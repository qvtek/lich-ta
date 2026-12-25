import 'package:material_ui/material_ui.dart';

import '../calendar/day_text.dart';
import '../data/database.dart';
import '../data/days.dart';
import '../l10n/app_localizations.dart';
import '../look/look.dart';
import '../look/look_widgets.dart';
import 'sync_client.dart';
import 'sync_scope.dart';
import 'sync_service.dart';

String _problemText(L10n l10n, SyncProblem problem) => switch (problem) {
  SyncProblem.offline => l10n.problemOffline,
  SyncProblem.badAddress => l10n.problemBadAddress,
  SyncProblem.insecureAddress => l10n.problemInsecure,
  SyncProblem.notServer => l10n.problemNotServer,
  SyncProblem.newerServer => l10n.problemNewerServer,
  SyncProblem.wrongLogin => l10n.problemWrongLogin,
  SyncProblem.tooManyTries => l10n.problemTooManyTries,
  SyncProblem.badPassword => l10n.problemBadPassword,
  SyncProblem.signedOut => l10n.problemSignedOut,
  SyncProblem.server => l10n.problemServer,
};

/// Câu báo lỗi của [work], null nếu xong xuôi.
Future<String?> _attempt(
  L10n l10n,
  Future<void> Function() work, {
  bool signedIn = false,
}) async {
  try {
    await work();
    return null;
  } on SyncFailure catch (failure) {
    if (signedIn && failure.problem == SyncProblem.wrongLogin) {
      return l10n.problemWrongPassword;
    }
    return _problemText(l10n, failure.problem);
  } catch (error, stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
    return l10n.problemServer;
  }
}

String _timeText(L10n l10n, DateTime time) {
  final now = DateTime.now();
  final minutes = now.difference(time).inMinutes;
  if (minutes < 1) return l10n.justNow;
  if (minutes < 60) return l10n.minutesAgo(minutes);
  final local = time.toLocal();
  return dayOf(local) == dayOf(now)
      ? l10n.syncTimeToday(l10n.timeText(local))
      : l10n.syncTimeOther(l10n.timeText(local), l10n.shortDateText(local));
}

/// Dòng "Đồng bộ nhiều máy" trong Cài đặt.
class SyncTile extends StatelessWidget {
  const SyncTile({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final sync = SyncScope.of(context);
    return ListTile(
      title: Text(l10n.syncTitle),
      subtitle: Text(
        sync.account == null
            ? l10n.syncOff
            : _Status.of(l10n, sync, LookStyle.of(context)).title,
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const SyncScreen()),
      ),
    );
  }
}

class SyncScreen extends StatelessWidget {
  const SyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = SyncScope.of(context);
    final account = sync.account;
    return LookBackdrop(
      child: Scaffold(
        appBar: AppBar(title: Text(L10n.of(context).sync)),
        body: SafeArea(
          child: account == null
              ? const _SignIn()
              : _Account(sync: sync, account: account),
        ),
      ),
    );
  }
}

