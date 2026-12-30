import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../utils/firebase/firebase_auth_gateway.dart';
import '../domain/auth_service.dart';

class FirebaseAuthService implements AuthService {
  FirebaseAuthService({FirebaseAuthGateway? gateway})
    : _gateway = gateway ?? FirebaseAuthGateway();

  final FirebaseAuthGateway _gateway;

  @override
  AuthSession? get currentSession => _session(_gateway.currentUser);

  @override
  Stream<AuthSession?> get sessionChanges =>
      _gateway.authStateChanges.map(_session).handleError((Object _) {
        throw const AuthFailure(AuthFailureKind.unknown);
      });

  AuthSession? _session(User? user) =>
      user == null ? null : AuthSession(uid: user.uid, email: user.email);

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _run(() => _gateway.signInWithEmail(email.trim(), password));

  @override
  Future<void> registerWithEmail(String email, String password) =>
      _run(() => _gateway.registerWithEmail(email.trim(), password));

  @override
  Future<void> resetPassword(String email) async {
    try {
      await _gateway.resetPassword(email.trim());
    } on FirebaseAuthException catch (error) {
      // The reset response must not disclose whether an address is registered.
      if (error.code == 'user-not-found') return;
      throw AuthFailure(_firebaseFailure(error.code));
    } catch (_) {
      throw const AuthFailure(AuthFailureKind.unknown);
    }
  }

  @override
  Future<void> signInWithGoogle() => _run(_gateway.signInWithGoogle);

  @override
  Future<void> signOut() => _run(_gateway.signOut);

  Future<void> _run(Future<void> Function() operation) async {
    try {
      await operation();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(_firebaseFailure(error.code));
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure(AuthFailureKind.googleNotCompleted);
      }
      throw const AuthFailure(AuthFailureKind.unavailable);
    } on UnsupportedError {
      throw const AuthFailure(AuthFailureKind.unavailable);
    } catch (_) {
      throw const AuthFailure(AuthFailureKind.unknown);
    }
  }
}

AuthFailureKind _firebaseFailure(String code) => switch (code) {
  'invalid-credential' ||
  'invalid-login-credentials' ||
  'wrong-password' ||
  'user-not-found' ||
  'user-disabled' => AuthFailureKind.invalidCredentials,
  'invalid-email' => AuthFailureKind.invalidEmail,
  'weak-password' => AuthFailureKind.weakPassword,
  'email-already-in-use' ||
  'account-exists-with-different-credential' ||
  'credential-already-in-use' => AuthFailureKind.registrationUnavailable,
  'network-request-failed' => AuthFailureKind.network,
  'too-many-requests' => AuthFailureKind.rateLimited,
  'operation-not-allowed' => AuthFailureKind.unavailable,
  _ => AuthFailureKind.unknown,
};
