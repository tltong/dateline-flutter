import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/features/media/media_module.dart';
import 'package:sevenfortwo/utils/firebase/callable_gateway.dart';
import 'package:sevenfortwo/utils/platform/liveness_camera.dart';

const id = '7dc08a92-f56b-4c09-914a-a60b69f6543a';
final now = DateTime.utc(2027, 1, 1);

class Gateway implements CallableGateway {
  final calls = <String>[];
  final responses = <Object?>[];
  @override
  Future<Object?> call(String name, Map<String, Object?> data) async {
    calls.add(name);
    return responses.removeAt(0);
  }
}

class Camera implements LivenessCamera {
  bool allowed = true;
  String captureResult = 'complete';
  int captures = 0;
  void Function()? onCapture;
  @override
  Future<bool> requestCamera() async => allowed;
  @override
  Future<String?> capture(Map<String, Object> session) async {
    captures++;
    expect(session['region'], 'ap-southeast-5');
    expect(session.containsKey('sessionId'), false);
    onCapture?.call();
    return captureResult;
  }
}

Map<String, Object> grant({
  String region = 'ap-southeast-5',
  DateTime? expires,
}) => {
  'sessionId': id,
  'awsSessionId': id,
  'region': region,
  'credentials': {
    'accessKeyId': 'fake',
    'secretAccessKey': 'fake',
    'sessionToken': 'fake',
    'expiration': (expires ?? now.add(const Duration(minutes: 5)))
        .toIso8601String(),
  },
};
void main() {
  late Gateway g;
  late Camera c;
  late FirebaseLivenessService service;
  setUp(() {
    g = Gateway();
    c = Camera();
    service = FirebaseLivenessService(g, c, now: () => now, wait: (_) async {});
  });
  test('permission refusal makes no backend call', () async {
    c.allowed = false;
    expect(await service.verify(id, () => true), LivenessOutcome.cancelled);
    expect(g.calls, isEmpty);
  });
  test('only backend result is verified after SDK completion', () async {
    g.responses.addAll([
      grant(),
      {'status': 'pending'},
      {'status': 'verified'},
    ]);
    expect(await service.verify(id, () => true), LivenessOutcome.verified);
    expect(g.calls, [
      'startPhotoVerification',
      'finishPhotoVerification',
      'finishPhotoVerification',
    ]);
    expect(c.captures, 1);
  });
  test('cancelled and failed SDK result never checks or verifies', () async {
    for (final result in ['cancelled', 'unavailable']) {
      c.captureResult = result;
      g.responses.add(grant());
      expect(
        await service.verify(id, () => true),
        result == 'cancelled'
            ? LivenessOutcome.cancelled
            : LivenessOutcome.unavailable,
      );
    }
    expect(g.calls, ['startPhotoVerification', 'startPhotoVerification']);
  });
  test('wrong region and expired grants are rejected before camera', () async {
    for (final response in [grant(region: 'us-east-1'), grant(expires: now)]) {
      g.responses.add(response);
      expect(await service.verify(id, () => true), LivenessOutcome.unavailable);
    }
    expect(c.captures, 0);
  });
  test(
    'session loss during capture prevents finishing the old session',
    () async {
      var current = true;
      c.onCapture = () => current = false;
      g.responses.add(grant());
      expect(
        await service.verify(id, () => current),
        LivenessOutcome.cancelled,
      );
      expect(g.calls, ['startPhotoVerification']);
    },
  );
  test('not verified is never turned into verified', () async {
    g.responses.addAll([
      grant(),
      {'status': 'not_verified'},
    ]);
    expect(await service.verify(id, () => true), LivenessOutcome.notVerified);
  });
}
