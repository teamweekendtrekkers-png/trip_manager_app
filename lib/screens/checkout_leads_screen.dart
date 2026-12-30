import 'dart:io';
import 'package:excel/excel.dart' as x;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/booking_review_service.dart';

typedef Lead = Map<String, dynamic>;
const stages = [
  'New',
  'Contacted',
  'Needs follow-up',
  'Booked',
  'Converted',
  'Not booked',
  'Follow up',
  'Closed',
];
int leadOrder(Lead a, Lead b, bool ascending) {
  final trip = (a['trip_name'] as String).compareTo(b['trip_name']);
  if (trip != 0) return trip;
  final date = (a['departure_date'] ?? '').toString().compareTo(
    (b['departure_date'] ?? '').toString(),
  );
  if (date != 0) return ascending ? date : -date;
  return (b['created_at'] as String).compareTo(a['created_at']);
}

String report(Lead r) => r['booking_reference'] == null
    ? 'No matching report'
    : 'Matching report · ' + (r['payment_review_status'] ?? 'Submitted');
String created(Lead r) =>
    DateTime.parse(r['created_at'])
        .toUtc()
        .add(const Duration(hours: 5, minutes: 30))
        .toString()
        .substring(0, 16) +
    ' IST';
List people(Lead r) => r['traveller_details'] ?? [];
const fields = ['name', 'age', 'phone', 'email', 'pickup'];
List<int> leadExcel(List<Lead> rows) {
  final book = x.Excel.createExcel();
  final sheet = book[book.getDefaultSheet()!];
  void add(List values) => sheet.appendRow(
    values.map((v) => x.TextCellValue((v ?? '').toString())).toList(),
  );
  add([
    'Lead ID',
    'Started',
    'Trip',
    'Departure',
    'Contact',
    'Email',
    'Phone',
    'Alternate',
    'Group size',
    'Group quote (INR)',
    'Coupon',
    'Requests',
    'Report match',
    'Reference',
    'Telegram',
    'Status',
    'Staff note',
    'Traveller',
    'Age',
    'Traveller phone',
    'Traveller email',
    'Pickup',
  ]);
  for (final r in rows) {
    for (final t in people(r).isEmpty ? [{}] : people(r)) {
      add([
        r['lead_id'],
        created(r),
        r['trip_name'],
        r['departure_label'],
        r['full_name'],
        r['email'],
        r['phone'],
        r['alternate_phone'],
        r['travellers'],
        r['total_amount'],
        r['coupon_code'],
        r['special_requests'],
        report(r),
        r['booking_reference'],
        r['telegram_status'],
        r['follow_up'],
        r['staff_note'],
        for (final f in fields) t[f],
      ]);
    }
  }
  return book.encode()!;
}

class CheckoutLeadsScreen extends StatefulWidget {
  final BookingReviewService service;
  const CheckoutLeadsScreen({super.key, required this.service});
  @override
  State<CheckoutLeadsScreen> createState() => _Leads();
}

