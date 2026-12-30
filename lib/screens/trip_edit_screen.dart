import '../services/reusable_library_store.dart';
import '../widgets/inline_formatting.dart';
import '../widgets/carry_library_dialog.dart';
import '../services/carry_library.dart';
import '../widgets/pickup_library_dialog.dart';
import '../services/pickup_library.dart';
import '../widgets/text_formatting_tools.dart';
import '../widgets/trip_cover_picker.dart';
import '../widgets/gallery_order_editor.dart';
import '../widgets/batch_color_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/local_draft.dart';
import '../services/draft_store.dart';
import '../widgets/draft_preview.dart';
import '../widgets/page_layout_editor.dart';
import 'dart:convert';
import 'manager_tools_screen.dart';
import '../widgets/manager_navigation.dart';
import 'dart:io';
import '../widgets/device_cover_editor.dart';
import '../widgets/trip_editor_sections.dart';
import 'commerce_settings_screen.dart';
import '../services/trip_identity.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import '../providers/trips_provider.dart';
import '../providers/settings_provider.dart';
import '../services/image_upload_service.dart';
import '../services/photo_advice.dart';
import '../services/trips_parser.dart';
import '../services/trip_date_utils.dart';
import '../services/trip_editor_document.dart';
import '../services/trip_pricing.dart';
import '../services/trip_detail_defaults.dart';
import '../services/trip_brochure_service.dart';
import '../models/trip_section_settings.dart';
import '../models/trip_card_settings.dart';
import '../widgets/trip_section_settings_editor.dart';
import '../widgets/trip_card_settings_editor.dart';
import '../widgets/trip_content_editor.dart';
import '../models/trip_content_settings.dart';
import '../services/trip_content_service.dart';
import '../services/github_service.dart';
import 'trip_brochure_screen.dart';

class TripEditScreen extends StatefulWidget {
  final Map<String, dynamic>? trip;
  final int? index;
  final Future<String?> Function()? cardCoverUploader;
  final Widget Function(String path)? cardImagePreviewBuilder;
  final DateTime? referenceDate;
  final TripEditorSection initialSection;

  const TripEditScreen({
    super.key,
    this.trip,
    this.index,
    this.cardCoverUploader,
    this.cardImagePreviewBuilder,
    this.referenceDate,
    this.initialSection = TripEditorSection.all,
  });

  @override
  State<TripEditScreen> createState() => _TripEditScreenState();
}

