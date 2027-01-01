import 'dart:async';

import 'package:flutter/material.dart';

import '../features/auth/auth_module.dart';
import '../features/notifications/notifications_module.dart';
import '../features/media/media_module.dart';
import '../utils/firebase/firebase_messaging_gateway.dart';
import '../utils/platform/device_location.dart';
import '../features/web_shell/web_shell_module.dart';
import '../utils/ui/brand_colors.dart';

typedef SignedInBuilder =
    Widget Function(AuthSession session, Future<void> Function() signOut);

class SevenForTwoApp extends StatefulWidget {
  const SevenForTwoApp({
    super.key,
    required this.auth,
    required this.issuer,
    this.signedInBuilder,
    this.messaging,
    this.notifications,
    this.mediaPicker,
    this.liveness,
    this.location,
  });

  final AuthService auth;
  final WebSessionIssuer issuer;
  final SignedInBuilder? signedInBuilder;
  final MessagingGateway? messaging;
  final NotificationService? notifications;
  final MediaPicker? mediaPicker;
  final LivenessService? liveness;
  final LocationGateway? location;

  @override
  State<SevenForTwoApp> createState() => _SevenForTwoAppState();
}

class _SevenForTwoAppState extends State<SevenForTwoApp> {
  late Stream<AuthSession?> _sessions = widget.auth.sessionChanges;
  NotificationAuthCleanup? _notificationCleanup;
  StreamSubscription<AuthSession?>? _authCleanupSubscription;

  @override
  void initState() {
    super.initState();
    _listenForNotificationCleanup();
  }

  void _listenForNotificationCleanup() {
    unawaited(_authCleanupSubscription?.cancel());
    final messaging = widget.messaging;
    if (messaging == null) return;
    final guard = _notificationCleanup ??= NotificationAuthCleanup(messaging);
    guard.observe(widget.auth.currentSession?.uid);
    _authCleanupSubscription = _sessions.listen(
      (session) => guard.observe(session?.uid),
      onError: (Object _) {},
    );
  }

  @override
  void dispose() {
    unawaited(_authCleanupSubscription?.cancel());
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SevenForTwoApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.auth != widget.auth) {
      _sessions = widget.auth.sessionChanges;
      _listenForNotificationCleanup();
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Seven for Two',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: BrandColors.garnet,
        brightness: Brightness.light,
        surface: BrandColors.surface,
      ),
      scaffoldBackgroundColor: BrandColors.background,
      useMaterial3: true,
    ),
    home: StreamBuilder<AuthSession?>(
      stream: _sessions,
      initialData: widget.auth.currentSession,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: widget.auth.signOut,
                child: const Text('Sign in again'),
              ),
            ),
          );
        }
        final session = snapshot.data;
        if (session == null) return AuthPage(auth: widget.auth);
        final builder = widget.signedInBuilder;
        if (builder != null) return builder(session, widget.auth.signOut);
        return WebShellPage(
          key: ValueKey(session.uid),
          uid: session.uid,
          currentUid: () => widget.auth.currentSession?.uid,
          issuer: widget.issuer,
          messaging: widget.messaging,
          notifications: widget.notifications,
          mediaPicker: widget.mediaPicker,
          liveness: widget.liveness,
          location: widget.location,
          notificationCleanup: _notificationCleanup,
          onSignOut: widget.auth.signOut,
        );
      },
    ),
  );
}
