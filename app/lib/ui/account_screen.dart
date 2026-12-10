import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config.dart';
import '../store/store.dart';
import '../sync/auth_errors.dart';
import '../sync/notes_migration.dart';
import '../sync/sync_service.dart';
import '../theme.dart';
import 'export_card.dart';
import 'restore_card.dart';

/// Account + sync. Three states: sync not configured in this build (no
/// SyncService exists), signed out (magic link / Google), and signed in
/// (status, manual sync, sign out). The backup/export panel shows in every
/// state — it works on-device, with no account and no network.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key, required this.store, this.sync});

  final MarginaliaStore store;
  final SyncService? sync;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: sync == null
          ? _NotConfigured(store: store)
          : ListenableBuilder(
              listenable: sync!,
              builder: (context, _) => sync!.signedIn
                  ? _SignedIn(sync: sync!, store: store)
                  : _SignedOut(sync: sync!),
            ),
    );
  }
}

class _NotConfigured extends StatelessWidget {
  const _NotConfigured({required this.store});

  final MarginaliaStore store;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const SizedBox(height: 8),
        const Icon(LucideIcons.cloudOff, size: 56, color: MPalette.inkSoft),
        const SizedBox(height: 16),
        const Text(
          'Sync is not switched on in this build.\n'
          'Your library lives safely on this device;\n'
          'accounts and cross-device sync are coming.',
          textAlign: TextAlign.center,
          style: TextStyle(color: MPalette.inkSoft, height: 1.5),
        ),
        const SizedBox(height: 24),
        ExportCard(store: store),
        const SizedBox(height: 16),
        RestoreCard(store: store),
        const SizedBox(height: 24),
        const _BuildStamp(),
      ],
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
  final _password = TextEditingController();
  bool _sending = false;
  bool _linkSent = false;
  bool _verifying = false;
  bool _usePassword = false;
  bool _signingIn = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signInWithPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'That doesn’t look like an email address.');
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _error = 'Type your password first.');
      return;
    }
    setState(() {
      _signingIn = true;
      _error = null;
    });
    try {
      await widget.sync.signInWithPassword(email, _password.text);
      // Success flips signedIn; the parent ListenableBuilder swaps the view.
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _signingIn = false);
    }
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
      if (mounted) setState(() => _error = friendlyAuthError(e));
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
        const Icon(LucideIcons.bookOpenText, size: 56, color: MPalette.accent),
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
                  const Icon(LucideIcons.mailCheck, size: 40),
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
                  const SizedBox(height: 8),
                  const Text(
                    'No 6-digit code in the email? Tapping the emailed link '
                    'works too — it signs in whichever browser opens it. '
                    'Codes need the template\'s one-line edit (SETUP.md step '
                    '3b) and are one-time use. Passwords skip email entirely.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: MPalette.inkSoft, fontSize: 12, height: 1.4),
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
          if (_usePassword) ...[
            TextField(
              controller: _password,
              obscureText: !_showPassword,
              decoration: InputDecoration(
                labelText: 'Password',
                border: const OutlineInputBorder(),
                suffixIcon: _RevealButton(
                  shown: _showPassword,
                  onTap: () => setState(() => _showPassword = !_showPassword),
                ),
              ),
              onSubmitted: (_) => _signInWithPassword(),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _signingIn ? null : _signInWithPassword,
              icon: const Icon(LucideIcons.lock),
              label: Text(_signingIn ? 'Signing in…' : 'Sign in'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _usePassword = false;
                _error = null;
              }),
              child: const Text('Email me a sign-in code instead'),
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: _sending ? null : _sendLink,
              icon: const Icon(LucideIcons.link),
              label: Text(_sending ? 'Sending…' : 'Email me a sign-in code'),
            ),
            TextButton(
              onPressed: () => setState(() {
                _usePassword = true;
                _linkSent = false;
                _error = null;
              }),
              child: const Text('Sign in with a password instead'),
            ),
          ],
          const SizedBox(height: 16),
          const Row(children: [
            Expanded(child: Divider()),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Text('or', style: TextStyle(color: MPalette.inkSoft)),
            ),
            Expanded(child: Divider()),
          ]),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => widget.sync.signInWithGoogle(),
            icon: const Icon(LucideIcons.logIn),
            label: const Text('Continue with Google'),
          ),
        ],
        const SizedBox(height: 24),
        const _BuildStamp(),
      ],
    );
  }
}

class _SignedIn extends StatefulWidget {
  const _SignedIn({required this.sync, required this.store});

  final SyncService sync;
  final MarginaliaStore store;

  @override
  State<_SignedIn> createState() => _SignedInState();
}

class _SignedInState extends State<_SignedIn> {
  final _newPassword = TextEditingController();
  bool _settingPassword = false;
  bool _showNewPassword = false;
  // The form stays tucked away until asked for — a permanently open
  // "set a password" box after you've already set one reads as "did it
  // not work?" (Allysa, 2026-07-10).
  bool _passwordFormOpen = false;
  String? _passwordError;

  SyncService get sync => widget.sync;

  @override
  void dispose() {
    _newPassword.dispose();
    super.dispose();
  }

