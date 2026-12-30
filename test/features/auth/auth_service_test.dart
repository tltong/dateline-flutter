import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sevenfortwo/features/auth/auth_module.dart';
import 'package:sevenfortwo/features/auth/domain/auth_input.dart';
import 'package:sevenfortwo/utils/firebase/firebase_auth_gateway.dart';

class _FakeUser implements User {
  _FakeUser(this.uid, this.email);

  @override
  final String uid;
  @override
  final String? email;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeGateway implements FirebaseAuthGateway {
  final events = StreamController<User?>.broadcast();
  Object? failure;
  String? operation;
  String? email;
  String? password;

  @override
  User? currentUser;
  @override
  Stream<User?> get authStateChanges => events.stream;

  Future<void> _call(String name, [String? email, String? password]) async {
    operation = name;
    this.email = email;
    this.password = password;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _call('signIn', email, password);

  @override
  Future<void> registerWithEmail(String email, String password) =>
      _call('register', email, password);

  @override
  Future<void> resetPassword(String email) => _call('reset', email);

  @override
  Future<void> signInWithGoogle() => _call('google');

  @override
  Future<void> signOut() => _call('signOut');
}

void main() {
  group('AuthInput', () {
    test('validates email and preserves existing-account password policy', () {
      expect(AuthInput.validateEmail('  test@example.invalid  '), isNull);
      expect(AuthInput.validateEmail('not-an-email'), isNotNull);
      expect(AuthInput.validateEmail(''), isNotNull);
      expect(AuthInput.validatePassword('1', registering: false), isNull);
      expect(AuthInput.validatePassword('12345', registering: true), isNotNull);
      expect(AuthInput.validatePassword('123456', registering: true), isNull);
      expect(AuthInput.validatePassword('', registering: false), isNotNull);
    });
  });

  group('FirebaseAuthService', () {
    late _FakeGateway gateway;
    late FirebaseAuthService service;
    setUp(() {
      gateway = _FakeGateway();
      service = FirebaseAuthService(gateway: gateway);
    });
    tearDown(() => gateway.events.close());

    test(
      'trims email without transforming password; delegates operations',
      () async {
        await service.signInWithEmail('  test@example.invalid ', ' Abc123 ');
        expect(gateway.operation, 'signIn');
        expect(gateway.email, 'test@example.invalid');
        expect(gateway.password, ' Abc123 ');
        await service.registerWithEmail('test@example.invalid', 'abc123');
        expect(gateway.operation, 'register');
        await service.resetPassword(' test@example.invalid ');
        expect(gateway.operation, 'reset');
        expect(gateway.email, 'test@example.invalid');
        await service.signInWithGoogle();
        expect(gateway.operation, 'google');
        await service.signOut();
        expect(gateway.operation, 'signOut');
      },
    );

    test(
      'maps session identities and sign-out events, without tokens',
      () async {
        expect(service.currentSession, isNull);
        final received = <AuthSession?>[];
        final subscription = service.sessionChanges.listen(received.add);
        gateway.currentUser = _FakeUser(
          'synthetic-uid',
          'test@example.invalid',
        );
        gateway.events.add(gateway.currentUser);
        expect(service.currentSession?.uid, 'synthetic-uid');
        expect(service.currentSession?.email, 'test@example.invalid');
        gateway.currentUser = null;
        gateway.events.add(null);
        await Future<void>.delayed(Duration.zero);
        expect(received.length, 2);
        expect(received.first?.uid, 'synthetic-uid');
        expect(received.last, isNull);
        await subscription.cancel();
      },
    );

    test('never returns raw Firebase errors to presentation', () async {
      gateway.failure = FirebaseAuthException(
        code: 'wrong-password',
        message: 'private diagnostic details',
      );
      await expectLater(
        service.signInWithEmail('test@example.invalid', 'wrong'),
        throwsA(
          isA<AuthFailure>()
              .having(
                (error) => error.kind,
                'kind',
                AuthFailureKind.invalidCredentials,
              )
              .having(
                (error) => error.message,
                'message',
                isNot(contains('private diagnostic')),
              ),
        ),
      );
    });

    test('reset does not reveal whether an address exists', () async {
      gateway.failure = FirebaseAuthException(code: 'user-not-found');
      await service.resetPassword('test@example.invalid');
      gateway.failure = FirebaseAuthException(code: 'network-request-failed');
      await expectLater(
        service.resetPassword('test@example.invalid'),
        throwsA(
          isA<AuthFailure>().having(
            (error) => error.kind,
            'kind',
            AuthFailureKind.network,
          ),
        ),
      );
    });

    test(
      'native Google cancellation is reported in friendly language',
      () async {
        gateway.failure = const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
        );
        await expectLater(
          service.signInWithGoogle(),
          throwsA(
            isA<AuthFailure>().having(
              (error) => error.kind,
              'kind',
              AuthFailureKind.googleNotCompleted,
            ),
          ),
        );
      },
    );
  });
}