class _TripEditScreenState extends State<TripEditScreen>
    with LocalDraft<TripEditScreen> {
  bool _allowLeave = false;
  bool _saving = false;
  @override
  bool get draftBusy => _saving;
  late final String _scope;
  final _sectionKeys = <String, GlobalKey>{};
  @override
  String get localScope => _scope;
  @override
  String get localSlot => 'trip:${widget.trip?['id'] ?? 'new'}';
  Map<String, dynamic>? get _publishedTrip => context
      .read<TripsProvider>()
      .baseTrips
      .where((t) => t['id'] == widget.trip?['id'])
      .firstOrNull;
  @override
  Map<String, dynamic>? get discardDraftBase {
    final published = _publishedTrip;
    return published == null
        ? super.discardDraftBase
        : publishedTripEditorDocument(published);
  }

  @override
  String get discardDraftExplanation => _publishedTrip == null
      ? super.discardDraftExplanation
      : 'Delete saved edits for this trip and return to its last loaded published version. Other trips and the live website will not change.';
  @override
  Future<void> afterDraftDeleted() async {
    if (widget.trip == null) return;
    final provider = context.read<TripsProvider>();
    if (provider.draftScope != localScope ||
        provider.isLoading ||
        !provider.hasCompleteRemoteSnapshot) {
      throw StateError('Reload this trip before deleting its draft.');
    }
    final published = _publishedTrip;
    if (published == null) return;
    final p = context.read<TripsProvider>();
    final index = p.trips.indexWhere((t) => t['id'] == published['id']);
    if (index >= 0) {
      p.updateTrip(index, published);
      await p.flushDraft();
      if (p.draftError != null)
        throw StateError('Could not save the restored workspace.');
    }
  }

  String _itineraryDayLabel(Object? day, int index) {
    final label = day?.toString().trim() ?? '';
    if (label.isEmpty) return 'Day ${index + 1}';
    return int.tryParse(label) == null ? label : 'Day $label';
  }

  bool _validPublicSlug(String slug) =>
      RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(slug) &&
      !const ['constructor', 'prototype', '__proto__'].contains(slug);

  String? _publicSlugError(String value) {
    final slug = value.trim();
    if (!_validPublicSlug(slug)) {
      return 'Use lowercase letters, numbers, hyphens or underscores.';
    }
    final currentId = widget.trip?['id']?.toString();
    for (final trip in context.read<TripsProvider>().trips) {
      if (trip['id']?.toString() == currentId) continue;
      final aliases = trip['previousSlugs'];
      if (trip['id'] == slug ||
          trip['publicSlug'] == slug ||
          (aliases is List && aliases.contains(slug))) {
        return 'This URL is already used by ${trip['title'] ?? trip['id']}.';
      }
    }
    return null;
  }

  Future<void> _copyTripLink(String url) async {
    var message = 'Trip link copied';
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {
      message = 'Could not copy the trip link.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _openLiveTrip() async {
    final published = _publishedTrip;
    if (published == null) return;
    final slug = (published['publicSlug'] ?? published['id']).toString();
    try {
      final opened = await launchUrl(
        Uri.https(
          'www.teamweekendtrekkers.com',
          '/trips/${Uri.encodeComponent(slug)}/',
        ),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('Could not open website');
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open the live trip. Try again.'),
          ),
        );
    }
  }

  Map<String, TextEditingController> get _textFields => {
    'publicSlug': _slugController,
    'departureTime': _departureTimeController,
    'videoUrl': _videoController,
    'title': _nameController,
    'location': _destinationController,
    'about': _descriptionController,
    'price': _priceController,
    'discountedPrice': _discountedPriceController,
    'groupSize': _groupSizeController,
    'pickupPoint': _pickupPointController,
    'image': _imageController,
    'badge': _badgeController,
    'distance': _distanceController,
    'elevation': _elevationController,
    'bestTime': _bestTimeController,
    'duration': _durationController,
  };
  @override
  Map<String, dynamic>? get currentDocument => {
    ...TripContentSettings.copy(_tripData),
    for (final entry in _textFields.entries) entry.key: entry.value.text,
    'availableDates': List<String>.from(_availableDates),
  };
  @override
  void applyDocument(Map<String, dynamic> value) {
    _tripData = TripContentSettings.copy(value);
    _customSlug = value['publicSlug'] != null && value['publicSlug'] != value['id'];
    _availableDates = List<String>.from(value['availableDates'] ?? []);
    for (final entry in _textFields.entries)
      entry.value.text = value[entry.key]?.toString() ?? '';
  }

  final _formKey = GlobalKey<FormState>();
  final _editorScroll = ScrollController();
  TripEditorSection _editingSection = TripEditorSection.all;
  late Map<String, dynamic> _tripData;
  Map<String, dynamic>? _sharedContent;
  String? _contentError;
  bool _contentLoading = false;
  Future<void> _loadSharedContent() async {
    if (_contentLoading) return;
    setState(() => _contentLoading = true);
    try {
      final cfg = await TripContentService(
        GitHubService(settings: context.read<SettingsProvider>().settings),
      ).load();
      if (mounted)
        setState(
          () => _sharedContent = Map<String, dynamic>.from(
            cfg['sections'] as Map,
          ),
        );
    } catch (e) {
      if (mounted) setState(() => _contentError = e.toString());
    } finally {
      if (mounted) setState(() => _contentLoading = false);
    }
  }

  // Controllers for text fields
  late TextEditingController _slugController;
  late TextEditingController _departureTimeController;
  late TextEditingController _nameController;
  late TextEditingController _destinationController;
  late TextEditingController _descriptionController;
  late TextEditingController _priceController;
  late TextEditingController _discountedPriceController;
  late TextEditingController _groupSizeController;
  late TextEditingController _pickupPointController;
  late TextEditingController _imageController;
  late TextEditingController _videoController;
  // Website-specific fields
  late TextEditingController _badgeController;
  late TextEditingController _distanceController;
  late TextEditingController _elevationController;
  late TextEditingController _bestTimeController;
  late TextEditingController _durationController;
  late List<String> _availableDates;

  bool get isEditing => widget.trip != null;
  bool _customSlug = false;
  void _suggestSlug(String name) {
    if (isEditing || _customSlug || name.trim().isEmpty) return;
    _slugController.text = TripIdentity.suggest(
      name, context.read<TripsProvider>().trips,
    );
  }

  @override
  void initState() {
    super.initState();
    _scope = DraftStore.scope(context.read<SettingsProvider>().settings);
    _editingSection = widget.initialSection;
    _tripData = TripContentSettings.copy(
      TripPricing.forEditor(widget.trip ?? _getDefaultTrip()),
    );

    if ((_tripData['departureCity'] ?? '').toString().trim().isEmpty) {
      _tripData['departureCity'] = 'Bengaluru';
    }
    _slugController = TextEditingController(
      text:
          _tripData['publicSlug']?.toString() ??
          _tripData['id']?.toString() ??
          '',
    );
    _departureTimeController = TextEditingController(
      text: TripDateUtils.departureClock(_tripData),
    );
    _slugController.addListener(_updateCardPreview);

    // Handle field name variations from parser (title/name, location/destination, about/description)
    _nameController = TextEditingController(
      text: _tripData['title'] ?? _tripData['name'] ?? '',
    );
    _destinationController = TextEditingController(
      text: _tripData['location'] ?? _tripData['destination'] ?? '',
    );
    _descriptionController = TextEditingController(
      text: _tripData['about'] ?? _tripData['description'] ?? '',
    );
    _priceController = TextEditingController(
      text: _tripData['price']?.toString() ?? '₹0',
    );
    _discountedPriceController = TextEditingController(
      text: _tripData['discountedPrice']?.toString() ?? '',
    );
    _groupSizeController = TextEditingController(
      text: _tripData['groupSize']?.toString() ?? '20',
    );
    _pickupPointController = TextEditingController(
      text: _tripData['pickupPoint'] ?? '',
    );
    _imageController = TextEditingController(text: _tripData['image'] ?? '');
    _videoController = TextEditingController(
      text: _tripData['videoUrl']?.toString() ?? '',
    );
    // Website-specific fields
    _badgeController = TextEditingController(
      text: _tripData['badge']?.toString() ?? 'Trek',
    );
    _distanceController = TextEditingController(
      text: _tripData['distance']?.toString() ?? '',
    );
    _elevationController = TextEditingController(
      text: _tripData['elevation']?.toString() ?? '',
    );
    _bestTimeController = TextEditingController(
      text: _tripData['bestTime']?.toString() ?? '',
    );
    _durationController = TextEditingController(
      text: _tripData['duration']?.toString() ?? '',
    );
    // Preserve remote labels until this trip is explicitly saved.
    final availableDates = _tripData['availableDates'] as List<dynamic>? ?? [];
    _availableDates = availableDates.map((date) => date.toString()).toList();
    for (final controller in [
      _nameController,
      _destinationController,
      _priceController,
      _durationController,
      _groupSizeController,
      _distanceController,
      _elevationController,
      _bestTimeController,
      _imageController,
      _videoController,
    ]) {
      controller.addListener(_updateCardPreview);
    }
    for (final controller in [
      _departureTimeController,
      _descriptionController,
      _discountedPriceController,
      _pickupPointController,
      _badgeController,
    ])
      controller.addListener(_updateCardPreview);
    startLocalDraft(currentDocument!);
  }

  void _updateCardPreview() {
    if (mounted) setState(() {});
  }

  Map<String, dynamic> _getDefaultTrip() {
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    return {
      'id': 'trip_$id',
      'name': '',
      'destination': '',
      'description': '',
      'image': '',
      'price': '₹0',
      'difficulty': 'Moderate',
      'groupSize': '',
      'pickupPoint': 'Bangalore',
      'departureCity': 'Bengaluru',
      'featured': false,
      'isActive': true,
      'badge': 'Trek',
      'distance': '',
      'elevation': '',
      'bestTime': '',
      'duration': '',
      'availableDates': <String>[],
      'highlights': <String>[],
      'itinerary': <Map<String, dynamic>>[],
      'inclusions': <String>[],
      'exclusions': <String>[],
      'thingsToCarry': <String>[],
      'galleryImages': <String>[],
      'boardingLocations': <Map<String, dynamic>>[],
    };
  }

  @override
  void dispose() {
    _editorScroll.dispose();
    _slugController.dispose();
    _departureTimeController.dispose();
    _nameController.dispose();
    _destinationController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _discountedPriceController.dispose();
    _groupSizeController.dispose();
    _pickupPointController.dispose();
    _imageController.dispose();
    _videoController.dispose();
    _badgeController.dispose();
    _distanceController.dispose();
    _elevationController.dispose();
    _bestTimeController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  void _changeEditingSection(TripEditorSection section) {
    setState(() => _editingSection = section);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editorScroll.hasClients) _editorScroll.jumpTo(0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _allowLeave || !hasLocalEdits,
      onPopInvokedWithResult: (didPop, result) async {
        if (!didPop && await leaveLocalDraft() && mounted) {
          setState(() => _allowLeave = true);
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(isEditing ? 'Edit Trip' : 'New Trip'),
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(
              _editingSection == TripEditorSection.all ? 70 : 84,
            ),
            child: TripEditorSectionPicker(
              value: _editingSection,
              onChanged: _changeEditingSection,
            ),
          ),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.save),
              onPressed: _saving ? null : _saveTrip,
              label: Text(_saving ? 'Saving…' : 'Save draft'),
            ),
            PopupMenuButton<String>(
              key: const Key('editor-quick-actions'),
              tooltip: 'Trip actions',
              enabled: !_saving,
              onSelected: (action) {
                switch (action) {
                  case 'pdf':
                    _openBrochure();
                  case 'preview':
                    _previewDraft();
                  case 'find':
                    _findEditorField();
                  case 'live':
                    _openLiveTrip();
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'preview',
                  child: ListTile(
                    leading: Icon(Icons.preview_outlined),
                    title: Text('Preview website draft'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'pdf',
                  enabled: !_contentLoading,
                  child: const ListTile(
                    leading: Icon(Icons.picture_as_pdf_outlined),
                    title: Text('Preview / share PDF'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                const PopupMenuItem(
                  value: 'find',
                  child: ListTile(
                    leading: Icon(Icons.search),
                    title: Text('Find an editor field'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                if (_publishedTrip != null)
                  const PopupMenuItem(
                    value: 'live',
                    child: ListTile(
                      leading: Icon(Icons.open_in_new),
                      title: Text('Open published trip'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
              ],
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final editor = CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.keyS, control: true):
                    _saveTrip,
              },
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1080),
                      child: SingleChildScrollView(
                        controller: _editorScroll,
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: visibleEditorChildren(_editingSection, [
                            localDraftBar(saveToWorkspace: _saveTrip),
                            Text(
                              isEditing
                                  ? 'Update trip details'
                                  : 'Create a new trip',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Choose a section above, preview your draft, then save it to the workspace. Publish separately when ready.',
                              style: TextStyle(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 20),
                            // Basic Info Card
                            _buildSectionCard(
                              title: 'Basic Information',
                              children: [
                                TextFormField(
                                  key: const ValueKey('trip-name'),
                                  controller: _nameController,
                                  onChanged: _suggestSlug,
                                  contextMenuBuilder: formattingContextMenu,
                                  decoration: const InputDecoration(
                                    labelText: 'Trip Name *',
                                    border: OutlineInputBorder(),
                                    prefixIcon: Icon(Icons.title),
                                  ),
                                  validator: (v) =>
                                      v?.isEmpty == true ? 'Required' : null,
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  key: const ValueKey('trip-destination'),
                                  controller: _destinationController,
                                  contextMenuBuilder: formattingContextMenu,
                                  decoration: const InputDecoration(
                                    labelText: 'Destination *',
                                    border: OutlineInputBorder(),
                                    prefixIcon: Icon(Icons.location_on),
                                  ),
                                  validator: (v) =>
                                      v?.isEmpty == true ? 'Required' : null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            _buildSectionCard(
                              title: 'Website URL & Booking Cutoff',
                              children: [
                                TextFormField(
                                  key: const Key('trip-public-slug'),
                                  controller: _slugController,
                                  onChanged: (text) => _customSlug = text.isNotEmpty,
                                  decoration: const InputDecoration(
                                    labelText: 'Public URL slug',
                                    helperText:
                                        'The new URL goes live after you publish.',
                                    border: OutlineInputBorder(),
                                  ),
                                  validator: (value) => _publicSlugError(value ?? ''),
                                ),
                                const SizedBox(height: 8),
                                ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: _slugController,
                                  builder: (context, value, _) {
                                    final slug = value.text.trim();
                                    final error = _publicSlugError(slug);
                                    if (error != null) return Text(error);
                                    final url = Uri(
                                      scheme: 'https',
                                      host: 'www.teamweekendtrekkers.com',
                                      pathSegments: ['trips', slug, ''],
                                    ).toString();
                                    return Row(
                                      children: [
                                        Expanded(child: SelectableText(url)),
                                        IconButton(
                                          tooltip: 'Copy trip link',
                                          onPressed: () => _copyTripLink(url),
                                          icon: const Icon(Icons.copy_outlined),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  key: const Key('trip-departure-time'),
                                  controller: _departureTimeController,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Departure time in India (HH:mm)',
                                    helperText:
                                        'Bookings close 24 hours after this time on the first departure day',
                                    border: OutlineInputBorder(),
                                  ),
                                  validator: (value) =>
                                      RegExp(
                                        r'^([01]\d|2[0-3]):[0-5]\d$',
                                      ).hasMatch(value ?? '')
                                      ? null
                                      : 'Use 24-hour time, for example 22:00',
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            // About Trip Card
                            _buildSectionCard(
                              title: 'About This Trip',
                              children: [
                                TextFormField(
                                  key: const ValueKey('trip-about'),
                                  controller: _descriptionController,
                                  contextMenuBuilder: formattingContextMenu,
                                  decoration: const InputDecoration(
                                    labelText: 'Trip Description / About',
                                    hintText:
                                        'Describe the trip experience, what makes it special, scenic beauty, etc.',
                                    border: OutlineInputBorder(),
                                    alignLabelWithHint: true,
                                  ),
                                  maxLines: 8,
                                  minLines: 5,
                                ),
                                TextFormattingTools(
                                  controller: _descriptionController,
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Date & Pricing Card
                            _buildSectionCard(
                              title: 'Date & Pricing',
                              children: [
                                if(widget.trip?['id']!=null)
                                  OutlinedButton.icon(icon:const Icon(Icons.account_balance_outlined),label:const Text('Trip payment account'),onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>CommerceSettingsScreen(tripId:widget.trip!['id'])))),
                                _responsivePair(
                                  TextFormField(
                                    key: const Key('trip-price'),
                                    controller: _priceController,
                                    decoration: const InputDecoration(
                                      labelText: 'Price (₹) *',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.currency_rupee),
                                    ),
                                    keyboardType: TextInputType.number,
                                    validator: (v) =>
                                        v?.isEmpty == true ? 'Required' : null,
                                  ),
                                  TextFormField(
                                    key: const Key('trip-discount-price'),
                                    controller: _discountedPriceController,
                                    decoration: const InputDecoration(
                                      labelText: 'Discounted Price (₹)',
                                      helperText:
                                          'Optional. Enter a lower amount than Price to show a discount.',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.local_offer),
                                    ),
                                    keyboardType: TextInputType.number,
                                    validator: (value) =>
                                        (value ?? '').trim().isEmpty ||
                                            TripPricing.lower(
                                              TripPricing.amount(
                                                _priceController.text,
                                              ),
                                              TripPricing.amount(value),
                                            )
                                        ? null
                                        : 'Enter a positive discount price below the original price.',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Trip Details Card
                            _buildSectionCard(
                              title: 'Trip Details',
                              children: [
                                _responsivePair(
                                  DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue:
                                        (_tripData['difficulty'] ?? 'Moderate')
                                            .toString(),
                                    decoration: const InputDecoration(
                                      labelText: 'Difficulty',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.trending_up),
                                    ),
                                    items:
                                        <String>{
                                              'Easy',
                                              'Easy-Moderate',
                                              'Moderate',
                                              'Moderate-Hard',
                                              'Challenging',
                                              'Difficult',
                                              'Extreme',
                                              // Retain a valid value introduced by the website
                                              // even before this app has learned its label.
                                              if ((_tripData['difficulty'] ??
                                                      '')
                                                  .toString()
                                                  .isNotEmpty)
                                                _tripData['difficulty']
                                                    .toString(),
                                            }
                                            .map(
                                              (d) => DropdownMenuItem(
                                                value: d,
                                                child: Text(d),
                                              ),
                                            )
                                            .toList(),
                                    onChanged: (v) {
                                      setState(() {
                                        _tripData['difficulty'] = v;
                                      });
                                    },
                                  ),
                                  TextFormField(
                                    controller: _groupSizeController,
                                    decoration: const InputDecoration(
                                      labelText: 'Group Size',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.group),
                                    ),
                                    keyboardType: TextInputType.number,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                DropdownButtonFormField<int>(
                                  key: ValueKey(
                                    'trip-max-travellers-${_tripData['maxTravellers'] ?? 50}',
                                  ),
                                  initialValue:
                                      _tripData['maxTravellers'] is int &&
                                          (_tripData['maxTravellers'] as int) >=
                                              1 &&
                                          (_tripData['maxTravellers'] as int) <=
                                              50
                                      ? _tripData['maxTravellers'] as int
                                      : 50,
                                  decoration: const InputDecoration(
                                    labelText: 'Maximum travellers per booking',
                                    helperText:
                                        'Limit the traveller selector and checkout for this trip.',
                                    helperMaxLines: 2,
                                    border: OutlineInputBorder(),
                                    prefixIcon: Icon(Icons.people_outline),
                                  ),
                                  items: [
                                    for (var count = 1; count <= 50; count++)
                                      DropdownMenuItem(
                                        value: count,
                                        child: Text('$count travellers'),
                                      ),
                                  ],
                                  onChanged: (value) {
                                    if (value != null)
                                      setState(
                                        () =>
                                            _tripData['maxTravellers'] = value,
                                      );
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Website Fields Card (badge, distance, elevation, etc.)
                            _buildSectionCard(
                              title: 'Website Display Fields',
                              children: [
                                _responsivePair(
                                  TextFormField(
                                    controller: _badgeController,
                                    decoration: const InputDecoration(
                                      labelText: 'Badge/Type',
                                      hintText: 'e.g., Weekend Trek, Road Trip',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.label),
                                    ),
                                  ),
                                  TextFormField(
                                    controller: _durationController,
                                    decoration: InputDecoration(
                                      labelText: 'Duration',
                                      hintText: 'Choose a preset or type a duration',
                                      border: const OutlineInputBorder(),
                                      prefixIcon: const Icon(Icons.schedule),
                                      suffixIcon: PopupMenuButton<String>(
                                        tooltip: 'Choose trip duration',
                                        onSelected: (duration) => _durationController.text = duration,
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(value: '2D/1N', child: Text('2 Days / 1 Night')),
                                          PopupMenuItem(value: '3D/2N', child: Text('3 Days / 2 Nights')),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _responsivePair(
                                  TextFormField(
                                    controller: _distanceController,
                                    decoration: const InputDecoration(
                                      labelText: 'Distance',
                                      hintText: 'e.g., 15-20 km',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.straighten),
                                    ),
                                  ),
                                  TextFormField(
                                    controller: _elevationController,
                                    decoration: const InputDecoration(
                                      labelText: 'Elevation',
                                      hintText: 'e.g., 1,420 m',
                                      border: OutlineInputBorder(),
                                      prefixIcon: Icon(Icons.terrain),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _bestTimeController,
                                  decoration: const InputDecoration(
                                    labelText: 'Best Time to Visit',
                                    hintText: 'e.g., Oct - Feb',
                                    border: OutlineInputBorder(),
                                    prefixIcon: Icon(Icons.wb_sunny),
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                            ),
                            const SizedBox(height: 16),

                            _buildSectionCard(
                              title: 'Departure Dates',
                              children: [
                                if (_editingSection == TripEditorSection.dates)
                                  const Text('Tap a departure row to set remaining seats. Leave blank to hide the count.'),
                                _buildAvailableDatesEditor(),
                              ],
                            ),
                            const SizedBox(height: 16),
                            // Image Card
                            _buildSectionCard(
                              title: 'Display Image — card 16:9 (1600×900 px)',
                              children: [
                                TripCoverPicker(
                                  controller: _imageController,
                                  galleryPhotos: List<String>.from(
                                    _tripData['galleryImages'] ?? [],
                                  ),
                                  onUpload: () => _pickAndUploadMainImage(),
                                  onCamera: () =>
                                      _pickAndUploadMainImage(fromCamera: true),
                                  onLibrary: () async {
                                    final photo = await Navigator.push<String>(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) =>
                                            const ManagerToolsScreen(
                                              tool: ManagerDestination.library,
                                              choosePhoto: true,
                                            ),
                                      ),
                                    );
                                    if (photo != null && mounted)
                                      _imageController.text = photo;
                                  },
                                  previewBuilder: (path) => Image.network(
                                    _getImageUrl(path),
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    errorBuilder: (_, _, _) => Container(
                                      padding: const EdgeInsets.all(12),
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerLow,
                                      child: const Center(
                                        child: Text(
                                          'Photo could not load. Check your connection or choose another photo.',
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                ValueListenableBuilder<TextEditingValue>(
                                  valueListenable: _imageController,
                                  builder: (context, value, _) {
                                    final path = value.text.trim();
                                    if (path.isEmpty) return const SizedBox.shrink();
                                    return OutlinedButton.icon(
                                      onPressed: () => _showDeviceImagePreview(path),
                                      icon: const Icon(Icons.devices_outlined),
                                      label: const Text('Preview on devices'),
                                    );
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            if (_editingSection == TripEditorSection.photos) TripEditorPanel(section: TripEditorSection.photos, child: PageLayoutEditor(
                              trip: {..._tripData, 'videoUrl': _videoController.text},
                              imageUrl: _getImageUrl,
                              onChange: (key, value) => setState(() {
                                if (value == null) {
                                  _tripData.remove(key);
                                } else {
                                  _tripData[key] = value;
                                }
                              }),
                            )),
                            _buildSectionCard(
                              title: 'Trip video',
                              children: [
                                TextFormField(
                                  key: const Key('trip-video-url'),
                                  controller: _videoController,
                                  keyboardType: TextInputType.url,
                                  decoration: const InputDecoration(
                                    labelText: 'YouTube or Instagram Reel link',
                                    helperText:
                                        'Use a YouTube video, Short, or public Instagram Reel.',
                                    helperMaxLines: 2,
                                    border: OutlineInputBorder(),
                                  ),
                                  validator: (value) =>
                                      value == null ||
                                          value.trim().isEmpty ||
                                          TripsParser.isTripVideoUrl(value)
                                      ? null
                                      : 'Enter a valid HTTPS YouTube or Instagram Reel link.',
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Featured Toggle & Active Status
                            _buildSectionCard(
                              title: 'Visibility',
                              children: [
                                SwitchListTile(
                                  title: const Text('Active Trip'),
                                  subtitle: Text(
                                    _tripData['isActive'] == false
                                        ? 'Trip is greyed out and hidden from bookings'
                                        : 'Trip is visible and available for booking',
                                  ),
                                  value: _tripData['isActive'] ?? true,
                                  activeTrackColor: Colors.green[200],
                                  onChanged: (v) {
                                    setState(() {
                                      _tripData['isActive'] = v;
                                    });
                                  },
                                ),
                                const Divider(),
                                SwitchListTile(
                                  title: const Text('Featured Trip'),
                                  subtitle: const Text(
                                    'Mark this trip as featured',
                                  ),
                                  value: _tripData['featured'] ?? false,
                                  onChanged: (v) {
                                    setState(() {
                                      _tripData['featured'] = v;
                                    });
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Highlights Card
                            _buildListSection(
                              title: 'Highlights',
                              items: List<String>.from(
                                _tripData['highlights'] ?? [],
                              ),
                              reorderField: 'highlights',
                              onAdd: () => _addListItem('highlights'),
                              onRemove: (index) =>
                                  _removeListItem('highlights', index),
                              onEdit: (index, value) =>
                                  _editListItem('highlights', index, value),
                            ),
                            const SizedBox(height: 16),

                            // Itinerary Card
                            _buildItinerarySection(),
                            const SizedBox(height: 16),

                            // Inclusions Card
                            _buildListSection(
                              title: 'Inclusions',
                              reorderField: 'inclusions',
                              items: List<String>.from(
                                _tripData['inclusions'] ?? [],
                              ),
                              onAdd: () => _addListItem('inclusions'),
                              onRemove: (index) =>
                                  _removeListItem('inclusions', index),
                              onEdit: (index, value) =>
                                  _editListItem('inclusions', index, value),
                            ),
                            const SizedBox(height: 16),

                            // Exclusions Card
                            _buildListSection(
                              title: 'Exclusions',
                              reorderField: 'exclusions',
                              items: List<String>.from(
                                _tripData['exclusions'] ?? [],
                              ),
                              onAdd: () => _addListItem('exclusions'),
                              onRemove: (index) =>
                                  _removeListItem('exclusions', index),
                              onEdit: (index, value) =>
                                  _editListItem('exclusions', index, value),
                            ),
                            const SizedBox(height: 16),

                            // Things to Carry Card
                            _buildTripDetailListSection(
                              field: 'thingsToCarry',
                              title: 'Things to Carry',
                              defaults: TripDetailDefaults.thingsToCarry,
                            ),
                            const SizedBox(height: 16),

                            _buildTripDetailListSection(
                              field: 'perfectFor',
                              title: 'Perfect For',
                              defaults: TripDetailDefaults.perfectFor,
                            ),
                            const SizedBox(height: 16),

                            // Website display preferences do not alter trip or PDF content.
                            TripEditorPanel(
                              section: TripEditorSection.website,
                              child: TripSectionSettingsEditor(
                                key: const ValueKey('website-section-display'),
                                expandedSections:
                                    TripSectionSettings.expandedFor(_tripData),
                                onChanged: (sections) => setState(() {
                                  _tripData['expandedSections'] = sections;
                                }),
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Boarding Locations Card
                            _buildSectionCard(
                              title: 'Pickup summary',
                              children: [
                                TextFormField(
                                  controller: _pickupPointController,
                                  decoration: const InputDecoration(
                                    labelText: 'Pickup Point',
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ],
                            ),
                            _buildBoardingLocationsSection(),
                            const SizedBox(height: 16),

                            // Gallery Images Card
                            TripEditorPanel(
                              section: TripEditorSection.photos,
                            child: DeviceCoverEditor(
                                trip: _tripData,
                                defaultImage: _imageController.text,
                                imageUrl: _getImageUrl,
                                onChanged: (field, path) => setState(() {
                                  if (path == null) {
                                    _tripData.remove(field);
                                  } else {
                                    _tripData[field] = path;
                                  }
                                }),
                              ),
                            ),
                            _buildGallerySection(),
                            TripEditorPanel(
                              section: TripEditorSection.photos,
                              child: Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: BatchColorPicker(
                                    value:
                                        _tripData['batchColor'] as String? ??
                                        defaultBatchColor(
                                          _tripData['id']?.toString(),
                                        ),
                                    onChanged: (value) => setState(
                                      () => _tripData['batchColor'] = value,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            const SizedBox(height: 16),

                            // Optional card controls follow every existing editor section.
                            _buildWebsiteCardEditor(),
                            const SizedBox(height: 32),

                            if (_sharedContent != null)
                              TripEditorPanel(
                                section: TripEditorSection.website,
                                child: TripContentEditor(
                                  value: Map<String, dynamic>.from(
                                    _tripData['contentSections'] as Map? ?? {},
                                  ),
                                  defaults: _sharedContent!,
                                  trip: {
                                    ..._tripData,
                                    'duration': _durationController.text,
                                    'location': _destinationController.text,
                                    'distance': _distanceController.text,
                                    'groupSize': _groupSizeController.text,
                                    'elevation': _elevationController.text,
                                    'bestTime': _bestTimeController.text,
                                  },
                                  onChanged: (v) => setState(
                                    () => _tripData['contentSections'] = v,
                                  ),
                                ),
                              ),
                            if (_sharedContent == null)
                              TripEditorPanel(
                                section: TripEditorSection.website,
                                child: ListTile(
                                  title: const Text(
                                    'Customisable trip sections',
                                  ),
                                  subtitle: Text(
                                    _contentError ??
                                        'Load shared content to customise this trip’s sections.',
                                  ),
                                  trailing: FilledButton(
                                    onPressed: _contentLoading
                                        ? null
                                        : _loadSharedContent,
                                    child: Text(
                                      _contentLoading
                                          ? 'Loading…'
                                          : 'Open editor',
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 16),
                            // Save Button
                            FilledButton.icon(
                              onPressed: _saveTrip,
                              icon: const Icon(Icons.save),
                              label: Text(
                                isEditing ? 'Update Trip' : 'Create Trip',
                              ),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.all(16),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            return constraints.maxWidth >= 1100
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 3, child: editor),
                      SizedBox(
                        width: 420,
                        child: DraftPreview(
                          settings: context.read<SettingsProvider>().settings,
                          trip: currentDocument,
                          sharedContent: _sharedContent,
                        ),
                      ),
                    ],
                  )
                : editor;
          },
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Save draft keeps your edits in the workspace. Review & publish makes them public.',
                  key: const Key('editor-publish-help'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 6),
                if (_editingSection != TripEditorSection.all) ...[
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        key: const Key('editor-guided-back'),
                        onPressed:
                            _saving ||
                                _editingSection == TripEditorSection.basics
                            ? null
                            : () => _changeEditingSection(
                                TripEditorSection.values[_editingSection.index -
                                    1],
                              ),
                        icon: const Icon(Icons.arrow_back, size: 18),
                        label: const Text('Back'),
                      ),
                      TextButton.icon(
                        key: const Key('editor-guided-next'),
                        onPressed: _saving
                            ? null
                            : _editingSection == TripEditorSection.website
                            ? _previewDraft
                            : () => _changeEditingSection(
                                TripEditorSection.values[_editingSection.index +
                                    1],
                              ),
                        icon: Icon(
                          _editingSection == TripEditorSection.website
                              ? Icons.preview_outlined
                              : Icons.arrow_forward,
                          size: 18,
                        ),
                        label: Text(
                          _editingSection == TripEditorSection.website
                              ? 'Review preview'
                              : 'Next section',
                        ),
                      ),
                    ],
                  ),
                ],
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _previewDraft,
                        icon: const Icon(Icons.preview_outlined),
                        label: const Text('Preview draft'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        key: const Key('editor-save-draft'),
                        onPressed: _saving ? null : _saveTrip,
                        icon: const Icon(Icons.save_outlined),
                        label: Text(_saving ? 'Saving…' : 'Save draft'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWebsiteCardEditor() => TripEditorPanel(
    section: TripEditorSection.website,
    child: TripCardSettingsEditor(
      key: const Key('website-trip-card'),
      trip: {
        ..._tripData,
        'title': _nameController.text,
        'location': _destinationController.text,
        'image': _imageController.text,
        'price': _priceController.text,
        'duration': _durationController.text,
        'availableDates': _availableDates,
      },
      referenceDate: widget.referenceDate,
      onChanged: (field, value) => setState(() {
        if (value == null) {
          _tripData.remove(field);
        } else {
          _tripData[field] = value;
        }
      }),
      onChooseCover: () async {
        final photo = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            builder: (_) => const ManagerToolsScreen(
              tool: ManagerDestination.library,
              choosePhoto: true,
            ),
          ),
        );
        if (photo != null && mounted)
          setState(() => _tripData['cardImage'] = photo);
      },
      onUploadCover: widget.cardCoverUploader ?? _uploadCardCover,
      imagePreviewBuilder:
          widget.cardImagePreviewBuilder ??
          (path) => Image.network(
            _getImageUrl(path),
            width: double.infinity,
            height: 200,
            fit: BoxFit.cover,
            alignment: switch (_tripData['cardFocalPoint']) {
              'top' => Alignment.topCenter,
              'bottom' => Alignment.bottomCenter,
              'left' => Alignment.centerLeft,
              'right' => Alignment.centerRight,
              _ => Alignment.center,
            },
            errorBuilder: (_, _, _) => const SizedBox(
              height: 150,
              child: Center(child: Icon(Icons.broken_image, size: 48)),
            ),
          ),
    ),
  );

  Future<void> _showDeviceImagePreview(String mainImage) async {
    final cardOverride = _tripData['cardImage']?.toString().trim() ?? '';
    final gallery = (_tripData['galleryImages'] as List? ?? [])
        .whereType<String>()
        .where((path) => path.startsWith('images/') && !path.contains('..'));
    final cardImage = cardOverride.isEmpty ? mainImage : cardOverride;
    final pageImage = gallery.firstOrNull ?? mainImage;
    var selected = 0;
    const devices = ['Phone', 'Tablet', 'Desktop'];
    const galleryRatios = [16 / 10, 16 / 9, 4 / 3];

    Widget crop(String path, double ratio, Object? focal) => AspectRatio(
      aspectRatio: ratio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          _getImageUrl(path),
          fit: BoxFit.cover,
          alignment: switch (focal) {
            'top' => Alignment.topCenter,
            'bottom' => Alignment.bottomCenter,
            'left' => Alignment.centerLeft,
            'right' => Alignment.centerRight,
            _ => Alignment.center,
          },
          errorBuilder: (_, _, _) => const Center(
            child: Text('Could not load the image.'),
          ),
        ),
      ),
    );

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Preview on devices'),
          content: SizedBox(
            width: 510,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (var i = 0; i < devices.length; i++)
                        ChoiceChip(
                          label: Text(devices[i]),
                          selected: selected == i,
                          onSelected: (_) => setDialogState(() => selected = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(cardOverride.isEmpty ? 'Trip list card' : 'Trip list card · separate cover'),
                  const SizedBox(height: 6),
                  crop(cardImage, selected == 0 ? 1.9 : 16 / 9, _tripData['cardFocalPoint']),
                  const SizedBox(height: 14),
                  Text(gallery.isEmpty ? 'Trip page gallery' : 'Trip page gallery · first gallery photo'),
                  const SizedBox(height: 6),
                  crop(pageImage, galleryRatios[selected], _tripData['imageFocalPoint']),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  void _previewDraft() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Draft website preview')),
          body: DraftPreview(
            settings: context.read<SettingsProvider>().settings,
            trip: currentDocument,
            sharedContent: _sharedContent,
          ),
        ),
      ),
    );
  }

  Future<void> _findEditorField() async {
    final fields = {
      'Name, destination, description, difficulty': 'Basic Information',
      'Dates': 'Departure Dates',
      'Price and discount': 'Date & Pricing',
      'Pickup locations': 'Boarding Locations',
      'Trip video, YouTube or Instagram Reel': 'Trip video',
      'Photos': 'Display Image — card 16:9 (1600×900 px)',
      'Visibility': 'Visibility',
      'URL and booking cutoff': 'Website URL & Booking Cutoff',
      'Maximum travellers per booking': 'Trip Details',
      'Duration, distance, elevation': 'Website Display Fields',
      'Daily itinerary and activities': 'Itinerary & highlights',
      'Packing list and things to carry': 'Things to Carry',
      'Inclusions and exclusions': 'Inclusions',
      'FAQs, cancellation, highlights': 'Website sections',
    };
    String search = '';
    final field = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Find an editor field'),
          content: SizedBox(
            width: 540,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Search fields'),
                  onChanged: (v) => set(() => search = v),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final entry in fields.entries.where(
                        (e) =>
                            e.key.toLowerCase().contains(search.toLowerCase()),
                      ))
                        ListTile(
                          title: Text(entry.key),
                          onTap: () => Navigator.pop(ctx, entry.value),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
    if (field == null || !mounted) return;
    setState(
      () => _editingSection = field == 'Website sections'
          ? TripEditorSection.website
          : field == 'Itinerary & highlights'
          ? TripEditorSection.itinerary
          : editorSectionFor(field),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _sectionKeys[field]?.currentContext;
      if (ctx != null)
        Scrollable.ensureVisible(ctx);
      else if (_editorScroll.hasClients)
        _editorScroll.jumpTo(0);
    });
  }

  Widget _buildSectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return TripEditorPanel(
      section: editorSectionFor(title),
      child: Card(
        key: _sectionKeys.putIfAbsent(title, () => GlobalKey()),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _responsivePair(Widget first, Widget second) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 640) {
          return Column(children: [first, const SizedBox(height: 16), second]);
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: 16),
            Expanded(child: second),
          ],
        );
      },
    );
  }

  Widget _buildTripDetailListSection({
    required String field,
    required String title,
    required List<String> defaults,
  }) {
    return TripEditorPanel(
      section: editorSectionFor(title),
      child: Column(
        key: ValueKey('trip-detail-list-$field'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildListSection(
            title: title,
            reorderField: field == 'thingsToCarry' ? field : null,
            items: List<String>.from(_tripData[field] ?? []),
            onAdd: () => _addListItem(field),
            onRemove: (index) => _removeListItem(field, index),
            onEdit: (index, value) => _editListItem(field, index, value),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Shown on this trip’s website page. An empty list stays hidden. Use defaults to insert: '
                  '${defaults.join(', ')}.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                TextButton.icon(
                  key: ValueKey('use-defaults-$field'),
                  onPressed: () => setState(() {
                    _tripData[field] = List<String>.from(defaults);
                  }),
                  icon: const Icon(Icons.restore),
                  label: const Text('Use defaults'),
                ),
                if (field == 'thingsToCarry')
                  OutlinedButton.icon(
                    key: const Key('reuse-carry-items'),
                    onPressed: _reuseCarryItems,
                    icon: const Icon(Icons.playlist_add),
                    label: const Text('Reuse things to carry'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _reuseCarryItems() async {
    final current = List<String>.from(_tripData['thingsToCarry'] ?? []);
    final result = await showDialog<List<String>>(
      context: context,
      builder: (_) => CarryLibraryDialog(
        current: current,
        store: ReusableLibraryStore(
          kind: 'carry',
          scope: DraftStore.scope(context.read<SettingsProvider>().settings),
        ),
        entries: buildCarryLibrary([
          ...context.read<TripsProvider>().trips,
          _tripData,
        ]),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _tripData['thingsToCarry'] = result);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Packing items added to this draft. Other trips are unchanged.',
        ),
      ),
    );
  }

  Widget _buildListSection({
    required String title,
    String? reorderField,
    required List<String> items,
    required VoidCallback onAdd,
    required Function(int) onRemove,
    required Function(int, String) onEdit,
  }) {
    return TripEditorPanel(
      section: editorSectionFor(title),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (reorderField != null && items.length > 1)
                        IconButton(
                          tooltip: 'Reorder $title',
                          icon: const Icon(Icons.swap_vert),
                          onPressed: () =>
                              _reorderList(reorderField, title, items),
                        ),
                      IconButton(
                        icon: const Icon(Icons.add_circle),
                        onPressed: onAdd,
                        color: Colors.green,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Text(
                  'No items yet. Tap + to add.',
                  style: TextStyle(color: Colors.grey[500]),
                )
              else
                ...items.asMap().entries.map((entry) {
                  final index = entry.key;
                  final item = entry.value;
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      radius: 12,
                      child: Text(
                        '${index + 1}',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    title: FormattedText(item),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, size: 20),
                          onPressed: () async {
                            final newValue = await _showEditDialog(item);
                            if (newValue != null) {
                              onEdit(index, newValue);
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.delete,
                            size: 20,
                            color: Colors.red,
                          ),
                          onPressed: () => onRemove(index),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildItinerarySection() {
    final itinerary = List<Map<String, dynamic>>.from(
      _tripData['itinerary'] ?? [],
    );

    return TripEditorPanel(
      section: TripEditorSection.itinerary,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  const Text(
                    'Itinerary',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle),
                    onPressed: _addItineraryDay,
                    color: Colors.green,
                  ),
                  OutlinedButton.icon(
                    key: const Key('trip-brochure'),
                    onPressed: _contentLoading ? null : _openBrochure,
                    icon: const Icon(Icons.picture_as_pdf),
                    label: Text(
                      _contentLoading
                          ? 'Loading trip sections…'
                          : 'Brochure (PDF)',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (itinerary.isEmpty)
                Text(
                  'No itinerary yet. Tap + to add days.',
                  style: TextStyle(color: Colors.grey[500]),
                )
              else
                ...itinerary.asMap().entries.map((entry) {
                  final index = entry.key;
                  final day = entry.value;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: Colors.grey[50],
                    child: ListTile(
                      title: Text(
                        '${_itineraryDayLabel(day['day'], index)}: ${day['title'] ?? ''}',
                      ),
                      subtitle: Text(
                        day['description'] ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit, size: 20),
                            onPressed: () => _editItineraryDay(index),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete,
                              size: 20,
                              color: Colors.red,
                            ),
                            onPressed: () {
                              setState(() {
                                itinerary.removeAt(index);
                                _tripData['itinerary'] = itinerary;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  void _openBrochure() async {
    if (_sharedContent == null &&
        context.read<SettingsProvider>().settings.isConfigured) {
      await _loadSharedContent();
      if (!mounted) return;
      if (_sharedContent == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not load shared website sections. Reload them in Website sections before exporting the complete brochure.',
            ),
          ),
        );
        return;
      }
    }
    try {
      final draft = <String, dynamic>{
        ..._tripData,
        'title': _nameController.text,
        'location': _destinationController.text,
        'about': _descriptionController.text,
        'price': _priceController.text,
        'duration': _durationController.text,
        'distance': _distanceController.text,
        'elevation': _elevationController.text,
        'groupSize': _groupSizeController.text,
        'availableDates': List<String>.from(_availableDates),
      };
      draft.remove('originalPrice');
      draft['discountedPrice'] = TripPricing.amount(
        _discountedPriceController.text,
      );
      final brochure = TripBrochure.fromTrip(
        TripPricing.forPublication(draft),
        whatsapp: context.read<SettingsProvider>().settings.whatsappNumber,
        sharedContent: _sharedContent,
      );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TripBrochureScreen(brochure: brochure),
        ),
      );
    } catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to preview brochure: $error')),
      );
    }
  }

  Widget _buildGallerySection() {
    final galleryImages = List<String>.from(_tripData['galleryImages'] ?? []);

    return TripEditorPanel(
      section: TripEditorSection.photos,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Gallery Photos — 4:3 (1600×1200 px)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.add_photo_alternate),
                        onPressed: () => _pickAndUploadImage(),
                        color: Colors.green,
                        tooltip: 'Upload from gallery',
                      ),
                      IconButton(
                        icon: const Icon(Icons.camera_alt),
                        onPressed: () => _pickAndUploadImage(fromCamera: true),
                        color: Colors.blue,
                        tooltip: 'Take photo',
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Drag the handle to change gallery and slideshow order. The trip-card cover is selected separately. Recommended originals: 4:3. Cards use a 16:9 crop; original images are retained.',
              ),
              const SizedBox(height: 8),
              const Text('Booking email photo',style:TextStyle(fontWeight:FontWeight.bold)),
              const Text('Automatic uses the first gallery photo, then the trip cover. Select a photo below to keep it even when you reorder. Publish to apply.'),
              Wrap(spacing:8,children:[
                ChoiceChip(label:const Text('Automatic'),selected:!galleryImages.contains(_tripData['emailPhoto']),
                    onSelected:(_)=>setState(()=>_tripData.remove('emailPhoto'))),
              ]),
              if(galleryImages.isNotEmpty) SizedBox(height:96,child:ListView.separated(
                 scrollDirection:Axis.horizontal,itemCount:galleryImages.length,
                 separatorBuilder:(_,__)=>const SizedBox(width:8),
                 itemBuilder:(context,index){
                   final path=galleryImages[index];
                   final selected=path==(_tripData['emailPhoto']??galleryImages.first);
                   return Semantics(selected:selected,button:true,label:'Use gallery photo ${index+1} for booking emails',
                     child:InkWell(onTap:()=>setState(()=>_tripData['emailPhoto']=path),
                       child:Container(width:125,decoration:BoxDecoration(border:Border.all(width:3,color:selected?Theme.of(context).colorScheme.primary:Colors.transparent)),
                       child:Stack(fit:StackFit.expand,children:[
                         Image.network(_getImageUrl(path),fit:BoxFit.contain,cacheWidth:280,errorBuilder:(_,__,___)=>const Icon(Icons.broken_image)),
                         if(selected)const Align(alignment:Alignment.topRight,child:CircleAvatar(radius:13,child:Icon(Icons.check,size:18))),
                       ]))));
                 })),
              const Divider(),
              if (galleryImages.isEmpty)
                Text(
                  'No gallery images yet. Tap icons to add photos.',
                  style: TextStyle(color: Colors.grey[500]),
                )
              else
                GalleryOrderEditor(
                  photos: galleryImages,
                  imageBuilder: (imagePath) => Image.network(
                    _getImageUrl(imagePath),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const ColoredBox(
                      color: Colors.black12,
                      child: Icon(Icons.broken_image),
                    ),
                  ),
                  onChanged: (photos) =>
                      setState(() => _tripData['galleryImages'] = photos),
                  onRemove: _removeGalleryImage,
                ),
              const SizedBox(height: 8),
              // Manual path input
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      decoration: const InputDecoration(
                        hintText: 'Or enter image path manually',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onSubmitted: (value) {
                        if (value.isNotEmpty) {
                          setState(() {
                            galleryImages.add(value);
                            _tripData['galleryImages'] = galleryImages;
                          });
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickAndUploadImage({bool fromCamera = false}) async {
    final picker = ImagePicker();
    final List<XFile> pickedFiles;

    if (fromCamera) {
      final photo = await picker.pickImage(source: ImageSource.camera);
      pickedFiles = photo != null ? [photo] : [];
    } else {
      pickedFiles = await picker.pickMultiImage();
    }

    if (pickedFiles.isEmpty) return;

    // Show loading dialog
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Uploading images...'),
          ],
        ),
      ),
    );

    try {
      final settings = context.read<SettingsProvider>().settings;
      final uploadService = ImageUploadService(settings: settings);
      final tripId =
          _tripData['id']?.toString() ??
          'trip_${DateTime.now().millisecondsSinceEpoch}';

      final galleryImages = List<String>.from(_tripData['galleryImages'] ?? []);

      for (final pickedFile in pickedFiles) {
        final file = File(pickedFile.path);
        final result = await uploadService.uploadImage(
          imageFile: file,
          tripId: tripId,
        );

        if (result.success && result.imagePath != null) {
          galleryImages.add(result.imagePath!);
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to upload: ${result.error}')),
            );
          }
        }
      }

      setState(() {
        _tripData['galleryImages'] = galleryImages;
      });
    } finally {
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
      }
    }
  }

  Future<void> _pickAndUploadMainImage({bool fromCamera = false}) async {
    final picker = ImagePicker();
    final XFile? pickedFile;

    if (fromCamera) {
      pickedFile = await picker.pickImage(source: ImageSource.camera);
    } else {
      pickedFile = await picker.pickImage(source: ImageSource.gallery);
    }

    if (pickedFile == null) return;

    // Show loading dialog
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Uploading image...'),
          ],
        ),
      ),
    );

    try {
      final settings = context.read<SettingsProvider>().settings;
      final uploadService = ImageUploadService(settings: settings);
      final tripId =
          _tripData['id']?.toString() ??
          'trip_${DateTime.now().millisecondsSinceEpoch}';

      final file = File(pickedFile.path);
      final result = await uploadService.uploadImage(
        imageFile: file,
        tripId: tripId,
        isMainImage: true,
      );

      if (result.success && result.imagePath != null) {
        setState(() {
          _tripData['image'] = result.imagePath;
          _imageController.text = result.imagePath!;
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Display image uploaded. Save this trip, then push to publish it.',
              ),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to upload: ${result.error}')),
          );
        }
      }
    } finally {
      if (mounted) {
        Navigator.of(context).pop(); // Close loading dialog
      }
    }
  }

  Future<String?> _uploadCardCover() async {
    final target = context.read<SettingsProvider>().settings.copyWith();
    bool targetMatches() {
      final current = context.read<SettingsProvider>().settings;
      return current.repositoryOwner == target.repositoryOwner &&
          current.repositoryName == target.repositoryName &&
          current.branch == target.branch &&
          current.githubToken == target.githubToken &&
          current.tripsDataPath == target.tripsDataPath;
    }

    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null) return null;
    if (!mounted || !targetMatches()) {
      throw StateError(
        'GitHub settings changed. Reopen this trip before uploading.',
      );
    }
    if (![
      'jpg',
      'jpeg',
      'png',
      'webp',
    ].contains(file.path.split('.').last.toLowerCase())) {
      throw StateError('Choose a JPG, PNG or WebP photograph.');
    }
    final result = await ImageUploadService(settings: target).uploadImage(
      imageFile: File(file.path),
      tripId: '${_tripData['id']}_card',
      isMainImage: true,
    );
    if (!result.success || result.imagePath == null) {
      throw StateError(result.error ?? 'Card cover upload failed.');
    }
    if (!mounted || !targetMatches()) {
      throw StateError(
        'GitHub settings changed. The uploaded asset was not applied to this trip.',
      );
    }
    final advice = await photoResolutionAdvice(File(file.path), minWidth: 960);
    if (advice != null && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(advice)));
    }
    return result.imagePath;
  }

  void _removeGalleryImage(int index) {
    setState(() {
      final galleryImages = List<String>.from(_tripData['galleryImages'] ?? []);
      galleryImages.removeAt(index);
      if (!galleryImages.contains(_tripData['emailPhoto'])) _tripData.remove('emailPhoto');
      _tripData['galleryImages'] = galleryImages;
    });
  }

  Widget _buildBoardingLocationsSection() {
    final boardingLocations = List<Map<String, dynamic>>.from(
      _tripData['boardingLocations'] ?? [],
    );
    final defaultPickupPoints = TripsParser.getDefaultPickupPoints();
    final hasCustomLocations = boardingLocations.isNotEmpty;

    return TripEditorPanel(
      section: TripEditorSection.pickup,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  const Text(
                    'Boarding Locations',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (!hasCustomLocations)
                        TextButton.icon(
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Use Defaults'),
                          onPressed: () {
                            setState(() {
                              _tripData['boardingLocations'] =
                                  List<Map<String, dynamic>>.from(
                                    defaultPickupPoints.map(
                                      (p) => Map<String, dynamic>.from(p),
                                    ),
                                  );
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Default pickup points copied. You can now edit them.',
                                ),
                              ),
                            );
                          },
                        ),
                      IconButton(
                        icon: const Icon(Icons.add_circle),
                        onPressed: _addBoardingLocation,
                        color: Colors.green,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Show info about what's displayed on website
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: hasCustomLocations
                      ? Colors.green[50]
                      : Colors.blue[50],
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: hasCustomLocations
                        ? Colors.green[200]!
                        : Colors.blue[200]!,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      hasCustomLocations ? Icons.check_circle : Icons.info,
                      color: hasCustomLocations
                          ? Colors.green[700]
                          : Colors.blue[700],
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        hasCustomLocations
                            ? 'Website shows custom pickup points below'
                            : 'Website shows default Bangalore pickup points (Majestic, Koramangala, Silk Board, Electronic City)',
                        style: TextStyle(
                          color: hasCustomLocations
                              ? Colors.green[700]
                              : Colors.blue[700],
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Show default points if no custom locations
              OutlinedButton.icon(
                key: const Key('reuse-pickup-points'),
                icon: const Icon(Icons.playlist_add),
                label: const Text('Reuse pickup points'),
                onPressed: _reusePickupPoints,
              ),
              const SizedBox(height: 12),
              if (!hasCustomLocations) ...[
                const Text(
                  'Default Pickup Points (shown on website):',
                  style: TextStyle(
                    fontWeight: FontWeight.w500,
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(height: 8),
                ...defaultPickupPoints.map(
                  (loc) => Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: Colors.grey[100],
                    child: ListTile(
                      leading: const Icon(
                        Icons.location_on,
                        color: Colors.blue,
                      ),
                      title: Text(loc['name']?.toString() ?? ''),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Landmark: ${loc['landmark']}'),
                          Text('Time: ${loc['time']}'),
                        ],
                      ),
                      trailing: const Icon(
                        Icons.lock,
                        color: Colors.grey,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap "Use Defaults" to copy and customize these points',
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],

              // Show custom locations if any
              if (hasCustomLocations) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Custom Pickup Points:',
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: Colors.green,
                      ),
                    ),
                    TextButton.icon(
                      icon: const Icon(
                        Icons.clear_all,
                        size: 18,
                        color: Colors.red,
                      ),
                      label: const Text(
                        'Clear All',
                        style: TextStyle(color: Colors.red),
                      ),
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            title: const Text('Clear Custom Points?'),
                            content: const Text(
                              'This will remove all custom pickup points. The website will show default Bangalore pickup points instead.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () {
                                  setState(() {
                                    _tripData['boardingLocations'] =
                                        <Map<String, dynamic>>[];
                                  });
                                  Navigator.pop(ctx);
                                },
                                child: const Text(
                                  'Clear',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (boardingLocations.length > 1)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.reorder),
                      label: const Text('Reorder pickup points'),
                      onPressed: () => _reorderList(
                        'boardingLocations',
                        'pickup points',
                        boardingLocations,
                        label: (stop) => [
                          stop['name'] ?? 'Unnamed Location',
                          stop['time'],
                          stop['landmark'],
                        ].where((v) => v != null && v.toString().isNotEmpty).join(' · '),
                      ),
                    ),
                  ),
                ...boardingLocations.asMap().entries.map((entry) {
                  final index = entry.key;
                  final loc = entry.value;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: Colors.green[50],
                    child: ListTile(
                      leading: const Icon(
                        Icons.location_on,
                        color: Colors.green,
                      ),
                      title: Text(
                        loc['name']?.toString() ?? 'Unnamed Location',
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (loc['landmark']?.toString().isNotEmpty == true)
                            Text('Landmark: ${loc['landmark']}'),
                          if (loc['time']?.toString().isNotEmpty == true)
                            Text('Time: ${loc['time']}'),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit, size: 20),
                            onPressed: () => _editBoardingLocation(index),
                          ),
                          IconButton(
                            icon: const Icon(
                              Icons.delete,
                              size: 20,
                              color: Colors.red,
                            ),
                            onPressed: () {
                              setState(() {
                                boardingLocations.removeAt(index);
                                _tripData['boardingLocations'] =
                                    boardingLocations;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reusePickupPoints() async {
    final current = List<Map<String, dynamic>>.from(
      _tripData['boardingLocations'] ?? [],
    );
    final entries = buildPickupLibrary([
      ...context.read<TripsProvider>().trips,
      _tripData,
    ]);
    final result = await showDialog<List<Map<String, dynamic>>>(
      context: context,
      builder: (_) => PickupLibraryDialog(
        entries: entries,
        current: current,
        store: ReusableLibraryStore(
          kind: 'pickup',
          scope: DraftStore.scope(context.read<SettingsProvider>().settings),
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _tripData['boardingLocations'] = result);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Pickup points added to this draft. Review times, then save. Other trips are unchanged.',
        ),
      ),
    );
  }

  void _addBoardingLocation() async {
    final result = await _showBoardingLocationDialog(null);
    if (result != null) {
      setState(() {
        final boardingLocations = List<Map<String, dynamic>>.from(
          _tripData['boardingLocations'] ?? [],
        );
        boardingLocations.add(result);
        _tripData['boardingLocations'] = boardingLocations;
      });
    }
  }

  void _editBoardingLocation(int index) async {
    final boardingLocations = List<Map<String, dynamic>>.from(
      _tripData['boardingLocations'] ?? [],
    );
    final loc = boardingLocations[index];

    final result = await _showBoardingLocationDialog(loc);
    if (result != null) {
      setState(() {
        boardingLocations[index] = result;
        _tripData['boardingLocations'] = boardingLocations;
      });
    }
  }

  Future<Map<String, dynamic>?> _showBoardingLocationDialog(
    Map<String, dynamic>? location,
  ) async {
    final nameController = TextEditingController(
      text: location?['name']?.toString() ?? '',
    );
    final landmarkController = TextEditingController(
      text: location?['landmark']?.toString() ?? '',
    );
    final timeController = TextEditingController(
      text: location?['time']?.toString() ?? '',
    );
    final mapLinkController = TextEditingController(
      text: location?['mapLink']?.toString() ?? '',
    );

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          location == null ? 'Add Boarding Location' : 'Edit Boarding Location',
        ),
        content: SingleChildScrollView(
          child: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Location Name *',
                    hintText: 'e.g., Silk Board, Majestic',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: landmarkController,
                  decoration: const InputDecoration(
                    labelText: 'Landmark',
                    hintText: 'e.g., Near Metro Station',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: timeController,
                  decoration: const InputDecoration(
                    labelText: 'Pickup Time',
                    hintText: 'e.g., 10:00 PM',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: mapLinkController,
                  decoration: const InputDecoration(
                    labelText: 'Google Maps Link',
                    hintText: 'https://maps.google.com/...',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (nameController.text.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Location name is required')),
                );
                return;
              }
              Navigator.pop(context, {
                'name': nameController.text,
                'landmark': landmarkController.text,
                'time': timeController.text,
                'mapLink': mapLinkController.text,
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _addListItem(String key) async {
    final value = await _showEditDialog('');
    if (value != null && value.isNotEmpty) {
      setState(() {
        final list = List<String>.from(_tripData[key] ?? []);
        list.add(value);
        _tripData[key] = list;
      });
    }
  }

  void _removeListItem(String key, int index) {
    setState(() {
      final list = List<String>.from(_tripData[key] ?? []);
      list.removeAt(index);
      _tripData[key] = list;
    });
  }

  Future<void> _reorderList<T>(
    String field,
    String title,
    List<T> items, {
    String Function(T)? label,
  }) async {
    final order = List<int>.generate(items.length, (index) => index);
    final result = await showDialog<List<T>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text('Reorder $title'),
          content: SizedBox(
            width: 540,
            height: 360,
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              itemCount: order.length,
              onReorder: (from, to) => update(() {
                order.insert(to > from ? to - 1 : to, order.removeAt(from));
              }),
              itemBuilder: (context, index) => ListTile(
                key: ValueKey(order[index]),
                contentPadding: EdgeInsets.zero,
                title: label == null
                    ? FormattedText(items[order[index]].toString())
                    : Text(label(items[order[index]])),
                leading: ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.all(8),
                    child: Icon(Icons.drag_handle),
                  ),
                ),
                trailing: PopupMenuButton<int>(
                  tooltip: 'Move item ${index + 1}',
                  onSelected: (to) => update(() {
                    order.insert(to, order.removeAt(index));
                  }),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: index - 1,
                      enabled: index > 0,
                      child: const Text('Move up'),
                    ),
                    PopupMenuItem(
                      value: index + 1,
                      enabled: index < order.length - 1,
                      child: const Text('Move down'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, <T>[
                for (final index in order) items[index],
              ]),
              child: const Text('Apply order'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) setState(() => _tripData[field] = result);
  }

  void _editListItem(String key, int index, String value) {
    setState(() {
      final list = List<String>.from(_tripData[key] ?? []);
      list[index] = value;
      _tripData[key] = list;
    });
  }

  Future<String?> _showEditDialog(String initialValue) async {
    final controller = TextEditingController(text: initialValue);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(initialValue.isEmpty ? 'Add Item' : 'Edit Item'),
        content: TextField(
          contextMenuBuilder: formattingContextMenu,
          controller: controller,
          decoration: const InputDecoration(border: OutlineInputBorder()),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _addItineraryDay() async {
    final itinerary = List<Map<String, dynamic>>.from(
      _tripData['itinerary'] ?? [],
    );
    final dayNumber = itinerary.length;
    final dayLabel = 'Day $dayNumber';

    final result = await _showItineraryDialog(dayLabel, '', []);
    if (result != null) {
      setState(() {
        itinerary.add(result);
        _tripData['itinerary'] = itinerary;
      });
    }
  }

  void _editItineraryDay(int index) async {
    final itinerary = List<Map<String, dynamic>>.from(
      _tripData['itinerary'] ?? [],
    );
    final day = itinerary[index];

    // Handle activities as list or description as string
    List<String> activities = [];
    if (day['activities'] != null) {
      activities = List<String>.from(day['activities']);
    } else if (day['description'] != null) {
      activities = day['description'].toString().split('\n');
    }

    final result = await _showItineraryDialog(
      day['day']?.toString() ?? 'Day ${index + 1}',
      day['title']?.toString() ?? '',
      activities,
    );

    if (result != null) {
      setState(() {
        itinerary[index] = result;
        _tripData['itinerary'] = itinerary;
      });
    }
  }

  Future<Map<String, dynamic>?> _showItineraryDialog(
    String dayLabel,
    String title,
    List<String> activities,
  ) async {
    final dayController = TextEditingController(text: dayLabel);
    final titleController = TextEditingController(text: title);
    final activitiesController = TextEditingController(
      text: activities.join('\n'),
    );

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Day'),
        content: SingleChildScrollView(
          child: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: dayController,
                  contextMenuBuilder: formattingContextMenu,
                  decoration: const InputDecoration(
                    labelText: 'Day Label',
                    hintText: 'e.g., Day 0, Day 1',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: titleController,
                  contextMenuBuilder: formattingContextMenu,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    hintText: 'e.g., Trek to Summit',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: activitiesController,
                  contextMenuBuilder: formattingContextMenu,
                  decoration: const InputDecoration(
                    labelText: 'Activities (one per line)',
                    hintText:
                        '6:00 AM - Wake up\n7:00 AM - Breakfast\n8:00 AM - Start trek',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 8,
                ),
                TextFormattingTools(controller: activitiesController),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final actList = activitiesController.text
                  .split('\n')
                  .map((s) => s.trim())
                  .where((s) => s.isNotEmpty)
                  .toList();
              Navigator.pop(context, {
                'day': dayController.text,
                'title': titleController.text,
                'activities': actList,
                'description': actList.join('\n'),
              });
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Map<String,dynamic> get _seats => Map<String,dynamic>.from(jsonDecode(_tripData['seatCounts'] ?? '{}'));
  void _storeSeats(Map<String,dynamic> counts) {
    if(counts.isEmpty) {
      _tripData.remove('seatCounts');
    } else {
      _tripData['seatCounts']=jsonEncode(counts);
    }
  }

  Future<void> _editSeats(String key,String label) async {
    String input=_seats[key]?.toString()??'';
    final form=GlobalKey<FormState>();
    final save=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('Seats left · $label'),
      content:SingleChildScrollView(child:Form(key:form,child:TextFormField(
        initialValue:input,autofocus:true,keyboardType:TextInputType.number,
        decoration:const InputDecoration(labelText:'Remaining seats',
          helperText:'Leave blank to hide the count. Zero blocks new bookings. Update after bookings and cancellations. Separate closure settings still apply.',helperMaxLines:7),
        onChanged:(v)=>input=v.trim(),
        validator:(_)=>input.isEmpty||RegExp(r'^[0-9]{1,4}$').hasMatch(input)?null:'Enter 0 to 9999 or leave blank.',
      ))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:(){if(form.currentState!.validate())Navigator.pop(ctx,true);},child:const Text('Apply to draft')),
      ],
    ));
    if(save==true&&mounted)setState((){
      final counts=_seats;
      if(input.isEmpty){counts.remove(key);}else{counts[key]=int.parse(input);}
      _storeSeats(counts);
    });
  }

  Widget _buildAvailableDatesEditor() {
    final theme = Theme.of(context);
    final rangeKeyCounts = <String, int>{};
    for (final label in _availableDates) {
      final key = TripDateUtils.parse(label)?.key;
      if (key != null) rangeKeyCounts[key] = (rangeKeyCounts[key] ?? 0) + 1;
    }
    return Column(
      key: const Key('available-dates-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.event),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Available Dates',
                style: theme.textTheme.titleMedium,
              ),
            ),
            FilledButton.tonalIcon(
              key: const Key('add-date-range'),
              onPressed: () => _pickDateRange(),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'These ranges power the website date tags and Upcoming Batches.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        if (_availableDates.isEmpty)
          Container(
            key: const Key('dates-empty-state'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'New dates coming soon. The website will show its empty-date message.',
            ),
          )
        else
          ...List.generate(_availableDates.length, (index) {
            final label = _availableDates[index];
            final range = TripDateUtils.parse(label);
            final invalid = range == null;
            final duplicate = range != null && rangeKeyCounts[range.key]! > 1;
            final expired =
                range != null &&
                !TripDateUtils.bookingCutoff(range, {
                  ..._tripData,
                  'departureTime': _departureTimeController.text,
                }).isAfter((widget.referenceDate ?? DateTime.now()).toUtc());
            final closed =
                range != null &&
                (_tripData['closedDepartures'] as List? ?? []).contains(
                  range.key,
                );
            final status =
                range != null &&
                    (_tripData['soldOutDepartures'] as List? ?? []).contains(
                      range.key,
                    )
                ? 'Sold out'
                : closed
                ? 'Bookings closed'
                : invalid
                ? 'Invalid — edit or remove before saving'
                : duplicate
                ? 'Duplicate — edit or remove before saving'
                : expired
                ? 'Expired'
                : (_tripData['confirmedDepartures'] as List? ?? []).contains(
                    range.key,
                  )
                ? 'Confirmed departure • ${range.weekdayLabel}'
                : 'Upcoming • ${range.weekdayLabel}';
            final statusColor = invalid || duplicate
                ? theme.colorScheme.error
                : expired
                ? theme.colorScheme.outline
                : Colors.green;

            final special = _departurePricing[range?.key] as Map?;
            final seats = _seats[range?.key];
            final info = seats == null ? status : '$status · $seats seats left';
            return Card(
              key: ValueKey('date-range-$index'),
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(
                  invalid || duplicate ? Icons.error_outline : Icons.date_range,
                  color: statusColor,
                ),
                title: Text(label),
                onTap: range == null || duplicate || expired ? null : () => _editSeats(range.key,label),
                subtitle: Text(
                  special == null
                      ? info
                      : '$info · ₹${special['price']} per traveller',
                  style: TextStyle(color: statusColor),
                ),
                trailing: Wrap(
                  spacing: 0,
                  children: [
                    if (range != null && !duplicate && !expired)
                      IconButton(
                        tooltip: 'Set departure price',
                        onPressed: () => _editDeparturePrice(range.key, label),
                        icon: const Icon(Icons.currency_rupee),
                      ),
                    IconButton(
                      key: ValueKey('edit-date-$index'),
                      tooltip: 'Edit date range',
                      onPressed: () => _pickDateRange(index: index),
                      icon: const Icon(Icons.edit_calendar),
                    ),
                    IconButton(
                      key: ValueKey('remove-date-$index'),
                      tooltip: 'Remove date range',
                      onPressed: () {
                        setState(() {
                          _availableDates.removeAt(index);
                          if(range!=null && !duplicate) _storeSeats(_seats..remove(range.key));
                          final prices = _departurePricing;
                          if (!duplicate && prices.remove(range?.key) != null) {
                            _saveDeparturePrices(prices);
                          }
                        });
                      },
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Map<String, dynamic> get _departurePricing =>
      Map<String, dynamic>.from(_tripData['departurePricing'] as Map? ?? {});

  void _saveDeparturePrices(Map<String, dynamic> prices) {
    if (prices.isEmpty) {
      _tripData.remove('departurePricing');
    } else {
      _tripData['departurePricing'] = prices;
    }
  }

  Future<void> _editDeparturePrice(String key, String date) async {
    final current = _departurePricing[key] as Map?;
    var price = current?['price']?.toString() ?? '';
    var note = current?['note']?.toString() ?? '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Departure price'),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(date),
                TextFormField(
                  initialValue: price,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Price per traveller (₹)',
                    helperText: 'Leave blank to use the standard trip price',
                  ),
                  onChanged: (value) => price = value,
                  validator: (value) {
                    final input = value?.trim() ?? '';
                    final amount = int.tryParse(input);
                    return input.isEmpty ||
                            (amount != null &&
                                amount > 0 &&
                                amount <= 1000000000)
                        ? null
                        : 'Enter a positive amount in whole rupees';
                  },
                ),
                TextFormField(
                  initialValue: note,
                  maxLength: 120,
                  decoration: const InputDecoration(
                    labelText: 'Note shown to travellers',
                    hintText: 'Long weekend pricing',
                  ),
                  onChanged: (value) => note = value,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != true || !mounted) return;
    setState(() {
      final prices = _departurePricing;
      final amount = int.tryParse(price.trim());
      if (amount == null) {
        prices.remove(key);
      } else {
        prices[key] = {'price': amount, 'note': note.trim()};
      }
      _saveDeparturePrices(prices);
    });
  }

  Future<void> _pickDateRange({int? index, bool duplicate = false}) async {
    final now = DateTime.now();
    final existing = index == null
        ? null
        : TripDateUtils.parse(_availableDates[index]);
    final initialStart = existing == null
        ? DateTime(now.year, now.month, now.day)
        : DateTime(
            existing.start.year,
            existing.start.month,
            existing.start.day,
          );
    final initialEnd = existing == null
        ? initialStart
        : DateTime(existing.end.year, existing.end.month, existing.end.day);
    final defaultFirstDate = DateTime(2020);
    final defaultLastDate = DateTime(now.year + 10, 12, 31);
    final firstDate = initialStart.isBefore(defaultFirstDate)
        ? initialStart
        : defaultFirstDate;
    final lastDate = initialEnd.isAfter(defaultLastDate)
        ? initialEnd
        : defaultLastDate;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
      helpText: duplicate
          ? 'Choose dates for the new departure'
          : index == null
          ? 'Add trip dates'
          : 'Edit trip dates',
    );
    if (picked == null || !mounted) return;

    final range = TripDateUtils.fromDates(picked.start, picked.end);
    final duplicateIndex = _availableDates.indexWhere((label) {
      final candidate = TripDateUtils.parse(label);
      return candidate?.key == range.key;
    });
    if (duplicateIndex >= 0 && (duplicate || duplicateIndex != index)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That date range already exists.')),
      );
      return;
    }

    setState(() {
      final canonical = TripDateUtils.formatCanonical(range);
      if (index == null || duplicate) {
        _availableDates.add(canonical);
      } else {
        final oldKey = TripDateUtils.parse(_availableDates[index])?.key;
        for (final field in [
          'closedDepartures',
          'confirmedDepartures',
          'soldOutDepartures',
        ]) {
          final values = List<String>.from(_tripData[field] as List? ?? []);
          if (values.remove(oldKey)) {
            values.add(range.key);
            _tripData[field] = values;
          }
        }
        final prices = _departurePricing;
        final counts = _seats;
        final left = counts.remove(oldKey);
        if(left!=null) {counts[range.key]=left;_storeSeats(counts);}
        final special = prices.remove(oldKey);
        if (special != null) {
          prices[range.key] = special;
          _tripData['departurePricing'] = prices;
        }
        _availableDates[index] = canonical;
      }
    });
  }

  String _getImageUrl(String image) {
    if (image.startsWith('http')) {
      return image;
    }
    final settings = context.read<SettingsProvider>().settings;
    return 'https://raw.githubusercontent.com/${settings.repositoryOwner}/${settings.repositoryName}/${settings.branch}/$image';
  }

  Future<void> _saveTrip() async {
    if (_saving) return;
    if (_editingSection != TripEditorSection.all) {
      setState(() => _editingSection = TripEditorSection.all);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          if (_editorScroll.hasClients) _editorScroll.jumpTo(0);
          _saveTrip();
        }
      });
      return;
    }

    if (DraftStore.scope(context.read<SettingsProvider>().settings) !=
        localScope) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Repository changed. Reopen the trip before saving. Your local draft is retained.',
          ),
        ),
      );
      return;
    }
    if (!_formKey.currentState!.validate()) {
      Element? firstError;
      void find(Element element) {
        if (firstError != null) return;
        if (element is StatefulElement &&
            element.state is FormFieldState &&
            (element.state as FormFieldState).hasError) {
          firstError = element;
          return;
        }
        element.visitChildren(find);
      }

      (_formKey.currentContext as Element).visitChildren(find);
      if (firstError != null) {
        void focusInput(Element element) {
          if (element.widget is EditableText) {
            (element.widget as EditableText).focusNode.requestFocus();
            return;
          }
          element.visitChildren(focusInput);
        }

        focusInput(firstError!);
        Scrollable.ensureVisible(
          firstError!,
          duration: const Duration(milliseconds: 200),
        );
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            firstError is StatefulElement
                ? ((firstError as StatefulElement).state as FormFieldState)
                          .errorText ??
                      'Please check the highlighted field'
                : 'Please check the highlighted fields',
          ),
        ),
      );
      return;
    }

    final slugError = _publicSlugError(_slugController.text);
    if (slugError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(slugError)),
      );
      return;
    }

    final invalidDates = _availableDates
        .where((label) => TripDateUtils.parse(label) == null)
        .toList();
    if (invalidDates.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Fix or remove ${invalidDates.length} invalid date range(s) before saving.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final seenDateKeys = <String>{};
    final duplicateDates = _availableDates.where((label) {
      final key = TripDateUtils.parse(label)!.key;
      return !seenDateKeys.add(key);
    }).toList();
    if (duplicateDates.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Remove ${duplicateDates.length} duplicate date range(s) before saving.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final videoUrl = _videoController.text.trim();
    if (videoUrl.isNotEmpty && !TripsParser.isTripVideoUrl(videoUrl)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid YouTube or Instagram Reel link in Photos → Trip video.'),
        ),
      );
      return;
    }
    final normalizedDates = _availableDates
        .map(TripDateUtils.parse)
        .whereType<TripDateRange>()
        .map(TripDateUtils.formatCanonical)
        .toList();

    // Update trip data from controllers - use both field name variations for compatibility
    try {
      TripContentSettings.validate(_tripData['contentSections'] as Map? ?? {});
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(e.toString())));
      return;
    }
    _tripData['title'] = _nameController.text;
    _tripData['name'] = _nameController.text;
    _tripData['location'] = _destinationController.text;
    _tripData['destination'] = _destinationController.text;
    _tripData['about'] = _descriptionController.text;
    _tripData['description'] = _descriptionController.text;
    if (normalizedDates.isNotEmpty) {
      _tripData['date'] = normalizedDates.first;
    } else {
      _tripData.remove('date');
    }
    // Keep price as string (e.g., "₹4,000")
    final priceText = _priceController.text.trim();
    _tripData['price'] = priceText.startsWith('₹') ? priceText : '₹$priceText';
    _tripData['image'] = _imageController.text;
    if (videoUrl.isEmpty) {
      _tripData.remove('videoUrl');
    } else {
      _tripData['videoUrl'] = videoUrl;
    }
    _tripData['groupSize'] = _groupSizeController.text;
    _tripData['pickupPoint'] = _pickupPointController.text;

    // Website-specific fields
    _tripData['badge'] = _badgeController.text.isNotEmpty
        ? _badgeController.text
        : 'Trek';
    _tripData['distance'] = _distanceController.text;
    _tripData['elevation'] = _elevationController.text;
    _tripData['bestTime'] = _bestTimeController.text;
    _tripData['duration'] = _durationController.text;
    _tripData['availableDates'] = normalizedDates;
    if ((_tripData['departureCity'] ?? '').toString().trim().isEmpty) {
      _tripData['departureCity'] = 'Bengaluru';
    }
    for (final field in TripCardSettings.optionalFields) {
      if (_tripData[field] is String) {
        _tripData[field] = (_tripData[field] as String).trim();
      }
    }

    final originalSlug =
        widget.trip?['publicSlug']?.toString() ??
        widget.trip?['id']?.toString();
    final currentSlug = _slugController.text.trim();
    _tripData['publicSlug'] = currentSlug;
    _tripData['departureTime'] = _departureTimeController.text.trim();
    if (originalSlug != null && originalSlug != currentSlug) {
      final aliases = List<String>.from(_tripData['previousSlugs'] ?? []);
      if (!aliases.contains(originalSlug)) aliases.add(originalSlug);
      _tripData['previousSlugs'] = aliases;
    }

    // Ensure galleryImages and boardingLocations are preserved
    _tripData['galleryImages'] = _tripData['galleryImages'] ?? <String>[];
    if (!(_tripData['galleryImages'] as List).contains(_tripData['emailPhoto'])) _tripData.remove('emailPhoto');
    _tripData['boardingLocations'] =
        _tripData['boardingLocations'] ?? <Map<String, dynamic>>[];

    if (_discountedPriceController.text.trim().isNotEmpty) {
      _tripData['discountedPrice'] = TripPricing.amount(
        _discountedPriceController.text,
      );
    } else {
      _tripData.remove('discountedPrice');
      _tripData.remove('originalPrice');
    }
    _tripData = TripPricing.forPublication(_tripData);

    final provider = context.read<TripsProvider>();

    if (isEditing) {
      final tripId = widget.trip?['id']?.toString() ?? '';
      final currentIndex = provider.getTripIndexById(tripId);
      if (currentIndex == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'This trip no longer exists in the current list. Refresh before editing.',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
      provider.updateTrip(currentIndex, _tripData);
    } else {
      final temporary = _tripData['id']?.toString();
      final id = currentSlug == temporary
          ? TripIdentity.suggest(_nameController.text, provider.trips)
          : currentSlug;
      _tripData['id'] = id;
      _tripData['publicSlug'] = id;
      final error = provider.addTrip(_tripData);
      if (error != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(error),
              backgroundColor: Colors.red,
              duration: const Duration(seconds: 4),
            ),
          );
        }
        return;
      }
    }

    setState(() => _saving = true);
    try {
      await context.read<TripsProvider>().flushDraft();
      await acceptLocalDraft();
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Draft is still in the workspace, but local saving failed: $e',
            ),
          ),
        );
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _allowLeave = true;
      _saving = false;
    });
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isEditing
              ? 'Draft saved to workspace. Publish when ready.'
              : 'New trip saved to workspace. Publish when ready.',
        ),
        action: SnackBarAction(label: 'OK', onPressed: () {}),
      ),
    );
  }
}
