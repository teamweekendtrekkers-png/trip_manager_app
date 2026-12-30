import 'checkout_leads_screen.dart';
import '../services/booking_review_filter.dart';
import '../widgets/whatsapp_messages.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/settings_provider.dart';
import '../services/github_service.dart';
import '../services/booking_review_service.dart';
import '../widgets/confirmation_email.dart';

class BookingReviewScreen extends StatefulWidget {
  const BookingReviewScreen({
    super.key,
    this.service,
    this.embedded = false,
    this.borrowSession = false,
    this.pickupManifest = false,
    this.tripId = '',
    this.departure = '',
    this.filterRequest = 0,
    this.initialFilter = BookingReviewFilter.all,
  });
  final bool embedded;
  final bool borrowSession;
  final bool pickupManifest;
  final String tripId;
  final String departure;
  final int filterRequest;
  final BookingReviewFilter initialFilter;
  final BookingReviewService? service;
  @override
  State<BookingReviewScreen> createState() => _BookingReviewScreenState();
}

class _BookingReviewScreenState extends State<BookingReviewScreen> {
  late final BookingReviewService service;
  final email = TextEditingController(),
      password = TextEditingController(),
      search = TextEditingController();
  List<Map<String, dynamic>> bookings = [];
  String? error;
  bool busy = false;
  bool _showPassword = false;
  int offset = 0;
  int? queueTotal;
  BookingReviewFilter filter = BookingReviewFilter.all;
  bool allPages=false;
  String accountFilter='All accounts';
  String _account(Map b)=>switch(_payment(b)?['accountId']){
    'primary'=>'Primary','backup'=>'Backup',_=>_payment(b)?['mode']=='manual'?_payment(b)!['method'] as String:'Unassigned',
  };
  Widget _accountSummary(){
    final totals=<String,num>{};
    for(final b in visibleBookings){
      final amount=verifiedReceipt(b) ?? _payment(b)?['amount'];
      if(b['payment_review_status']=='verified'&&amount is num){
        totals[_account(b)]=(totals[_account(b)]??0)+amount;
      }
    }
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Include all booking pages'),subtitle:const Text('Apply account filters and totals to all matching bookings'),value:allPages,onChanged:busy?null:(v)=>_load(pageOffset:0,includeAll:v)),
      Wrap(spacing:6,children:[for(final label in ['All accounts','Primary','Backup','Unassigned',...['UPI','Cash','Bank transfer'].where((m)=>bookings.any((b)=>_account(b)==m)||accountFilter==m)])
        ChoiceChip(label:Text(label),selected:accountFilter==label,onSelected:(_)=>setState(()=>accountFilter=label))]),
      Text('Verified ${allPages?'across matching bookings':'on this page'} · ${totals.isEmpty?"₹0":totals.entries.map((e)=>"${e.key} ₹${e.value.toStringAsFixed(2)}").join(" · ")}'),
    ]);
  }
  List<Map<String, dynamic>> get visibleBookings => bookings
      .where((b)=>accountFilter=='All accounts'||_account(b)==accountFilter)
      .where(
        (booking) =>
            queueTotal != null || matchesBookingReview(booking, filter),
      )
      .toList();
  @override
  void initState() {
    super.initState();
    filter = widget.initialFilter;
    service =
        widget.service ??
        BookingReviewService.shared(
          GitHubService(settings: context.read<SettingsProvider>().settings),
        );
    service.session.addListener(_sessionChanged);
    if ((widget.borrowSession || widget.service==null) && service.signedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    } else if(!service.signedIn && service.store!=null){
      restoring=true;
      WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted)_resume();});
    }
  }

  bool restoring=false,retryRestore=false;
  void _sessionChanged(){
    if(!mounted)return;
    setState((){
      if(!service.signedIn){bookings=[];queueTotal=null;search.clear();password.clear();}
    });
    if(service.signedIn && !busy && !restoring)_load(pageOffset:0);
  }
  Future<void> _resume() async {
    setState((){restoring=true;retryRestore=false;error=null;});
    try{
      final ready=await service.restore();
      if(mounted&&ready)await _load(pageOffset:0);
    }catch(_){
      if(mounted)setState((){retryRestore=true;error='Could not reconnect. Check your connection and retry.';});
    }finally{if(mounted)setState(()=>restoring=false);}
  }

  @override
  void didUpdateWidget(covariant BookingReviewScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialFilter != widget.initialFilter ||
        oldWidget.filterRequest != widget.filterRequest) {
      filter = widget.initialFilter;
      if (service.signedIn)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _load(pageOffset: 0);
        });
    }
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    search.dispose();
    service.session.removeListener(_sessionChanged);
    if (widget.service!=null && !widget.borrowSession) service.dispose();
    super.dispose();
  }

  Future<void> _load({int? pageOffset,bool? includeAll}) async {
    final full=includeAll??allPages;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (widget.pickupManifest) {
        final rows = await service.pickupManifest(
          widget.tripId,
          widget.departure,
        );
        if (mounted) setState(() => bookings = rows);
        return;
      }
      final next = full?0:pageOffset ?? offset;
      final query=search.text;
      final result = await service.queue(
        filter: filter.name,
        search: query,
        offset: next,
        tripId: widget.tripId,
        departure: widget.departure,
      );
      final rows=[...result.rows];
      if(full){
        while(mounted && (result.total==null?rows.isNotEmpty&&rows.length%50==0:rows.length<result.total!)){
          final page=await service.queue(filter:filter.name,search:query,offset:rows.length,tripId:widget.tripId,departure:widget.departure);
          if(page.rows.isEmpty)break;
          rows.addAll(page.rows);
          if(result.total==null&&page.rows.length<50)break;
        }
        final ids=<Object>{};
        rows.removeWhere((row)=>row['id']!=null&&!ids.add(row['id']));
      }
      if (mounted)
        setState(() {
          allPages=full;
          bookings = rows;
          queueTotal = result.total;
          offset = next;
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _signIn() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await service.signIn(email.text, password.text);
      password.clear();
      if (mounted) await _load(pageOffset: 0);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _moveBooking(Map<String,dynamic> booking,String folder)async{
    final label=switch(folder){'deleted'=>'Delete booking','duplicates'=>'Mark as duplicate',_=>'Restore booking'};
    final message=switch(folder){
      'deleted'=>'Move to Deleted? Restore it anytime from that filter.',
      'duplicates'=>'Move this record to Duplicates? Other bookings stay unchanged.',
      _=>'Return this booking to the active queue?'
    };
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text('$label?'),
      content:SingleChildScrollView(child:Text([booking['booking_reference'],booking['full_name'],booking['trip_name'],booking['departure_label'],'',message,'This changes the queue only. Seats, payment records and checkout leads stay unchanged.'].join('\n'))),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),style:folder=='deleted'?FilledButton.styleFrom(backgroundColor:Theme.of(ctx).colorScheme.error):null,child:Text(label)),
      ]));
    if(ok!=true||!mounted)return;
    setState(()=>busy=true);
    try{
      final saved=await service.moveBooking(booking,folder);
      if(!mounted)return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(saved? 'Booking moved to $folder':'Booking changed. Check the latest record.')));
      await _load(pageOffset:0);
    }catch(_){
      if(mounted)setState((){error='Could not confirm the move. Refresh before trying again.';busy=false;});
    }
  }

  Future<void> _signOut() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await service.signOut();
      if (mounted)
        setState(() {
          bookings = [];
          search.clear();
          offset = 0;
        });
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Map? _payment(Map booking) => bookingPaymentReport(booking);
  Future<void> _review(Map<String, dynamic> booking, String status) async {
    final verify = status == 'verified';
    final total = num.tryParse(booking['total_amount'].toString()) ?? 0;
    final reported = _payment(booking)?['amount'];
    var input = (verifiedReceipt(booking) ?? reported ?? '').toString();
    var note = '';
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) {
        final received = validReceipt(input, total);
        return AlertDialog(
        scrollable: true,
        title: Text(
          status == 'verified'
              ? 'Verify payment and confirm seats?'
              : status == 'rejected'
              ? 'Mark payment rejected?'
              : 'Return payment to pending?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${booking['booking_reference']} · ${booking['full_name']}'),
            Text(
              status=='verified' ? 'Check your bank and seat availability. Confirming queues an email with a calendar invite when enabled.' : 'This changes payment review only. It does not cancel an existing booking or recall an email.',
            ),
            if (verify) ...[
              Text('Trip total ₹$total · Reported ₹$reported'),
              Text('Email: ${booking['email']}'),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: input,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                onChanged: (v) => refresh(() => input = v.trim()),
                decoration: InputDecoration(
                  labelText: 'Total received (₹)',
                  errorText: received == null ? 'Enter ₹0.01 to ₹$total, up to two decimals' : null,
                ),
              ),
              if (received != null)
                Text(received == total ? 'Paid in full' : 'Balance due ₹${(total - received).toStringAsFixed(2)}'),
            ],
            TextField(
              onChanged: (v) => note = v,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Review note (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: verify && received == null ? null : () => Navigator.pop(ctx, true),
              child: Text(status=='verified'?'Verify & confirm':'Save review'),
          ),
        ],
      );
      }),
    );
    if (yes != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await service.review(booking, status, note, received: verify ? validReceipt(input,total) : null);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.embedded
      ? _content()
      : Scaffold(
          appBar: AppBar(
            title: Text(
              widget.pickupManifest
                  ? 'Pickup List'
                  : 'Bookings & payment review',
            ),
            actions: [
              if (service.signedIn && !widget.borrowSession)
                TextButton(
                  onPressed: busy ? null : _signOut,
                  child: const Text('Sign out'),
                ),
            ],
          ),
          body: _content(),
        );

  bool _pickupMissingOnly = false;

  List<Widget> _pickupList() {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final booking in bookings) {
      final value = booking['stop']?.toString().trim() ?? '';
      final stop = value.isEmpty ? 'Pickup not selected' : value;
      (groups[stop] ??= []).add(booking);
    }
    int people(List<Map<String, dynamic>> rows) => rows.fold(
      0, (total, row) => total + ((row['people'] as num?)?.toInt() ?? 0),
    );
    final missing = people(groups['Pickup not selected'] ?? const []);
    return [
      OutlinedButton.icon(
        onPressed: busy ? null : () => _load(),
        icon: const Icon(Icons.refresh),
        label: const Text('Refresh pickup list'),
      ),
      if (!busy && error == null && bookings.isEmpty)
        const Text('No confirmed bookings for this departure.'),
      if (bookings.isNotEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${people(bookings)} confirmed travellers expected'),
                Text('$missing travellers without a pickup point'),
                if (missing > 0)
                  FilterChip(
                    label: const Text('Missing pickup only'),
                    selected: _pickupMissingOnly,
                    onSelected: (value) => setState(() => _pickupMissingOnly = value),
                  ),
              ],
            ),
          ),
        ),
      for (final group in groups.entries.where((entry) => !(_pickupMissingOnly && missing > 0) || entry.key == 'Pickup not selected'))
        Card(
          child: Column(
            children: [
              ListTile(
                title: Text(group.key),
                subtitle: Text(
                  '${group.value.fold<int>(0, (total, row) => total + (row['people'] as num).toInt())} travellers',
                ),
              ),
              for (final row in group.value)
                ListTile(
                  title: Text('${row['name']} · ${row['people']} travelling'),
                  subtitle: SelectableText(row['phone']?.toString() ?? ''),
                  trailing: IconButton(
                    tooltip: 'Open private WhatsApp chat',
                    icon: const Icon(Icons.chat_outlined),
                    onPressed: () async {
                      var digits = '${row['phone'] ?? ''}'.replaceAll(
                        RegExp(r'\D'),
                        '',
                      );
                      if (digits.length == 10) digits = '91$digits';
                      if (digits.length < 11 || digits.length > 15) return;
                      final uri = Uri.https('wa.me', '/$digits', {
                        'text':
                            'Hi ${row['name']}, your pickup for ${widget.departure} is ${group.key}. Please check your private booking link for the latest pickup details.',
                      });
                      try {
                        if (await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        ))
                          return;
                      } catch (_) {
                        // The device may not have a browser configured.
                      }
                      if (mounted)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Could not open WhatsApp.'),
                          ),
                        );
                    },
                  ),
                ),
            ],
          ),
        ),
    ];
  }

  Widget _content() => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 850),
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (widget.embedded) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Bookings & payment review',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (service.signedIn)
                  TextButton(
                    onPressed: busy ? null : _signOut,
                    child: const Text('Sign out'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (service.signedIn && !widget.pickupManifest)
            ConfirmationEmail(service:service),
          if (widget.departure.isNotEmpty)
            Text('Departure: ${widget.departure}'),
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if(restoring) const LinearProgressIndicator()
          else if (!service.signedIn) ...[
            if(retryRestore) OutlinedButton(onPressed:_resume,child:const Text('Retry saved session')),
            const Text(
              'Bookings and Customer Journey stay signed in together on this device. Signing out ends both. Your password is not saved.',
            ),
            TextField(
              controller: email,
              enabled: !busy,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Administrator email',
              ),
            ),
            TextField(
              controller: password,
              enabled: !busy,
              obscureText: !_showPassword,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                labelText: 'Password',
                suffixIcon: IconButton(
                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                    _showPassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                ),
              ),
              onSubmitted: (_) {
                if (!busy) _signIn();
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: busy ? null : _signIn,
              child: const Text('Sign in'),
            ),
            const SizedBox(height: 16),
            const ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Need access?'),
              children: [
                Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Ask your account owner to enable booking administrator access. Initial setup requires the booking-review database migration and trip_manager_admin access in Supabase. See BOOKING_REVIEW_SETUP.md.',
                  ),
                ),
              ],
            ),
          ] else if (widget.pickupManifest)
            ..._pickupList()
          else ...[
            Wrap(spacing: 16, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('Booking queue', style: Theme.of(context).textTheme.titleMedium),
              OutlinedButton.icon(
                icon: const Icon(Icons.contacts_outlined),
                label: const Text('Checkout Leads'),
                onPressed: () async {await Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => CheckoutLeadsScreen(service: service),
                ));if(mounted&&service.signedIn)await _load(pageOffset:0);},
              ),
            ]),
            const SizedBox(height: 12),
            TextField(
              controller: search,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              enabled: !busy,
              decoration: InputDecoration(
                labelText: 'Find booking, customer, phone or transaction ID',
                suffixIcon: IconButton(
                  tooltip: 'Search bookings',
                  onPressed: busy ? null : () => _load(pageOffset: 0),
                  icon: const Icon(Icons.search),
                ),
              ),
              onSubmitted: (_) => _load(pageOffset: 0),
            ),
            TextButton.icon(
              onPressed: busy ? null : () => _load(),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh bookings'),
            ),
            const SizedBox(height: 8),
            Text(
              queueTotal == null
                  ? 'Search covers all bookings. Status filters apply to this page.'
                  : filter == BookingReviewFilter.pending
                  ? 'Oldest pending payments first'
                  : 'Newest bookings first',
            ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final option in BookingReviewFilter.values)
                  ChoiceChip(
                    label: Text(option.label),
                    selected: filter == option,
                    onSelected: busy
                        ? null
                        : (_) {
                            if (filter == option) return;
                            setState(() {filter = option;accountFilter='All accounts';});
                            if (queueTotal != null) _load(pageOffset: 0);
                          },
                  ),
              ],
            ),
            Text(
              allPages||accountFilter!='All accounts' ? '${visibleBookings.length} shown · ${allPages?"all pages":"current page"}' : queueTotal == null
                  ? '${visibleBookings.length} of ${bookings.length} bookings on this page'
                  : '${queueTotal!} matching bookings',
              key: const Key('booking-results-count'),
            ),
            if (allPages || accountFilter!='All accounts'||search.text.isNotEmpty || filter != BookingReviewFilter.all)
              TextButton.icon(
                key: const Key('clear-booking-filters'),
                onPressed: busy
                    ? null
                    : () {
                        setState(() {
                          filter = BookingReviewFilter.all;
                          accountFilter='All accounts';
                          search.clear();
                        });
                        _load(pageOffset: 0, includeAll: false);
                      },
                icon: const Icon(Icons.filter_alt_off),
                label: const Text('Clear search & filters'),
              ),
            const Divider(height: 24),
            Text('Payment totals', style: Theme.of(context).textTheme.titleMedium),
            _accountSummary(),
            const Divider(height: 24),
            if (visibleBookings.isEmpty && !busy)
              ListTile(
                title: const Text('No bookings found'),
                subtitle: Text(
                  bookings.isEmpty
                      ? 'Try a different search.'
                      : 'Choose All or try another page.',
                ),
              ),
            for (final booking in visibleBookings)
              Builder(
                builder: (_) {
                  final report = _payment(booking);
                  final folder=booking['queue_folder']??'active';
                  return Card(
                    key:booking['id']==null?null:ValueKey(booking['id']),
                    child: ExpansionTile(
                      title: Text(
                        '${booking['booking_reference']} · ${booking['full_name']}',
                      ),
                      subtitle: Text(
                        '${booking['trip_name']} · ${booking['departure_label']}\n${report == null ? 'Availability request' : 'Payment: ${booking['payment_review_status'] ?? 'pending'}'}',
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SelectableText(
                                'Phone: ${booking['phone']}\nEmail: ${booking['email']}\nTravellers: ${booking['travellers']}\nTrip total: ₹${booking['total_amount']}',
                              ),
                              if (booking['payment_review_status']=='verified' && report?['mode']!='manual' && verifiedReceipt(booking)!=null)
                                Text('Received ₹${verifiedReceipt(booking)} · Balance ₹${((num.tryParse(booking['total_amount'].toString()) ?? 0) - verifiedReceipt(booking)!).toStringAsFixed(2)}'),
                              if(folder=='active') MessageButton.booking(booking, verifiedReceipt(booking) == null ? report : {...?report, "amount": verifiedReceipt(booking)}),
                              if(folder=='active' && booking['payment_review_status']=='verified' && booking['id'] is String)
                                ConfirmationEmail(service:service,id:booking['id'] as String),
                              if (report != null) ...[
                                SelectableText(
                                  report['mode']=='manual'?'Manually confirmed · ${report['method']}\nReceived ₹${report['amount']} · Balance ₹${report['balance']}\nReference · ${report['transactionId']}':
                                  'Reported account: ${_account(booking)}\nAmount reported: ₹${report['amount']}\nTransaction ID: ${report['transactionId']}\n${report['type'] == 'half' ? '50% advance' : 'Full payment'}',
                                ),
                                if (booking['traveller_details']
                                    case final List details)
                                  for (final person in details.whereType<Map>())
                                    ListTile(
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(person['name'].toString()),
                                      subtitle: SelectableText(
                                        [
                                          'Age: ${person['age']}',
                                          '${person['phone']}',
                                          '${person['email']}',
                                          if (person['pickup'] is String &&
                                              (person['pickup'] as String)
                                                  .isNotEmpty)
                                            'Pickup: ${person['pickup']}',
                                        ].join('\n'),
                                      ),
                                    ),
                                if (booking['payment_review_note']
                                        ?.toString()
                                        .isNotEmpty ==
                                    true)
                                  Text(
                                    'Review note: ${booking['payment_review_note']}',
                                  ),
                                if(folder=='active' && report['mode']!='manual') Wrap(
                                  spacing: 8,
                                  children: [
                                    if (booking['payment_review_status'] != 'verified') FilledButton(
                                      onPressed: busy
                                          ? null
                                          : () => _review(booking, 'verified'),
                                      child: const Text('Mark verified'),
                                    ),
                                    OutlinedButton(
                                      onPressed: busy
                                          ? null
                                          : () => _review(booking, 'rejected'),
                                      child: const Text('Reject payment'),
                                    ),
                                    TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => _review(booking, 'pending'),
                                      child: const Text('Return to pending'),
                                    ),
                                  ],
                                ),
                              ],
                              if(booking['queue_revision']!=null)Wrap(spacing:8,children:[
                                if(folder=='active') TextButton.icon(onPressed:busy?null:()=>_moveBooking(booking,'duplicates'),icon:const Icon(Icons.copy_all_outlined),label:const Text('Mark as duplicate')),
                                if(folder!='active') TextButton.icon(onPressed:busy?null:()=>_moveBooking(booking,'active'),icon:const Icon(Icons.restore),label:const Text('Restore booking')),
                                if(folder!='deleted') TextButton.icon(onPressed:busy?null:()=>_moveBooking(booking,'deleted'),style:TextButton.styleFrom(foregroundColor:Theme.of(context).colorScheme.error),icon:const Icon(Icons.delete_outline),label:const Text('Delete booking')),
                              ]),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: busy || offset == 0
                      ? null
                      : () => _load(pageOffset: offset - 50),
                  child: const Text('Previous'),
                ),
                Text('Page ${offset ~/ 50 + 1}'),
                TextButton(
                  onPressed:
                      busy || allPages ||
                          (queueTotal == null
                              ? bookings.length < 50
                              : offset + bookings.length >= queueTotal!)
                      ? null
                      : () => _load(pageOffset: offset + 50),
                  child: const Text('Next'),
                ),
              ],
            ),
          ],
        ],
      ),
    ),
  );
}
