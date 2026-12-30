/// Local usability checks. Firebase continues to own authentication policy.
abstract final class AuthInput {
  static String? validateEmail(String? input) {
    final email = input?.trim() ?? '';
    if (email.isEmpty) return 'Enter your email address.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? validatePassword(String? input, {required bool registering}) {
    final password = input ?? '';
    if (password.isEmpty) return 'Enter your password.';
    if (registering && password.length < 6) {
      return 'Use at least 6 characters.';
    }
    return null;
  }
}
