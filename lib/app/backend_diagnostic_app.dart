import 'package:flutter/material.dart';

import '../backend_check.dart';

/// Retained solely as the read-only backend diagnostic fixture.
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
