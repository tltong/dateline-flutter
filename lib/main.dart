import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'backend_check.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(MyApp(check: FirebaseBackendCheck()));
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, required this.check});

  final BackendCheck check;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Seven for Two',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff7b233b)),
    ),
    home: BackendCheckPage(check: check),
  );
}
