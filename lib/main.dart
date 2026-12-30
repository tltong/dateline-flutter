import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'app/seven_for_two_app.dart';
import 'features/auth/auth_module.dart';
import 'features/web_shell/web_shell_module.dart';
import 'firebase_options.dart';
import 'utils/firebase/callable_gateway.dart';

// Preserve the existing diagnostic widget tests without making that page the
// main application entry point.
export 'app/backend_diagnostic_app.dart' show MyApp;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(
    SevenForTwoApp(
      auth: FirebaseAuthService(),
      issuer: FirebaseWebSessionIssuer(FirebaseCallableGateway()),
    ),
  );
}
