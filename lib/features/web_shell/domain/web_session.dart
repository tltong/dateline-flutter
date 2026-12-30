import 'dart:convert';

/// Only the existing product screens are allowed inside the authenticated shell.
/// External checkout, arbitrary sites, login and safety-recipient links are not.
abstract final class WebShellPolicy {
  static const host = 'dateline-bb0ff.web.app';
  static final origin = Uri.https(host);
  static final bootstrap = Uri.https(host, '/native/session.html');
  static final discovery = Uri.https(
    host,
    '/features/dating/date_discovery/pages/discover/discover.html',
  );
  static Uri dateDetail(String dateId) => Uri.https(
    host,
    '/features/dating/date_lifecycle/pages/date/date.html',
    {'dateId': dateId},
  );
  static const loginPath =
      '/features/accounts/onboarding/pages/sign-in/sign-in.html';
  static const _pages = {
    '/features/accounts/profile_management/pages/profile/profile.html',
    '/features/accounts/profile_management/pages/delete-account/delete-account.html',
    '/features/accounts/profile_management/pages/favorites/favorites.html',
    '/features/accounts/profile_management/pages/favorite-profile/favorite-profile.html',
    '/features/safety/pages/blocked-contacts/blocked-contacts.html',
    '/features/dating/date_discovery/pages/host-profile/host-profile.html',
    '/features/dating/date_discovery/pages/discover/discover.html',
    '/features/dating/date_discovery/pages/date-preview/date-preview.html',
    '/features/safety/share_my_date/pages/dashboard/dashboard.html',
    '/features/dating/date_objects/pages/my-dates/my-dates.html',
    '/features/dating/date_objects/pages/create-date/create-date.html',
    '/features/dating/date_objects/pages/edit-date/edit-date.html',
    '/features/dating/date_lifecycle/pages/date/date.html',
    '/features/dating/date_lifecycle/pages/guest-profile/guest-profile.html',
    '/features/dating/date_lifecycle/pages/applications/applications.html',
    '/features/dating/date_lifecycle/pages/invitations/invitations.html',
    '/features/chat/pages/thread/thread.html',
    '/features/payments/token_wallet/pages/wallet/wallet.html',
    '/features/notifications/pages/inbox/inbox.html',
    '/features/safety/pages/block/block.html',
    '/features/safety/pages/admin/admin.html',
    '/privacy/photo-verification.html',
  };

  static Uri? trustedUri(String? value) {
    if (value == null) return null;
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host != host ||
        uri.port != 443 ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  static bool isBootstrap(String? url) =>
      trustedUri(url)?.toString() == bootstrap.toString();

  static bool isProductPage(String? url) {
    final uri = trustedUri(url);
    if (uri == null || !_pages.contains(uri.path)) return false;
    // In-app wallet access is read-only; payment-return links are not app routes.
    if (uri.path ==
            '/features/payments/token_wallet/pages/wallet/wallet.html' &&
        (uri.queryParameters.containsKey('checkout') ||
            uri.queryParameters.containsKey('orderId'))) {
      return false;
    }
    return true;
  }

  static bool isLogin(String? url) => trustedUri(url)?.path == loginPath;
  static bool isRoot(String? url) =>
      trustedUri(url)?.toString() == origin.replace(path: '/').toString();
}

final _challengePattern = RegExp(r'^[A-Za-z0-9_-]{43}$');
bool validChallenge(Object? value) {
  if (value is! String || !_challengePattern.hasMatch(value)) return false;
  try {
    final decoded = base64Url.decode('$value=');
    return decoded.length == 32 &&
        base64Url.encode(decoded).replaceAll('=', '') == value;
  } on FormatException {
    return false;
  }
}

class WebSessionGrant {
  const WebSessionGrant._(this.challenge, this.customToken, this.expiresAt);
  final String challenge;
  final String customToken;
  final int expiresAt;

  factory WebSessionGrant.fromResponse(
    Object? response, {
    required String expectedChallenge,
    required int nowMs,
  }) {
    if (response is! Map || response['version'] != 1) {
      throw const FormatException('Invalid handoff response.');
    }
    final result = response['result'];
    if (result is! Map) {
      throw const FormatException('Invalid handoff result.');
    }
    final challenge = result['challenge'];
    final token = result['customToken'];
    final expiresAt = result['expiresAt'];
    if (!validChallenge(challenge) ||
        challenge != expectedChallenge ||
        token is! String ||
        token.length > 8192 ||
        !RegExp(
          r'^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$',
        ).hasMatch(token) ||
        expiresAt is! num ||
        !expiresAt.isFinite ||
        expiresAt != expiresAt.toInt() ||
        expiresAt <= nowMs ||
        expiresAt > nowMs + 120000) {
      throw const FormatException('Invalid or expired handoff.');
    }
    return WebSessionGrant._(challenge as String, token, expiresAt.toInt());
  }

  // Only consumed by the trusted top-frame bootstrap. Never put it in a URL,
  // persistent storage, logs, diagnostics, or a displayed error.
  Map<String, Object> toBootstrapPayload() => {
    'challenge': challenge,
    'customToken': customToken,
    'expiresAt': expiresAt,
  };
}

enum BridgeEventType { challenge, ready, error, signedOut }

class BridgeEvent {
  const BridgeEvent._(this.type, {this.challenge, this.uid});
  final BridgeEventType type;
  final String? challenge;
  final String? uid;

  static BridgeEvent? parse(String message) {
    if (message.length > 1024) return null;
    try {
      final data = jsonDecode(message);
      if (data is! Map<String, dynamic>) return null;
      final type = data['type'];
      if (type == 'session-challenge' &&
          data.length == 2 &&
          validChallenge(data['challenge'])) {
        return BridgeEvent._(
          BridgeEventType.challenge,
          challenge: data['challenge'] as String,
        );
      }
      if (type == 'session-ready' &&
          data.length == 3 &&
          validChallenge(data['challenge']) &&
          data['uid'] is String &&
          (data['uid'] as String).isNotEmpty &&
          (data['uid'] as String).length <= 128) {
        return BridgeEvent._(
          BridgeEventType.ready,
          challenge: data['challenge'] as String,
          uid: data['uid'] as String,
        );
      }
      if (type == 'session-error' &&
          data.length <= 3 &&
          data.keys.every((k) => {'type', 'code', 'challenge'}.contains(k))) {
        return const BridgeEvent._(BridgeEventType.error);
      }
      if (type == 'signed-out' && data.length == 1) {
        return const BridgeEvent._(BridgeEventType.signedOut);
      }
    } on FormatException {
      // Ignore malformed/untrusted channel messages. Never log their contents.
    }
    return null;
  }
}

abstract interface class WebSessionIssuer {
  Future<WebSessionGrant> issue(String challenge);
}
