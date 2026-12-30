import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Reusable device-side provider adapter. No business logic or token storage.
class FirebaseAuthGateway {
  FirebaseAuthGateway({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;
  static final GoogleSignIn _google = GoogleSignIn.instance;

  // Google Sign-In 7.x uses a singleton and requires one initialization.
  // Android obtains the OAuth client from the generated Firebase configuration.
  static Future<void>? _googleInitialization;

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<void> signInWithEmail(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> registerWithEmail(String email, String password) async {
    await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email);

  Future<void> _initializeGoogle() async {
    final initialization = _googleInitialization ??= _google.initialize();
    try {
      await initialization;
    } catch (_) {
      // Do not retain a failed initialization future across retry attempts.
      if (identical(initialization, _googleInitialization)) {
        _googleInitialization = null;
      }
      rethrow;
    }
  }

  Future<void> signInWithGoogle() async {
    await _initializeGoogle();
    if (!_google.supportsAuthenticate()) {
      throw UnsupportedError('Native Google authentication unavailable');
    }
    final account = await _google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Google authentication did not return an ID token');
    }
    // This is exchanged directly with the native Firebase SDK. Never send it
    // to the WebView, log it, or persist it in application-owned storage.
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );
  }

  Future<void> signOut() async {
    final usedGoogle =
        _auth.currentUser?.providerData.any(
          (provider) => provider.providerId == 'google.com',
        ) ??
        false;

    // End the Firebase session first. A native Google cleanup error must not
    // keep the Firebase user signed in.
    await _auth.signOut();
    if (usedGoogle || _googleInitialization != null) {
      await _initializeGoogle();
      await _google.signOut();
    }
  }
}
