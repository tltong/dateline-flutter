import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/features/notifications/notifications_module.dart';
import 'package:sevenfortwo/utils/firebase/firebase_messaging_gateway.dart';

const ref = 'a1b2c3d4-1234-4321-8123-a1b2c3d4e5f6';
const notice = {'kind': 'date-update', 'ref': ref};

class FakeMessaging implements MessagingGateway {
  bool auto = false;
  bool permission = false;
  bool grant = true;
  String? consent;
  String token = 'device-token';
  int requests = 0;
  int deleted = 0;
  int cleared = 0;
  Completer<bool>? permissionResult;
  final foregroundMessages = StreamController<PushData>.broadcast();
  final openedMessages = StreamController<PushData>.broadcast();
  final refreshes = StreamController<String>.broadcast();
  PushData? initial;
  @override
  bool get autoInitEnabled => auto;
  @override
  Future<void> setAutoInit(bool enabled) async {
    auto = enabled;
  }

  @override
  Future<bool> permissionGranted() async => permission;
  @override
  Future<bool> requestPermission() async {
    requests++;
    return permission = await (permissionResult?.future ?? Future.value(grant));
  }

  @override
  Future<String?> getToken() async => token;
  @override
  Future<void> deleteToken() async {
    deleted++;
  }

  @override
  Future<void> clearDeliveredNotifications() async {
    cleared++;
  }

  @override
  Future<bool> consentFor(String uid) async => consent == uid;
  @override
  Future<void> setConsent(String? uid) async {
    consent = uid;
  }

  @override
  Stream<String> get tokenRefresh => refreshes.stream;
  @override
  Stream<PushData> get foreground => foregroundMessages.stream;
  @override
  Stream<PushData> get opened => openedMessages.stream;
  @override
  Future<PushData?> initialMessage() async => initial;
  Future<void> close() async {
    await foregroundMessages.close();
    await openedMessages.close();
    await refreshes.close();
  }
}

class FakeService implements NotificationService {
  final registered = <String>[], unregistered = <String>[];
  bool fail = false;
  Completer<String>? resolution;
  @override
  Future<void> register(String token) async {
    if (fail) throw StateError('Unavailable');
    registered.add(token);
  }

  @override
  Future<void> unregister(String token) async {
    unregistered.add(token);
  }

  @override
  Future<String> resolve(PushNotice notice, String deviceToken) async =>
      resolution?.future ?? Future.value('date1');
}

