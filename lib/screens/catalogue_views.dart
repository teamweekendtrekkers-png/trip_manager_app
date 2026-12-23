part of 'trips_list_screen.dart';

enum CatalogueView {
  large('Large cards', Icons.crop_landscape),
  medium('Medium cards', Icons.grid_view),
  small('Small cards', Icons.apps),
  list('List', Icons.view_list_outlined),
  details('Details', Icons.table_rows_outlined),
  classic('Classic', Icons.view_agenda_outlined);

  const CatalogueView(this.label, this.icon);
  final String label;
  final IconData icon;
}

const _widths = {
  'Duration': 90.0,
  'Price': 120.0,
  'Next departure': 150.0,
  'UPI account': 172.0,
  'Status': 116.0,
};

class CataloguePreferences {
  CatalogueView? selected;
  Set<String> hidden = {};
  CataloguePreferences() {
    final data = DraftStore.read('local-ui', 'trip-layout')?['data'];
    if (data is Map) {
      selected = CatalogueView.values
          .where((v) => v.name == data['view'])
          .firstOrNull;
      if (data['hidden'] is List)
        hidden = (data['hidden'] as List)
            .whereType<String>()
            .where(_widths.containsKey)
            .toSet();
    }
  }
  CatalogueView resolve(BuildContext context) =>
      selected ??
      (MediaQuery.sizeOf(context).width >= managerDesktopBreakpoint
          ? CatalogueView.details
          : CatalogueView.medium);
  Future<void> persist() => DraftStore.write('local-ui', 'trip-layout', {
    'view': selected?.name,
    'hidden': hidden.toList(),
  });
  Future<void> save(BuildContext context, VoidCallback refresh) async {
    refresh();
    try {
      if (!DraftStore.available) return;
      await persist();
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not remember the view on this device.'),
          ),
        );
    }
  }

  Widget controls(
    BuildContext context,
    CatalogueView current,
    VoidCallback refresh,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      PopupMenuButton<CatalogueView>(
        tooltip: 'Change trip view',
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(current.icon, size: 20),
              const SizedBox(width: 6),
              Text(
                MediaQuery.sizeOf(context).width < 600 ? 'View' : current.label,
              ),
              const Icon(Icons.arrow_drop_down),
            ],
          ),
        ),
        onSelected: (v) {
          selected = v;
          save(context, refresh);
        },
        itemBuilder: (_) => [
          for (final v in CatalogueView.values)
            PopupMenuItem(
              value: v,
              child: Row(
                children: [
                  Icon(v.icon),
                  const SizedBox(width: 12),
                  Expanded(child: Text(v.label)),
                  if (v == current) const Icon(Icons.check),
                ],
              ),
            ),
        ],
      ),
      if (current == CatalogueView.details)
        IconButton(
          tooltip: 'Choose columns',
          icon: const Icon(Icons.view_column_outlined),
          onPressed: () async {
            final next = {...hidden};
            final apply = await showDialog<bool>(
              context: context,
              builder: (ctx) => StatefulBuilder(
                builder: (ctx, update) => AlertDialog(
                  title: const Text('Visible columns'),
                  scrollable: true,
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final name in _widths.keys)
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(name),
                          value: !next.contains(name),
                          onChanged: (checked) => update(() {
                            if (checked == true) {
                              next.remove(name);
                            } else {
                              next.add(name);
                            }
                          }),
                        ),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Apply'),
                    ),
                  ],
                ),
              ),
            );
            if (apply == true && context.mounted) {
              hidden = next;
              save(context, refresh);
            }
          },
        ),
    ],
  );
}

Widget _columns(
  Set<String> hidden,
  Widget title,
  Map<String, Widget> cells,
  Widget actions,
) => Row(
  children: [
    Expanded(child: title),
    for (final e in _widths.entries)
      if (!hidden.contains(e.key))
        SizedBox(width: e.value, child: cells[e.key]),
    SizedBox(width: 72, child: actions),
  ],
);

