import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

class WhatsAppLibrary extends StatefulWidget {
  const WhatsAppLibrary({super.key, required this.trips});
  final List<Map<String, dynamic>> trips;

  @override
  State<WhatsAppLibrary> createState() => _WhatsAppLibraryState();
}

class _WhatsAppLibraryState extends State<WhatsAppLibrary> {
  int selected = 0;
  final filter = TextEditingController();
  @override
  void dispose() {
    filter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final trips = widget.trips;
    final fields = trips.isEmpty ? const <String,String>{} : MessageButton.trip(trips[selected]).fields;
    final query = filter.text.trim().toLowerCase();
    bool matches(String key) => key.toLowerCase().contains(query) ||
        (messages[key] ?? '').toLowerCase().contains(query);
    return Scaffold(
      appBar: AppBar(title: const Text('WhatsApp copy & paste')),
      body: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Choose a trip, open a message and replace any {fields}. Copy it or choose a chat after reviewing.'),
          const SizedBox(height: 16),
          if (trips.isNotEmpty)
            DropdownButtonFormField<int>(
              isExpanded: true, initialValue: selected,
              decoration: const InputDecoration(labelText: 'Trip'),
              items: [
                for (var i = 0; i < trips.length; i++)
                  DropdownMenuItem(value: i, child: Text(trips[i]['title'].toString(), overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (i) { if (i != null) setState(() => selected = i); },
            ),
          if (fields.containsKey('itinerary'))
            ListTile(
              title: const Text('Copy trip link'),
              subtitle: Text(fields['itinerary']!),
              trailing: const Icon(Icons.copy),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: fields['itinerary']!));
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Trip link copied')));
              },
            ),
          TextField(
            controller: filter,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search messages, e.g. pickup',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty ? null : IconButton(
                tooltip: 'Clear message search',
                icon: const Icon(Icons.clear),
                onPressed: () => setState(filter.clear),
              ),
            ),
          ),
          for (final group in const {
            'Enquiries & availability': ['Welcome enquiry','Trip quote','Private group request','Waitlist','Date change request'],
            'Trip details & booking': ['Booking steps', 'Itinerary and PDF', 'Upcoming trips'],
            'Check-in & pickup': ['Group welcome','Departure checklist','Meeting point','Check-in link','Group pickup','Packing checklist','Departure reminder','Balance instructions'],
            'On the trip': ['Meet the captain','Itinerary change','Stay information','Vehicle details','Pickup delay','Group announcement','Return journey'],
            'After the trip': [...followUps, 'Lost property'],
          }.entries.where((entry) => entry.value.any(matches))) ...[
            Padding(padding: const EdgeInsets.only(top: 16), child: Text(group.key, style: Theme.of(context).textTheme.titleMedium)),
            for (final key in group.value.where(matches))
              ListTile(
                title: Text(key),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => MessageButton(fields: fields, options: [key]).open(context),
              ),
          ],
          if (query.isNotEmpty)
            TextButton.icon(onPressed: () => setState(filter.clear), icon: const Icon(Icons.list), label: const Text('Show all messages')),
          const Text('For filled pickup times and check-in links, open Check-in and choose a departure. Send personal balances privately.'),
          const MessageButton(label: 'Manage templates'),
        ]),
      )),
    );
  }
}

