/// Opaque delivery reference; never accept an arbitrary URL or date identifier
/// from the notification transport itself.
final class PushNotice {
  const PushNotice._(this.ref);
  final String ref;
  static final _ref = RegExp(
    r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
  );
  static PushNotice? parse(Map<String, dynamic>? data) {
    if (data == null ||
        data.length != 2 ||
        data['kind'] != 'date-update' ||
        data['ref'] is! String ||
        !_ref.hasMatch(data['ref'] as String)) {
      return null;
    }
    return PushNotice._(data['ref'] as String);
  }
}

abstract interface class NotificationService {
  Future<void> register(String token);
  Future<void> unregister(String token);
  Future<String> resolve(PushNotice notice, String deviceToken);
}