Future<void> settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeMessaging messaging;
  late FakeService service;
  late NotificationController controller;
  late bool signedIn;
  late DateTime now;
  setUp(() {
    messaging = FakeMessaging();
    service = FakeService();
    signedIn = true;
    now = DateTime(2026, 12, 30);
    controller = NotificationController(
      messaging: messaging,
      service: service,
      currentUser: () => signedIn,
      uid: 'user-a',
      clock: () => now,
    );
  });
  tearDown(() async {
    controller.dispose();
    await messaging.close();
  });
  test(
    'permission is never requested automatically; denial and gate failure stay off',
    () async {
      await controller.start();
      expect(messaging.requests, 0);
      expect(service.registered, isEmpty);
      messaging.grant = false;
      expect(await controller.enable(), false);
      expect(messaging.auto, false);
      messaging.grant = true;
      service.fail = true;
      expect(await controller.enable(), false);
      expect(messaging.auto, false);
      expect(messaging.consent, isNull);
    },
  );
  test(
    'explicit opt-in, refresh and rotation, disable removes association and OS updates',
    () async {
      await controller.start();
      expect(await controller.enable(), true);
      expect(messaging.consent, 'user-a');
      expect(service.registered, ['device-token']);
      await controller.refresh();
      expect(service.registered.length, 1);
      now = now.add(const Duration(hours: 25));
      await controller.refresh();
      expect(service.registered.length, 2);
      messaging.token = 'replacement';
      messaging.refreshes.add(messaging.token);
      await settle();
      expect(service.registered.last, 'replacement');
      expect(service.unregistered, ['device-token']);
      await controller.disable();
      expect(service.unregistered.last, 'replacement');
      expect(messaging.auto, false);
      expect(messaging.consent, isNull);
      expect(messaging.deleted, 1);
      expect(messaging.cleared, 1);
    },
  );
  test('wrong-account persisted opt-in cannot be inherited', () async {
    messaging.consent = 'old-user';
    messaging.permission = true;
    messaging.auto = true;
    await controller.start();
    expect(controller.enabled, false);
    expect(messaging.consent, isNull);
    expect(messaging.auto, false);
    expect(service.registered, isEmpty);
  });
  test(
    'foreground and tap accept only opaque messages and server resolution; signout invalidates route',
    () async {
      await controller.start();
      await controller.enable();
      messaging.foregroundMessages.add({
        ...notice,
        'url': 'https://untrusted.invalid',
      });
      await settle();
      expect(controller.notice, isNull);
      messaging.foregroundMessages.add(notice);
      await settle();
      expect(controller.notice?.ref, ref);
      controller.dismiss();
      expect(controller.notice, isNull);
      messaging.openedMessages.add(notice);
      await settle();
      expect(controller.pending?.ref, ref);
      final pending = controller.pending!;
      controller.consume(pending);
      expect(await controller.resolve(pending), 'date1');
      service.resolution = Completer<String>();
      final result = controller.resolve(pending);
      await controller.disable();
      service.resolution!.complete('date1');
      expect(await result, isNull);
    },
  );
  test('notification tap at cold start with prior consent', () async {
    messaging.consent = 'user-a';
    messaging.permission = true;
    messaging.auto = true;
    messaging.initial = notice;
    await controller.start();
    expect(controller.pending?.ref, ref);
    expect(await controller.resolve(controller.pending!), 'date1');
  });
  test(
    'late positive permission response cannot re-enable after logout',
    () async {
      await controller.start();
      messaging.permissionResult = Completer<bool>();
      final enabling = controller.enable();
      await settle();
      final disabling = controller.disable();
      messaging.permissionResult!.complete(true);
      expect(await enabling, false);
      await disabling;
      expect(controller.enabled, false);
      expect(messaging.auto, false);
      expect(messaging.consent, isNull);
      expect(service.registered, isEmpty);
    },
  );
  test('signed-out startup clears prior opt-in once', () async {
    messaging.auto = true;
    messaging.consent = 'old-user';
    final cleanup = NotificationAuthCleanup(messaging);
    cleanup.observe(null);
    cleanup.observe(null);
    await cleanup.settled;
    expect(messaging.auto, false);
    expect(messaging.consent, isNull);
    expect(messaging.deleted, 1);
    expect(messaging.cleared, 1);
  });

  test('unexpected auth change finishes old cleanup before next account', () async {
    await controller.start();
    await controller.enable();
    final cleanup = NotificationAuthCleanup(messaging);
    cleanup.track('user-a', controller.disable, () => controller.needsCleanup);
    signedIn = false;
    cleanup.observe(null);
    cleanup.observe('user-b');
    await cleanup.settled;
    expect(messaging.auto, false);
    expect(messaging.consent, isNull);
    expect(messaging.deleted, 1);
    expect(controller.enabled, false);
    cleanup.observe(null);
    await cleanup.settled;
    expect(messaging.deleted, 1);
  });

  test('restored consent is disabled when registration fails', () async {
    messaging.auto = true;
    messaging.permission = true;
    messaging.consent = 'user-a';
    service.fail = true;
    await controller.start();
    expect(controller.enabled, false);
    expect(messaging.auto, false);
    expect(messaging.consent, isNull);
  });

  testWidgets(
    'foreground banner is brief copy with tappable open and dismiss',
    (tester) async {
      var opened = 0, dismissed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NotificationBanner(
              open: () => opened++,
              dismiss: () => dismissed++,
            ),
          ),
        ),
      );
      expect(find.text('You have a new update.'), findsOneWidget);
      await tester.tap(find.text('You have a new update.'));
      expect(opened, 1);
      await tester.tap(find.byTooltip('Dismiss update'));
      expect(dismissed, 1);
    },
  );
}
