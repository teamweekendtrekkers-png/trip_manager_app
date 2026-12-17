import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/pickup_service.dart';

class CaptainAccessDialog extends StatefulWidget {
  const CaptainAccessDialog({
    super.key,
    required this.service,
    required this.trip,
  });
  final PickupDeparture trip;
  final PickupService service;
  @override
  State<CaptainAccessDialog> createState() => _CaptainAccessDialogState();
}

class _CaptainAccessDialogState extends State<CaptainAccessDialog> {
  static const link = 'https://www.teamweekendtrekkers.com/pickup/list.html';
  final user = TextEditingController(), password = TextEditingController();
  bool busy = true, loaded = false, visible = false, showInput = false;
  Map<String, dynamic>? access;
  String? message;
  @override
  void initState() {
    super.initState();
    _request();
  }

  @override
  void dispose() {
    user.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _request({
    bool manual = false,
    bool generate = false,
    bool reveal = false,
  }) async {
    final name = user.text.trim(), secret = password.text;
    if (manual &&
        (!RegExp(r'^[a-zA-Z0-9._-]{3,72}$').hasMatch(name) ||
            secret.runes.length < 4 ||
            secret.runes.length > 12 ||
            secret.trim() != secret)) {
      setState(
        () => message =
            'Use a username of 3-72 letters, numbers, dots, underscores or hyphens and a 4-12 character password without surrounding spaces.',
      );
      return;
    }
    if ((manual || generate) && access != null) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Replace captain login?'),
          content: Text(
            'The current login for ${widget.trip.title} will stop working immediately.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Replace login'),
            ),
          ],
        ),
      );
      if (!mounted || yes != true) return;
    }
    setState(() {
      busy = true;
      message = null;
      visible = false;
    });
    try {
      final result = await widget.service.captainAccess(
        widget.trip.slug,
        username: manual ? name : null,
        password: manual ? secret : null,
        generate: generate,
        reveal: reveal,
      );
      if (!mounted) return;
      if ((manual || generate) && result == null)
        throw StateError('Could not confirm access. Refresh and try again.');
      access = result;
      loaded = true;
      user.text = result?['username'] ?? '';
      password.clear();
      showInput = false;
      if (manual || generate)
        message = 'Captain access saved. Share only with the assigned captain.';
      if (reveal) visible = result?['password'] != null;
    } catch (e) {
      loaded = false;
      message = e is StateError
          ? e.message.toString()
          : 'Connection failed. Refresh to check the current login.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) setState(() => message = 'Copied to clipboard.');
  }

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final end = DateTime.parse(
      '${trip.date}T00:00:00Z',
    ).add(const Duration(days: 7));
    final expired = !DateTime.now()
        .toUtc()
        .add(const Duration(hours: 5, minutes: 30))
        .isBefore(end.add(const Duration(days: 1)));
    final name = access?['username'], secret = access?['password'];
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Captain access'),
        content: SizedBox(
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${trip.date} | ${trip.title}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                expired
                    ? 'Access expired. Choose a current departure.'
                    : 'Valid through ${end.toIso8601String().substring(0, 10)} (IST)',
              ),
              if (busy) const LinearProgressIndicator(),
              if (!busy && loaded && !expired) ...[
                const Divider(),
                if (access == null)
                  const Text('No captain login yet. Choose one option below.'),
                if (access != null) ...[
                  SelectableText('Username: $name'),
                  if (secret != null || access?['saved'] == true) ...[
                    if (visible) SelectableText('Password: $secret'),
                    Wrap(
                      children: [
                        TextButton(
                          onPressed: () => secret == null
                              ? _request(reveal: true)
                              : setState(() => visible = !visible),
                          child: Text(
                            visible ? 'Hide password' : 'Show password',
                          ),
                        ),
                        if (visible)
                          TextButton(
                            onPressed: () => _copy(secret),
                            child: const Text('Copy password'),
                          ),
                        if (visible)
                          FilledButton(
                            onPressed: () => _copy(
                              '${trip.title}\n$link\nUsername: $name\nPassword: $secret',
                            ),
                            child: const Text('Copy access details'),
                          ),
                      ],
                    ),
                    if (access?['saved'] != true)
                      const Text(
                        'Copy this generated password before closing. It is shown only once.',
                      ),
                  ] else
                    const Text(
                      'The generated password cannot be retrieved. Replace the login if needed.',
                    ),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: () => _copy(name),
                        child: const Text('Copy username'),
                      ),
                      TextButton(
                        onPressed: () => _copy(link),
                        child: const Text('Copy captain link'),
                      ),
                      TextButton(
                        onPressed: () => launchUrl(
                          Uri.parse(link),
                          mode: LaunchMode.externalApplication,
                        ),
                        child: const Text('Open captain list'),
                      ),
                    ],
                  ),
                ],
                ExpansionTile(
                  initiallyExpanded: access == null,
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    access == null
                        ? 'Create manually'
                        : 'Replace login manually',
                  ),
                  children: [
                    TextField(
                      controller: user,
                      autocorrect: false,
                      decoration: const InputDecoration(
                        labelText: 'Captain username',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: password,
                      obscureText: !showInput,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: InputDecoration(
                        labelText: 'Captain password',
                        helperText: '4-12 characters',
                        suffixIcon: IconButton(
                          tooltip: showInput ? 'Hide entry' : 'Show entry',
                          icon: Icon(
                            showInput ? Icons.visibility_off : Icons.visibility,
                          ),
                          onPressed: () =>
                              setState(() => showInput = !showInput),
                        ),
                      ),
                    ),
                    FilledButton(
                      onPressed: () => _request(manual: true),
                      child: const Text('Save captain access'),
                    ),
                  ],
                ),
                OutlinedButton(
                  onPressed: () => _request(generate: true),
                  child: const Text('Generate username and password'),
                ),
              ],
              if (message != null) Text(message!),
              if (!busy && !loaded && widget.service.signedIn)
                TextButton(
                  onPressed: () => _request(),
                  child: const Text('Refresh access'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: busy ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}
