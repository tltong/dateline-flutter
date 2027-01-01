import 'package:flutter/services.dart';

abstract interface class LivenessCamera {
  Future<bool> requestCamera();
  Future<String?> capture(Map<String, Object> session);
}

/// The Kotlin side receives temporary stream credentials only via a private
/// platform channel. They are not persisted or returned to the WebView.
class AndroidLivenessCamera implements LivenessCamera {
  static const _channel = MethodChannel('dateline/media');

  @override
  Future<bool> requestCamera() async =>
      await _channel.invokeMethod<bool>('cameraPermission') == true;

  @override
  Future<String?> capture(Map<String, Object> session) =>
      _channel.invokeMethod<String>('liveness', session);
}
