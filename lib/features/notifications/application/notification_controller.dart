import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../utils/firebase/firebase_messaging_gateway.dart';
import '../domain/notification_service.dart';

/// Per signed-in account. Opt-in uses the SDK's persisted auto-init flag;
/// sign-out disables it. All routes are resolved by the authenticated server.
class NotificationController extends ChangeNotifier {
  NotificationController({
    required MessagingGateway messaging,
    required NotificationService service,
    required bool Function() currentUser,
    required String uid,
    DateTime Function()? clock,
  }) : _messaging = messaging,
       _service = service,
       _currentUser = currentUser,
       _uid = uid,
       _clock = clock ?? DateTime.now;

  final MessagingGateway _messaging;
  final NotificationService _service;
  final bool Function() _currentUser;
  final String _uid;
  final DateTime Function() _clock;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Future<void> _queue = Future.value();
  String? _token;
  DateTime? _registeredAt;
  PushNotice? _notice;
  PushNotice? _pending;
  Timer? _dismissal;
  bool _closed = false;
  bool _enabled = false;
  bool _registered = false;
  bool _busy = false;
  bool _started = false;
  int _generation = 0;
  Future<bool>? _enabling;
  Future<void>? _disabling;
  bool _valid(int generation) => _active && generation == _generation;

  bool get enabled => _enabled && _registered;
  bool get needsCleanup => _enabled || _busy || _messaging.autoInitEnabled;
  bool get busy => _busy;
  PushNotice? get notice => _notice;
  PushNotice? get pending => _pending;
  bool get _active => !_closed && _currentUser();

  void _changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> start() async {
    if (!_active || _started) return;
    _started = true;
    _subscriptions.addAll([
      _messaging.tokenRefresh.listen((token) {
        if (_active && _enabled) unawaited(_refreshToken(token));
      }, onError: (Object _) {}),
      _messaging.foreground.listen((data) {
        final notice = PushNotice.parse(data);
        if (!_active || !enabled || notice == null) return;
        _notice = notice;
        _dismissal?.cancel();
        _dismissal = Timer(const Duration(seconds: 8), dismiss);
        _changed();
      }, onError: (Object _) {}),
      _messaging.opened.listen(_opened, onError: (Object _) {}),
    ]);
    try {
      await refresh();
      final data = await _messaging.initialMessage();
      if (data != null) _opened(data);
    } catch (_) {
      // Messaging never blocks access to the app.
    }
  }

  Future<void> _refreshToken(String token) async {
    final generation = _generation;
    try {
      await _register(token, throwOnFailure: true);
    } catch (_) {
      if (_valid(generation)) await disable();
    }
  }

  void _opened(PushData data) {
    final notice = PushNotice.parse(data);
    if (!_active || !enabled || notice == null) return;
    _pending = notice;
    _changed();
  }

  Future<void> refresh() async {
    if (!_active || _busy || _disabling != null) return;
    final generation = _generation;
    try {
      final granted =
          await _messaging.permissionGranted() &&
          await _messaging.consentFor(_uid);
      if (!_valid(generation)) return;
      if (_messaging.autoInitEnabled && granted) {
        _enabled = true;
        final token = await _messaging.getToken();
        if (_valid(generation) && _enabled && token != null) {
          await _register(token, throwOnFailure: true);
        } else if (_valid(generation)) {
          await disable();
        }
      } else if (_messaging.autoInitEnabled || _token != null) {
        await disable();
      }
    } catch (_) {
      // A failed registration cannot appear enabled. Disable only messaging;
      // the web session remains available and the user can retry opt-in.
      if (_valid(generation)) await disable();
    }
  }

  Future<bool> enable() {
    if (!_active || _busy || _disabling != null) return Future.value(false);
    final generation = ++_generation;
    final result = _enable(generation);
    _enabling = result;
    return result.whenComplete(() {
      _enabling = null;
    });
  }