/// Ô nhập mật khẩu, có nút xem.
class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    required this.label,
    this.hint,
    this.validator,
    this.autofillHints = const [AutofillHints.password],
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? Function(String? value)? validator;
  final List<String> autofillHints;
  final VoidCallback? onSubmitted;

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return TextFormField(
      controller: widget.controller,
      obscureText: _hidden,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: widget.autofillHints,
      textInputAction: widget.onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      validator: widget.validator ?? (value) => _required(l10n, value),
      decoration: _decoration(context, widget.label).copyWith(
        helperText: widget.hint,
        suffixIcon: IconButton(
          tooltip: _hidden ? l10n.showPassword : l10n.hidePassword,
          icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}

String? _required(L10n l10n, String? value) =>
    (value ?? '').trim().isEmpty ? l10n.fieldRequired : null;

InputDecoration _decoration(BuildContext context, String label) =>
    InputDecoration(
      labelText: label,
      filled: true,
      fillColor: LookStyle.of(context).card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      errorMaxLines: 3,
    );

class _SignIn extends StatefulWidget {
  const _SignIn();

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _form = GlobalKey<FormState>();
  late final _last = SyncScope.read(context).lastAccount;
  late final _server = TextEditingController(
    text: _last?.server.replaceFirst('https://', ''),
  );
  late final _name = TextEditingController(text: _last?.username);
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _server.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await _attempt(
      L10n.of(context),
      () =>
          SyncScope.read(context)
              .signIn(_server.text, _name.text, _password.text),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final note = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: style.muted);
    return Form(
      key: _form,
      child: AutofillGroup(
        // Không dùng ListView: ô cuộn khuất bị gỡ đi thì không được kiểm tra.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.syncLead, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 20),
              TextFormField(
                controller: _server,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                validator: (value) => _required(l10n, value),
                decoration: _decoration(
                  context,
                  l10n.syncServer,
                ).copyWith(hintText: l10n.syncServerHint),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _name,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                autofillHints: const [AutofillHints.username],
                validator: (value) => _required(l10n, value),
                decoration: _decoration(context, l10n.syncName),
              ),
              const SizedBox(height: 14),
              _PasswordField(
                controller: _password,
                label: l10n.syncPassword,
                onSubmitted: _submit,
              ),
              const SizedBox(height: 16),
              if (_error case final error?) ...[
                _ErrorText(error),
                const SizedBox(height: 12),
              ],
              _MainButton(label: l10n.signIn, busy: _busy, onPressed: _submit),
              const SizedBox(height: 16),
              Text(l10n.syncMerge, style: note),
              const SizedBox(height: 10),
              Text(l10n.syncTrust, style: note),
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium
          ?.copyWith(color: LookStyle.of(context).sunday),
    ),
  );
}

class _MainButton extends StatelessWidget {
  const _MainButton({
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final style = LookStyle.of(context);
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: style.button,
        foregroundColor: style.onButton,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 28),
      ),
      onPressed: busy ? null : onPressed,
      child: busy
          ? SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: style.accent,
              ),
            )
          : Text(label),
    );
  }
}

/// Tình trạng đồng bộ, dùng chung cho thẻ lớn và dòng trong Cài đặt.
class _Status {
  const _Status(
    this.title,
    this.body,
    this.icon,
    this.color, {
    this.signIn = false,
    this.failed = false,
  });

  factory _Status.of(L10n l10n, SyncService sync, LookStyle style) {
    final last = sync.account?.lastSyncAt;
    final waiting = [
      if (sync.pending > 0) l10n.syncPending(sync.pending),
      l10n.syncOfflineBody,
    ].join(' ');
    if (sync.isSyncing && sync.problem == null) {
      return _Status(l10n.syncing, '', Icons.sync, style.accent);
    }
    return switch (sync.problem) {
      null when last == null => _Status(
        l10n.syncWaiting,
        '',
        Icons.sync,
        style.accent,
      ),
      null => _Status(
        l10n.syncDone,
        _timeText(l10n, last!),
        Icons.check,
        // Xanh lá ở mọi giao diện, sáng hơn khi nền tối.
        ThemeData.estimateBrightnessForColor(style.text) == Brightness.light
            ? const Color(0xFF7FD3B0)
            : const Color(0xFF1B7A5A),
      ),
      SyncProblem.offline => _Status(
        l10n.syncOffline,
        waiting,
        Icons.priority_high,
        style.lunarMark,
        failed: true,
      ),
      SyncProblem.signedOut => _Status(
        l10n.syncSignedOut,
        l10n.syncSignedOutBody,
        Icons.priority_high,
        style.lunarMark,
        signIn: true,
        failed: true,
      ),
      _ => _Status(
        l10n.syncServerError,
        l10n.syncServerErrorBody,
        Icons.priority_high,
        style.lunarMark,
        failed: true,
      ),
    };
  }

  final String title;
  final String body;
  final IconData icon;
  final Color color;
  final bool signIn;
  final bool failed;
}

class _Account extends StatelessWidget {
  const _Account({required this.sync, required this.account});

  final SyncService sync;
  final SyncAccount account;