const messages = <String, String>{
  'Booking confirmation':
      'Hi {name}, your booking for {trip} on {date} is confirmed. Reference: {reference}. See you soon!',
  'Booking enquiry':
      'Hi {name}, we received your enquiry for {trip} on {date}. Reference: {reference}. We will check availability and get back to you.',
  'Payment received':
      'Hi {name}, we verified your payment of {paid} for {trip} on {date}. Reference: {reference}. Thank you!',
  'Balance reminder':
      'Hi {name}, the remaining balance for {trip} on {date} is {balance}. Please contact Team Weekend Trekkers if already paid.',
  'Welcome enquiry': 'Hi! Welcome to *Team Weekend Trekkers* 👋\nInterested in {trip}? Send your preferred departure date and number of travellers. We’ll check the available options.\n{itinerary}',
  'Trip quote': '*{trip} · {date}*\nPrice per person: {price}\nFor {people} travellers: {total}\nPlease review what’s included and the cancellation terms before booking.\n{itinerary}',
  'Private group request': 'Planning *{trip}* for your own group? Share your preferred dates, group size, starting city and any room preferences. We’ll put together an option for you.',
  'Waitlist': 'We can’t confirm a place for *{trip}* on {date} yet. Would you like us to contact you if a spot opens, or check another date?\n{itinerary}',
  'Date change request': 'We’ve received your request to move *{trip}* to {date}. We’ll check availability and any price difference. Please wait for written confirmation before changing your travel plans.',
  'Group welcome': 'Welcome to the *{trip}* group! 🚌\nWe’ll post pickup and journey updates here. Please send payment details, ID documents and personal requests only in a private chat with the organiser.',
  'Departure checklist': '*Ready for {trip}?*\n☐ Complete one check-in per booking\n☐ Confirm your stop and pickup time\n☐ Tick off Things to carry\n☐ Save your captain’s number\nCheck-in and packing list: {link}',
  'Meeting point': '*{trip} · Meet at {stop} by {time}*\nMap: {map}\nPlease let the captain know privately if you’re running late.',
  'Itinerary change': '*Route update · {trip}*\nChange: {update}\nNext meeting point: {stop} at {time}. Please acknowledge with a 👍 so we know you’ve seen this.',
  'Stay information': '*{trip} · Stay details*\nProperty: {stay}\nMeeting time: {time}\nMap: {map}\nThe captain will share room assignments privately.',
  'Lost property': 'Did you leave something behind on *{trip}*? Message us privately with a description and where you last saw it. Please don’t post personal documents in this group.',
  'Booking steps': 'Hi! Here’s how to book *{trip}* with Team Weekend Trekkers.\n\n1. Open {itinerary}\n2. Choose a departure and group size.\n3. Add each traveller’s details and pickup point.\n4. Check the total and follow the payment instructions.\n5. Submit the payment details and wait for our confirmation.',
  'Group pickup': '*{trip} · {date}*\n📍 {stop} · {time}\n{map}\nPlease arrive 15 minutes early. Call the captain if you need help finding the stop.',
  'Balance instructions': 'For *{trip}*, please check the amount already paid and the outstanding group balance. Choose UPI or cash if you have a balance. Send payment questions privately.',
  'Meet the captain': 'Welcome to *{trip}*! Your trip captain is {captain}. For pickup help, call {contact}.',
  'Vehicle details': '*{trip} · {date}*\nLook for {vehicle} at {stop}. Please check the vehicle number with the captain before boarding.',
  'Pickup delay': '*Pickup update · {trip}*\nWe now expect to reach {stop} at {time}. Sorry for the delay. Please stay near the pickup point and watch this chat for updates.',
  'Return journey': '*Return journey · {trip}*\nPlease meet at {stop} by {time}. Check your bags, chargers and valuables before leaving.',
  'Check-in link':
      '👋 *{trip} · {date}*\nOne person per booking, please check in for the whole group. Add traveller details, choose your pickup and confirm the group payment amounts.\n{link}',
  'Pickup reminder':
      'Hi {name}, your pickup for {trip} on {date} is at {stop} · {time}. Please arrive 15 minutes early. {map}',
  'Packing checklist':
      'For {trip} on {date}, open Things to carry and tick off each item as you pack: {link}',
  'Itinerary and PDF':
      'Explore {trip} here: {itinerary}\nOpen the trip page to download the itinerary PDF.',
  'Departure reminder':
      'Reminder for {trip} on {date}. Please check your pickup time and arrive 15 minutes early: {link}',
  'Captain handover': 'Captain handover\n{counts}',
  'Group announcement': 'Update for {trip} on {date}: {update}',
  'Thank you':
      'Thank you for joining Team Weekend Trekkers on {trip}! We hope to see you again soon.',
  'Google review':
      'Thanks for joining us on {trip}! What stood out, and what could we improve? We’d love your honest review on Google. https://maps.app.goo.gl/6ZimFRc231p2BWMv6',
  'Upcoming trips':
      'Planning your next weekend? Browse upcoming departures: https://www.teamweekendtrekkers.com/trips.html',
};

final _slot = RegExp(r'\{([^{}]+)\}');
String fillMessage(String template, Map<String, String> fields) =>
    template.replaceAllMapped(_slot, (m) => fields[m[1]] ?? m[0]!);

String? chatPhone(String raw) {
  if (!RegExp(r'^\+?[0-9 ()-]+$').hasMatch(raw.trim())) return null;
  var digits = raw.replaceAll(RegExp('[^0-9]'), '');
  if (digits.length == 11 && digits.startsWith('0')) {
    digits = digits.substring(1);
  }
  if (digits.length == 10 && !raw.trim().startsWith('+')) {
    digits = '91' + digits;
  }
  return RegExp(r'^[1-9][0-9]{9,14}$').hasMatch(digits) ? digits : null;
}

const followUps = ['Thank you', 'Google review', 'Upcoming trips'];
const departureMessages = [
  'Departure checklist',
  'Group welcome',
  'Balance instructions',
  'Meet the captain',
  'Vehicle details',
  'Pickup delay',
  'Return journey',
  'Check-in link',
  'Packing checklist',
  'Departure reminder',
];

class MessageButton extends StatelessWidget {
  const MessageButton({
    super.key,
    this.phone,
    this.fields = const {},
    this.options = const [],
    this.label = 'WhatsApp',
  });
  final String? phone;
  final Map<String, String> fields;
  final List<String> options;
  final String label;

