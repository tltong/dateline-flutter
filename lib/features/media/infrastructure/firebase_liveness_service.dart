import '../../../utils/firebase/callable_gateway.dart';
import '../../../utils/platform/liveness_camera.dart';
import '../domain/liveness.dart';

class FirebaseLivenessService implements LivenessService {
  FirebaseLivenessService(
    this._gateway,
    this._camera, {
    Future<void> Function(Duration)? wait,
    DateTime Function()? now,
  }) : _wait = wait ?? Future<void>.delayed,
       _now = now ?? DateTime.now;

  final CallableGateway _gateway;
  final LivenessCamera _camera;
  final Future<void> Function(Duration) _wait;
  final DateTime Function() _now;

  @override
  Future<LivenessOutcome> verify(
    String photoId,
    bool Function() current,
  ) async {
    try {
      if (!current() || !await _camera.requestCamera() || !current()) {
        return LivenessOutcome.cancelled;
      }
      final response = await _gateway.call('startPhotoVerification', {
        'photoId': photoId,
      });
      if (!current()) return LivenessOutcome.cancelled;
      if (response is! Map) return LivenessOutcome.unavailable;
      final sessionId = response['sessionId'];
      final awsSession = response['awsSessionId'];
      final credentials = response['credentials'];
      if (sessionId is! String ||
          !_uuid(sessionId) ||
          awsSession is! String ||
          !_uuid(awsSession) ||
          response['region'] != 'ap-southeast-5' ||
          credentials is! Map) {
        return LivenessOutcome.unavailable;
      }
      final access = credentials['accessKeyId'];
      final secret = credentials['secretAccessKey'];
      final token = credentials['sessionToken'];
      final expiration = credentials['expiration'];
      if (!_nonempty(access, 256) ||
          !_nonempty(secret, 512) ||
          !_nonempty(token, 8192) ||
          expiration is! String) {
        return LivenessOutcome.unavailable;
      }
      final expiry = DateTime.tryParse(expiration);
      if (expiry == null ||
          !expiry.isAfter(_now().add(const Duration(seconds: 20)))) {
        return LivenessOutcome.unavailable;
      }
      if (!current()) return LivenessOutcome.cancelled;
      final capture = await _camera.capture({
        'awsSessionId': awsSession,
        'region': 'ap-southeast-5',
        'accessKeyId': access as String,
        'secretAccessKey': secret as String,
        'sessionToken': token as String,
        'expirationSeconds': expiry.millisecondsSinceEpoch ~/ 1000,
      });
      if (!current() || capture == 'cancelled') {
        return LivenessOutcome.cancelled;
      }
      if (capture != 'complete') return LivenessOutcome.unavailable;
      // Only the authenticated backend can set the verified flag.
      for (var attempt = 0; attempt < 5 && current(); attempt++) {
        final result = await _gateway.call('finishPhotoVerification', {
          'sessionId': sessionId,
        });
        if (!current()) return LivenessOutcome.cancelled;
        if (result is! Map) return LivenessOutcome.unavailable;
        switch (result['status']) {
          case 'verified':
            return LivenessOutcome.verified;
          case 'not_verified':
            return LivenessOutcome.notVerified;
          case 'pending':
            await _wait(const Duration(milliseconds: 1250));
          default:
            return LivenessOutcome.unavailable;
        }
      }
      return LivenessOutcome.unavailable;
    } catch (_) {
      // Provider and credential errors must not be logged or surfaced verbatim.
      return LivenessOutcome.unavailable;
    }
  }

  static bool _uuid(String v) => RegExp(
    r'^[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$',
  ).hasMatch(v);
  static bool _nonempty(Object? v, int max) =>
      v is String && v.isNotEmpty && v.length <= max;
}
