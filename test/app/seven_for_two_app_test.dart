import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/app/seven_for_two_app.dart';
import 'package:sevenfortwo/features/auth/auth_module.dart';
import 'package:sevenfortwo/features/web_shell/domain/web_session.dart';

class FakeAuth implements AuthService {
  final _changes = StreamController<AuthSession?>.broadcast();
  AuthSession? _current;
  @override
  AuthSession? get currentSession => _current;
  @override
  Stream<AuthSession?> get sessionChanges => _changes.stream;
  @override
  Future<void> signInWithEmail(String email, String password) async {
    _current = AuthSession(uid: 'fake-user', email: email);
    _changes.add(_current);
  }

  @override
  Future<void> registerWithEmail(String email, String password) =>
      signInWithEmail(email, password);
  @override
  Future<void> resetPassword(String email) async {}
  @override
  Future<void> signInWithGoogle() =>
      signInWithEmail('fake@example.invalid', 'unused');
  @override
  Future<void> signOut() async {
    _current = null;
    _changes.add(null);
  }

  Future<void> close() => _changes.close();
}

class UnusedIssuer implements WebSessionIssuer {
  @override
  Future<WebSessionGrant> issue(String challenge) =>
      throw StateError('No real credential or platform access in this test');
}

void main() {
  testWidgets(
    'native session selects the shell and logout returns to native auth',
    (tester) async {
      final auth = FakeAuth();
      await tester.pumpWidget(
        SevenForTwoApp(
          auth: auth,
          issuer: UnusedIssuer(),
          signedInBuilder: (session, signOut) => Scaffold(
            body: Column(
              children: [
                Text('Shell for ${session.uid}'),
                TextButton(
                  onPressed: signOut,
                  child: const Text('Shell logout'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      expect(find.text('Shell for fake-user'), findsNothing);
      await auth.signInWithEmail('fake@example.invalid', 'test-password');
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsNothing);
      expect(find.text('Shell for fake-user'), findsOneWidget);
      await tester.tap(find.text('Shell logout'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      expect(find.text('Shell for fake-user'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await auth.close();
    },
  );
}
