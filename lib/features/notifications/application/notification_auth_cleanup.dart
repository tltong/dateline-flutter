import 'dart:async';

import '../../../utils/firebase/firebase_messaging_gateway.dart';

/// Reconciles an unexpected native auth-state change without blocking sign-in.
/// Only notification initialization for the next account awaits cleanup.
class NotificationAuthCleanup {
  NotificationAuthCleanup(this._messaging);
  final MessagingGateway _messaging;

  String? _owner;
  Future<void> Function()? _stop;
  bool Function()? _needsCleanup;
  Future<void> _pending = Future.value();
  bool _running = false;

  Future<void> get settled => _pending;

  void track(
    String uid,
    Future<void> Function() stop,
    bool Function() needsCleanup,
  ) {
    observe(uid);
    _owner = uid;
    _stop = stop;
    _needsCleanup = needsCleanup;
  }

  void observe(String? uid) {
    if (_owner != null && _owner != uid) {
      final stop = _stop;
      final needsCleanup = _needsCleanup?.call() == true;
      _owner = null;
      _stop = null;
      _needsCleanup = null;
      // An explicit sign-out has already disabled messaging. Do not repeat
      // cleanup; unexpected revocation instead drains that controller first.
      if (needsCleanup || _messaging.autoInitEnabled) {
        _enqueue(stop ?? _clearDevice);
      }
    } else if (uid == null &&
        _owner == null &&
        !_running &&
        _messaging.autoInitEnabled) {
      _enqueue(_clearDevice);
    }
  }

  void _enqueue(Future<void> Function() action) {
    _running = true;
    final work = _pending.then((_) => action()).catchError((Object _) {});
    _pending = work;
    unawaited(work.whenComplete(() {
      if (identical(_pending, work)) _running = false;
    }));
  }

  Future<void> _clearDevice() async {
    // Independent best-effort steps: an unavailable backend/SDK must not
    // prevent the other cleanup steps or delay auth UI.
    for (final clear in <Future<void> Function()>[
      () => _messaging.setAutoInit(false),
      () => _messaging.setConsent(null),
      _messaging.deleteToken,
      _messaging.clearDeliveredNotifications,
    ]) {
      try {
        await clear();
      } catch (_) {}
    }
  }
}
