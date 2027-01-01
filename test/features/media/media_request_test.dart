import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/features/media/media_module.dart';

void main() {
  const profile =
      '/features/accounts/profile_management/pages/profile/profile.html';
  const date =
      '/features/dating/date_objects/pages/create-date/create-date.html';
  const safety =
      '/features/safety/share_my_date/pages/dashboard/dashboard.html';
  MediaRequest? request(
    String path,
    List<String> types, {
    bool single = true,
    bool capture = false,
  }) => MediaRequest.fromForm(
    path: path,
    acceptTypes: types,
    singleFile: single,
    capture: capture,
  );

  test('each known media workflow selects the expected native page', () {
    expect(
      request(profile, ['image/jpeg', 'image/png', 'image/webp'])?.purpose,
      MediaPurpose.profilePhoto,
    );
    expect(
      request(profile, ['video/*,.mov,.mp4'])?.purpose,
      MediaPurpose.profileVideo,
    );
    expect(request(date, ['image/jpeg'])?.purpose, MediaPurpose.datePhoto);
    expect(request(safety, ['image/jpeg'])?.purpose, MediaPurpose.checkInPhoto);
  });
  test(
    'only explicit single-media requests allowed; no arbitrary file chooser',
    () {
      expect(request('/admin', ['image/jpeg']), isNull);
      expect(request(profile, ['*/*']), isNull);
      expect(request(profile, ['image/jpeg', 'application/pdf']), isNull);
      expect(request(profile, ['image/jpeg', 'video/*']), isNull);
      expect(request(profile, []), isNull);
      expect(request(profile, ['image/jpeg'], single: false), isNull);
      expect(request(profile, ['image/jpeg'], capture: true), isNull);
      expect(request(date, ['video/*']), isNull);
    },
  );
  test('liveness bridge accepts only a strict request', () {
    final id = '7dc08a92-f56b-4c09-914a-a60b69f6543a';
    final p = '{"type":"liveness","requestId":"$id","photoId":"$id"}';
    expect(LivenessRequest.parse(p)?.photoId, id);
    expect(
      LivenessRequest.parse(
        '{"type":"liveness","requestId":"$id","photoId":"../../other"}',
      ),
      isNull,
    );
    expect(
      LivenessRequest.parse(
        '{"type":"liveness","requestId":"$id","photoId":"$id","credentials":{}}',
      ),
      isNull,
    );
  });
}
