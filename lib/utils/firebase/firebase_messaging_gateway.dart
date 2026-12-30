import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';

/// Provider-neutral incoming data. No notification body or user data is logged.
typedef PushData = Map<String, dynamic>;

abstract interface class MessagingGateway {
  bool get autoInitEnabled;
  Future<void> setAutoInit(bool enabled);
  Future<bool> permissionGranted();
  Future<bool> requestPermission();
  Future<String?> getToken();
  Future<void> deleteToken();
  Future<void> clearDeliveredNotifications();
  Future<bool> consentFor(String uid);
  Future<void> setConsent(String? uid);
  Stream<String> get tokenRefresh;
  Stream<PushData> get foreground;
  Stream<PushData> get opened;
  Future<PushData?> initialMessage();
}

class FirebaseMessagingGateway implements MessagingGateway {
  FirebaseMessagingGateway({FirebaseMessaging? messaging})
    : _messaging = messaging ?? FirebaseMessaging.instance;

  final FirebaseMessaging _messaging;

  @override
  bool get autoInitEnabled => _messaging.isAutoInitEnabled;

  @override
  Future<void> setAutoInit(bool enabled) =>
      _messaging.setAutoInitEnabled(enabled);

  @override
  Future<bool> permissionGranted() async =>
      (await _messaging.getNotificationSettings()).authorizationStatus ==
      AuthorizationStatus.authorized;

  @override
  Future<bool> requestPermission() async =>
      (await _messaging.requestPermission()).authorizationStatus ==
      AuthorizationStatus.authorized;

  @override
  // Admin SDK 13.10.0 still uses legacy token-targeted messages; FIDs require
  // a coordinated backend migration. Keep compatibility limited to this adapter.
  // ignore: deprecated_member_use
  Future<String?> getToken() => _messaging.getToken();

  @override
  // ignore: deprecated_member_use
  Future<void> deleteToken() => _messaging.deleteToken();

  static const _platform = MethodChannel('dateline/notifications');

  @override
  Future<void> clearDeliveredNotifications() =>
      _platform.invokeMethod<void>('clear');

  @override
  Future<bool> consentFor(String uid) async =>
      await _platform.invokeMethod<bool>('consentFor', uid) == true;

  @override
  Future<void> setConsent(String? uid) =>
      _platform.invokeMethod<void>('setConsent', uid);

  @override
  // ignore: deprecated_member_use
  Stream<String> get tokenRefresh => _messaging.onTokenRefresh;

  @override
  Stream<PushData> get foreground =>
      FirebaseMessaging.onMessage.map((message) => message.data);

  @override
  Stream<PushData> get opened =>
      FirebaseMessaging.onMessageOpenedApp.map((message) => message.data);

  @override
  Future<PushData?> initialMessage() async =>
      (await _messaging.getInitialMessage())?.data;
}
