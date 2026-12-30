import '../../../utils/firebase/callable_gateway.dart';
import '../domain/notification_service.dart';

class FirebaseNotifications implements NotificationService {
  FirebaseNotifications(this._gateway);

  final CallableGateway _gateway;

  Future<Map> _request(String operation, Map<String, Object?> payload) async {
    final response = await _gateway.call('datelineApi', {
      'version': 1,
      'operation': 'notifications.$operation',
      'payload': payload,
    });
    if (response is! Map ||
        response['version'] != 1 ||
        response['result'] is! Map) {
      throw const FormatException('Invalid notification result.');
    }
    return response['result'] as Map;
  }

  @override
  Future<void> register(String token) async {
    if ((await _request('registerDevice', {'token': token}))['ok'] != true) {
      throw const FormatException('Registration unavailable.');
    }
  }

  @override
  Future<void> unregister(String token) async {
    if ((await _request('unregisterDevice', {'token': token}))['ok'] != true) {
      throw const FormatException('Unregistration unavailable.');
    }
  }

  @override
  Future<String> resolve(PushNotice notice, String deviceToken) async {
    final result = await _request('resolvePush', {
      'ref': notice.ref,
      'token': deviceToken,
    });
    final id = result['dateId'];
    if (id is! String || !RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) {
      throw const FormatException('Update unavailable.');
    }
    return id;
  }
}
