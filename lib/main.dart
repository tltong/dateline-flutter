import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/seven_for_two_app.dart';
import 'features/auth/auth_module.dart';
import 'features/notifications/notifications_module.dart';
import 'features/media/media_module.dart';
import 'utils/platform/liveness_camera.dart';
import 'utils/platform/device_location.dart';
import 'utils/platform/media_picker.dart';
import 'utils/firebase/firebase_messaging_gateway.dart';
import 'features/web_shell/web_shell_module.dart';
import 'firebase_options.dart';
import 'utils/firebase/callable_gateway.dart';

// Preserve the existing diagnostic widget tests without making that page the
// main application entry point.
export 'app/backend_diagnostic_app.dart' show MyApp;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await DeviceMediaPicker.discardStale();
  final auth = FirebaseAuthService();
  final messaging = FirebaseMessagingGateway();
  runApp(
    SevenForTwoApp(
      auth: auth,
      issuer: FirebaseWebSessionIssuer(FirebaseCallableGateway()),
      notifications: FirebaseNotifications(FirebaseCallableGateway()),
      messaging: messaging,
      mediaPicker: NativeMediaPicker(),
      location: DeviceLocation(),
      liveness: FirebaseLivenessService(
        FirebaseCallableGateway(),
        AndroidLivenessCamera(),
      ),
    ),
  );
}
