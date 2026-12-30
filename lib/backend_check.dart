import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

class BackendResult {
  const BackendResult({
    required this.registered,
    required this.complete,
    required this.displayName,
    required this.balance,
  });

  final bool registered;
  final bool complete;
  final String displayName;
  final int balance;

  factory BackendResult.fromResponses(Object? profile, Object? wallet) {
    if (profile is! Map || wallet is! Map ||
        profile['registered'] is! bool || profile['complete'] is! bool ||
        wallet['balance'] is! num ||
        !wallet['balance'].isFinite ||
        wallet['balance'] != wallet['balance'].toInt() ||
        wallet['balance'] < 0) {
      throw const FormatException('Unexpected backend response');
    }
    final draft = profile['draft'];
    final name = draft is Map ? draft['displayName'] : null;
    return BackendResult(
      registered: profile['registered'] as bool,
      complete: profile['complete'] as bool,
      displayName: name is String ? name : '',
      balance: (wallet['balance'] as num).toInt(),
    );
  }
}

abstract interface class BackendCheck {
  Future<BackendResult> run(String email, String password);
}

class FirebaseBackendCheck implements BackendCheck {
  @override
  Future<BackendResult> run(String email, String password) async {
    final auth = FirebaseAuth.instance;
    final functions = FirebaseFunctions.instanceFor(region: 'asia-southeast1');
    // The temporary diagnostic reads only the supplied account's own records.
    // It never registers an account, changes a profile, or modifies a wallet.
    await auth.signOut();
    try {
      await auth.signInWithEmailAndPassword(email: email, password: password);
      final responses = await Future.wait([
        functions.httpsCallable('getMyOnboarding').call(<String, dynamic>{}),
        functions.httpsCallable('getMyTokenWallet').call(<String, dynamic>{}),
      ]);
      return BackendResult.fromResponses(responses[0].data, responses[1].data);
    } finally {
      await auth.signOut();
    }
  }
}

class BackendCheckPage extends StatefulWidget {
  const BackendCheckPage({super.key, required this.check});

  final BackendCheck check;

  @override
  State<BackendCheckPage> createState() => _BackendCheckPageState();
}

class _BackendCheckPageState extends State<BackendCheckPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  BackendResult? _result;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_busy || !_form.currentState!.validate()) return;
    final email = _email.text.trim();
    final password = _password.text;
    _password.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _result = null;
      _error = null;
    });
    try {
      final result = await widget.check.run(email, password);
      if (mounted) setState(() => _result = result);
    } on FirebaseAuthException {
      if (mounted) {
        setState(() => _error = 'Sign-in failed. Check your existing Dateline account.');
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        setState(() => _error = 'Backend request failed (${error.code}). Try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not complete the check. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(title: const Text('Dateline backend check')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Sign in with an existing Dateline email and password to check your own profile and token balance. No data is changed.'),
                    const SizedBox(height: 20),
                    TextFormField(
                      controller: _email,
                      enabled: !_busy,
                      decoration: const InputDecoration(labelText: 'Email'),
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      validator: (value) => value == null || !value.contains('@') ? 'Enter your email.' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      enabled: !_busy,
                      obscureText: true,
                      autocorrect: false,
                      enableSuggestions: false,
                      decoration: const InputDecoration(labelText: 'Password'),
                      validator: (value) => value == null || value.isEmpty ? 'Enter your password.' : null,
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _run,
                      child: Text(_busy ? 'Checking…' : 'Check backend'),
                    ),
                    if (_busy) const LinearProgressIndicator(),
                    if (_error != null) ...[
                      const SizedBox(height: 16),
                      Text(_error!),
                    ],
                    if (result != null) ...[
                      const SizedBox(height: 24),
                      const Text('Backend connection successful'),
                      Text(result.registered
                        ? 'Profile: ${result.complete ? 'Complete' : 'Incomplete'}'
                        : 'No Dateline profile found for this account'),
                      if (result.displayName.isNotEmpty) Text('Display name: ${result.displayName}'),
                      Text('Token balance: ${result.balance}'),
                      TextButton(
                        onPressed: () => setState(() => _result = null),
                        child: const Text('Clear results'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
