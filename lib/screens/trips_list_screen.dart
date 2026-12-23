import '../widgets/app_version_card.dart';
import '../widgets/trip_payment_summary.dart';
import '../models/homepage_config.dart';
import '../services/homepage_settings_service.dart';
import '../services/github_service.dart';
import '../services/commerce_settings_service.dart';
import '../services/trip_visibility.dart';
import '../services/trip_workspace_filter.dart';
import '../services/draft_store.dart';
import 'manager_tools_screen.dart';
import '../widgets/change_review.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../widgets/whatsapp_messages.dart';
import '../widgets/batch_editor.dart';
import 'commerce_settings_screen.dart';
import 'booking_review_screen.dart';
import 'analytics_screen.dart';
import 'departure_management_screen.dart';
import 'checkin_screen.dart';
import 'trip_content_settings_screen.dart';
import '../widgets/quick_trip_editor.dart';
import '../widgets/trip_editor_sections.dart';
import '../services/quick_edit_safety.dart';
import '../services/booking_review_filter.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/trips_provider.dart';
import '../providers/settings_provider.dart';
import '../services/trip_date_utils.dart';
import 'trip_edit_screen.dart';
import 'settings_screen.dart';
import 'data_health_screen.dart';
import 'deployment_status_screen.dart';
import 'upcoming_batches_screen.dart';
import 'homepage_settings_screen.dart';
import '../widgets/manager_navigation.dart';
import 'reusable_libraries_screen.dart';
import '../widgets/trip_price.dart';

part 'catalogue_views.dart';

class TripsListScreen extends StatefulWidget {
  const TripsListScreen({
    super.key,
    this.initialDestination = ManagerDestination.trips,
    this.toolsService,
    this.fixedView,
  });
  final ManagerDestination initialDestination;
  final GitHubService? toolsService;
  final CatalogueView? fixedView;

  @override
  State<TripsListScreen> createState() => _TripsListScreenState();
}

