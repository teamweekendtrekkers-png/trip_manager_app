import 'dart:convert';
import '../widgets/whatsapp_messages.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/settings_provider.dart';
import '../providers/trips_provider.dart';
import '../services/carry_library.dart';
import '../services/draft_store.dart';
import '../services/pickup_library.dart';
import '../services/pickup_service.dart';
import '../services/reusable_library_store.dart';
import '../widgets/carry_library_dialog.dart';
import '../widgets/pickup_library_dialog.dart';
import 'pickup_manifest_screen.dart';

Future<void> openPickupOrganizer(
  BuildContext context,
  Map<String, String> parameters, {
  String? librarySelection,
}) async {
  final url = Uri.https(
    'www.teamweekendtrekkers.com',
    '/pickup/captain.html',
    parameters,
  ).replace(fragment: librarySelection);
  try {
    if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Show the same message if the operating system cannot open a browser.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open the check-in organizer.')),
    );
  }
}

class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key});

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  String _area = 'Roster';
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  late Future<List<PickupDeparture>> _lists = _loadLists();

  Future<List<PickupDeparture>> _loadLists() async =>
      (await PickupService.organizer.departures())
          .where((trip) => trip.open)
          .toList();

  void _review([String? slug]) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => PickupManifestScreen(initialDeparture: slug),
    ),
  );

  Future<void> _reuseLibraries(BuildContext context) async {
    final trips = context.read<TripsProvider>().trips;
    final scope = DraftStore.scope(context.read<SettingsProvider>().settings);
    final stops = await showDialog<List<Map<String, dynamic>>>(
      context: context,
      builder: (_) => PickupLibraryDialog(
        entries: buildPickupLibrary(trips),
        current: const [],
        store: ReusableLibraryStore(kind: 'pickup', scope: scope),
      ),
    );
    if (!context.mounted) return;
    final packing = await showDialog<List<String>>(
      context: context,
      builder: (_) => CarryLibraryDialog(
        entries: buildCarryLibrary(trips),
        current: const [],
        store: ReusableLibraryStore(kind: 'carry', scope: scope),
      ),
    );
    if (!context.mounted || (stops == null && packing == null)) return;
    final data = jsonEncode({'stops': stops ?? [], 'packing': packing ?? []});
    if (data.length > 12000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select fewer library items and try again.'),
        ),
      );
      return;
    }
    await openPickupOrganizer(context, {
      'create': '1',
    }, librarySelection: Uri(queryParameters: {'library': data}).query);
  }

  @override
  Widget build(BuildContext context) {
    final loading = context.watch<TripsProvider>().isLoading;
    return Scaffold(
      appBar: AppBar(title: const Text('Check-in')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 700),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final entry in const {
                  'Roster': Icons.groups_outlined,
                  'Setup': Icons.add_box_outlined,
                  'Captain': Icons.key_outlined,
                  'WhatsApp': Icons.chat_outlined,
                }.entries)
                  ChoiceChip(
                    avatar: Icon(entry.value, size: 18),
                    label: Text(entry.key),
                    selected: _area == entry.key,
                    onSelected: (_) => setState(() => _area = entry.key),
                  ),
              ]),
              const SizedBox(height: 16),
              if (_area == 'Roster') ...[
              Text('Traveller roster & sharing',
                style: Theme.of(context).textTheme.titleLarge),
              ListTile(
                leading: const Icon(Icons.history),
                title: const Text('Manage traveller check-ins'),
                subtitle: const Text(
                  'Rename, close or reopen lists and edit traveller details',
                ),
                onTap: _review,
              ),
              ListTile(leading:const Icon(Icons.manage_search),title:const Text('All check-ins'),
                subtitle:const Text('Search travellers across current and closed trips'),
                onTap:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>const PickupManifestScreen(history:true)))),
              ListTile(
                leading: const Icon(Icons.link),
                title: const Text('Share a check-in link'),
                subtitle: const Text(
                  'Copy one link for everyone on a departure',
                ),
                onTap: _review,
              ),
              ListTile(
                title: const Text('Published pickup lists'),
                trailing: IconButton(
                  onPressed: () => setState(() => _lists = _loadLists()),
                  tooltip: 'Refresh published lists',
                  icon: const Icon(Icons.refresh),
                ),
              ),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Find a trip or date',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _search.text.isEmpty ? null : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(_search.clear),
                  ),
                ),
              ),
              FutureBuilder(
                future: _lists,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  if (snapshot.hasError) {
                    return const Text(
                      'The lists are unavailable. Try Refresh or open the organizer.',
                    );
                  }
                  final rows = snapshot.data ?? [];
                  if (rows.isEmpty) {
                    return const Text(
                      'No pickup lists have been published yet.',
                    );
                  }
                  final query = _search.text.trim().toLowerCase();
                  final matches = rows.where((row) =>
                    '${row.title} ${row.date}'.toLowerCase().contains(query)).toList();
                  if (matches.isEmpty) return const ListTile(title: Text('No matching open departures'));
                  return Column(
                    children: [
                      for (final row in matches)
                        ListTile(
                          title: Text(row.title),
                          subtitle: Text(row.date),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _review(row.slug),
                        ),
                    ],
                  );
                },
              ),
              ] else if (_area == 'Setup') ...[
                Text('Set up a departure', style: Theme.of(context).textTheme.titleLarge),
              FilledButton.icon(
                onPressed: () => openPickupOrganizer(context, {'create': '1'}),
                icon: const Icon(Icons.add),
                label: const Text('Create check-in list'),
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_outlined),
                title: const Text('Create from reusable libraries'),
                subtitle: const Text(
                  'Choose pickup points and things to carry',
                ),
                onTap: loading ? null : () => _reuseLibraries(context),
              ),
              const Divider(),
              ListTile(
                leading:const Icon(Icons.copy_all_outlined),
                title:const Text('Duplicate a departure'),
                subtitle:const Text('Select a list in the organizer and choose Duplicate setup. Copies pickup stops and packing only.'),
                onTap:()=>openPickupOrganizer(context,{'view':'all'}),
              ),
              const Divider(),
              Text('Packing checklist', style: Theme.of(context).textTheme.titleLarge),
              ListTile(
                leading: const Icon(Icons.checklist),
                title: const Text('Edit a departure packing checklist'),
                subtitle: const Text('Add or remove the items travellers can tick off'),
                onTap: () => openPickupOrganizer(context, {'view': 'packing'}),
              ),
              ] else if (_area == 'Captain') ...[
              Text('Captain access', style: Theme.of(context).textTheme.titleLarge),
              ListTile(
                leading: const Icon(Icons.key_outlined),
                title: const Text('Set captain access'),
                subtitle: const Text(
                  'Generate credentials or set them manually for one departure',
                ),
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => const PickupManifestScreen(openAccess: true),
                )),
              ),
              ListTile(
                leading: const Icon(Icons.open_in_browser),
                title: const Text('Manage captain access in browser'),
                onTap: () => openPickupOrganizer(context, {'view': 'access'}),
              ),
              ] else ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.chat_outlined),
                label: const Text('WhatsApp copy & paste'),
                onPressed: () {
                  final trips = context.read<TripsProvider>().trips.toList();
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => WhatsAppLibrary(trips: trips),
                  ));
                },
              ),
              const Align(alignment:Alignment.centerLeft,child:MessageButton(label:'WhatsApp templates')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
