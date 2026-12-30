import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/features/web_shell/application/session_handshake.dart';
import 'package:sevenfortwo/features/web_shell/domain/web_session.dart';
import 'package:sevenfortwo/features/web_shell/infrastructure/firebase_web_session_issuer.dart';
import 'package:sevenfortwo/utils/firebase/callable_gateway.dart';

final challenge = base64Url.encode(List<int>.filled(32, 1)).replaceAll('=', '');
final otherChallenge = base64Url
    .encode(List<int>.filled(32, 2))
    .replaceAll('=', '');

Map<String, Object> response(String c, {int expires = 91000}) => {
  'version': 1,
  'result': {
    'challenge': c,
    'customToken': 'abc.def.ghi',
    'expiresAt': expires,
  },
};

class FakeGateway implements CallableGateway {
  String? name;
  Map<String, Object?>? data;
  @override
  Future<Object?> call(String name, Map<String, Object?> data) async {
    this.name = name;
    this.data = data;
    return response(challenge);
  }
}

void main() {
  test(
    'bootstrap requires exact trusted origin, path, no query or fragment',
    () {
      expect(
        WebShellPolicy.isBootstrap(WebShellPolicy.bootstrap.toString()),
        isTrue,
      );
      for (final url in [
        'http://dateline-bb0ff.web.app/native/session.html',
        'https://dateline-bb0ff.web.app.evil.invalid/native/session.html',
        'https://dateline-bb0ff.web.app@evil.invalid/native/session.html',
        'https://user@\\dateline-bb0ff.web.app/native/session.html',
        'https://dateline-bb0ff.web.app:8443/native/session.html',
        'https://dateline-bb0ff.web.app/native/session.html?fake=1',
        'https://dateline-bb0ff.web.app/native/session.html#fake',
        'https://dateline-bb0ff.web.app/native/other.html',
      ]) {
        expect(WebShellPolicy.isBootstrap(url), isFalse, reason: url);
      }
    },
  );

  test('product pages allowed, external payments and unapproved paths blocked', () {
    expect(
      WebShellPolicy.isProductPage(WebShellPolicy.discovery.toString()),
      isTrue,
    );
    expect(
      WebShellPolicy.isProductPage(
        'https://dateline-bb0ff.web.app/features/dating/date_lifecycle/pages/date/date.html?dateId=test',
      ),
      isTrue,
    );
    for (final url in [
      'https://checkout.stripe.com/c/pay/test',
      'https://dateline-bb0ff.web.app/features/payments/token_wallet/pages/wallet/wallet.html?checkout=success',
      'https://dateline-bb0ff.web.app/share/#test',
      'javascript:alert(1)',
      'file:///data/local/test',
      'https://dateline-bb0ff.web.app/diagnostics.html',
    ]) {
      expect(WebShellPolicy.isProductPage(url), isFalse);
    }
  });

  test('grant validation rejects malformed, mismatched and expired values', () {
    final grant = WebSessionGrant.fromResponse(
      response(challenge),
      expectedChallenge: challenge,
      nowMs: 1000,
    );
    expect(grant.challenge, challenge);
    for (final bad in [
      null,
      {},
      response(otherChallenge),
      response(challenge, expires: 999),
      response(challenge, expires: 200000),
    ]) {
      expect(
        () => WebSessionGrant.fromResponse(
          bad,
          expectedChallenge: challenge,
          nowMs: 1000,
        ),
        throwsFormatException,
      );
    }
  });

  test(
    'only a matching UID and fresh challenge become ready, exactly once',
    () {
      final h = SessionHandshake('test-user');
      BridgeEvent ready(String uid, String c) => BridgeEvent.parse(
        jsonEncode({'type': 'session-ready', 'uid': uid, 'challenge': c}),
      )!;
      expect(h.ready(ready('test-user', challenge)), isFalse);
      expect(h.begin(challenge), isTrue);
      expect(h.begin(otherChallenge), isFalse);
      expect(h.ready(ready('test-user', challenge)), isFalse);
      expect(h.markIssued(challenge), isTrue);
      expect(h.ready(ready('other-user', challenge)), isFalse);
      expect(h.ready(ready('test-user', otherChallenge)), isFalse);
      expect(h.ready(ready('test-user', challenge)), isTrue);
      expect(h.ready(ready('test-user', challenge)), isFalse);
    },
  );

  test('malformed or overlong bridge messages fail closed', () {
    expect(BridgeEvent.parse('not json'), isNull);
    expect(
      BridgeEvent.parse('{"type":"session-challenge","challenge":"bad"}'),
      isNull,
    );
    expect(
      BridgeEvent.parse(
        jsonEncode({
          'type': 'session-challenge',
          'challenge': challenge,
          'extra': true,
        }),
      ),
      isNull,
    );
    expect(
      BridgeEvent.parse('{"type":"signed-out"}')!.type,
      BridgeEventType.signedOut,
    );
  });

  test(
    'trusted callable passes only challenge; validates the response',
    () async {
      final gateway = FakeGateway();
      final issuer = FirebaseWebSessionIssuer(
        gateway,
        clock: () => DateTime.fromMillisecondsSinceEpoch(1000),
      );
      await issuer.issue(challenge);
      expect(gateway.name, 'datelineApi');
      expect(gateway.data, {
        'version': 1,
        'operation': 'nativeSession.issue',
        'payload': {'challenge': challenge},
      });
      await expectLater(issuer.issue('bad'), throwsFormatException);
    },
  );
}