  Future<bool> _enable(int generation) async {
    _busy = true;
    _changed();
    try {
      if (!await _messaging.requestPermission() || !_valid(generation)) {
        return false;
      }
      await _messaging.setAutoInit(true);
      if (!_valid(generation)) return false;
      final token = await _messaging.getToken();
      if (!_valid(generation)) return false;
      if (token == null) throw StateError('Unavailable');
      _enabled = true;
      await _register(token, throwOnFailure: true);
      if (!_valid(generation)) return false;
      await _messaging.setConsent(_uid);
      return _valid(generation) && enabled;
    } catch (_) {
      // If registration fails, remain opted out rather than silently claiming
      // notifications work. The user can retry the enable action.
      _enabled = false;
      _registered = false;
      try {
        await _messaging.setConsent(null);
      } catch (_) {}
      try {
        await _messaging.setAutoInit(false);
      } catch (_) {}
      if (_token != null && _currentUser()) {
        try {
          await _service.unregister(_token!);
        } catch (_) {}
      }
      _token = null;
      _registeredAt = null;
      try {
        await _messaging.deleteToken();
      } catch (_) {}
      return false;
    } finally {
      _busy = false;
      _changed();
    }
  }

  Future<void> _register(String token, {bool throwOnFailure = false}) {
    final action = _queue.then((_) async {
      if (!_active || !_enabled) return;
      if (_registered &&
          token == _token &&
          _registeredAt != null &&
          _clock().difference(_registeredAt!) < const Duration(hours: 24)) {
        return;
      }
      final old = _token;
      try {
        await _service.register(token);
      } catch (_) {
        _registered = false;
        _changed();
        rethrow;
      }
      _registered = true;
      _token = token;
      _registeredAt = _clock();
      _changed();
      if (old != null && old != token && _currentUser()) {
        try {
          await _service.unregister(old);
        } catch (_) {}
      }
    });
    _queue = action.catchError((Object _) {});
    return throwOnFailure ? action : _queue;
  }

  void dismiss() {
    _dismissal?.cancel();
    _notice = null;
    _changed();
  }

  void consume(PushNotice notice) {
    if (_pending?.ref == notice.ref) _pending = null;
    if (_notice?.ref == notice.ref) dismiss();
  }

  Future<String?> resolve(PushNotice notice) async {
    if (!_active || !enabled || _token == null) return null;
    final generation = _generation;
    try {
      final date = await _service.resolve(notice, _token!);
      return _valid(generation) && enabled ? date : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> disable() {
    if (_disabling != null) return _disabling!;
    ++_generation;
    final result = _disable();
    _disabling = result;
    return result.whenComplete(() {
      _disabling = null;
      _changed();
    });
  }

  Future<void> _disable() async {
    final wasEnabled =
        _enabled || _messaging.autoInitEnabled || _token != null;
    _enabled = false;
    _registered = false;
    _pending = null;
    dismiss();
    // Disable future token generation before unregistering. Finish an already
    // started registration first so it cannot recreate the association later.
    // Wait for the permission/registration operation to observe cancellation.
    // A late permission result must never re-enable auto-init after sign-out.
    await _enabling;
    // A cancelled permission prompt that never enabled auto-init must not
    // create a token just to clean it up.
    final hadRegistration =
        wasEnabled || _messaging.autoInitEnabled || _token != null;
    try {
      await _messaging.setConsent(null);
    } catch (_) {}
    try {
      await _messaging.setAutoInit(false);
    } catch (_) {}
    await _queue;
    var token = _token;
    if (token == null && hadRegistration) {
      try {
        token = await _messaging.getToken();
      } catch (_) {}
    }
    if (token != null && _currentUser()) {
      try {
        await _service.unregister(token);
      } catch (_) {}
    }
    _token = null;
    _registeredAt = null;
    _registered = false;
    if (hadRegistration) {
      try {
        await _messaging.deleteToken();
      } catch (_) {}
    }
    try {
      await _messaging.clearDeliveredNotifications();
    } catch (_) {}
    _changed();
  }

  @override
  void dispose() {
    _closed = true;
    _dismissal?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
