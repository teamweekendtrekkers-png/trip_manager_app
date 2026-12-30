import 'dart:async';
import '../widgets/whatsapp_messages.dart';
import 'captain_access_dialog.dart';
import 'acknowledgements.dart';
import 'dart:io';
import '../widgets/departure_readiness.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/pickup_service.dart';
import '../services/pickup_workbook.dart';

class PickupManifestScreen extends StatefulWidget {
  const PickupManifestScreen({
    super.key,
    this.initialDeparture,
    this.service,
    this.history = false,
    this.openAccess = false,
  });
  final bool history;
  final bool openAccess;

  final String? initialDeparture;
  final PickupService? service;

  @override
  State<PickupManifestScreen> createState() => _PickupManifestScreenState();
}

class _PickupManifestScreenState extends State<PickupManifestScreen> {
  late final service = widget.service ?? PickupService.organizer;
  final email = TextEditingController();
  final password = TextEditingController();
  final rosterSearch = TextEditingController();
  String? pickupFilter;
  FollowUp task = FollowUp.all;
  Timer? refresh;
  DateTime? updated;
  void _setAuto(bool enabled) {
    refresh?.cancel();
    refresh = enabled ? Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted || busy || !service.signedIn ||
          ModalRoute.of(context)?.isCurrent != true ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      _run(_loadList);
    }) : null;
  }
  void _resetList() {
    _setAuto(false);
    task = FollowUp.all;
    updated = null;
    pickupFilter = null;
    rosterSearch.clear();
    rows = [];
    stops = [];
  }
  List<PickupDeparture> departures = [];
  List<Map<String, dynamic>> stops = [], rows = [];
  String? selected, error;
  bool busy = false, showPassword = false;

  @override
  void initState() {
    super.initState();
    if (service.signedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _run(_loadDepartures);
      });
    }else if(service.store!=null){
      restoring=true;
      WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)_resume();});
    }
  }

  bool restoring=false;
  Future<void> _resume()async{
    await _run(()async{
      if(await service.restore()&&mounted)await _loadDepartures();
    });
    if(mounted)setState(()=>restoring=false);
  }

  @override
  void dispose() {
    refresh?.cancel();
    email.dispose();
    password.dispose();
    rosterSearch.dispose();
    super.dispose();
  }

  Future<void> _editItinerary(String slug) async {
    var value = service.itinerary(slug);
    var custom = value.isNotEmpty;
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => StatefulBuilder(builder: (context, update) {
        final raw = value.trim();
        final uri = Uri.tryParse(raw);
        final valid = uri != null && ['https', 'http'].contains(uri.scheme) &&
            uri.host.isNotEmpty && uri.userInfo.isEmpty && !uri.authority.contains('@') &&
            raw.length <= 2048 && !RegExp(r'[\s\\]').hasMatch(raw);
        return AlertDialog(
          title: const Text('Itinerary link'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Automatic')),
                ButtonSegment(value: true, label: Text('Custom link')),
              ],
              selected: {custom},
              onSelectionChanged: (choice) => update(() => custom = choice.first),
            ),
            const SizedBox(height: 16),
            if (custom)
              TextFormField(
                initialValue: value,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Public itinerary URL',
                  hintText: 'https://…',
                  errorText: raw.isEmpty || valid ? null : 'Use a full HTTP or HTTPS link',
                  helperText: 'Visible to travellers. Use a shareable link.',
                  helperMaxLines: 3,
                ),
                onChanged: (text) => update(() => value = text),
              )
            else
              const Text('Use the matching website trip page. If there is no unique match, travellers can browse all trips.'),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
            FilledButton(
              onPressed: custom && !valid ? null : () => Navigator.pop(dialog, custom ? raw : ''),
              child: const Text('Save link'),
            ),
          ],
        );
      }),
    );
    if (result == null || !mounted || selected != slug) return;
    await _run(() => service.setItinerary(slug, result));
  }

  Future<void> _run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } on StateError catch (err) {
      if (mounted) setState(() => error = err.message.toString());
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load Pickup. Try again.');
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          if (error != null) _setAuto(false);
          if (!service.signedIn) _resetList();
        });
      }
    }
  }

  Future<void> _captainAccess(PickupDeparture trip) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => CaptainAccessDialog(service: service, trip: trip),
    );
    if (mounted && !service.signedIn) setState(_resetList);
  }

  Future<void> _loadDepartures() async {
    if (widget.history) {
      final entries = await service.history();
      if (mounted) setState(() => rows = entries);
      return;
    }
    final result = await service.departures();
    if (!mounted) return;
    final requested = selected ?? widget.initialDeparture;
    setState(() {
      if (!result.any((d) => d.slug == selected)) _resetList();
      departures = result;
      selected = result.any((row) => row.slug == requested)
          ? requested
          : result.firstOrNull?.slug;
    });
    if (!widget.openAccess) await _loadList();
  }

  Future<void> _loadList() async {
    final slug = selected;
    if (slug == null) return;
    final locations = await service.stops(slug);
    final checkIns = await service.checkIns(slug);
    if (!mounted || selected != slug) return;
    setState(() {
      stops = locations;
      if (!stops.any((stop) => stop['id'] == pickupFilter)) {
        pickupFilter = null;
      }
      rows = checkIns;
      updated = DateTime.now();
      if (rows.isEmpty || (task == FollowUp.waiting && Readiness(rows).onBoard == null)) {
        task = FollowUp.all;
      }
    });
  }

  Future<void> _downloadExcel() async {
    final departure = departures
        .where((trip) => trip.slug == selected)
        .firstOrNull;
    if (departure == null || rows.isEmpty) return;
    final bytes = buildPickupWorkbook(departure, rows, stops);
    final slug = departure.slug.replaceAll(RegExp(r'[^a-zA-Z0-9-]'), '-');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final filename = 'check-ins-$slug-$stamp.xlsx';
    final directory = Platform.isWindows
        ? await getDownloadsDirectory()
        : await getTemporaryDirectory();
    if (directory == null) throw StateError('Downloads folder is unavailable.');
    await directory.create(recursive: true);
    final file = File(path.join(directory.path, filename));
    await file.writeAsBytes(bytes, flush: true);
    if (!mounted) return;
    if (Platform.isWindows) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved to Downloads: $filename'),
          action: SnackBarAction(
            label: 'Open folder',
            onPressed: () => launchUrl(Uri.directory(directory.path)),
          ),
        ),
      );
    } else {
      await Share.shareXFiles([
        XFile(
          file.path,
          mimeType:
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      ]);
    }
  }

  Future<void> _call(String value) async {
    final phone = value.replaceAll(RegExp(r'[^+\d]'), '');
    try {
      if (await launchUrl(Uri(scheme: 'tel', path: phone))) return;
    } catch (_) {
      // Devices without a dialler can still copy the number.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the phone dialler.')),
      );
    }
  }

  Future<void> _editCheckIn([Map<String, dynamic>? party]) async {
    final slug = selected;
    if (slug == null || stops.isEmpty) return;
    final form = GlobalKey<FormState>();
    var name = party?['lead_name']?.toString() ?? '';
    var phone = party?['phone']?.toString() ?? '';
    var people = party?['party_size'] as int? ?? 1;
    var passengers = ((party?['passenger_names'] as List?) ?? [])
        .whereType<String>()
        .join('\n');
    var stop = party?['stop'] as String?;
    if (!stops.any((item) => item['id'] == stop)) stop = null;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(party == null ? 'Add check-in' : 'Edit check-in'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: name,
                    maxLength: 100,
                    decoration: const InputDecoration(
                      labelText: 'Lead traveller',
                    ),
                    validator: (value) => value!.trim().isEmpty
                        ? 'Enter the lead traveller’s name'
                        : null,
                    onSaved: (value) => name = value!.trim(),
                  ),
                  TextFormField(
                    initialValue: phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Phone number',
                    ),
                    validator: (value) {
                      final input = value!.trim();
                      final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
                      return RegExp(r'^\+?[0-9 ()-]{10,21}$').hasMatch(input) &&
                              digits.length >= 10 &&
                              digits.length <= 15
                          ? null
                          : 'Enter a valid phone number';
                    },
                    onSaved: (value) => phone = value!.trim(),
                  ),
                  TextFormField(
                    initialValue: people.toString(),
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Total travellers',
                    ),
                    validator: (value) {
                      final count = int.tryParse(value!.trim());
                      return count != null && count >= 1 && count <= 50
                          ? null
                          : 'Enter a count between 1 and 50';
                    },
                    onSaved: (value) => people = int.parse(value!.trim()),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: stop,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Pickup point',
                    ),
                    items: [
                      for (final item in stops)
                        DropdownMenuItem(
                          value: item['id'] as String,
                          child: Text(
                            item['name'] as String,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => stop = value,
                    validator: (value) =>
                        value == null ? 'Select a pickup point' : null,
                  ),
                  TextFormField(
                    initialValue: passengers,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Additional traveller names',
                      helperText: 'Optional · one name per line',
                    ),
                    validator: (value) =>
                        value!
                            .split('\n')
                            .any((line) => line.trim().length > 100)
                        ? 'Keep each name within 100 characters'
                        : null,
                    onSaved: (value) => passengers = value!,
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              form.currentState!.save();
              Navigator.pop(dialog, true);
            },
            child: const Text('Save check-in'),
          ),
        ],
      ),
    );
    if (save != true || !mounted || selected != slug) return;
    final names = passengers.split('\n').map((name) => name.trim()).toList();
    while (names.isNotEmpty && names.last.isEmpty) {
      names.removeLast();
    }
    await _run(() async {
      if (names.length >= people) {
        throw StateError(
          'Enter no more than ${people - 1} additional traveller names.',
        );
      }
      await service.saveCheckIn(
        slug,
        code: party?['code'] as String?,
        name: name,
        phone: phone,
        people: people,
        stop: stop!,
        passengers: names,
      );
      await _loadList();
    });
  }

  String _groupPayment(Map<String, dynamic> party) {
    final paid = party['reported_paid_paise'] as int?;
    final due = party['captain_balance_paise'] as int?;
    final method = party['balance_method'] == 'upi' ? 'UPI' : party['balance_method'] == 'cash' ? 'Cash' : 'Method unknown';
    return [
      if (paid != null) 'Reported paid ${rupees(paid)}',
      if (due == null) 'Balance unknown',
      if (due == 0) 'Paid in full',
      if (due != null && due > 0) 'Collect ${rupees(due)} · $method',
      if (paid != null && due != null) 'Group total ${rupees(paid + due)}',
      if (party['balance_override'] != null) 'Balance locked by manager'
      else if (paid != null) 'Self-reported',
    ].join(' · ');
  }

  Future<void> _editCaptainDetails(Map<String, dynamic> party) async {
    final slug = selected;
    if (slug == null) return;
    final form = GlobalKey<FormState>();
    final savedBalance = party['balance_override'] as int?;
    int? balance = savedBalance;
    var room = party['captain_room'] as String? ?? '';
    var request = party['captain_request'] as String? ?? '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Captain details'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(party['lead_name']?.toString() ?? ''),
                  Text(_groupPayment(party)),
                  if (party['reported_balance_paise'] != null)
                    Text('Reported balance ${rupees(party["reported_balance_paise"] as int)}'),
                  const SizedBox(height: 12),
                  TextFormField(
                    initialValue: savedBalance == null
                        ? ''
                        : (savedBalance / 100).toStringAsFixed(2),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Override group balance (₹)',
                      helperText:
                          'Enter 0 for paid. An amount locks the balance. Clear to unlock.',
                      helperMaxLines: 3,
                    ),
                    validator: (value) {
                      final text = (value ?? '').trim();
                      return text.isEmpty ||
                              RegExp(
                                r'^[0-9]{1,7}(\.[0-9]{1,2})?$',
                              ).hasMatch(text)
                          ? null
                          : 'Enter an amount such as 1500 or 1500.50';
                    },
                    onSaved: (value) {
                      final text = (value ?? '').trim();
                      if (text.isEmpty) {
                        balance = null;
                        return;
                      }
                      final parts = text.split('.');
                      balance =
                          int.parse(parts.first) * 100 +
                          (parts.length == 1
                              ? 0
                              : int.parse(parts.last.padRight(2, '0')));
                    },
                  ),
                  TextFormField(
                    initialValue: room,
                    maxLength: 120,
                    decoration: const InputDecoration(
                      labelText: 'Room allocation',
                    ),
                    onSaved: (value) => room = (value ?? '').trim(),
                  ),
                  TextFormField(
                    initialValue: request,
                    maxLength: 500,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Special requests',
                    ),
                    onSaved: (value) => request = (value ?? '').trim(),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              form.currentState!.save();
              Navigator.pop(dialog, true);
            },
            child: const Text('Save captain details'),
          ),
        ],
      ),
    );
    if (saved != true || !mounted || selected != slug) return;
    await _run(() async {
      await service.saveCaptainDetails(
        slug,
        party['code'] as String,
        balancePaise: balance,
        room: room,
        request: request,
      );
      await _loadList();
    });
  }

  Future<void> _removeCheckIn(Map<String, dynamic> party) async {
    final slug = selected;
    if (slug == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Remove check-in?'),
        content: Text(
          'Remove ${party['lead_name']} and their group from this departure’s roster?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || selected != slug) return;
    await _run(() async {
      await service.removeCheckIn(slug, party['code'] as String);
      await _loadList();
    });
  }

  Future<void> _editDeparture(PickupDeparture trip, bool rename) async {
    var title = trip.title;
    final action = rename
        ? 'Rename'
        : trip.open
        ? 'Close'
        : 'Reopen';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('$action departure?'),
        content: rename
            ? TextFormField(
                initialValue: title,
                maxLength: 100,
                decoration: const InputDecoration(
                  labelText: 'Trip name',
                  helperText: 'Your shared link stays the same.',
                ),
                onChanged: (value) => title = value,
              )
            : Text(
                trip.open
                    ? 'Hide ${trip.title} from published lists and stop new check-ins? Saved records stay in All check-ins.'
                    : 'Make ${trip.title} visible again?',
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      await service.updateDeparture(
        trip.slug,
        title: rename ? title : null,
        open: rename ? null : !trip.open,
      );
      if (mounted) await _loadDepartures();
    });
  }

  Widget _genderTotals(Iterable<Map<String, dynamic>> parties) {
    final counts = {'man': 0, 'woman': 0, 'non-binary': 0, 'missing': 0};
    for (final row in parties) {
      final values = row['traveller_genders'] as List? ?? const [];
      final size = (row['party_size'] as num?)?.toInt() ?? 0;
      for (var i = 0; i < size; i++) {
        final value = i < values.length ? values[i] : null;
        final key = counts.containsKey(value) ? value as String : 'missing';
        counts[key] = counts[key]! + 1;
      }
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Text([
        'Men ${counts['man']}',
        'Women ${counts['woman']}',
        if (counts['non-binary']! > 0) 'Non-binary ${counts['non-binary']}',
        if (counts['missing']! > 0) 'Not provided ${counts['missing']}',
      ].join(' · ')),
    );
  }

  int _total(Iterable<Map<String, dynamic>> parties) => parties.fold(
    0,
    (sum, row) => sum + ((row['party_size'] as num?)?.toInt() ?? 0),
  );

  @override
  Widget build(BuildContext context) {
    final query = rosterSearch.text.trim().toLowerCase();
    final digits = query.replaceAll(RegExp(r'[^0-9]'), '');
    final phoneSearch =
        digits.isNotEmpty && RegExp(r'^[+0-9 ()-]+$').hasMatch(query);
    final readiness = Readiness(rows);
    final departure = departures.where((d)=>d.slug==selected).firstOrNull;
    final filtering = task != FollowUp.all || query.isNotEmpty || pickupFilter != null;
    final visibleRows = rows.where((row) {
      if (!task.matches(row)) return false;
      if (pickupFilter != null && row['stop'] != pickupFilter) return false;
      if (query.isEmpty) return true;
      final names = [
        row['lead_name'],
        if (widget.history) ...[
          row['pickup_departures']?['title'],
          row['pickup_departures']?['departure_date'],
          row['pickup_stops']?['name'],
        ],
        ...((row['passenger_names'] as List?) ?? const []),
      ];
      return names.whereType<String>().any(
            (name) => name.toLowerCase().contains(query),
          ) ||
          (phoneSearch &&
              (row['phone']?.toString() ?? '')
                  .replaceAll(RegExp(r'[^0-9]'), '')
                  .contains(digits));
    }).toList();
    final byStop = <String, List<Map<String, dynamic>>>{};
    final stopLabels = {for (final stop in stops) stop['id']: stop};
    for (final row in visibleRows) {
      final id = (row['stop'] as String?) ?? '';
      (byStop[id] ??= []).add(row);
    }
    final groups = [
      for (final stop in stops)
        if (byStop.containsKey(stop['id'])) stop['id'] as String,
      for (final id in byStop.keys)
        if (!stopLabels.containsKey(id)) id,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.openAccess ? 'Captain access' : widget.history ? 'All check-ins' : 'Pickup check-ins'),
        actions: [
          if (service.signedIn)
            TextButton(
              onPressed: busy
                  ? null
                  : () => _run(() async {
                      await service.signOut();
                      if (mounted) {
                        setState(() {
                          departures = [];
                          stops = [];
                          rows = [];
                          selected = null;
                          pickupFilter = null;
                          rosterSearch.clear();
                        });
                      }
                    }),
              child: const Text('Sign out'),
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (busy) const LinearProgressIndicator(),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if(restoring) const Text('Restoring Pickup session…')
              else if (!service.signedIn) ...[
                if(error!=null&&service.store!=null)OutlinedButton(onPressed:busy?null:_resume,child:const Text('Retry saved session')),
                const Text(
                  'Your Pickup organizer account stays signed in on this device until you sign out. Its session is separate from Bookings.',
                ),
                TextField(
                  controller: email,
                  enabled: !busy,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Organizer email',
                  ),
                ),
                TextField(
                  controller: password,
                  enabled: !busy,
                  obscureText: !showPassword,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: InputDecoration(
                    labelText: 'Password',
                    suffixIcon: IconButton(
                      tooltip: showPassword ? 'Hide password' : 'Show password',
                      icon: Icon(
                        showPassword ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => showPassword = !showPassword),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => _run(() async {
                          try {
                            await service.signIn(email.text, password.text);
                          } finally {
                            password.clear();
                          }
                          if (mounted) await _loadDepartures();
                        }),
                  child: const Text('Sign in'),
                ),
              ] else if (widget.openAccess) ...[
                ListTile(
                  title: const Text('Choose a departure'),
                  subtitle: const Text('Create or copy a captain login for one pickup list.'),
                  trailing: IconButton(
                    tooltip: 'Refresh lists',
                    onPressed: busy ? null : () => _run(_loadDepartures),
                    icon: const Icon(Icons.refresh),
                  ),
                ),
                if (!busy && error == null && departures.isEmpty)
                  const Text('Create a check-in list first.'),
                for (final trip in departures)
                  Card(child: ListTile(
                    leading: const Icon(Icons.key),
                    title: Text(trip.title),
                    subtitle: Text(trip.date),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => _captainAccess(trip),
                  )),
              ] else if (widget.history) ...[
                TextField(
                  controller: rosterSearch,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Trip, date, pickup, traveller or phone',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                ListTile(
                  title: Text(
                    '${_total(visibleRows)} travellers · ${visibleRows.length} groups',
                  ),
                  subtitle: Text(
                    '${visibleRows.map((r) => r["departure"]).toSet().length} departures',
                  ),
                  trailing: IconButton(
                    tooltip: 'Refresh history',
                    onPressed: busy ? null : () => _run(_loadDepartures),
                    icon: const Icon(Icons.refresh),
                  ),
                ),
                if (!busy && visibleRows.isEmpty && error == null)
                  const Text('No matching check-ins'),
                if (visibleRows.isNotEmpty) _genderTotals(visibleRows),
                if(widget.history && visibleRows.isNotEmpty)
                  Card(child:ExpansionTile(title:const Text('Departure totals & boarding'),initiallyExpanded:true,children:[
                  for(final slug in visibleRows.map((r)=>r['departure']).toSet())
                    Builder(builder:(_){
                      final group=visibleRows.where((r)=>r['departure']==slug).toList();
                      final total=_total(group);
                      final boarded=group.fold<int>(0,(n,r)=>n+((r['boarded_count'] as int?)??0));
                      return ListTile(title:Text("${group.first['pickup_departures']?['title']??slug} · ${group.first['pickup_departures']?['departure_date']??''}"),
                        subtitle:Text('${group.length} parties · $total travellers · '+(group.any((r)=>r['boarded_count']==null)?'Boarding unknown':'$boarded boarded · ${total-boarded} expected')));
                    })
                  ])),
                for (final row in visibleRows)
                  Card(
                    child: ListTile(
                      title: Text(
                        '${row["pickup_departures"]?["title"] ?? row["departure"]} · ${row["pickup_departures"]?["departure_date"] ?? ""}',
                      ),
                      subtitle: Text(
                        [
                              row['lead_name'],
                              ...(row['passenger_names'] as List? ?? []),
                              row['phone'],
                              row['pickup_stops']?['name'],
                              "${row['party_size']} travelling · ${row['boarded_count']??'—'} boarded",
                              (row['traveller_genders'] as List?)?.join(', '),
                            ]
                            .whereType<String>()
                            .where((s) => s.isNotEmpty)
                            .join(' · '),
                      ),
                      trailing: Text('× ${row["party_size"]}'),
                      onTap: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PickupManifestScreen(
                              service: service,
                              initialDeparture: row['departure'],
                            ),
                          ),
                        );
                        if (mounted) {
                          setState(() => rows = []);
                          if (service.signedIn) await _run(_loadDepartures);
                        }
                      },
                    ),
                  ),
              ] else ...[
                if (departures.isNotEmpty)
                  Text('Departure tools', style: Theme.of(context).textTheme.titleMedium),
                for (final trip in departures.where((d) => d.slug == selected))
                  Wrap(
                    children: [
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => _editDeparture(trip, true),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Rename departure'),
                      ),
                      TextButton.icon(
                        onPressed: busy
                            ? null
                            : () => _editDeparture(trip, false),
                        icon: const Icon(Icons.inventory_2_outlined),
                        label: Text(trip.open ? 'Close list' : 'Reopen list'),
                      ),
                    ],
                  ),
                if (departures.isNotEmpty)
                  DropdownButtonFormField<String>(
                    key: ValueKey(selected),
                    initialValue: selected,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Departure'),
                    items: [
                      for (final trip in departures)
                        DropdownMenuItem(
                          value: trip.slug,
                          child: Text(
                            '${trip.date} · ${trip.title}${trip.open ? '' : ' · Closed'}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: busy
                        ? null
                        : (value) {
                            setState(() {
                              _resetList();
                              selected = value;
                            });
                            _run(_loadList);
                          },
                  ),
                if(selected!=null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.fact_check_outlined),
                    title: const Text('Acknowledgements'),
                    subtitle: const Text('Edit disclaimer, share link and track responses'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: busy ? null : () => Navigator.push(context, MaterialPageRoute<void>(
                      builder: (_) => Acknowledgements(service, departures.firstWhere((d)=>d.slug==selected)),
                    )),
                  ),
                if(selected!=null)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.link),
                    title: const Text('Itinerary link'),
                    subtitle: Text(service.itinerary(selected!).isEmpty
                        ? 'Automatic · Match trip name'
                        : service.itinerary(selected!), maxLines: 2, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.edit_outlined),
                    onTap: busy ? null : () => _editItinerary(selected!),
                  ),
                if (selected != null)
                  SwitchListTile.adaptive(
                    contentPadding:EdgeInsets.zero,
                    title:const Text('Allow government ID uploads'),
                    subtitle:const Text('Optional per traveller after check-in. Organizers and the assigned captain can view photos online. Deleted 30 days after departure. Switching off stops new uploads.'),
                    value:service.idUploads(selected!),
                    onChanged:busy?null:(enabled){
                      final slug=selected!;
                      _run(()=>service.setIdUploads(slug,enabled));
                    },
                  ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (selected != null)
                      FilledButton.icon(
                        onPressed: busy ? null : () => _captainAccess(
                          departures.firstWhere((d) => d.slug == selected)),
                        icon: const Icon(Icons.key),
                        label: const Text('Captain access'),
                      ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => _run(_loadDepartures),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Refresh check-ins'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy || rows.isEmpty
                          ? null
                          : () => _run(_downloadExcel),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Download Excel'),
                    ),
                    if (selected != null)
                      FilledButton.icon(
                        onPressed: busy || stops.isEmpty
                            ? null
                            : () => _editCheckIn(),
                        icon: const Icon(Icons.person_add_outlined),
                        label: const Text('Add check-in'),
                      ),
                    if (selected != null)
                      OutlinedButton.icon(
                        onPressed: () async {
                          final url = Uri.https(
                            'www.teamweekendtrekkers.com',
                            '/pickup/',
                            {'trip': selected!},
                          );
                          await Clipboard.setData(
                            ClipboardData(text: url.toString()),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Shared check-in link copied.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.link),
                        label: const Text('Copy check-in link'),
                      ),
                    if(departure!=null && !busy && error==null)
                      MessageButton.departure(departure.slug,departure.title,departure.date,counts:rows.isEmpty?null:readiness.handover('${departure.date} · ${departure.title}', stops)),
                  ],
                ),
                if (selected != null && updated != null)
                  DepartureReadiness(
                    data: readiness,
                    filter: task,
                    onFilter: (value) => setState(() => task = value),
                    auto: refresh != null,
                    onAuto: (value) => setState(() => _setAuto(value)),
                    updated: updated,
                  ),
                if (rows.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: rosterSearch,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: 'Search name or phone',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: rosterSearch.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () => setState(rosterSearch.clear),
                              icon: const Icon(Icons.clear),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (stops.isNotEmpty)
                    DropdownButtonFormField<String>(
                      key: ValueKey(pickupFilter),
                      initialValue: pickupFilter ?? '',
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Pickup point',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('All pickup points'),
                        ),
                        for (final stop in stops)
                          DropdownMenuItem(
                            value: stop['id'] as String,
                            child: Text(
                              stop['name'] as String,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(() {
                        pickupFilter = value == '' ? null : value;
                      }),
                    ),
                ],
                if (filtering)
                  Align(alignment: Alignment.centerLeft, child: TextButton.icon(
                    icon: const Icon(Icons.filter_alt_off_outlined),
                    label: const Text('Clear roster filters'),
                    onPressed: () => setState(() {
                      rosterSearch.clear();
                      pickupFilter = null;
                      task = FollowUp.all;
                    }),
                  )),
                if (filtering && visibleRows.isEmpty && rows.isNotEmpty)
                  const ListTile(
                    title: Text('No check-ins match your filters.'),
                  ),
                if (!busy && error == null && rows.isEmpty)
                  Text(
                    departures.isEmpty
                        ? 'No departure lists yet.'
                        : 'No travellers have checked in.',
                  ),
                if (rows.isNotEmpty)
                  ListTile(
                    title: Text('${_total(rows)} travellers checked in'),
                    subtitle: Text(
                      filtering
                          ? 'Showing ${visibleRows.length} of ${rows.length} parties'
                          : '${rows.length} parties',
                    ),
                  ),
                if (rows.isNotEmpty) _genderTotals(rows),
                if (rows.isNotEmpty)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.copy_outlined),
                    label: const Text('Copy handover counts'),
                    onPressed: () async {
                      final trip = departures.firstWhere((d) => d.slug == selected);
                      await Clipboard.setData(ClipboardData(
                        text: readiness.handover('${trip.date} · ${trip.title}', stops),
                      ));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Handover counts copied'),
                          ),
                        );
                      }
                    },
                  ),
                for (final id in groups)
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          title: Text(
                            '${stopLabels[id]?['name'] ?? 'Pickup not selected'} · ${_total(byStop[id]!)} travellers',
                          ),
                          subtitle: Text(
                            stopLabels[id]?['pickup_time']?.toString() ?? '',
                          ),
                        ),
                        for (final party in byStop[id]!)
                          ListTile(
                            title: Text(
                              '${party['lead_name']} · ${party['party_size']} travelling',
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if(departure!=null && !busy && error==null)
                                  MessageButton.departure(departure.slug,departure.title,departure.date,party:party,stop:stopLabels[id]),
                                if (boarded(party) != null)
                                  Text('${boarded(party)} of ${size(party)} boarded'),
                                Text(_groupPayment(party)),
                                if (!FollowUp.rooms.matches(party))
                                  Text('Room · ${party["captain_room"]}'),
                                if (FollowUp.requests.matches(party))
                                  const Text('Special request · see Captain details'),
                                SelectableText(
                                  party['phone']?.toString() ?? '',
                                ),
                                for (final name
                                    in ((party['passenger_names'] as List?) ??
                                            [])
                                        .whereType<String>()
                                        .take(
                                          ((party['party_size'] as num?)
                                                      ?.toInt() ??
                                                  1) -
                                              1,
                                        ))
                                  if (name.isNotEmpty) Text(name),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.call_outlined),
                                  tooltip: 'Call ${party['lead_name']}',
                                  onPressed: party['phone'] == null
                                      ? null
                                      : () => _call(party['phone'].toString()),
                                ),
                                PopupMenuButton<String>(
                                  enabled: !busy,
                                  tooltip: 'Manage check-in',
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(
                                      vertical: 12,
                                      horizontal: 4,
                                    ),
                                    child: Text('Manage'),
                                  ),
                                  onSelected: (action) {
                                    if (action == 'edit') {
                                      _editCheckIn(party);
                                    } else if (action == 'captain') {
                                      _editCaptainDetails(party);
                                    } else {
                                      _removeCheckIn(party);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'edit',
                                      enabled: stops.isNotEmpty,
                                      child: const Text('Edit check-in'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'captain',
                                      child: Text('Captain details'),
                                    ),
                                    const PopupMenuItem(
                                      value: 'remove',
                                      child: Text('Remove check-in'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