  factory MessageButton.booking(Map booking, Map? report) {
    final verified = booking['payment_review_status'] == 'verified';
    return MessageButton(
      phone: booking['phone']?.toString() ?? '',
      fields: {
        'name': booking['full_name']?.toString() ?? '',
        'trip': booking['trip_name']?.toString() ?? '',
        'date': booking['departure_label']?.toString() ?? '',
        'reference': booking['booking_reference']?.toString() ?? '',
        if (verified && report?['amount'] != null)
          'paid': '₹${report!['amount']}',
      },
      options: [
        if (verified && report?['amount'] != null) 'Payment received',
        if (report == null && !verified) 'Booking enquiry',
        if (verified &&
            (booking['booking_status'] == 'confirmed' ||
                booking['booking_status'] == null))
          'Booking confirmation',
        ...followUps,
      ],
    );
  }

  factory MessageButton.departure(
    String slug,
    String title,
    String date, {
    Map? party,
    Map? stop,
    String? counts,
  }) {
    final balance = party?['captain_balance_paise'] as int?;
    final map = Uri.tryParse(stop?['map_url']?.toString() ?? '');
    return MessageButton(
      label: party == null ? 'WhatsApp departure' : 'WhatsApp',
      phone: party == null ? null : party['phone']?.toString() ?? '',
      fields: {
        'trip': title,
        'date': date,
        'link': Uri.https('www.teamweekendtrekkers.com', '/pickup/', {
          'trip': slug,
        }).toString(),
        if (counts != null) 'counts': counts,
        if (party != null) 'name': party['lead_name'].toString(),
        if (balance != null)
          'balance': '₹${(balance / 100).toStringAsFixed(2)}',
        if (stop != null) ...{
          'stop': stop['name'].toString(),
          'time': stop['pickup_time']?.toString() ?? '',
          'map': [
            stop['landmark']?.toString() ?? '',
            if (map != null && map.scheme == 'https' && map.host.isNotEmpty)
              map.toString(),
          ].where((s) => s.isNotEmpty).join(' · '),
        },
      },
      options: [
        if (stop != null &&
            party != null &&
            (stop['pickup_time'] ?? '').toString().isNotEmpty)
          'Pickup reminder',
        if (balance != null && balance > 0) 'Balance reminder',
        ...departureMessages,
        if (counts != null) 'Captain handover',
        if (party == null) 'Group announcement',
        ...followUps,
      ],
    );
  }
  factory MessageButton.trip(Map trip) {
    final slug = trip['publicSlug']?.toString().trim() ?? '';
    final id = slug.isEmpty ? trip['id'].toString() : slug;
    return MessageButton(
      label: 'WhatsApp itinerary',
      fields: {
        'trip': trip['title']?.toString() ?? 'Trip',
        'itinerary': RegExp(r'^[a-z0-9][a-z0-9_-]*$').hasMatch(id)
            ? 'https://www.teamweekendtrekkers.com/trips/$id/'
            : 'https://www.teamweekendtrekkers.com/trips.html',
      },
      options: const ['Itinerary and PDF', 'Upcoming trips'],
    );
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.chat_outlined, size: 18),
    label: Text(label),
    onPressed: () => open(context),
  );
  Future<void> open(BuildContext context) async {
    try {
      final box = await Hive.openBox<String>('whatsapp_templates_v1');
      final defaults = <String,String>{
        for (final entry in messages.entries)
          if (!box.containsKey('default:${entry.key}') || box.get('default:${entry.key}') != entry.value)
            'default:${entry.key}': entry.value,
      };
      if (defaults.isNotEmpty) await box.putAll(defaults);
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _Messages(source: this, box: box),
        ),
      );
    } catch (_) {
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open message templates on this device.'),
          ),
        );
    }
  }
}

class _Messages extends StatefulWidget {
  const _Messages({required this.source, required this.box});
  final MessageButton source;
  final Box<String> box;
  @override
  State<_Messages> createState() => _MessageState();
}

class _MessageState extends State<_Messages> {
  MessageButton get source => widget.source;
  Box<String> get box => widget.box;
  bool enabled(String key) => box.get('off:$key') != 'yes';
  String template(String key) => box.get(key) ?? box.get('default:$key') ?? messages[key]!;
  void notify(String text) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> save(String key, String? text) async {
    try {
      if (text == null) {
        await box.delete(key);
      } else {
        await box.put(key, text);
      }
      if (mounted) setState(() {});
    } catch (_) {
      notify('Could not save on this device.');
    }
  }