class _TripsListScreenState extends State<TripsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  late ManagerDestination _workspace;
  bool _visitedHome = false, _visitedBookings = false;
  BookingReviewFilter _bookingFilter = BookingReviewFilter.all;
  int _bookingFilterRequest = 0;
  String _searchQuery = '';
  bool _showFeaturedOnly = false;
  final _preferences = CataloguePreferences();
  String _tripFilter = 'All';
  TripWorkspaceSort _tripSort = TripWorkspaceSort.website;
  bool _publishing = false;
  String? _publishedCommitSha;
  String? _publishFailure;
  HomepageConfig? _homepageSelection;
  bool _orderUnavailable = false;

  void _moveRecommendation(
    List<Map<String, dynamic>> trips, int from, int to,
  ) {
    final base = _homepageSelection;
    final provider = context.read<TripsProvider>();
    if (base == null || provider.isLoading || _publishing) return;
    if (to > from) to--;
    if (to == from) return;
    final order = movedExploreOrder(
      trips, provider.recommendedDraft ?? base.exploreOrder, from, to,
      hideComingSoon: base.hideComingSoon,
    );
    if (order == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Hidden trips stay below homepage trips. Move within the same group.'),
      ));
      return;
    }
    provider.stageRecommended(order, base);
  }

  Future<void> _loadSelection() async {
    final provider = context.read<TripsProvider>();
    if (!provider.persistentDrafts) return;
    final target = context.read<SettingsProvider>().settings.copyWith();
    final scope = provider.draftScope;
    try {
      final config = await HomepageSettingsService(
        GitHubService(settings: target),
      ).load();
      if (mounted && scope == provider.draftScope)
        setState(() { _homepageSelection = config; _orderUnavailable = false; });
    } catch (_) {
      if (mounted && scope == provider.draftScope) setState(() { _homepageSelection = null; _orderUnavailable = true; });
    }
  }

  @override
  void initState() {
    super.initState();
    _workspace = widget.initialDestination == ManagerDestination.dashboard
        ? ManagerDestination.dashboard
        : ManagerDestination.trips;
    _visitedHome = _workspace == ManagerDestination.dashboard;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadTrips();
    });
  }

  TripPaymentSummary? _payment;
  int _paymentRequest = 0;

  Future<void> _loadAccounts() async {
    final request = ++_paymentRequest;
    final settings = context.read<SettingsProvider>().settings.copyWith();
    final scope = DraftStore.scope(settings);
    TripPaymentSummary? next;
    try {
      final config = await CommerceSettingsService(GitHubService(settings: settings)).load();
      next = TripPaymentSummary.fromSettings(config, DraftStore.read(scope, 'payments'));
    } catch (_) {
      next = null;
    }
    if (mounted && request == _paymentRequest &&
        scope == DraftStore.scope(context.read<SettingsProvider>().settings)) {
      setState(() => _payment = next);
    }
  }

  Future<void> _loadTrips() async {
    final settingsProvider = context.read<SettingsProvider>();
    if (!settingsProvider.isConfigured) {
      _showSetupDialog();
      return;
    }

    final tripsProvider = context.read<TripsProvider>();
    _loadAccounts();
    tripsProvider.updateSettings(settingsProvider.settings);
    final refreshed = await tripsProvider.refreshTrips();

    _loadSelection();
    debugPrint('Trips loaded: ${tripsProvider.tripCount}');
    if (tripsProvider.error != null) {
      debugPrint('Error: ${tripsProvider.error}');
    }
    if (!refreshed && tripsProvider.hasConflict && mounted) {
      _showConflictDialog(
        tripsProvider,
        tripsProvider.error ?? 'Remote changes conflict with local edits.',
      );
    }
  }

  Future<void> _confirmAndRefresh() async {
    final provider = context.read<TripsProvider>();
    if (provider.isLoading) return;
    if (provider.hasUnsavedChanges && !provider.hasCompleteRemoteSnapshot) {
      await _confirmDiscardAndReload(
        provider,
        explanation:
            'The repository target changed, so these local edits cannot be '
            'safely merged into it. Reloading will replace them with the '
            'currently selected repository.',
      );
      return;
    }
    if (provider.hasUnsavedChanges) {
      final shouldMerge = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Refresh and Merge?'),
          content: const Text(
            'You have unsaved changes. Refresh will merge remote updates into '
            'your current work and list any true conflicts; it will not discard '
            'your edits.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Refresh & Merge'),
            ),
          ],
        ),
      );
      if (shouldMerge != true || !mounted) return;
    }
    await _loadTrips();
  }

  Future<void> _confirmDiscardAndReload(
    TripsProvider provider, {
    String explanation =
        'Reloading will permanently replace every unsaved local trip change '
        'with the current remote version.',
  }) async {
    if (provider.isLoading || !mounted) return;
    final firstConfirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard Local Changes?'),
        content: Text(explanation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Local Changes'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.orange),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (firstConfirm != true || !mounted) return;

    final finalConfirm = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Final Discard Confirmation'),
        content: const Text(
          'This cannot be undone in the app. Discard all local changes and '
          'reload from GitHub now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text('Discard & Reload'),
          ),
        ],
      ),
    );
    if (finalConfirm != true || !mounted) return;

    final reloaded = await provider.reloadDiscardingLocalChanges();
    if (!mounted) return;
    if (reloaded) {
      _loadAccounts();
      await _loadSelection();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(provider.error ?? 'Reload failed.'),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _showSetupDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Setup Required'),
        content: const Text(
          'Please configure your GitHub token to access the repository.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
            child: const Text('Go to Settings'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Future<void> _openDestination(
    ManagerDestination destination, {
    String? section,
  }) async {
    if (!mounted) return;
    if (destination == ManagerDestination.trips ||
        destination == ManagerDestination.dashboard ||
        destination == ManagerDestination.bookingReview) {
      setState(() {
        _workspace = destination;
        _visitedHome |= destination == ManagerDestination.dashboard;
        _visitedBookings |= destination == ManagerDestination.bookingReview;
      });
      _searchFocusNode.unfocus();
      FocusManager.instance.primaryFocus?.unfocus();
      if (destination == ManagerDestination.dashboard && section != null) {
        final trips=context.read<TripsProvider>();
        if(trips.isLoading)return;
        if(section=='bulk-dates')await bulkDates(context,trips);
        if(section=='bulk-fares'||section=='bulk-visibility')await editBatch(context,trips,visibility:section=='bulk-visibility');
      }
      if (destination == ManagerDestination.trips && section != null) {
        await _openGuideTripSection(section);
      }
      return;
    }
    final provider = context.read<TripsProvider>();
    provider.lastPublishedCommit =
        DraftStore.read(
          provider.draftScope,
          'publication',
        )?['data']?['commit']?.toString() ??
        provider.lastPublishedCommit;
    final trips = context.read<TripsProvider>().trips;
    final route = switch (destination) {
      ManagerDestination.dashboard ||
      ManagerDestination.library ||
      ManagerDestination.history => MaterialPageRoute<void>(
        builder: (_) =>
            ManagerToolsScreen(tool: destination, onNavigate: _openDestination),
      ),
      ManagerDestination.homepage => MaterialPageRoute<void>(
        builder: (_) =>
            HomepageSettingsScreen(initialSection: section ?? 'All'),
      ),
      ManagerDestination.reusableLibrary => MaterialPageRoute<void>(
        builder: (_) => const ReusableLibrariesScreen(),
      ),
      ManagerDestination.batches => MaterialPageRoute<void>(
        builder: (_) => UpcomingBatchesScreen(trips: trips),
      ),
      ManagerDestination.payments => MaterialPageRoute<void>(
        builder: (_) => const CommerceSettingsScreen(),
      ),
      ManagerDestination.checkIn => MaterialPageRoute<void>(
        builder: (_) => const CheckInScreen(),
      ),
      ManagerDestination.departureManagement => MaterialPageRoute<void>(
        builder: (_) => const DepartureManagementScreen(),
      ),
      ManagerDestination.analytics => MaterialPageRoute<void>(
        builder: (_) => AnalyticsScreen(catalogue: provider.baseTrips),
      ),
      ManagerDestination.bookingReview => MaterialPageRoute<void>(
        builder: (_) => const BookingReviewScreen(),
      ),
      ManagerDestination.sharedContent => MaterialPageRoute<void>(
        builder: (_) => const TripContentSettingsScreen(),
      ),
      ManagerDestination.health => MaterialPageRoute<void>(
        builder: (_) => const DataHealthScreen(),
      ),
      ManagerDestination.deployment => MaterialPageRoute<void>(
        builder: (_) => DeploymentStatusScreen(
          savedCommitSha: context.read<TripsProvider>().lastPublishedCommit,
        ),
      ),
      ManagerDestination.settings => MaterialPageRoute<void>(
        builder: (_) => const SettingsScreen(),
      ),
      ManagerDestination.trips => null,
    };
    if (route == null) return;
    await Navigator.push(context, route);
    if (mounted && (destination == ManagerDestination.payments ||
        destination == ManagerDestination.settings)) _loadAccounts();
    if (mounted && destination == ManagerDestination.homepage) _loadSelection();
    if (destination == ManagerDestination.settings && mounted) {
      await _confirmAndRefresh();
    }
  }

  Future<void> _draftOverview(TripsProvider provider) async {
    final slots=DraftStore.editorSlots(provider.draftScope);
    String? editId;
    final changes=provider.changes;
    final target=await showDialog<ManagerDestination>(context:context,builder:(ctx)=>SimpleDialog(
      title:const Text('Unpublished changes'),
      children:[
        ListTile(title:const Text('Trips and order'),subtitle:Text(provider.hasUnsavedChanges?'${changes.length} edited trips${provider.orderChanged?" · order changed":""}':'No workspace changes'),
        onTap:()=>Navigator.pop(ctx,ManagerDestination.trips)),
        for(final change in changes.entries)
          ListTile(title:Text(provider.getTripById(change.key)?['title']?.toString()??change.key),
            subtitle:Text(change.value.map((c)=>c.label).join(', '),maxLines:3,overflow:TextOverflow.ellipsis),
            onTap:provider.getTripById(change.key)==null?null:(){editId=change.key;Navigator.pop(ctx,ManagerDestination.trips);}),
        for(final slot in slots)
          ListTile(leading:const Icon(Icons.edit_note),title:Text(slot.replaceAll('-', ' ')),
          subtitle:const Text('Local editor draft · publish separately'),
          onTap:(){
            if(slot.startsWith('trip:')) editId=slot.substring(5);
            Navigator.pop(ctx,switch(slot){
           'homepage'=>ManagerDestination.homepage,'payments'=>ManagerDestination.payments,'shared-content'=>ManagerDestination.sharedContent,_=>ManagerDestination.trips});}),
      ]));
    if(target!=null && mounted) {
      await _openDestination(target);
      if(mounted && editId!=null){
        if(editId=='new'){_addNewTrip();}else{_editTrip(editId!);}
      }
    }
  }

  Widget _buildPublishBar(TripsProvider provider) {
    final status = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _publishing
              ? 'Publishing…'
              : provider.isLoading
              ? 'Loading…'
              : provider.error != null
              ? 'Needs attention'
              : provider.hasUnsavedChanges
              ? (provider.recommendedDraft != null
                    ? 'Recommended order pending'
                    : provider.isDraftSaved
                    ? 'Draft saved on device'
                    : 'Unsaved changes')
              : !provider.hasCompleteRemoteSnapshot
              ? 'Load trips first'
              : (_publishedCommitSha ?? provider.lastPublishedCommit) != null
              ? 'Published · verify website'
              : DraftStore.editorSlots(provider.draftScope).isNotEmpty ? 'Local editor drafts · Tap to review' : 'No unpublished changes',
          key: const Key('workspace-publish-state'),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        Text(
          _publishFailure != null
              ? 'Publish failed — your draft is retained.'
              : (provider.hasUnsavedChanges
                    ? provider.draftError ??
                          (!provider.isDraftSaved
                              ? 'Changes are not saved on this device yet.'
                              : 'Local draft saved ${provider.lastDraftSaved!.toLocal().toString().split('.').first}. Publish when ready.')
                    : (_publishedCommitSha ?? provider.lastPublishedCommit) !=
                          null
                    ? '${provider.lastPublishedAt == null ? '' : 'Published to GitHub ${provider.lastPublishedAt!.toLocal().toString().split('.').first}. '}Open publishing status to verify the live website.'
                    : 'Workspace edits are not live until published.'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
    if (!provider.hasUnsavedChanges &&
        !_publishing &&
        _publishFailure == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(child: InkWell(onTap:()=>_draftOverview(provider),child:status)),
            IconButton(
              key: const Key('workspace-publish'),
              tooltip:
                  (_publishedCommitSha ?? provider.lastPublishedCommit) != null
                  ? 'Check website update'
                  : 'No trip changes to publish',
              onPressed:
                  (_publishedCommitSha ?? provider.lastPublishedCommit) != null
                  ? () => _openDestination(ManagerDestination.deployment)
                  : null,
              icon: const Icon(Icons.cloud_done_outlined),
            ),
          ],
        ),
      );
    }
    final action = FilledButton.icon(
      key: const Key('workspace-publish'),
      onPressed: provider.isLoading || _publishing || !provider.hasTrips
          ? null
          : () => _saveTrips(provider),
      icon: const Icon(Icons.cloud_upload),
      label: const Text('Review & publish'),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) => constraints.maxWidth < 600
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [InkWell(onTap:()=>_draftOverview(provider),child:status), const SizedBox(height: 8), action],
              )
            : Row(
                children: [
                  Expanded(child: InkWell(onTap:()=>_draftOverview(provider),child:status)),
                  const SizedBox(width: 12),
                  action,
                ],
              ),
      ),
    );
  }

  void _showMoreTools() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Browse workspaces',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.undo),
                title: const Text('Undo last workspace edit'),
                onTap: context.read<TripsProvider>().canUndo
                    ? () {
                        Navigator.pop(ctx);
                        context.read<TripsProvider>().undo();
                      }
                    : null,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ManagerToolFinder(
                        onTaskSelected: (destination, {section}) {
                          Navigator.pop(ctx);
                          _openDestination(destination, section: section);
                        },
                        onSelected: (destination) {
                          Navigator.pop(ctx);
                          _openDestination(destination);
                        },
                      ),
                      ManagerGuideButton(
                        onSelected: (destination, {section}) {
                          Navigator.pop(ctx);
                          _openDestination(destination, section: section);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final (destination, title) in const [
                (ManagerDestination.departureManagement, 'Manage a departure'),
                (ManagerDestination.checkIn, 'Open traveller check-in'),
                (ManagerDestination.analytics, 'View customer journey'),
              ])
                ListTile(
                  leading: Icon(destination.icon),
                  title: Text(title),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.pop(ctx);
                    _openDestination(destination);
                  },
                ),
              const Divider(indent: 16, endIndent: 16),
              for (final group in managerNavigationGroups.entries)
                Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: ExpansionTile(
                    leading: Icon(
                      group.value.first.icon,
                      color: Theme.of(ctx).colorScheme.primary,
                    ),
                    title: Text(group.key),
                    subtitle: Text(managerNavigationDescriptions[group.key]!),
                    initiallyExpanded: group.value.contains(_workspace),
                    children: [
                      for (final destination in group.value)
                        ListTile(
                          leading: Icon(destination.icon),
                          title: Text(destination.label),
                          subtitle: Text(destination.description),
                          selected: destination == _workspace,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () {
                            Navigator.pop(ctx);
                            _openDestination(destination);
                          },
                        ),
                    ],
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.system_update_outlined),
                title: const Text('App updates'),
                subtitle: const Text(
                  'Check for a new Android or Windows build',
                ),
                onTap: () {
                  Navigator.pop(ctx);
                  showManagerUpdates(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.exit_to_app),
                title: const Text('Close app'),
                onTap: () {
                  Navigator.pop(ctx);
                  confirmManagerClose(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _targetKey() {
    final settings = context.read<SettingsProvider>().settings;
    return [
      settings.repositoryOwner,
      settings.repositoryName,
      settings.branch,
      settings.tripsDataPath,
    ].join('|');
  }

  Future<void> _quickEditTrip(String id) async {
    final provider = context.read<TripsProvider>();
    final original = provider.getTripById(id);
    if (original == null || provider.isLoading) return;
    final initial = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(original)) as Map,
    );
    final target = _targetKey();
    final edited = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => QuickTripEditor(trip: initial),
    );
    if (edited == null || !mounted) return;
    final current = provider.getTripById(id),
        index = provider.getTripIndexById(id);
    if (target != _targetKey() ||
        provider.isLoading ||
        current == null ||
        index == null) {
      _showTripUnavailable();
      return;
    }
    try {
      provider.updateTrip(index, mergeQuickTripEdit(current, initial, edited));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Draft saved to workspace. Review & publish when ready.',
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is StateError ? e.message : e.toString())),
      );
    }
  }

  bool get _hasFilters =>
      _searchQuery.isNotEmpty ||
      _showFeaturedOnly ||
      _tripFilter != 'All' ||
      _tripSort != TripWorkspaceSort.website;

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _showFeaturedOnly = false;
      _tripFilter = 'All';
      _tripSort = TripWorkspaceSort.website;
    });
  }

  void _toggleFeaturedFilter() {
    setState(() => _showFeaturedOnly = !_showFeaturedOnly);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        MediaQuery.sizeOf(context).width >= managerDesktopBreakpoint;
    final provider = context.watch<TripsProvider>();
    final publishedSlugs = {
      for (final trip in provider.baseTrips)
        trip['id']: (trip['publicSlug'] ?? trip['id'] ?? '').toString(),
    };
    final searchResults = provider
        .searchTrips(_searchQuery)
        .where((trip) => !_showFeaturedOnly || trip['featured'] == true)
        .toList();
    bool matchesFilter(Map<String, dynamic> trip, String filter) =>
        matchesTripWorkspaceFilter(
          trip,
          filter,
          hasDraft: provider.changes.containsKey(trip['id']),
        );
    return Scaffold(
      drawer: isDesktop
          ? null
          : ManagerNavigationDrawer(
              selected: _workspace,
              onSelected: _openDestination,
              onTaskSelected: _openDestination,
            ),
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!isDesktop) ...[
              Icon(Icons.terrain, color: Theme.of(context).colorScheme.primary),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Text(
                _workspace == ManagerDestination.dashboard
                    ? 'Home'
                    : _workspace == ManagerDestination.bookingReview
                    ? 'Bookings'
                    : 'Trips workspace',
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'WhatsApp copy & paste',
            icon: const Icon(Icons.chat_outlined),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => WhatsAppLibrary(trips: provider.trips.toList()),
            )),
          ),
          if (isDesktop)
            IconButton(
              onPressed: () => _openDestination(ManagerDestination.dashboard),
              tooltip: 'Daily dashboard',
              icon: const Icon(Icons.dashboard_outlined),
            ),
          if (isDesktop)
            IconButton(
              onPressed: provider.canUndo ? provider.undo : null,
              tooltip: 'Undo workspace edit',
              icon: const Icon(Icons.undo),
            ),
          if (provider.hasUnsavedChanges)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Tooltip(
                message: 'Changes have not been published',
                child: Container(
                  key: const Key('unsaved-status'),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.edit_outlined, size: 15),
                      if (isDesktop) ...[
                        const SizedBox(width: 5),
                        const Text(
                          'Unpublished',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          if (isDesktop) ...[
            IconButton(
              icon: const Icon(Icons.calendar_month),
              onPressed: () => _openDestination(ManagerDestination.batches),
              tooltip: 'Preview Upcoming Batches',
            ),
            IconButton(
              icon: Icon(_showFeaturedOnly ? Icons.star : Icons.star_border),
              onPressed: _toggleFeaturedFilter,
              tooltip: 'Show featured only',
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: provider.isLoading ? null : _confirmAndRefresh,
              tooltip: 'Refresh trips',
            ),
          ],
          if (!isDesktop)
            PopupMenuButton<String>(
              tooltip: 'More tools',
              icon: const Icon(Icons.more_vert),
              onSelected: (action) {
                if (action == 'refresh') {
                  _confirmAndRefresh();
                  return;
                }
                if (action == 'featured') {
                  setState(() {
                    _workspace = ManagerDestination.trips;
                    _showFeaturedOnly = !_showFeaturedOnly;
                  });
                  return;
                }
                _openDestination(ManagerDestination.values.byName(action));
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'batches',
                  child: ListTile(
                    leading: Icon(Icons.calendar_month_outlined),
                    title: Text('Preview departures'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'refresh',
                  enabled: !provider.isLoading,
                  child: const ListTile(
                    leading: Icon(Icons.refresh),
                    title: Text('Refresh trips'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'featured',
                  child: ListTile(
                    leading: Icon(
                      _showFeaturedOnly ? Icons.star : Icons.star_border,
                    ),
                    title: Text(
                      _showFeaturedOnly
                          ? 'Show all trips'
                          : 'Show featured only',
                    ),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'homepage',
                  child: ListTile(
                    leading: Icon(Icons.web_outlined),
                    title: Text('Homepage editor'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'health',
                  child: ListTile(
                    leading: Icon(Icons.health_and_safety_outlined),
                    title: Text('Data health'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'deployment',
                  child: ListTile(
                    leading: Icon(Icons.rocket_launch_outlined),
                    title: Text('Deployment'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'settings',
                  child: ListTile(
                    leading: Icon(Icons.settings_outlined),
                    title: Text('Settings'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          const SizedBox(width: 6),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_workspace != ManagerDestination.bookingReview)
              _buildPublishBar(provider),
            if (!isDesktop)
              NavigationBar(
                key: const Key('manager-bottom-navigation'),
                selectedIndex: _workspace == ManagerDestination.dashboard
                    ? 0
                    : _workspace == ManagerDestination.bookingReview
                    ? 2
                    : 1,
                onDestinationSelected: (index) {
                  if (index == 0)
                    _openDestination(ManagerDestination.dashboard);
                  if (index == 1) _openDestination(ManagerDestination.trips);
                  if (index == 2)
                    _openDestination(ManagerDestination.bookingReview);
                  if (index == 3) _showMoreTools();
                },
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home),
                    label: 'Home',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.route_outlined),
                    selectedIcon: Icon(Icons.route),
                    label: 'Trips',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.fact_check_outlined),
                    selectedIcon: Icon(Icons.fact_check),
                    label: 'Bookings',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.more_horiz),
                    label: 'More',
                  ),
                ],
              ),
          ],
        ),
      ),
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          if(isDesktop)...{
            const SingleActivator(LogicalKeyboardKey.digit1, control:true):()=>_openDestination(ManagerDestination.dashboard),
            const SingleActivator(LogicalKeyboardKey.digit2, control:true):()=>_openDestination(ManagerDestination.trips),
            const SingleActivator(LogicalKeyboardKey.digit3, control:true):()=>_openDestination(ManagerDestination.bookingReview),
            const SingleActivator(LogicalKeyboardKey.keyD, control:true, shift:true):()=>_draftOverview(context.read<TripsProvider>()),
          },
          if (_workspace == ManagerDestination.trips)
            const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
                _searchFocusNode.requestFocus(),
          if (isDesktop)
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () {
              ManagerToolFinder.open(
                context,
                onSelected: _openDestination,
                onTaskSelected: _openDestination,
              );
            },
          const SingleActivator(LogicalKeyboardKey.keyN, control: true):
              _addNewTrip,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
            if (_workspace != ManagerDestination.bookingReview &&
                !provider.isLoading &&
                provider.hasTrips)
              _saveTrips(provider);
          },
        },
        child: Focus(
          autofocus: isDesktop,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isDesktop) ...[
                ManagerSideNavigation(
                  onGuideSelected: _openDestination,
                  selected: _workspace,
                  onSelected: _openDestination,
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1320),
                    child: IndexedStack(
                      index: _workspace == ManagerDestination.dashboard
                          ? 0
                          : _workspace == ManagerDestination.bookingReview
                          ? 2
                          : 1,
                      children: [
                        _visitedHome
                            ? ManagerToolsScreen(
                                key: const ValueKey('home-workspace'),
                                tool: ManagerDestination.dashboard,
                                embedded: true,
                                githubService: widget.toolsService,
                                onNavigate: _openDestination,
                                onGuideNavigate: _openDestination,
                                onPendingBookings: () {
                                  setState(() {
                                    _bookingFilter =
                                        BookingReviewFilter.pending;
                                    _bookingFilterRequest++;
                                  });
                                  _openDestination(
                                    ManagerDestination.bookingReview,
                                  );
                                },
                              )
                            : const SizedBox.shrink(),
                        Column(
                          children: [
                            _WorkspaceSummary(
                              provider: provider,
                              compact: !isDesktop,
                            ),
                            // Conflict banner
                            Consumer<TripsProvider>(
                              builder: (context, provider, _) {
                                if (provider.hasConflict) {
                                  return Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    color: Colors.red[100],
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.warning,
                                          color: Colors.red,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Conflict Detected',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.red,
                                                ),
                                              ),
                                              Text(
                                                'Remote changes detected. Choose an action:',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.red[800],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              _handlePullAndMerge(provider),
                                          child: const Text('Merge'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              _handleForceOverwrite(provider),
                                          style: TextButton.styleFrom(
                                            foregroundColor: Colors.red,
                                          ),
                                          child: const Text('Overwrite'),
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                            // Duplicate trip ID warning banner
                            Consumer<TripsProvider>(
                              builder: (context, provider, _) {
                                final duplicates = provider.trips
                                    .where(
                                      (t) => t['_duplicateWarning'] == true,
                                    )
                                    .toList();
                                if (duplicates.isNotEmpty) {
                                  final ids = duplicates
                                      .map((t) => t['id'])
                                      .toSet()
                                      .join(', ');
                                  return Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    color: Colors.orange[100],
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.error_outline,
                                          color: Colors.orange,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              const Text(
                                                'Duplicate Trip IDs Found',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  color: Colors.orange,
                                                ),
                                              ),
                                              Text(
                                                'IDs: $ids — website only uses the last occurrence.',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.orange[800],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.health_and_safety,
                                            color: Colors.orange,
                                          ),
                                          onPressed: () {
                                            Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    const DataHealthScreen(),
                                              ),
                                            );
                                          },
                                          tooltip: 'View Data Health',
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                            // Search bar
                            Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: TextField(
                                controller: _searchController,
                                focusNode: _searchFocusNode,
                                decoration: InputDecoration(
                                  hintText:
                                      'Search by trip, destination, or departure city',
                                  labelText: 'Find a trip',
                                  prefixIcon: const Icon(Icons.search),
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear),
                                          tooltip: 'Clear search',
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() {
                                              _searchQuery = '';
                                            });
                                          },
                                        )
                                      : null,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  helperText: isDesktop
                                      ? 'Ctrl+F to search · drag cards to reorder within a tier'
                                      : null,
                                ),
                                onChanged: (value) {
                                  setState(() {
                                    _searchQuery = value;
                                  });
                                },
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    if (_hasFilters)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: ActionChip(
                                          key: const Key('clear-trip-filters'),
                                          avatar: const Icon(
                                            Icons.filter_alt_off,
                                            size: 18,
                                          ),
                                          label: const Text('Clear filters'),
                                          onPressed: _clearFilters,
                                        ),
                                      ),
                                    for (final filter in [
                                      'All',
                                      'Active',
                                      'Draft',
                                      'Upcoming',
                                      'Inactive',
                                      'Needs attention',
                                      'Needs dates',
                                      'Needs photo',
                                      'Needs price',
                                    ])
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: ChoiceChip(
                                          label: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                filter == 'Draft'
                                                    ? 'Unpublished'
                                                    : filter,
                                              ),
                                              const SizedBox(width: 5),
                                              Text(
                                                '(${searchResults.where((trip) => matchesFilter(trip, filter)).length})',
                                              ),
                                            ],
                                          ),
                                          selected: _tripFilter == filter,
                                          onSelected: (_) => setState(
                                            () => _tripFilter = filter,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            // Trips list
                            Expanded(
                              child: Consumer<TripsProvider>(
                                builder: (context, provider, child) {
                                  if (provider.isLoading) {
                                    return const Center(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          CircularProgressIndicator(),
                                          SizedBox(height: 16),
                                          Text('Loading trips from GitHub...'),
                                        ],
                                      ),
                                    );
                                  }

                                  if (provider.error != null &&
                                      !provider.hasConflict) {
                                    return Center(
                                      child: SingleChildScrollView(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.error_outline,
                                              size: 64,
                                              color: Colors.red[300],
                                            ),
                                            const SizedBox(height: 16),
                                            Text(
                                              'Error loading trips',
                                              style: Theme.of(
                                                context,
                                              ).textTheme.titleLarge,
                                            ),
                                            const SizedBox(height: 8),
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 32,
                                                  ),
                                              child: Text(
                                                provider.error!,
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: Colors.grey[600],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(height: 16),
                                            ElevatedButton.icon(
                                              onPressed: _confirmAndRefresh,
                                              icon: const Icon(Icons.refresh),
                                              label: const Text('Retry'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  }

                                  final view = widget.fixedView ?? _preferences.resolve(context);
                                  final trips = sortTripWorkspace(
                                    searchResults
                                        .where(
                                          (trip) =>
                                              matchesFilter(trip, _tripFilter),
                                        )
                                        .toList(),
                                    _tripSort,
                                    exploreOrder: provider.recommendedDraft ?? _homepageSelection?.exploreOrder ?? const [],
                                    hideComingSoon: _homepageSelection?.hideComingSoon ?? false,
                                  );

                                  if (trips.isEmpty) {
                                    return Center(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.hiking,
                                            size: 64,
                                            color: Colors.grey[400],
                                          ),
                                          const SizedBox(height: 16),
                                          Text(
                                            _searchQuery.isNotEmpty
                                                ? 'No trips match your search'
                                                : 'No trips found',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleLarge,
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            _hasFilters
                                                ? 'Try another search or clear your filters.'
                                                : 'Tap + to add a new trip',
                                            style: TextStyle(
                                              color: Colors.grey[600],
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          ElevatedButton.icon(
                                            key: const Key(
                                              'empty-trips-action',
                                            ),
                                            onPressed: _hasFilters
                                                ? _clearFilters
                                                : _confirmAndRefresh,
                                            icon: Icon(
                                              _hasFilters
                                                  ? Icons.filter_alt_off
                                                  : Icons.refresh,
                                            ),
                                            label: Text(
                                              _hasFilters
                                                  ? 'Show all trips'
                                                  : 'Refresh',
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }

                                  // When a search or filter is active, trips is a filtered sublist.
                                  // The itemBuilder index is the position in that sublist — NOT the
                                  // position in provider.trips. We must resolve the real index via
                                  // the trip's ID so that edit/delete/toggleFeatured operate on the
                                  // correct trip in the full list instead of trashing trip #0.
                                  final isFiltered =
                                      _searchQuery.isNotEmpty ||
                                      _showFeaturedOnly ||
                                      _tripFilter != 'All' ||
                                      (_tripSort != TripWorkspaceSort.original &&
                                       (_tripSort != TripWorkspaceSort.website || _publishing || provider.persistentDrafts && _homepageSelection == null));

                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          6,
                                          16,
                                          4,
                                        ),
                                        child: Wrap(
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          spacing: 12,
                                          children: [
                                            Text(
                                              '${trips.length} of ${provider.tripCount} trips'
                                              '${_showFeaturedOnly ? ' · Featured only' : ''}',
                                              key: const Key(
                                                'trip-results-count',
                                              ),
                                            ),
                                            Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                                            if (widget.fixedView == null) _preferences.controls(context, view, () => setState(() {})),
                                            DropdownButton<TripWorkspaceSort>(
                                              key: const Key('trip-sort'),
                                              value: _tripSort,
                                              isDense: false,
                                              hint: const Text('Sort trips'),
                                              onChanged: (value) {
                                                if (value != null)
                                                  setState(
                                                    () => _tripSort = value,
                                                  );
                                              },
                                              items: [
                                                for (final sort
                                                    in TripWorkspaceSort.values)
                                                  if (sort != TripWorkspaceSort.original || _homepageSelection != null || _tripSort == sort)
                                                  DropdownMenuItem(
                                                    value: sort,
                                                    child: Text(
                                                      sort == TripWorkspaceSort.website && _homepageSelection == null
                                                          ? (_orderUnavailable ? 'Unavailable' : 'Website order')
                                                          : sort.label,
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            ]),
                                          ],
                                        ),
                                      ),
                                      Expanded(
                                        child: RefreshIndicator(
                                          onRefresh: _confirmAndRefresh,
                                          child: _catalogueBody(view: view, hidden: _preferences.hidden,
                                            key: ValueKey<String>(
                                              '$_searchQuery|$_tripFilter|$_showFeaturedOnly|$_tripSort',
                                            ),
                                            padding: const EdgeInsets.only(
                                              bottom: 80,
                                            ),
                                            itemCount: trips.length,
                                            buildDefaultDragHandles:
                                                !isFiltered,
                                            onReorder: isFiltered
                                                ? (
                                                    _,
                                                    _,
                                                  ) {} // Reordering while filtered would corrupt order
                                                : (oldIndex, newIndex) {
                                                    if (_tripSort == TripWorkspaceSort.website && _homepageSelection != null) {
                                                      _moveRecommendation(trips, oldIndex, newIndex);
                                                      return;
                                                    }
                                                    final moved = provider
                                                        .reorderTrips(
                                                          oldIndex,
                                                          newIndex,
                                                        );
                                                    if (!moved) {
                                                      ScaffoldMessenger.of(
                                                        context,
                                                      ).showSnackBar(
                                                        const SnackBar(
                                                          content: Text(
                                                            'Trips can only be reordered within the same visibility tier.',
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  },
                                            itemBuilder: (context, index) {
                                              final trip = trips[index];
                                              final tripId =
                                                  trip['id']?.toString() ?? '';
                                              return KeyedSubtree(
                                                key: ValueKey<dynamic>(
                                                  tripId.trim().isEmpty
                                                      ? 'invalid-trip-$index'
                                                      : tripId,
                                                ),
                                                child: _TripCard(
                                                  view: view, hidden: _preferences.hidden,
                                                  accountLabel: _payment?.label(tripId) ?? '',
                                                  changeAccount:()async{
                                                    await Navigator.push(context,MaterialPageRoute(builder:(_)=>CommerceSettingsScreen(tripId:tripId)));
                                                    if(mounted)_loadAccounts();
                                                  },
                                                  trip: trip,
                                                  publishedSlug:
                                                      publishedSlugs[tripId],
                                                  upcomingLabel:
                                                      TripVisibility.upcoming(
                                                        trip,
                                                        _homepageSelection,
                                                      ),
                                                  onTap: () =>
                                                      _editTrip(tripId),
                                                  onDelete: () =>
                                                      _deleteTrip(tripId),
                                                  onToggleFeatured: () =>
                                                      _toggleFeatured(tripId),
                                                  onQuickEdit: () =>
                                                      _quickEditTrip(tripId),
                                                  onDepartures: () =>
                                                      Navigator.of(
                                                        context,
                                                      ).push(
                                                        MaterialPageRoute<void>(
                                                          builder: (_) =>
                                                              DepartureManagementScreen(
                                                                tripId: tripId,
                                                              ),
                                                        ),
                                                      ),
                                                  draftChanged: provider.changes
                                                      .containsKey(tripId),
                                                  onDuplicate: () async {
                                                    final id = await duplicateOptions(context,provider,tripId);
                                                    if (mounted && id != null)
                                                      _editTrip(id);
                                                  },
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ],
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        _visitedBookings
                            ? BookingReviewScreen(
                                key: ValueKey(
                                  Object.hash(
                                    context
                                        .watch<SettingsProvider>()
                                        .settings
                                        .repositoryOwner,
                                    context
                                        .watch<SettingsProvider>()
                                        .settings
                                        .repositoryName,
                                    context
                                        .watch<SettingsProvider>()
                                        .settings
                                        .branch,
                                    context
                                        .watch<SettingsProvider>()
                                        .settings
                                        .githubToken,
                                  ),
                                ),
                                initialFilter: _bookingFilter,
                                filterRequest: _bookingFilterRequest,
                                embedded: true,
                              )
                            : const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: _workspace != ManagerDestination.trips
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Consumer<TripsProvider>(
                  builder: (context, provider, _) => FloatingActionButton(
                    heroTag: 'add',
                    onPressed: provider.isLoading ? null : _addNewTrip,
                    child: const Icon(Icons.add),
                  ),
                ),
              ],
            ),
    );
  }

  void _addNewTrip() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const TripEditScreen(initialSection: TripEditorSection.basics),
      ),
    );
  }

  Future<void> _openGuideTripSection(String section) async {
    if (section == 'create') {
      _addNewTrip();
      return;
    }
    final target = TripEditorSection.values.byName(section);
    final trips = context.read<TripsProvider>().trips;
    if (trips.isEmpty) {
      _showTripUnavailable();
      return;
    }
    final id = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Choose a trip'),
        children: [
          for (final trip in trips)
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(dialogContext, trip['id'].toString()),
              child: Text(trip['title']?.toString() ?? trip['id'].toString()),
            ),
        ],
      ),
    );
    if (id != null && mounted) _editTrip(id, initialSection: target);
  }

  void _editTrip(
    String tripId, {
    TripEditorSection initialSection = TripEditorSection.basics,
  }) {
    final provider = context.read<TripsProvider>();
    final index = provider.getTripIndexById(tripId);
    final trip = provider.getTripById(tripId);
    if (tripId.isEmpty || index == null || trip == null) {
      _showTripUnavailable();
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TripEditScreen(
          trip: trip,
          index: index,
          initialSection: initialSection,
        ),
      ),
    ).then((_) { if (mounted) _loadAccounts(); });
  }

  void _toggleFeatured(String tripId) {
    final provider = context.read<TripsProvider>();
    final index = provider.getTripIndexById(tripId);
    if (tripId.isEmpty || index == null) {
      _showTripUnavailable();
      return;
    }
    provider.toggleFeatured(index);
  }

  Future<void> _deleteTrip(String tripId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Trip'),
        content: const Text(
          'Remove this trip from your workspace? The live website changes only after you review and publish. You can undo this deletion before publishing.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final provider = context.read<TripsProvider>();
    final index = provider.getTripIndexById(tripId);
    if (tripId.isEmpty || index == null) {
      _showTripUnavailable();
      return;
    }
    final title = provider.getTripById(tripId)?['title']?.toString() ?? 'Trip';
    final scope = provider.draftScope;
    provider.deleteTrip(index);
    final token = provider.undoToken;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$title removed from workspace.'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            if (scope != provider.draftScope ||
                !provider.undoIfCurrent(token)) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Workspace changed. Use edit history to review earlier changes.',
                  ),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  void _showTripUnavailable() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'That trip changed or no longer exists. Refresh before retrying.',
        ),
        backgroundColor: Colors.red,
      ),
    );
  }

  Future<void> _saveTrips(TripsProvider provider) async {
    if (provider.isLoading || _publishing) return;
    // Review actual changed fields and choose only ready trips.
    final selected = provider.changes.keys.toSet();
    final controller = TextEditingController(
      text: 'Update trips via Trip Manager',
    );
    final action = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Review & publish'),
          content: SizedBox(
            width: 650,
            child: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (ctx, set) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (provider.recommendedDraft != null) ...[
                      const Text('Homepage - Recommended order',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const Text('Next departure stays sorted by date.'),
                      TextButton(
                        onPressed: () {
                          Navigator.pop(context);
                          provider.discardRecommended();
                          _loadSelection();
                        },
                        child: const Text('Discard order only'),
                      ),
                      for (final entry in sortTripWorkspace(
                        provider.orderedTrips, TripWorkspaceSort.website,
                        exploreOrder: provider.recommendedDraft!,
                        hideComingSoon: _homepageSelection?.hideComingSoon ?? false,
                      ).asMap().entries)
                        Text('${entry.key + 1}. ${entry.value["title"]}'),
                      const Divider(),
                    ],
                    if (provider.orderChanged)
                      const Text(
                        'Trip order changed: publish the complete workspace to preserve ordering.',
                      ),
                    if (!provider.orderChanged && provider.changes.isNotEmpty)
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        children: [
                          Text('${selected.length} of ${provider.changes.length} trips selected',
                            style: Theme.of(ctx).textTheme.titleSmall),
                          TextButton(
                            onPressed: () => set(() {
                              if (selected.length == provider.changes.length) {
                                selected.clear();
                              } else {
                                selected.addAll(provider.changes.keys);
                              }
                            }),
                            child: Text(selected.length == provider.changes.length ? 'Clear selection' : 'Select all'),
                          ),
                        ],
                      ),
                    for (final entry in provider.changes.entries)
                      Card.outlined(
                        child: ExpansionTile(
                          key: PageStorageKey('publish-${entry.key}'),
                          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
                          leading: provider.orderChanged ? null : Checkbox(
                            semanticLabel: 'Publish ${entry.key}',
                            value: selected.contains(entry.key),
                            onChanged: (v) => set(() {
                              if (v == true) {
                                selected.add(entry.key);
                              } else {
                                selected.remove(entry.key);
                              }
                            }),
                          ),
                          title: Text(provider.getTripById(entry.key)?['title']?.toString() ?? 'Remove ${entry.key}'),
                          subtitle: Text(entry.value.map((change) => change.label).join(' · '),maxLines:2,overflow:TextOverflow.ellipsis),
                          children: [ChangeReview(changes: entry.value)],
                        ),
                      ),
                    if (provider.intentionalDeletedIds.intersection(selected).isNotEmpty)
                      Text('Trips to remove: ${provider.intentionalDeletedIds.intersection(selected).length}',
                        style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                    const SizedBox(height: 12),
                    // Info box explaining the process
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue[50],
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.blue[200]!),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline,
                            color: Colors.blue[700],
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              provider.recommendedDraft != null
                                  ? 'Publish sends the Recommended order and all pending trip edits together. Cancel to keep editing.'
                                  : 'Tap a trip to compare changes. Unselected edits stay in drafts. Quick Publish usually takes about a minute with cached photos. New images or code can take longer.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.blue[800],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: controller,
                      decoration: const InputDecoration(
                        labelText: 'Change note',
                        border: OutlineInputBorder(),
                        hintText: 'Describe your changes...',
                      ),
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _openDestination(ManagerDestination.history);
              },
              icon: const Icon(Icons.history),
              label: const Text('Restore a draft'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                if (!provider.orderChanged && provider.changes.isNotEmpty && selected.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Select at least one trip to publish.')));
                  return;
                }
                Navigator.pop(context, controller.text);
              },
              icon: const Icon(Icons.cloud_upload),
              label: const Text('Publish to website'),
            ),
          ],
        );
      },
    );

    controller.dispose();
    if (action == null || !mounted || _publishing) return;
    setState(() {
      _publishing = true;
      _publishFailure = null;
    });

    final pendingOrder = provider.recommendedDraft;
    final result = await provider.saveTrips(
      commitMessage: action,
      selectedTripIds:
          provider.orderChanged || selected.isEmpty && provider.changes.isEmpty
          ? null
          : selected,
    );

    if (!mounted) return;
    setState(() {
      if (result.success && pendingOrder != null && _homepageSelection != null) {
        final data = _homepageSelection!.toJson();
        data['tripDisplayOrder']['explore'] = pendingOrder;
        _homepageSelection = HomepageConfig.parse(jsonEncode(data));
      }
      _publishing = false;
      _publishFailure = result.success ? null : result.error;
    });

    if (result.success) {
      _showPublicationSuccess(
        message:
            'Saved to GitHub. Check deployment to confirm the website is live.',
        commitSha: result.commitSha,
      );
    } else if (result.hasConflict) {
      // Show conflict resolution dialog
      _showConflictDialog(provider, result.error ?? 'Conflict detected');
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.error, color: Colors.white),
              const SizedBox(width: 8),
              Expanded(child: Text('Failed: ${result.error}')),
            ],
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 5),
        ),
      );
    }
  }

  void _showConflictDialog(TripsProvider provider, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning, color: Colors.orange[700]),
            const SizedBox(width: 8),
            const Text('Conflict Detected'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            const SizedBox(height: 16),
            const Text(
              'Choose how to resolve:',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _buildOption(
              icon: Icons.merge,
              title: 'Pull & Merge',
              subtitle: 'Keep your changes and add new remote trips',
              color: Colors.blue,
            ),
            const SizedBox(height: 8),
            _buildOption(
              icon: Icons.cloud_download,
              title: 'Discard Local',
              subtitle: 'Replace with remote version (lose your changes)',
              color: Colors.orange,
            ),
            const SizedBox(height: 8),
            _buildOption(
              icon: Icons.cloud_upload,
              title: 'Overwrite',
              subtitle: 'Create a normal commit using your local trip data',
              color: Colors.red,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _handlePullAndMerge(provider);
            },
            child: const Text('Merge'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _confirmDiscardAndReload(provider);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.orange),
            child: const Text('Discard'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              _handleForceOverwrite(provider);
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Overwrite'),
          ),
        ],
      ),
    );
  }

  Widget _buildOption({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontWeight: FontWeight.bold, color: color),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePullAndMerge(TripsProvider provider) async {
    final result = await provider.pullAndMerge();

    if (!mounted) return;

    if (result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Merged! ${result.newTripsAdded} new trips added. Push to save.',
          ),
          backgroundColor: Colors.blue,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Merge failed: ${result.error}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _handleForceOverwrite(TripsProvider provider) async {
    final firstConfirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Overwrite Remote Trip Data?'),
        content: const Text(
          'This fallback discards conflicting remote edits inside the managed '
          'trip object and featured array. Other website code and Git history '
          'remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Continue'),
          ),
        ],
      ),
    );

    if (firstConfirm != true || !mounted) return;

    final finalConfirm = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Final Confirmation'),
        content: const Text(
          'Remote changes in the two managed data sections may be lost. '
          'Create the overwrite commit now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Go Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Create Overwrite Commit'),
          ),
        ],
      ),
    );

    if (finalConfirm != true) return;

    final result = await provider.forceSaveTrips(
      commitMessage: 'Overwrite managed trip data via mobile app',
    );

    if (!mounted) return;

    if (result.success) {
      _loadSelection();
      _showPublicationSuccess(
        message: 'Overwrite commit created successfully!',
        commitSha: result.commitSha,
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Overwrite failed: ${result.error}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _showPublicationSuccess({
    required String message,
    required String? commitSha,
  }) {
    final exactSha = commitSha?.trim();
    setState(() => _publishedCommitSha = exactSha);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 5),
        action: exactSha == null || exactSha.isEmpty
            ? null
            : SnackBarAction(
                key: ValueKey<String>('view-deployment-$exactSha'),
                label: 'View Deployment',
                textColor: Colors.white,
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          DeploymentStatusScreen(savedCommitSha: exactSha),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _WorkspaceSummary extends StatelessWidget {
  const _WorkspaceSummary({required this.provider, required this.compact});

  final TripsProvider provider;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final trips = provider.trips;
    final active = trips.where((trip) => trip['isActive'] != false).length;
    final featured = trips
        .where((trip) => trip['isActive'] != false && trip['featured'] == true)
        .length;
    final scheduled = trips
        .where(
          (trip) =>
              trip['isActive'] != false &&
              TripDateUtils.getUpcomingDateRanges(trip).isNotEmpty,
        )
        .length;
    final scheme = Theme.of(context).colorScheme;
    final stats = <({IconData icon, String label, String value})>[
      (icon: Icons.route_outlined, label: 'Trips', value: '${trips.length}'),
      (icon: Icons.visibility_outlined, label: 'Active', value: '$active'),
      (icon: Icons.star_outline, label: 'Featured', value: '$featured'),
      (
        icon: Icons.event_available_outlined,
        label: 'With dates',
        value: '$scheduled',
      ),
    ];

    if (compact) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        color: scheme.surface,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final stat in stats) ...[
                _CompactStat(stat: stat),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      );
    }

    return Padding(
      key: const Key('desktop-workspace-summary'),
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Manage your travel catalogue',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Review trips, update departure dates, and publish when everything is ready.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (var index = 0; index < stats.length; index++) ...[
                Expanded(child: _DesktopStat(stat: stats[index])),
                if (index != stats.length - 1) const SizedBox(width: 12),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _CompactStat extends StatelessWidget {
  const _CompactStat({required this.stat});

  final ({IconData icon, String label, String value}) stat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(stat.icon, size: 16, color: scheme.primary),
          const SizedBox(width: 6),
          Text(
            '${stat.value} ${stat.label}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _DesktopStat extends StatelessWidget {
  const _DesktopStat({required this.stat});

  final ({IconData icon, String label, String value}) stat;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(stat.icon, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stat.value,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                Text(
                  stat.label,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TripCard extends StatelessWidget {
  final Map<String, dynamic> trip;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onToggleFeatured;
  final VoidCallback onQuickEdit;
  final VoidCallback onDepartures;
  final VoidCallback onDuplicate;
  final bool draftChanged;
  final String upcomingLabel;
  final String? publishedSlug;

  final String accountLabel;
  final VoidCallback changeAccount;
  final CatalogueView view;
  final Set<String> hidden;
  const _TripCard({
    required this.view, required this.hidden,
    required this.accountLabel,
    required this.changeAccount,
    required this.trip,
    required this.onTap,
    required this.onDelete,
    required this.onToggleFeatured,
    required this.onQuickEdit,
    required this.onDepartures,
    required this.onDuplicate,
    this.draftChanged = false,
    this.publishedSlug,
    this.upcomingLabel = 'Upcoming Batches: check Website content',
  });

  @override
  Widget build(BuildContext context) {
    final isFeatured = trip['featured'] == true;
    final isActive = trip['isActive'] != false; // Default to true if not set
    final name = trip['title'] ?? trip['name'] ?? 'Untitled Trip';
    final location = trip['location'] ?? trip['destination'] ?? '';
    final duration = trip['duration']?.toString().trim() ?? '';
    final durationLabel = switch (duration.toUpperCase()) {
      '2D/1N' => '2 Days / 1 Night',
      '3D/2N' => '3 Days / 2 Nights',
      '2D/2N' => '2 Days / 2 Nights',
      _ => duration,
    };
    final tripMetadata = [durationLabel, location.toString()]
        .where((value) => value.isNotEmpty)
        .join(' · ');
    final upcomingDates = TripDateUtils.getUpcomingDateRanges(trip);
    final date = upcomingDates.isEmpty
        ? 'New dates coming soon'
        : upcomingDates.first.shortLabel;

    final viewportWidth = MediaQuery.sizeOf(context).width;
    final narrow = viewportWidth < 440;
    final paymentButton = Tooltip(
      message: 'Change payment account \u00b7 $accountLabel',
      child: TextButton(
        onPressed: changeAccount,
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
        child: Text('UPI \u00b7 $accountLabel', textAlign: TextAlign.start),
      ),
    );
    final desktop = viewportWidth >= managerDesktopBreakpoint;
    final colors = Theme.of(context).colorScheme;
    if (view != CatalogueView.classic) return _alternate(context, name.toString(), date);
    final photoSize = narrow ? 56.0 : 80.0;

    return Opacity(
      opacity: 1.0,
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        color: isActive
            ? null
            : Theme.of(context).colorScheme.surfaceContainerLow,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: EdgeInsets.all(narrow ? 10 : 12),
            child: Row(
              crossAxisAlignment: narrow ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                // Trip image
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: photoSize,
                    height: photoSize,
                    color: Colors.grey[200],
                    child:
                        trip['image'] != null &&
                            trip['image'].toString().isNotEmpty
                        ? Image.network(
                            _getImageUrl(context, trip['image']),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => Icon(
                              Icons.terrain,
                              size: 40,
                              color: Colors.green[400],
                            ),
                          )
                        : Icon(
                            Icons.terrain,
                            size: 40,
                            color: Colors.green[400],
                          ),
                  ),
                ),
                SizedBox(width: narrow ? 8 : 12),
                // Trip info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      if (draftChanged)
                        const Text(
                          'Unpublished draft',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: narrow ? 15 : 16,
                                color: isActive ? null : Colors.grey,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (!isActive)
                            Container(
                              margin: const EdgeInsets.only(right: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.grey[600],
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Text(
                                'INACTIVE',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          if (isFeatured)
                            const Icon(
                              Icons.star,
                              color: Colors.amber,
                              size: 20,
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            Icons.location_on,
                            size: 14,
                            color: Colors.grey[600],
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              tripMetadata,
                              style: TextStyle(
                                color: Colors.grey[600],
                                fontSize: 14,
                              ),
                              maxLines: narrow ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (accountLabel.isNotEmpty && !narrow)
                            Flexible(child: paymentButton),
                        ],
                      ),
                      if (accountLabel.isNotEmpty && narrow) paymentButton,
                      const SizedBox(height: 4),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final price = TripPrice(trip: trip, active: isActive);
                          final dateLabel = Text(
                            date,
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 12,
                            ),
                          );
                          if (desktop) {
                            return Wrap(
                              spacing: 16,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                price,
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.event_outlined, size: 16, color: colors.primary),
                                    const SizedBox(width: 5),
                                    Flexible(child: dateLabel),
                                  ],
                                ),
                              ],
                            );
                          }
                          if (constraints.maxWidth < 300) {
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                price,
                                const SizedBox(height: 2),
                                dateLabel,
                              ],
                            );
                          }
                          return Row(
                            children: [
                              Flexible(child: price),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: dateLabel,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: narrow ? 0 : 4,
                        runSpacing: 0,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          TextButton.icon(
                            onPressed: onTap,
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            style: narrow ? TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)) : null,
                            label: const Text('Edit trip'),
                          ),
                          TextButton.icon(
                            onPressed: onQuickEdit,
                            icon: const Icon(
                              Icons.edit_calendar_outlined,
                              size: 18,
                            ),
                            style: narrow ? TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)) : null,
                            label: const Text('Dates & price'),
                          ),
                          Tooltip(
                            message: 'Departure workspace · $upcomingLabel',
                            child: Semantics(
                              button: true,
                              child: InkWell(
                                onTap: onDepartures,
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Icon(
                                    Icons.visibility_outlined,
                                    size: 18,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (trip['badge'] != null &&
                          trip['badge'].toString().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isActive
                                  ? Colors.blue[100]
                                  : Colors.grey[300],
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              trip['badge'].toString(),
                              style: TextStyle(
                                fontSize: 11,
                                color: isActive
                                    ? Colors.blue[800]
                                    : Colors.grey[600],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // Actions
                _actions(context, isFeatured),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _actions(BuildContext context, bool isFeatured) => PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'account') { changeAccount(); } else if (value == 'duplicate') {
                      onDuplicate();
                    } else if (value == 'whatsapp') {
                      MessageButton.trip(trip).open(context);
                    } else if (value == 'departures') {
                      onDepartures();
                    } else if (value == 'quick') {
                      onQuickEdit();
                    } else if (value == 'delete') {
                      onDelete();
                    } else if (value == 'featured') {
                      onToggleFeatured();
                    } else if (value == 'copy-link') {
                      _copyPublishedLink(context);
                    }
                  },
                  tooltip: 'Trip actions',
                  itemBuilder: (context) => [
                    if (view != CatalogueView.classic) ...[
                      const PopupMenuItem(value: 'account', child: Text('Change payment account')),
                    ],
                    if (publishedSlug?.isNotEmpty == true)
                      const PopupMenuItem(
                        value: 'copy-link',
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.link),
                          title: Text('Copy website link'),
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'duplicate',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.copy),
                        title: Text('Duplicate as draft'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'whatsapp',
                      child: ListTile(
                        leading: Icon(Icons.chat_outlined),
                        title: Text('WhatsApp itinerary'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'departures',
                      child: ListTile(
                        leading: Icon(Icons.event_available_outlined),
                        title: Text('Departure workspace'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'quick',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.edit_calendar_outlined),
                        title: Text('Quick edit dates & price'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'featured',
                      child: Row(
                        children: [
                          Icon(
                            isFeatured ? Icons.star_border : Icons.star,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isFeatured ? 'Remove Featured' : 'Mark Featured',
                          ),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete, size: 20, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Delete', style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                  ],
                );

  Future<void> _copyPublishedLink(BuildContext context) async {
    final slug = publishedSlug;
    if (slug == null || slug.isEmpty) return;
    final url = Uri(
      scheme: 'https',
      host: 'www.teamweekendtrekkers.com',
      pathSegments: ['trips', slug, ''],
    );
    var message = 'Website link copied';
    try {
      await Clipboard.setData(ClipboardData(text: url.toString()));
    } catch (_) {
      message = 'Could not copy the website link.';
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String _getImageUrl(BuildContext context, String image) {
    if (image.startsWith('http')) {
      return image;
    }
    final settings = context.read<SettingsProvider>().settings;
    return 'https://raw.githubusercontent.com/${settings.repositoryOwner}/${settings.repositoryName}/${settings.branch}/$image';
  }
}