Widget _catalogueBody({
  required CatalogueView view,
  required Set<String> hidden,
  required Key key,
  required EdgeInsets padding,
  required int itemCount,
  required bool buildDefaultDragHandles,
  required ReorderCallback onReorder,
  required IndexedWidgetBuilder itemBuilder,
}) {
  Widget rows() => ReorderableListView.builder(
    key: key,
    padding: padding,
    itemCount: itemCount,
    buildDefaultDragHandles: buildDefaultDragHandles,
    onReorder: onReorder,
    itemBuilder: itemBuilder,
  );
  if (view == CatalogueView.list || view == CatalogueView.classic)
    return rows();
  if (view == CatalogueView.details) {
    return LayoutBuilder(
      builder: (context, size) {
        final min =
            320.0 +
            _widths.entries
                .where((e) => !hidden.contains(e.key))
                .fold<double>(0, (a, e) => a + e.value);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: min > size.maxWidth ? min : size.maxWidth,
            height: size.maxHeight,
            child: Column(
              children: [
                Container(
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: DefaultTextStyle(
                    style: Theme.of(context).textTheme.labelLarge!,
                    child: _columns(hidden, const Text('Trip'), {
                      for (final k in _widths.keys) k: Text(k),
                    }, const SizedBox.shrink()),
                  ),
                ),
                Expanded(child: rows()),
              ],
            ),
          ),
        );
      },
    );
  }
  return LayoutBuilder(
    builder: (context, size) {
      final width = switch (view) {
        CatalogueView.large => 330,
        CatalogueView.medium => 235,
        _ => 158,
      };
      final cols = (size.maxWidth / width).floor().clamp(1, 10).toInt();
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final height = switch (view) {
        CatalogueView.large => 338.0,
        CatalogueView.medium => size.maxHeight.clamp(188.0, 268.0).toDouble(),
        _ => 178.0,
      };
      return GridView.builder(
        key: key,
        padding: padding.copyWith(left: 8, right: 8),
        itemCount: itemCount,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          mainAxisExtent: height + (scale > 1 ? (scale - 1) * 148 : 0),
        ),
        itemBuilder: (ctx, i) {
          final card = itemBuilder(ctx, i);
          if (!buildDefaultDragHandles) return card;
          return DragTarget<int>(
            onWillAcceptWithDetails: (d) => d.data != i,
            onAcceptWithDetails: (d) =>
                onReorder(d.data, d.data < i ? i + 1 : i),
            builder: (ctx, candidates, _) => LongPressDraggable<int>(
              data: i,
              dragAnchorStrategy: pointerDragAnchorStrategy,
              maxSimultaneousDrags: 1,
              feedback: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: 64,
                  height: 56,
                  child: const Center(child: Icon(Icons.swap_horiz, size: 42)),
                ),
              ),
              childWhenDragging: Opacity(opacity: .35, child: card),
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: candidates.isEmpty
                      ? null
                      : Border.all(
                          color: Theme.of(ctx).colorScheme.primary,
                          width: 3,
                        ),
                ),
                child: card,
              ),
            ),
          );
        },
      );
    },
  );
}

extension _CatalogueCard on _TripCard {
  Widget _alternate(BuildContext context, String name, String date) {
    final scheme = Theme.of(context).colorScheme;
    final active = trip['isActive'] != false;
    final color = draftChanged
        ? scheme.tertiary
        : active
        ? scheme.primary
        : scheme.onSurfaceVariant;
    final status = Text(
      draftChanged
          ? 'Unpublished'
          : active
          ? 'Active'
          : 'INACTIVE',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 11),
    );
    final menu = _actions(context, trip['featured'] == true);
    final cover = trip['image']?.toString() ?? '';
    final placeholder = ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: Center(
        child: Icon(Icons.landscape_outlined, color: scheme.primary),
      ),
    );
    final image = cover.isEmpty
        ? placeholder
        : Image.network(
            _getImageUrl(context, cover),
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => placeholder,
          );
    final title = Tooltip(
      message: name,
      child: Text(
        name,
        maxLines: view == CatalogueView.list ? 1 : 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
    final price = TripPrice(trip: trip, active: active);
    Widget action(String hint, VoidCallback tap, Widget child) => Tooltip(
      message: hint,
      child: InkWell(
        onTap: tap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
      ),
    );
    final dates = action(
      'Dates & price',
      onQuickEdit,
      Text(date, maxLines: 2, overflow: TextOverflow.ellipsis),
    );
    final account = action(
      'Change payment account · $accountLabel',
      changeAccount,
      Text(
        accountLabel.isEmpty ? 'Select account' : accountLabel,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: scheme.primary),
      ),
    );
    final photo = ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox.square(dimension: 42, child: image),
    );
    if (view == CatalogueView.details || view == CatalogueView.list) {
      return Material(
        color: scheme.surface,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            ),
            child: view == CatalogueView.details
                ? _columns(
                    hidden,
                    Row(
                      children: [
                        photo,
                        const SizedBox(width: 10),
                        Expanded(child: title),
                        const SizedBox(width: 8),
                      ],
                    ),
                    {
                      'Duration': Text(trip['duration']?.toString() ?? '—'),
                      'Price': action('Edit price', onQuickEdit, price),
                      'Next departure': dates,
                      'UPI account': account,
                      'Status': status,
                    },
                    Align(alignment: Alignment.centerLeft, child: menu),
                  )
                : Row(
                    children: [
                      photo,
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [title, status],
                        ),
                      ),
                      if (MediaQuery.sizeOf(context).width > 700)
                        SizedBox(width: 150, child: dates),
                      IconButton(
                        tooltip: 'Dates & price',
                        onPressed: onQuickEdit,
                        icon: const Icon(Icons.edit_calendar_outlined),
                      ),
                      menu,
                      const SizedBox(width: 24),
                    ],
                  ),
          ),
        ),
      );
    }
    final small = view == CatalogueView.small;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  Positioned(
                    top: 6,
                    left: 6,
                    right: 6,
                    child: Row(
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: status,
                          ),
                        ),
                        if (trip['featured'] == true)
                          const Icon(Icons.star, color: Colors.amber, size: 20),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: title,
            ),
            if (!small)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Flexible(child: price),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        date,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                if (small)
                  IconButton(
                    tooltip: 'Dates & price',
                    onPressed: onQuickEdit,
                    icon: const Icon(Icons.edit_calendar_outlined),
                  )
                else
                  Expanded(
                    child: TextButton.icon(
                      onPressed: onQuickEdit,
                      icon: const Icon(Icons.edit_calendar_outlined, size: 17),
                      label: const Text(
                        'Dates & price',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                if (small) const Spacer(),
                if (view == CatalogueView.large)
                  IconButton(
                    tooltip: 'Change payment account · $accountLabel',
                    onPressed: changeAccount,
                    icon: const Icon(Icons.account_balance_wallet_outlined),
                  ),
                menu,
              ],
            ),
          ],
        ),
      ),
    );
  }
}
