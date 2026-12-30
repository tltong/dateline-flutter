import '../../../utils/firebase/callable_gateway.dart';
import '../domain/web_session.dart';

class FirebaseWebSessionIssuer implements WebSessionIssuer {
  FirebaseWebSessionIssuer(this.gateway, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final CallableGateway gateway;
  final DateTime Function() _clock;

  @override
  Future<WebSessionGrant> issue(String challenge) async {
    if (!validChallenge(challenge)) {
      throw const FormatException('Invalid handoff challenge.');
    }
    final result = await gateway.call('datelineApi', {
      'version': 1,
      'operation': 'nativeSession.issue',
      'payload': {'challenge': challenge},
    });
    return WebSessionGrant.fromResponse(
      result,
      expectedChallenge: challenge,
      nowMs: _clock().millisecondsSinceEpoch,
    );
  }
}