class _Leads extends State<CheckoutLeadsScreen> {
  List<Lead> rows = [];
  String folder = 'Active';
  final search = TextEditingController();
  final filters = <String, String>{};
  bool ascending = false;
  bool busy = true, failed = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      rows = await widget.service.checkoutLeads(folder: folder);
    } catch (_) {
      rows = [];
      failed = true;
    }
    if (mounted) setState(() => busy = false);
  }

  void tell(String msg) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> edit(Lead r) async {
    String status = r['follow_up'], note = r['staff_note'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(r['full_name']),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: status,
                decoration: const InputDecoration(
                  labelText: 'Booking outcome / follow-up',
                ),
                items: [
                  for (final s in stages.where(
                    (v) =>
                        v != 'Converted' &&
                        (!['Follow up', 'Closed'].contains(v) || v == status),
                  ))
                    DropdownMenuItem(value: s, child: Text(s)),
                ],
                onChanged: (s) => status = s!,
              ),
              TextFormField(
                initialValue: note,
                maxLength: 1500,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Private staff note',
                ),
                onChanged: (v) => note = v,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      final rev = await widget.service.followUp(r, status, note);
      if (rev < 0) {
        tell('Another admin updated this lead. Review the latest note.');
        if (mounted) await load();
        return;
      }
      r.addAll({
        'follow_up': status,
        'staff_note': note.trim(),
        'revision': rev,
      });
      tell('Follow-up saved');
    } catch (_) {
      tell('Could not save. Refresh and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> export(List<Lead> selected) async {
    try {
      final dir = Platform.isWindows
          ? await getDownloadsDirectory()
          : await getTemporaryDirectory();
      final file = File(
        dir!.path +
            '/checkout-leads-' +
            DateTime.now().millisecondsSinceEpoch.toString() +
            '.xlsx',
      );
      await file.writeAsBytes(leadExcel(selected), flush: true);
      if (Platform.isWindows) {
        tell('Saved to ' + file.path);
      } else {
        await Share.shareXFiles([XFile(file.path)]);
      }
    } catch (_) {
      tell('Could not export leads. Check storage and retry.');
    }
  }

  Future<void> open(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    tell('Could not open the link. Copy the phone number instead.');
  }

  Future<void> convert(Lead r) async {
    final total = num.tryParse(r['total_amount'].toString());
    if (total == null || total <= 0) {
      tell('Check the group quote before converting.');
      return;
    }
    String method = 'UPI', reference = '', note = '', amount = total.toString();
    bool full = true, checked = false;
    final key = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) {
          final paid = num.tryParse(amount) ?? 0;
          return AlertDialog(
            title: const Text('Verify payment & create booking'),
            content: SingleChildScrollView(
              child: Form(
                key: key,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      [
                        r['full_name'],
                        r['trip_name'],
                        r['departure_label'],
                        'Group total · ₹' + total.toString(),
                      ].join('\n'),
                    ),
                    DropdownButtonFormField<bool>(
                      initialValue: true,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Payment type',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: true,
                          child: Text('Full payment'),
                        ),
                        DropdownMenuItem(value: false, child: Text('Advance')),
                      ],
                      onChanged: (v) => change(() {
                        full = v!;
                        amount = full ? total.toString() : '';
                        checked = false;
                      }),
                    ),
                    TextFormField(
                      key: ValueKey(full),
                      initialValue: amount,
                      readOnly: full,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Amount received (₹)',
                      ),
                      onChanged: (v) => change(() {
                        amount = v.trim();
                        checked = false;
                      }),
                      validator: (_) =>
                          !RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(amount) ||
                              paid <= 0 ||
                              paid > total ||
                              (!full && paid >= total)
                          ? 'Enter a positive advance below the total'
                          : null,
                    ),
                    Text(
                      'Balance due · ₹' +
                          (total - paid).clamp(0, total).toStringAsFixed(2),
                    ),
                    DropdownButtonFormField<String>(
                      initialValue: method,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Payment method',
                      ),
                      items: [
                        for (final m in ['UPI', 'Cash', 'Bank transfer'])
                          DropdownMenuItem(value: m, child: Text(m)),
                      ],
                      onChanged: (v) => change(() {
                        method = v!;
                        checked = false;
                      }),
                    ),
                    TextFormField(
                      decoration: InputDecoration(
                        labelText: method == 'Cash'
                            ? 'Receipt ID (optional)'
                            : 'Transaction ID',
                      ),
                      onChanged: (v) => change(() {
                        reference = v.trim();
                        checked = false;
                      }),
                      validator: (_) =>
                          reference.isEmpty && method == 'Cash' ||
                              RegExp(
                                r'^[a-zA-Z0-9/-]{1,64}$',
                              ).hasMatch(reference)
                          ? null
                          : 'Enter a valid transaction ID',
                    ),
                    TextFormField(
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Remarks (optional)',
                      ),
                      onChanged: (v) => note = v,
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: checked,
                      onChanged: (v) => change(() => checked = v!),
                      title: const Text(
                        'I verified the payment and can confirm these seats.',
                      ),
                    ),
                    const Text(
                      'Creates a confirmed booking and queues a confirmation email with a calendar invite when enabled.',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: checked
                    ? () {
                        if (key.currentState!.validate())
                          Navigator.pop(ctx, true);
                      }
                    : null,
                child: const Text('Confirm & create booking'),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      final result = await widget.service.convertLead(
        r,
        num.parse(amount),
        method,
        reference,
        note,
      );
      if (!mounted) return;
      tell(
        result['duplicate'] == true
            ? 'Possible duplicate. Check Bookings for this group or transaction.'
            : (result['created'] == true
                      ? 'Booking confirmed · '
                      : 'Already converted · ') +
                  result['reference'],
      );
      await load();
    } catch (_) {
      tell(
        'Could not confirm the result. Refresh and check Bookings before retrying.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> move(Lead r, String target) async {
    final action = switch (target) {
      'Deleted' => 'Delete enquiry',
      'Duplicates' => 'Mark as duplicate',
      _ => 'Restore enquiry',
    };
    final message = switch (target) {
      'Deleted' =>
        'You can restore this enquiry from Deleted. Bookings and payments stay unchanged.',
      'Duplicates' =>
        'Only this enquiry moves to Duplicates. Other enquiries stay unchanged.',
      _ => 'This enquiry returns to Active with its original follow-up status.',
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('$action?'),
        content: SingleChildScrollView(
          child: Text(
            [
              r['full_name'],
              r['trip_name'],
              r['departure_label'],
              created(r),
              '',
              message,
            ].join('\n'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: target == 'Deleted'
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                  )
                : null,
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => busy = true);
    try {
      final saved = await widget.service.moveLead(r, target);
      if (!mounted) return;
      tell(
        saved
            ? 'Enquiry moved to $target'
            : 'Enquiry changed. Review the latest version.',
      );
      await load();
    } catch (_) {
      if (mounted) {
        tell('Could not confirm the change. Refresh before retrying.');
        setState(() => busy = false);
      }
    }
  }

  Widget card(Lead r) {
    final digits = r['phone'].toString().replaceAll(RegExp('[^0-9]'), '');
    final number = digits.length == 10 ? '91' + digits : digits;
    return Card(
      child: ExpansionTile(
        key: ValueKey(r['lead_id']),
        title: Text(r['full_name'] + ' · ' + r['follow_up']),
        subtitle: Text(
          [
            (r['travellers'] ?? people(r).length).toString() +
                ' travelling · ₹' +
                (r['total_amount'] ?? '—').toString() +
                ' quoted',
            created(r),
            report(r),
          ].join('\n'),
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        childrenPadding: const EdgeInsets.all(16),
        children: [
          SelectableText(
            [
              r['phone'],
              r['alternate_phone'],
              r['email'],
              'Travellers · ' + r['travellers'].toString(),
              'Group quote · ₹' + r['total_amount'].toString(),
              r['coupon_code'],
              r['special_requests'],
              r['booking_reference'],
              'Telegram · ' + r['telegram_status'],
            ].where((v) => v != null && v != '').join('\n'),
          ),
          for (final t in people(r))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SelectableText(
                [
                  for (final f in fields)
                    if (t[f] != null) f + ' · ' + t[f].toString(),
                ].join('\n'),
              ),
            ),
          if (r['staff_note'] != '') Text('Staff note · ' + r['staff_note']),
          if (folder == 'Active')
            Wrap(
              children: [
                TextButton(
                  onPressed: () => open(Uri.parse('tel:+' + number)),
                  child: const Text('Call'),
                ),
                TextButton(
                  onPressed: () => open(Uri.https('wa.me', '/' + number)),
                  child: const Text('WhatsApp'),
                ),
                if (r['follow_up'] != 'Converted')
                  FilledButton.tonal(
                    onPressed: () => edit(r),
                    child: const Text('Edit follow-up'),
                  ),
                if (r['follow_up'] != 'Converted' &&
                    r['booking_reference'] == null)
                  FilledButton(
                    onPressed: () => convert(r),
                    child: const Text('Verify payment & create booking'),
                  ),
                if (r['booking_reference'] != null)
                  SelectableText('Open Bookings · ' + r['booking_reference']),
              ],
            ),
          if (r['follow_up'] != 'Converted')
            Wrap(
              spacing: 8,
              children: [
                if (folder == 'Active')
                  TextButton.icon(
                    onPressed: () => move(r, 'Duplicates'),
                    icon: const Icon(Icons.copy_all_outlined),
                    label: const Text('Mark as duplicate'),
                  ),
                if (folder != 'Active')
                  TextButton.icon(
                    onPressed: () => move(r, 'Active'),
                    icon: const Icon(Icons.restore),
                    label: const Text('Restore enquiry'),
                  ),
                if (folder != 'Deleted')
                  TextButton.icon(
                    onPressed: () => move(r, 'Deleted'),
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete enquiry'),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final keys = <String, String Function(Lead)>{
      'Trip': (r) => r['trip_name'],
      'Departure': (r) => r['departure_label'],
      'Payment report': report,
    };
    final q = search.text.trim().toLowerCase();
    final scope = rows
        .where(
          (r) =>
              filters.entries.every(
                (e) => e.key == 'Outcome' || keys[e.key]!(r) == e.value,
              ) &&
              [
                r['full_name'],
                r['phone'],
                r['email'],
                r['trip_name'],
                r['booking_reference'],
                ...people(r),
              ].join(' ').toLowerCase().contains(q),
        )
        .toList();
    final selected = scope
        .where(
          (r) =>
              filters['Outcome'] == null ||
              filters['Outcome'] == r['follow_up'],
        )
        .toList();
    final counts = <String, int>{};
    for (final r in scope) {
      counts.update(r['follow_up'], (n) => n + 1, ifAbsent: () => 1);
    }
    selected.sort((a, b) => leadOrder(a, b, ascending));
    final dates = <String, String>{
      for (final r in rows) r['departure_label']: r['departure_date'] ?? '',
    };
    final entries = <Object>[];
    for (final r in selected) {
      if (entries.isEmpty ||
          (entries.last as Lead)['trip_name'] != r['trip_name'] ||
          (entries.last as Lead)['departure_label'] != r['departure_label']) {
        entries.add(r['trip_name'] + ' · ' + r['departure_label']);
      }
      entries.add(r);
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Checkout Leads'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Download Excel',
            onPressed: busy || selected.isEmpty ? null : () => export(selected),
            icon: const Icon(Icons.download),
          ),
        ],
      ),
      body: busy
          ? const Center(child: CircularProgressIndicator())
          : failed
          ? Center(
              child: OutlinedButton(
                onPressed: load,
                child: const Text('Cannot load leads. Retry'),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 940),
                child: ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: entries.length + 1,
                  itemBuilder: (_, i) => i > 0
                      ? entries[i - 1] is String
                            ? Padding(
                                padding: const EdgeInsets.only(
                                  top: 16,
                                  bottom: 6,
                                ),
                                child: Text(
                                  entries[i - 1] as String,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              )
                            : card(entries[i - 1] as Lead)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final f in [
                                  'Active',
                                  'Duplicates',
                                  'Deleted',
                                ])
                                  ChoiceChip(
                                    label: Text(f),
                                    selected: folder == f,
                                    onSelected: (_) {
                                      if (f == folder) return;
                                      folder = f;
                                      search.clear();
                                      filters.clear();
                                      load();
                                    },
                                  ),
                              ],
                            ),
                            if (folder == 'Active')
                              const Text(
                                'Verify payments in Bookings. Outcomes are staff labels. Report matches use a 24-hour window.',
                              )
                            else
                              const Text(
                                'Restore an enquiry to return it to Active.',
                              ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: search,
                              onChanged: (_) => setState(() {}),
                              decoration: const InputDecoration(
                                labelText: 'Search name, phone, email or trip',
                                prefixIcon: Icon(Icons.search),
                              ),
                            ),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final k in keys.keys)
                                  SizedBox(
                                    width: 212,
                                    child: DropdownButton<String>(
                                      isExpanded: true,
                                      hint: Text(k),
                                      value: filters[k],
                                      items: [
                                        DropdownMenuItem(
                                          value: '',
                                          child: Text('All · ' + k),
                                        ),
                                        for (final v
                                            in ({
                                              ...rows
                                                  .where(
                                                    (r) =>
                                                        k != 'Departure' ||
                                                        filters['Trip'] ==
                                                            null ||
                                                        r['trip_name'] ==
                                                            filters['Trip'],
                                                  )
                                                  .map(keys[k]!),
                                              if (filters.containsKey(k))
                                                filters[k]!,
                                            }..remove('')).toList()..sort(
                                              (a, b) => k == 'Departure'
                                                  ? (ascending ? 1 : -1) *
                                                        (dates[a] ?? '')
                                                            .compareTo(
                                                              dates[b] ?? '',
                                                            )
                                                  : a.compareTo(b),
                                            ))
                                          DropdownMenuItem(
                                            value: v,
                                            child: Text(
                                              v,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                      ],
                                      onChanged: (v) => setState(() {
                                        if (v == '') {
                                          filters.remove(k);
                                        } else {
                                          filters[k] = v!;
                                        }
                                        if (k == 'Trip')
                                          filters.remove('Departure');
                                      }),
                                    ),
                                  ),
                              ],
                            ),
                            Wrap(
                              spacing: 6,
                              children: [
                                for (final s in stages.where(
                                  (s) =>
                                      !['Closed', 'Follow up'].contains(s) ||
                                      counts.containsKey(s) ||
                                      filters['Outcome'] == s,
                                ))
                                  FilterChip(
                                    label: Text(
                                      s +
                                          ' (' +
                                          (counts[s] ?? 0).toString() +
                                          ')',
                                    ),
                                    selected: filters['Outcome'] == s,
                                    onSelected: (active) => setState(() {
                                      if (active) {
                                        filters['Outcome'] = s;
                                      } else {
                                        filters.remove('Outcome');
                                      }
                                    }),
                                  ),
                              ],
                            ),
                            if (selected.isEmpty)
                              const Text(
                                'No matching leads. Clear a filter or reset the search.',
                              ),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  selected.length.toString() +
                                      ' of ' +
                                      rows.length.toString() +
                                      ' leads',
                                ),
                                TextButton.icon(
                                  onPressed: () =>
                                      setState(() => ascending = !ascending),
                                  icon: Icon(
                                    ascending
                                        ? Icons.arrow_upward
                                        : Icons.arrow_downward,
                                  ),
                                  label: Text(
                                    ascending
                                        ? 'Earliest first'
                                        : 'Latest first',
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(() {
                                    filters.clear();
                                    search.clear();
                                  }),
                                  child: const Text('Reset filters'),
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
}
