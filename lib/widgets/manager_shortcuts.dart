import 'package:flutter/material.dart';
import '../providers/trips_provider.dart';
import '../services/draft_store.dart';
import 'manager_navigation.dart';

class ManagerShortcuts extends StatefulWidget {
  const ManagerShortcuts({
    super.key,
    required this.trips,
    required this.go,
    required this.edit,
  });
  final TripsProvider trips;
  final ValueChanged<ManagerDestination> go;
  final ValueChanged<String> edit;
  @override
  State<ManagerShortcuts> createState() => _ShortcutsState();
}

class _ShortcutsState extends State<ManagerShortcuts> {
  static const slot = 'home-shortcuts';
  late final scope = widget.trips.draftScope;
  late final Map? saved = DraftStore.read(scope, slot)?['data'];
  late List<ManagerDestination> favourites = [
    for (final id in saved?['tools'] as List? ?? [])
      for (final d in ManagerDestination.values)
        if (d.name == id && d != ManagerDestination.dashboard) d,
  ];
  late bool recent = saved?['recent'] != false;
  Future<void> customize() async {
    final list = favourites.toList();
    var show = recent;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => AlertDialog(
          title: const Text('Customize Home'),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Recently edited trips'),
                    value: show,
                    onChanged: (v) => update(() => show = v),
                  ),
                  Text('Pinned tools (${list.length})',
                      style: Theme.of(ctx).textTheme.titleMedium),
                  const Text('Use the arrows to reorder. Saved on this device.'),
                  for (final d in list)
                    Row(key: ValueKey(d), children: [
                      Expanded(child: Text(d.label)),
                      IconButton(
                        tooltip: 'Move ${d.label} up',
                        icon: const Icon(Icons.arrow_upward),
                        onPressed: d == list.first ? null : () => update(() {
                          final i = list.indexOf(d);
                          list.insert(i - 1, list.removeAt(i));
                        }),
                      ),
                      IconButton(
                        tooltip: 'Move ${d.label} down',
                        icon: const Icon(Icons.arrow_downward),
                        onPressed: d == list.last ? null : () => update(() {
                          final i = list.indexOf(d);
                          list.insert(i + 1, list.removeAt(i));
                        }),
                      ),
                      IconButton(
                        tooltip: 'Unpin ${d.label}',
                        icon: const Icon(Icons.close),
                        onPressed: () => update(() => list.remove(d)),
                      ),
                    ]),
                  for (final group in managerNavigationGroups.entries) ...[
                    const Divider(),
                    Text(group.key, style: Theme.of(ctx).textTheme.titleSmall),
                    for (final d in group.value.where(
                      (d) => d != ManagerDestination.dashboard,
                    ))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(d.label),
                      secondary: list.contains(d)
                          ? CircleAvatar(
                              radius: 14,
                              child: Text('${list.indexOf(d) + 1}'),
                            )
                          : Icon(d.icon),
                      value: list.contains(d),
                      onChanged: (v) => update(() {
                        if (v == true) {
                          list.add(d);
                        } else {
                          list.remove(d);
                        }
                      }),
                    ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save shortcuts'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ok != true || scope != widget.trips.draftScope) return;
    setState(() {
      favourites = list;
      recent = show;
    });
    try {
      if (!DraftStore.available) throw StateError('No storage');
      await DraftStore.write(scope, slot, {
        'tools': list.map((d) => d.name).toList(),
        'recent': show,
      });
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Local storage unavailable. Shortcuts apply only to this session.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.trips;
    final ids = p.recentIds.where((id) => p.getTripById(id) != null).take(4);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'My shortcuts',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: customize,
              icon: const Icon(Icons.tune),
              label: const Text('Customize'),
            ),
          ],
        ),
        if (favourites.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final d in favourites)
                ActionChip(
                  avatar: Icon(d.icon, size: 18),
                  label: Text(d.label),
                  onPressed: () => widget.go(d),
                ),
            ],
          )
        else
          const Text('Pin frequently used tools here.'),
        if (recent && ids.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            leading: const Icon(Icons.history),
            title: const Text('Recently edited trips'),
            children: [
              for (final id in ids)
                ListTile(
                  title: Text(p.getTripById(id)?['title']?.toString() ?? id),
                  trailing: const Icon(Icons.edit_outlined),
                  onTap: p.isLoading ? null : () => widget.edit(id),
                ),
            ],
          ),
      ],
    );
  }
}
