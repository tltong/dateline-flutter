import 'dart:convert';

final _uuid = RegExp(r'^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$');

class LivenessRequest {
  const LivenessRequest._(this.requestId, this.photoId);
  final String requestId;
  final String photoId;

  static LivenessRequest? parse(String message) {
    if (message.length > 512) return null;
    try {
      final data = jsonDecode(message);
      if (data is! Map || data.length != 3 || data['type'] != 'liveness') {
        return null;
      }
      final id = data['requestId'], photo = data['photoId'];
      if (id is! String ||
          photo is! String ||
          !_uuid.hasMatch(id) ||
          !_uuid.hasMatch(photo)) {
        return null;
      }
      return LivenessRequest._(id, photo);
    } on FormatException {
      return null;
    }
  }
}

enum LivenessOutcome { verified, notVerified, cancelled, unavailable }

abstract interface class LivenessService {
  Future<LivenessOutcome> verify(String photoId, bool Function() current);
}