  Future<void> edit(String key, {bool settings = false}) async {
    if (!settings && key == 'Booking confirmation') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Has this trip booking been confirmed?'),
          content: Text(
            '${source.fields['name']} · ${source.fields['trip']} · ${source.fields['date']}\nCheck availability and confirmation separately from payment. This draft does not change the booking.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Yes, preview'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    final text = TextEditingController(
      text: settings
          ? template(key)
          : fillMessage(template(key), source.fields),
    );
    final tags = _slot.allMatches(messages[key]!).map((m) => m[0]!).toSet();
    final phone = source.phone == null ? null : chatPhone(source.phone!);
    final route = DialogRoute<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(settings ? 'Edit $key' : 'Review · $key'),
        scrollable: true,
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                settings
                    ? 'Saved on this device. Keep personal information out of templates.'
                    : source.phone != null
                    ? '${source.fields['name']} · ${source.phone}'
                    : key == 'Captain handover'
                    ? 'Choose only the assigned captain.'
                    : 'Choose the intended chat in WhatsApp Business.',
              ),
              if (settings && tags.isNotEmpty)
                SelectableText('Available fields: ${tags.join(' ')}'),
              const SizedBox(height: 12),
              TextField(
                controller: text,
                minLines: 4,
                maxLines: 10,
                maxLength: 1500,
                decoration: const InputDecoration(
                  labelText: 'Message',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
              if (!settings)
                Text(
                  phone == null && source.phone != null
                      ? 'Check the phone number. You can copy the draft.'
                      : 'Check the details and recipient before sending. Only contact travellers who agreed to these messages.',
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          if (settings)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'reset'),
              child: const Text('Restore default'),
            ),
          if (!settings)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'copy'),
              child: const Text('Copy'),
            ),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: text,
            builder: (_, value, child) {
              final body = value.text.trim();
              final invalid =
                  body.isEmpty ||
                  body.length > 1500 ||
                  (settings
                      ? _slot.allMatches(body).any((m) => !tags.contains(m[0]))
                      : _slot.hasMatch(body)) ||
                  (!settings && source.phone != null && phone == null);
              return FilledButton(
                onPressed: invalid
                    ? null
                    : () => Navigator.pop(ctx, settings ? 'save' : 'share'),
                child: Text(
                  settings
                      ? 'Save template'
                      : phone == null
                      ? 'Choose chat'
                      : 'Open WhatsApp',
                ),
              );
            },
          ),
        ],
      ),
    );
    final result = await Navigator.of(context).push(route);
    final body = text.text.trim();
    route.completed.then((_) {
      text.dispose();
    });
    if (!mounted || result == null) return;
    if (settings) {
      await save(key, result == 'reset' ? null : body);
      return;
    }
    if (body.isEmpty || _slot.hasMatch(body)) {
      notify('Replace all fields before copying.');
      return;
    }
    try {
      if (result == 'copy') {
        await Clipboard.setData(ClipboardData(text: body));
        notify('Message copied');
        return;
      }
      if (phone == null) {
        await Share.share(body);
        return;
      }
      final uri = Uri.parse(
        'https://wa.me/$phone?text=${Uri.encodeComponent(body)}',
      );
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication))
        notify('Could not open WhatsApp. Use Copy instead.');
    } catch (_) {
      notify('Could not share. Use Copy instead.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = source.options.isEmpty;
    final keys = settings
        ? messages.keys.toList()
        : source.options.where(enabled).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text(settings ? 'WhatsApp templates' : 'WhatsApp drafts'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                settings
                    ? 'Tap a template to edit it. Switch off messages you don’t use on this device.'
                    : 'Review a draft, then send it yourself in WhatsApp Business. Nothing is sent automatically.',
              ),
              if (!settings)
                const Align(
                  alignment: Alignment.centerLeft,
                  child: MessageButton(label: 'Manage templates'),
                ),
              if (!settings && keys.isEmpty)
                const Text(
                  'All matching templates are off. Enable them in Manage templates.',
                ),
              for (final key in keys) ...[
                if (settings &&
                    [
                      'Booking confirmation',
                      'Welcome enquiry',
                      'Check-in link',
                      'Thank you',
                    ].contains(key))
                  Padding(
                    padding: const EdgeInsets.only(top: 18, bottom: 6),
                    child: Text(
                      key == 'Booking confirmation'
                          ? 'Bookings & payments'
                          : key == 'Welcome enquiry'
                          ? 'Trip planning & group updates'
                          : key == 'Check-in link'
                          ? 'Departure & captain'
                          : 'After the trip',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                Card(
                  child: ListTile(
                    title: Text(key),
                    subtitle: Text(
                      settings
                          ? template(key)
                          : fillMessage(template(key), source.fields),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () => edit(key, settings: settings),
                    trailing: settings
                        ? Switch(
                            value: enabled(key),
                            onChanged: (on) =>
                                save('off:$key', on ? null : 'yes'),
                          )
                        : const Icon(Icons.chevron_right),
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
