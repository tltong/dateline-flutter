import 'dart:convert';

import '../../../utils/platform/device_location.dart';

/// Only existing pages exposing authenticated safety check-in controls.
abstract final class CheckInLocationPolicy {
  static const paths = {
    '/features/dating/date_objects/pages/my-dates/my-dates.html',
    '/features/dating/date_lifecycle/pages/date/date.html',
    '/features/safety/share_my_date/pages/dashboard/dashboard.html',
    '/features/chat/pages/thread/thread.html',
  };

  static bool allowsPath(String? path) => paths.contains(path);
}

final _uuid = RegExp(r'^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$');

class CheckInLocationRequest {
  const CheckInLocationRequest._(this.requestId);
  final String requestId;

  static CheckInLocationRequest? parse(String raw) {
    if (raw.length > 256) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map ||
          data.length != 2 ||
          data['type'] != 'checkInLocation') {
        return null;
      }
      final id = data['requestId'];
      if (id is! String || !_uuid.hasMatch(id)) return null;
      return CheckInLocationRequest._(id);
    } on FormatException {
      return null;
    }
  }
}

class CheckInLocationResult {
  const CheckInLocationResult.success(LocationFix value)
    : fix = value,
      failure = null;
  const CheckInLocationResult.failure(LocationFailure value)
    : fix = null,
      failure = value;

  final LocationFix? fix;
  final LocationFailure? failure;

  Map<String, Object> payload(String requestId, DateTime now) {
    final position = fix;
    if (position != null && position.isFresh(now)) {
      return {
        'requestId': requestId,
        'status': 'success',
        'location': position.toPayload(),
      };
    }
    return {
      'requestId': requestId,
      'status': (failure ?? LocationFailure.unavailable).name,
    };
  }
}