  Future<void> _signOut(BuildContext context) async {
    final l10n = L10n.of(context);
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signOutConfirm),
        content: Text(
          [
            if (sync.pending > 0) l10n.syncUnsent(sync.pending),
            l10n.signOutBody,
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.signOut),
          ),
        ],
      ),
    );
    if (agreed ?? false) await sync.signOut();
  }

  Future<void> _dialog(BuildContext context, _PasswordDialog dialog) async {
    final messenger = ScaffoldMessenger.of(context);
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => dialog,
    );
    if (done ?? false) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(dialog.done)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final style = LookStyle.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: style.muted, fontSize: 15);
    final status = _Status.of(l10n, sync, style);
    final last = account.lastSyncAt;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        LookPanel(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Column(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: status.color, width: 3),
                  ),
                  child: Icon(status.icon, size: 32, color: status.color),
                ),
                const SizedBox(height: 12),
                Text(
                  status.title,
                  textAlign: TextAlign.center,
                  style: text.titleLarge?.copyWith(fontSize: 21),
                ),
                if (status.body.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(status.body, textAlign: TextAlign.center, style: muted),
                ],
                if (sync.tooLong > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.syncTooLong(sync.tooLong),
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                ],
                const SizedBox(height: 18),
                if (status.signIn)
                  _MainButton(label: l10n.signInAgain, onPressed: sync.signOut)
                else
                  _MainButton(
                    label: status.failed ? l10n.tryAgain : l10n.syncNow,
                    busy: sync.isSyncing,
                    onPressed: sync.sync,
                  ),
                if (status.failed && last != null) ...[
                  const SizedBox(height: 14),
                  Text(
                    l10n.syncLast(_timeText(l10n, last)),
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(
                      color: style.muted,
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        LookPanel(
          child: Column(
            children: [
              ListTile(
                title: Text(l10n.account),
                subtitle: Text(account.username),
              ),
              const Divider(height: 1),
              ListTile(
                title: Text(l10n.server),
                subtitle: Text(account.server.replaceFirst('https://', '')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        LookPanel(
          child: Column(
            children: [
              ListTile(
                title: Text(l10n.changePassword),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _dialog(
                  context,
                  _PasswordDialog(
                    title: l10n.changePassword,
                    action: l10n.changePassword,
                    done: l10n.passwordChanged,
                    asksNew: true,
                    submit: sync.changePassword,
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                title: Text(l10n.signOut),
                subtitle: Text(l10n.signOutHint),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _signOut(context),
              ),
              const Divider(height: 1),
              ListTile(
                title: Text(
                  l10n.deleteAccount,
                  style: TextStyle(color: style.sunday),
                ),
                subtitle: Text(l10n.deleteAccountHint),
                onTap: () => _dialog(
                  context,
                  _PasswordDialog(
                    title: l10n.deleteAccount,
                    body: l10n.deleteAccountBody,
                    action: l10n.delete,
                    done: l10n.accountDeleted,
                    submit: (password, _) => sync.deleteAccount(password),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Hỏi mật khẩu rồi làm [submit]; sai thì báo ngay trong hộp.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.action,
    required this.done,
    required this.submit,
    this.body,
    this.asksNew = false,
  });

  final String title;
  final String? body;
  final String action;
  final String done;
  final bool asksNew;
  final Future<void> Function(String password, String newPassword) submit;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _next.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await _attempt(
      L10n.of(context),
      () => widget.submit(_password.text, _next.text),
      signedIn: true,
    );
    if (!mounted) return;
    if (error == null) return Navigator.pop(context, true);
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.body case final body?) ...[
              Text(body),
              const SizedBox(height: 16),
            ],
            _PasswordField(
              controller: _password,
              label: widget.asksNew ? l10n.currentPassword : l10n.syncPassword,
              onSubmitted: widget.asksNew ? null : _submit,
            ),
            if (widget.asksNew) ...[
              const SizedBox(height: 14),
              _PasswordField(
                controller: _next,
                label: l10n.newPassword,
                hint: l10n.newPasswordHint,
                autofillHints: const [AutofillHints.newPassword],
                validator: (value) =>
                    (value ?? '').length < 8 ? l10n.problemBadPassword : null,
                onSubmitted: _submit,
              ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              _ErrorText(error),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(widget.action),
        ),
      ],
    );
  }
}
