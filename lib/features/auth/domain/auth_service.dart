/// Identity only. Credentials and tokens stay with Firebase Authentication.
class AuthSession {
  const AuthSession({required this.uid, this.email});

  final String uid;
  final String? email;
}

/// The feature's contract; presentation code never uses provider APIs.
abstract interface class AuthService {
  Stream<AuthSession?> get sessionChanges;
  AuthSession? get currentSession;

  Future<void> signInWithEmail(String email, String password);
  Future<void> registerWithEmail(String email, String password);
  Future<void> resetPassword(String email);
  Future<void> signInWithGoogle();
  Future<void> signOut();
}

enum AuthFailureKind {
  invalidCredentials,
  invalidEmail,
  weakPassword,
  registrationUnavailable,
  network,
  rateLimited,
  unavailable,
  googleNotCompleted,
  unknown,
}

/// Deliberately excludes provider exception messages, emails and identifiers.
class AuthFailure implements Exception {
  const AuthFailure(this.kind);

  final AuthFailureKind kind;

  String get message => switch (kind) {
    AuthFailureKind.invalidCredentials =>
      'Unable to sign in. Check your email and password.',
    AuthFailureKind.invalidEmail => 'Enter a valid email address.',
    AuthFailureKind.weakPassword => 'Choose a stronger password and try again.',
    AuthFailureKind.registrationUnavailable =>
      'Unable to create your account. If you already have an account, try signing in or resetting your password.',
    AuthFailureKind.network => 'Check your internet connection and try again.',
    AuthFailureKind.rateLimited =>
      'Too many attempts. Wait a moment before trying again.',
    AuthFailureKind.unavailable =>
      'This sign-in option is temporarily unavailable. Please try again.',
    AuthFailureKind.googleNotCompleted =>
      'Google sign-in was not completed. Try again or use email.',
    AuthFailureKind.unknown => 'Something went wrong. Please try again.',
  };
}
