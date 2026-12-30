import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../utils/ui/brand_colors.dart';
import '../domain/auth_input.dart';
import '../domain/auth_service.dart';

enum _AuthMode { signIn, register, reset }

class AuthPage extends StatefulWidget {
  const AuthPage({super.key, required this.auth});

  final AuthService auth;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _AuthMode _mode = _AuthMode.signIn;
  bool _showPassword = false;
  bool _busy = false;
  String? _error;
  String? _notice;

  bool get _registering => _mode == _AuthMode.register;
  bool get _resetting => _mode == _AuthMode.reset;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _setMode(_AuthMode mode) {
    if (_busy || mode == _mode) return;
    final email = _email.text;
    _form.currentState?.reset();
    _email.text = email;
    // Keep the email typed by the user, never keep a password on mode change.
    _password.clear();
    setState(() {
      _mode = mode;
      _showPassword = false;
      _error = null;
      _notice = null;
    });
  }

  Future<void> _submit() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    final mode = _mode;
    final email = _email.text.trim();
    final password = _password.text;
    await _run(
      () async {
        switch (mode) {
          case _AuthMode.signIn:
            await widget.auth.signInWithEmail(email, password);
          case _AuthMode.register:
            await widget.auth.registerWithEmail(email, password);
          case _AuthMode.reset:
            await widget.auth.resetPassword(email);
        }
        if (mounted && mode != _AuthMode.reset) {
          TextInput.finishAutofillContext(shouldSave: true);
        }
      },
      notice: mode == _AuthMode.reset
          ? 'If an account exists for that email, you will receive a password reset link.'
          : null,
    );
  }

  Future<void> _google() {
    if (_busy) return Future<void>.value();
    return _run(widget.auth.signInWithGoogle);
  }

  Future<void> _run(Future<void> Function() operation, {String? notice}) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _showPassword = false;
      _error = null;
      _notice = null;
    });
    try {
      await operation();
      if (mounted && notice != null) setState(() => _notice = notice);
    } on AuthFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = const AuthFailure(AuthFailureKind.unknown).message,
        );
      }
    } finally {
      if (mounted) {
        _password.clear();
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BrandColors.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 760;
            return SingleChildScrollView(
              padding: EdgeInsets.all(wide ? 32 : 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1000),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Expanded(child: _BrandHero()),
                            const SizedBox(width: 24),
                            Expanded(child: _buildCard(context)),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const _BrandHero(compact: true),
                            const SizedBox(height: 18),
                            _buildCard(context),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCard(BuildContext context) {
    final body = Theme.of(context).textTheme;
    final title = _resetting
        ? 'Reset your password'
        : _registering
        ? 'Create your account'
        : 'Welcome back';
    final action = _resetting
        ? 'Send reset link'
        : _registering
        ? 'Create account'
        : 'Sign in';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: BrandColors.surface,
        border: Border.all(color: BrandColors.border),
        borderRadius: BorderRadius.circular(23),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0c501629),
            blurRadius: 24,
            offset: Offset(0, 9),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: AutofillGroup(
          onDisposeAction: AutofillContextAction.cancel,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_resetting) ...[
                  _modeSelector(),
                  const SizedBox(height: 22),
                ],
                Text(
                  title,
                  style: body.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: BrandColors.garnetDeep,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _resetting
                      ? 'Enter the email address you use for your account.'
                      : _registering
                      ? 'A real date starts with a real account.'
                      : 'Enter your details to continue.',
                  style: body.bodyMedium?.copyWith(color: BrandColors.muted),
                ),
                const SizedBox(height: 24),
                TextFormField(
                  key: const Key('auth-email'),
                  controller: _email,
                  enabled: !_busy,
                  autofillHints: const [AutofillHints.email],
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: _resetting
                      ? TextInputAction.done
                      : TextInputAction.next,
                  decoration: _inputDecoration(
                    'Email address',
                    hint: 'name@example.com',
                  ),
                  validator: AuthInput.validateEmail,
                  onFieldSubmitted: _resetting ? (_) => _submit() : null,
                ),
                if (!_resetting) ...[
                  const SizedBox(height: 16),
                  TextFormField(
                    key: const Key('auth-password'),
                    controller: _password,
                    enabled: !_busy,
                    obscureText: !_showPassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    autofillHints: [
                      _registering
                          ? AutofillHints.newPassword
                          : AutofillHints.password,
                    ],
                    textInputAction: TextInputAction.done,
                    decoration: _inputDecoration(
                      'Password',
                      suffix: IconButton(
                        tooltip: _showPassword
                            ? 'Hide password'
                            : 'Show password',
                        onPressed: _busy
                            ? null
                            : () => setState(() {
                                _showPassword = !_showPassword;
                              }),
                        icon: Icon(
                          _showPassword
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          color: BrandColors.muted,
                        ),
                      ),
                    ),
                    validator: (value) => AuthInput.validatePassword(
                      value,
                      registering: _registering,
                    ),
                    onFieldSubmitted: (_) => _submit(),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: body.bodyMedium?.copyWith(
                        color: BrandColors.error,
                      ),
                    ),
                  ),
                ],
                if (_notice != null) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _notice!,
                      style: body.bodyMedium?.copyWith(
                        color: BrandColors.success,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                FilledButton(
                  key: const Key('auth-submit'),
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: BrandColors.garnet,
                    foregroundColor: BrandColors.surface,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(action),
                ),
                if (_busy) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(
                    color: BrandColors.garnet,
                    backgroundColor: BrandColors.tint,
                    semanticsLabel: 'Authentication in progress',
                  ),
                ],
                if (_resetting)
                  TextButton(
                    key: const Key('auth-back-to-sign-in'),
                    onPressed: _busy ? null : () => _setMode(_AuthMode.signIn),
                    child: const Text('Back to sign in'),
                  )
                else ...[
                  if (!_registering)
                    TextButton(
                      key: const Key('auth-forgot-password'),
                      onPressed: _busy ? null : () => _setMode(_AuthMode.reset),
                      child: const Text('Forgot password?'),
                    ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Expanded(child: Divider(color: BrandColors.border)),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          'or',
                          style: TextStyle(color: BrandColors.muted),
                        ),
                      ),
                      Expanded(child: Divider(color: BrandColors.border)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('auth-google'),
                    onPressed: _busy ? null : _google,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: BrandColors.ink,
                      backgroundColor: BrandColors.surface,
                      side: const BorderSide(color: BrandColors.border),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Image.asset(
                          'assets/icons/google-sign-in.png',
                          width: 20,
                          height: 20,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: 10),
                        const Flexible(
                          child: Text(
                            'Continue with Google',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(
    String label, {
    String? hint,
    Widget? suffix,
  }) => InputDecoration(
    labelText: label,
    hintText: hint,
    suffixIcon: suffix,
    filled: true,
    fillColor: BrandColors.background,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: BrandColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: BrandColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: BrandColors.garnet, width: 2),
    ),
  );

  Widget _modeSelector() => DecoratedBox(
    decoration: BoxDecoration(
      color: BrandColors.background,
      border: Border.all(color: BrandColors.border),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          _modeButton(_AuthMode.signIn, 'Sign in', 'auth-mode-sign-in'),
          _modeButton(
            _AuthMode.register,
            'Create account',
            'auth-mode-register',
          ),
        ],
      ),
    ),
  );

  Widget _modeButton(_AuthMode mode, String label, String key) {
    final selected = mode == _mode;
    return Expanded(
      child: Semantics(
        selected: selected,
        child: TextButton(
          key: Key(key),
          onPressed: _busy ? null : () => _setMode(mode),
          style: TextButton.styleFrom(
            foregroundColor: selected ? BrandColors.garnet : BrandColors.muted,
            backgroundColor: selected
                ? BrandColors.tint
                : BrandColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          child: Text(label, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

class _BrandHero extends StatelessWidget {
  const _BrandHero({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(23),
      gradient: const LinearGradient(
        colors: [BrandColors.garnet, BrandColors.garnetDeep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
    ),
    child: Padding(
      padding: EdgeInsets.all(compact ? 20 : 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Seven for Two',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: BrandColors.champagne,
              fontWeight: FontWeight.w700,
            ),
          ),
          SizedBox(height: compact ? 10 : 38),
          Text(
            compact
                ? 'Real dates. Real times. Real places.'
                : 'Real dates.\nReal times.\nReal places.',
            style:
                (compact
                        ? Theme.of(context).textTheme.headlineSmall
                        : Theme.of(context).textTheme.displayMedium)
                    ?.copyWith(
                      color: BrandColors.surface,
                      height: 1.12,
                      fontWeight: FontWeight.w600,
                    ),
          ),
        ],
      ),
    ),
  );
}
