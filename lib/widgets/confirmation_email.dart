import 'package:flutter/material.dart';
import '../services/booking_review_service.dart';

class ConfirmationEmail extends StatelessWidget {
  final BookingReviewService service;
  final String? id;
  const ConfirmationEmail({super.key, required this.service, this.id});
  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.outgoing_mail),
    label: Text(
      id == null ? 'Confirmation email settings' : 'Email & calendar invite',
    ),
    onPressed: () =>
        showDialog<void>(context: context, builder: (_) => _Panel(service, id)),
  );
}

class _Panel extends StatefulWidget {
  final BookingReviewService service;
  final String? id;
  const _Panel(this.service, this.id);
  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  Map<String, dynamic>? data;
  bool busy = false, confirm = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load('status');
  }

  Future<void> load(String action) async {
    setState(() {
      busy = true;
      confirm = false;
      error = null;
    });
    try {
      final result = await widget.service.confirmationEmail(action, widget.id);
      if (mounted)
        setState(() {
          data = result;
          if (action == 'send' && result['state'] != 'queued')
            error = 'Please wait one minute before sending again.';
        });
    } catch (_) {
      if (mounted)
        setState(() {
          data = null;
          error = 'Could not confirm email status. Refresh before retrying.';
        });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = data;
    return AlertDialog(
      scrollable: true,
      title: Text(
        widget.id == null ? 'Booking emails' : 'Confirmation & invite',
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          if (d != null) ...[
            if (d['ready'] != true)
              const Text(
                'Sender setup required. Queued emails will wait until connected.',
              ),
            if (widget.id == null) ...[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Automatic confirmations'),
                subtitle: const Text(
                  'Send after payment and seat confirmation or lead conversion. Pausing holds queued mail and skips new confirmations.',
                ),
                value: d['enabled'] == true,
                onChanged: busy ? null : (v) => load(v ? 'enable' : 'pause'),
              ),
              Text("${d['queued']} queued • ${d['failed']} failed"),
              const Text(
                'Open a verified booking to preview, check status or resend.',
              ),
            ] else ...[
              Text("To: ${d['email']}"),
              Text(
                "Status: ${d['state'] ?? 'Not queued'} ${d['result'] ?? ''}",
              ),
              if (d['state'] == 'accepted')
                const Text(
                  'Accepted by email provider. Inbox delivery is unconfirmed.',
                ),
              if (d['enabled'] != true)
                const Text('Sending paused in Booking emails.'),
              if (d['eligible'] != true)
                const Text(
                  'Requires a current confirmed booking, verified payment and valid email.',
                ),
              if (d['preview'] != null) ...[
                const Divider(),
                SelectableText(d['preview'] as String),
              ],
              if (d['ready'] == true &&
                  d['enabled'] == true &&
                  d['eligible'] == true &&
                  d['state'] != 'queued')
                FilledButton(
                  onPressed: busy
                      ? null
                      : () {
                          if (confirm) {
                            load('send');
                          } else {
                            setState(() => confirm = true);
                          }
                        },
                  child: Text(
                    confirm
                        ? 'Confirm send to this address'
                        : d['state'] == 'accepted'
                        ? 'Resend confirmation'
                        : 'Send confirmation',
                  ),
                ),
            ],
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => load('status'),
          child: const Text('Refresh'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
