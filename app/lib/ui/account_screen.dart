import 'package:flutter/material.dart';

import '../sync/sync_service.dart';
import '../theme.dart';

/// Account + sync. Three states: sync not configured in this build (no
/// SyncService exists), signed out (magic link / Google), and signed in
/// (status, manual sync, sign out).
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, this.sync});

  final SyncService? sync;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: sync == null
          ? const _NotConfigured()
          : ListenableBuilder(
              listenable: sync!,
              builder: (context, _) => sync!.signedIn
                  ? _SignedIn(sync: sync!)
                  : _SignedOut(sync: sync!),
            ),
    );
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, size: 56, color: MPalette.inkSoft),
            SizedBox(height: 16),
            Text(
              'Sync is not switched on in this build.\n'
              'Your library lives safely on this device;\n'
              'accounts and cross-device sync are coming.',
              textAlign: TextAlign.center,
              style: TextStyle(color: MPalette.inkSoft, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignedOut extends StatefulWidget {
  const _SignedOut({required this.sync});

  final SyncService sync;

  @override
  State<_SignedOut> createState() => _SignedOutState();
}

class _SignedOutState extends State<_SignedOut> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  bool _sending = false;
  bool _linkSent = false;
  bool _verifying = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verifyCode() async {
    final code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length < 6) {
      setState(() => _error = 'The code is the 6 digits from the email.');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      await widget.sync.verifyEmailCode(_email.text.trim(), code);
      // Success flips signedIn; the parent ListenableBuilder swaps the view.
    } catch (_) {
      if (mounted) {
        setState(() =>
            _error = 'That code didn’t work — codes expire after an hour, '
                'and each “send” makes a fresh one. Try the newest email.');
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  Future<void> _sendLink() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'That doesn’t look like an email address.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.sync.sendMagicLink(email);
      if (mounted) setState(() => _linkSent = true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Couldn’t send the link: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 8),
        const Icon(Icons.auto_stories_outlined, size: 56, color: MPalette.terracotta),
        const SizedBox(height: 16),
        const Text(
          'Sign in to back up your library and\nsync it across your devices.',
          textAlign: TextAlign.center,
          style: TextStyle(color: MPalette.inkSoft, height: 1.5),
        ),
        const SizedBox(height: 32),
        if (_linkSent) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const Icon(Icons.mark_email_read_outlined, size: 40),
                  const SizedBox(height: 12),
                  Text(
                    'Check your email (${_email.text.trim()}) and type the '
                    '6-digit code here. You’ll stay signed in on this '
                    'device from then on.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _code,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    maxLength: 6,
                    style: const TextStyle(fontSize: 22, letterSpacing: 8),
                    decoration: const InputDecoration(
                      counterText: '',
                      hintText: '······',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _verifyCode(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ],
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _verifying ? null : _verifyCode,
                    child: Text(_verifying ? 'Signing in…' : 'Sign in'),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: () => setState(() {
                      _linkSent = false;
                      _code.clear();
                      _error = null;
                    }),
                    child: const Text('Use a different email / resend'),
                  ),
                ],
              ),
            ),
          ),
        ] else ...[
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'you@example.com',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _sendLink(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _sending ? null : _sendLink,
            icon: const Icon(Icons.link),
            label: Text(_sending ? 'Sending…' : 'Email me a sign-in code'),
          ),
          const SizedBox(height: 24),
          const Row(children: [
            Expanded(child: Divider()),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('or', style: TextStyle(color: MPalette.inkSoft)),
            ),
            Expanded(child: Divider()),
          ]),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => widget.sync.signInWithGoogle(),
            icon: const Icon(Icons.login),
            label: const Text('Continue with Google'),
          ),
        ],
      ],
    );
  }
}

class _SignedIn extends StatelessWidget {
  const _SignedIn({required this.sync});

  final SyncService sync;

  @override
  Widget build(BuildContext context) {
    final syncing = sync.status == SyncStatus.syncing;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(sync.user?.email ?? 'Signed in'),
            subtitle: const Text('Your library syncs to this account'),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: syncing
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Icon(
                    sync.status == SyncStatus.error
                        ? Icons.cloud_off_outlined
                        : Icons.cloud_done_outlined,
                    color: sync.status == SyncStatus.error
                        ? Theme.of(context).colorScheme.error
                        : MPalette.sage,
                  ),
            title: Text(
              syncing
                  ? 'Syncing…'
                  : sync.status == SyncStatus.error
                      ? 'Last sync failed'
                      : 'Synced',
            ),
            subtitle: Text(
              sync.status == SyncStatus.error
                  ? (sync.lastError ?? 'Unknown error')
                  : sync.lastSyncedAt == null
                      ? 'Not synced yet this session'
                      : 'Last synced ${_timeAgo(sync.lastSyncedAt!)}',
            ),
            trailing: TextButton(
              onPressed: syncing ? null : sync.syncNow,
              child: const Text('Sync now'),
            ),
          ),
        ),
        if (sync.notesTableMissing) ...[
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.sticky_note_2_outlined, color: MPalette.terracottaDark),
              title: const Text('Notes aren’t syncing yet'),
              subtitle: const Text(
                'Your book notes are safe on this device, but the backend '
                'needs one more table. Run supabase/migrations/'
                '2026-07-10-notes.sql in the Supabase SQL editor '
                '(SETUP.md step 2b) and they’ll sync on the next round.',
              ),
            ),
          ),
        ],
        const SizedBox(height: 32),
        OutlinedButton.icon(
          onPressed: () => sync.signOut(),
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
        const SizedBox(height: 12),
        const Text(
          'Signing out keeps this device’s copy of your library.',
          textAlign: TextAlign.center,
          style: TextStyle(color: MPalette.inkSoft, fontSize: 12),
        ),
      ],
    );
  }

  String _timeAgo(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    if (d.inHours < 24) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