  Future<void> _setPassword() async {
    if (_newPassword.text.length < 6) {
      setState(() => _passwordError = 'Passwords need at least 6 characters.');
      return;
    }
    setState(() {
      _settingPassword = true;
      _passwordError = null;
    });
    try {
      await sync.setPassword(_newPassword.text);
      _newPassword.clear();
      if (mounted) {
        setState(() => _passwordFormOpen = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Password set — sign in with it on any device, '
              'no email needed.'),
        ));
      }
    } catch (e) {
      if (mounted) setState(() => _passwordError = friendlyAuthError(e));
    } finally {
      if (mounted) setState(() => _settingPassword = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final syncing = sync.status == SyncStatus.syncing;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(LucideIcons.userRound),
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
                        ? LucideIcons.cloudOff
                        : LucideIcons.cloudCheck,
                    color: sync.status == SyncStatus.error
                        ? Theme.of(context).colorScheme.error
                        : MPalette.gold,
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
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(children: [
                    Icon(LucideIcons.stickyNote, color: MPalette.accentDeep),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text('Notes aren’t syncing yet',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  const Text(
                    'Your book notes are safe on this device, but the '
                    'backend needs one more table. Copy the SQL below, '
                    'paste it into the Supabase SQL editor (Dashboard → '
                    'SQL Editor → New query) and press Run — notes sync '
                    'from the next round on.',
                    style: TextStyle(color: MPalette.inkSoft, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonalIcon(
                      onPressed: () async {
                        await Clipboard.setData(
                            const ClipboardData(text: notesMigrationSql));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('SQL copied — paste it into '
                                    'the Supabase SQL editor and Run.')),
                          );
                        }
                      },
                      icon: const Icon(LucideIcons.copy, size: 16),
                      label: const Text('Copy the SQL'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: _passwordFormOpen
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(LucideIcons.lock, color: MPalette.gold),
                        const SizedBox(width: 12),
                        Text(
                            sync.hasPassword
                                ? 'Change password'
                                : 'Set a password',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                      ]),
                      const SizedBox(height: 8),
                      const Text(
                        'Every device signs in with email + password — '
                        'no emailed codes, no send limits.',
                        style: TextStyle(color: MPalette.inkSoft, height: 1.4),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _newPassword,
                        obscureText: !_showNewPassword,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: 'New password',
                          border: const OutlineInputBorder(),
                          isDense: true,
                          suffixIcon: _RevealButton(
                            shown: _showNewPassword,
                            onTap: () => setState(
                                () => _showNewPassword = !_showNewPassword),
                          ),
                        ),
                        onSubmitted: (_) => _setPassword(),
                      ),
                      if (_passwordError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _passwordError!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TextButton(
                            onPressed: () => setState(() {
                              _passwordFormOpen = false;
                              _passwordError = null;
                              _newPassword.clear();
                            }),
                            child: const Text('Cancel'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.tonal(
                            onPressed: _settingPassword ? null : _setPassword,
                            child: Text(_settingPassword
                                ? 'Saving…'
                                : 'Save password'),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              // Collapsed by default: once a password exists this is a
              // quiet "it's on" row, not a nagging empty form.
              : ListTile(
                  leading: Icon(
                    sync.hasPassword
                        ? LucideIcons.lockKeyhole
                        : LucideIcons.lock,
                    color: sync.hasPassword
                        ? MPalette.gold
                        : MPalette.inkSoft,
                  ),
                  title: Text(sync.hasPassword
                      ? 'Password sign-in is on'
                      : 'Password sign-in'),
                  subtitle: Text(sync.hasPassword
                      ? 'This account signs in with email + password.'
                      : 'Set a password once — no emailed codes, '
                          'no send limits.'),
                  trailing: TextButton(
                    onPressed: () =>
                        setState(() => _passwordFormOpen = true),
                    child: Text(sync.hasPassword ? 'Change' : 'Set it up'),
                  ),
                ),
        ),
        const SizedBox(height: 24),
        ExportCard(store: widget.store),
        const SizedBox(height: 32),
        OutlinedButton.icon(
          onPressed: () => sync.signOut(),
          icon: const Icon(LucideIcons.logOut),
          label: const Text('Sign out'),
        ),
        const SizedBox(height: 12),
        const Text(
          'Signing out keeps this device’s copy of your library.',
          textAlign: TextAlign.center,
          style: TextStyle(color: MPalette.inkSoft, fontSize: 12),
        ),
        const SizedBox(height: 24),
        const _BuildStamp(),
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

/// The eye toggle that reveals what you're typing into a password field.
/// Every sign-in surface we build carries one (Allysa, 2026-07-12: "there is
/// no option to view the password you're typing in. Every sign in system we
/// build should have that").
class _RevealButton extends StatelessWidget {
  const _RevealButton({required this.shown, required this.onTap});

  final bool shown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(shown ? LucideIcons.eyeOff : LucideIcons.eye, size: 20),
      color: MPalette.inkSoft,
      tooltip: shown ? 'Hide password' : 'Show password',
      onPressed: onTap,
    );
  }
}

/// Which bundle is this device actually running? On a pinned iOS app the
/// service worker can serve a stale build for a launch or two after a
/// deploy — a visible stamp turns "did the update reach your phone?" into
/// a ten-second question.
class _BuildStamp extends StatelessWidget {
  const _BuildStamp();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Marginalia · $kBuildStamp',
      textAlign: TextAlign.center,
      style: TextStyle(color: MPalette.inkSoft, fontSize: 11),
    );
  }
}
