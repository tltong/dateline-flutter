import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../notifications/notifications_module.dart';
import '../../media/media_module.dart';
import '../../location/location_module.dart';
import '../../../utils/platform/device_location.dart';
import '../../../utils/firebase/firebase_messaging_gateway.dart';
import '../application/session_handshake.dart';
import '../domain/web_session.dart';

/// Native-owned browser container. A web session is never shown until an exact
/// bootstrap challenge has been exchanged and the signed-in UID is confirmed.
class WebShellPage extends StatefulWidget {
  const WebShellPage({
    super.key,
    required this.uid,
    required this.currentUid,
    required this.issuer,
    required this.onSignOut,
    this.messaging,
    this.notifications,
    this.notificationCleanup,
    this.mediaPicker,
    this.liveness,
    this.location,
  });

  final String uid;
  final String? Function() currentUid;
  final WebSessionIssuer issuer;
  final Future<void> Function() onSignOut;
  final MessagingGateway? messaging;
  final NotificationService? notifications;
  final MediaPicker? mediaPicker;
  final LivenessService? liveness;
  final LocationGateway? location;
  final NotificationAuthCleanup? notificationCleanup;

  @override
  State<WebShellPage> createState() => _WebShellPageState();
}

class _WebShellPageState extends State<WebShellPage>
    with WidgetsBindingObserver {
  NotificationController? _push;
  bool _notificationsStarted = false;
  bool _openingNotice = false;
  bool _mediaOpen = false;
  int _documentGeneration = 0;
  final Set<File> _stagedMedia = {};
  String? _lastBadgeRef;
  late final WebViewController _controller;
  late SessionHandshake _handshake;
  Timer? _deadline;
  int _generation = 0;
  bool _configured = false;
  bool _authenticated = false;
  bool _ready = false;
  bool _failed = false;
  bool _logout = false;
  bool _finishingLogout = false;
  int _progress = 0;

  bool get _sameUser => widget.currentUid() == widget.uid;
  bool _current(int generation) =>
      mounted && !_logout && !_failed && _sameUser && generation == _generation;

  @override
  void initState() {
    super.initState();
    _handshake = SessionHandshake(widget.uid);
    WidgetsBinding.instance.addObserver(this);
    if (widget.messaging != null && widget.notifications != null) {
      _push = NotificationController(
        messaging: widget.messaging!,
        service: widget.notifications!,
        currentUser: () => _sameUser,
        uid: widget.uid,
      )..addListener(_pushChanged);
      widget.notificationCleanup?.track(
        widget.uid,
        _push!.disable,
        () => _push!.needsCleanup,
      );
      unawaited(_startNotifications());
    }
    _controller = WebViewController(
      onPermissionRequest: (request) => unawaited(request.deny()),
    );
    unawaited(_configure());
  }

  Future<void> _startNotifications() async {
    await widget.notificationCleanup?.settled;
    if (!mounted || !_sameUser || _logout) return;
    await _push?.start();
    if (mounted && _sameUser && !_logout) {
      setState(() => _notificationsStarted = true);
    }
  }

  Future<void> _configure() async {
    try {
      final platform = _controller.platform;
      if (platform is AndroidWebViewController) {
        // Device capabilities belong to later native features, not arbitrary web
        // content. Keep mixed content, files, content URLs and debugging disabled.
        await AndroidWebViewController.enableDebugging(false);
        await platform.setAllowFileAccess(false);
        await platform.setAllowContentAccess(false);
        await platform.setGeolocationEnabled(false);
        await platform.setMixedContentMode(MixedContentMode.neverAllow);
        await platform.setMediaPlaybackRequiresUserGesture(true);
        if (widget.mediaPicker != null) {
          await platform.setOnShowFileSelector(_selectMedia);
        }
      }
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setBackgroundColor(Colors.transparent);
      await _controller.addJavaScriptChannel(
        'DatelineNative',
        onMessageReceived: (message) => unawaited(_onMessage(message.message)),
      );
      if (widget.liveness != null) {
        await _controller.addJavaScriptChannel(
          'DatelineMedia',
          onMessageReceived: (message) =>
              unawaited(_verifyMedia(message.message)),
        );
      }
      if (widget.location != null) {
        await _controller.addJavaScriptChannel(
          'DatelineLocation',
          onMessageReceived: (message) =>
              unawaited(_checkInLocation(message.message)),
        );
      }
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _navigate,
          onPageStarted: _pageStarted,
          onPageFinished: (url) => unawaited(_pageFinished(url)),
          onProgress: (progress) {
            if (mounted && !_logout) setState(() => _progress = progress);
          },
          onSslAuthError: (error) {
            unawaited(error.cancel());
            _fail();
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true ||
                !_ready && error.isForMainFrame == null) {
              if (_logout) {
                unawaited(_finishLogout());
              } else {
                _fail();
              }
            }
          },
        ),
      );
      if (!mounted) return;
      _configured = true;
      await _start();
    } catch (_) {
      _fail();
    }
  }

  Future<void> _start() async {
    if (!_configured || !mounted || _logout || !_sameUser) return;
    final generation = ++_generation;
    _deadline?.cancel();
    _handshake = SessionHandshake(widget.uid);
    setState(() {
      _failed = false;
      _authenticated = false;
      _ready = false;
      _progress = 0;
    });
    _deadline = Timer(const Duration(seconds: 40), () {
      if (_current(generation) && !_ready) _fail();
    });
    try {
      await _controller.loadRequest(WebShellPolicy.bootstrap);
    } catch (_) {
      if (_current(generation)) _fail();
    }
  }

  NavigationDecision _navigate(NavigationRequest request) {
    // A JavaScript channel has no trustworthy frame-origin metadata. Deny
    // subframe navigation and allow only known HTTPS main-frame destinations.
    if (!request.isMainFrame || !mounted || !_sameUser) {
      return NavigationDecision.prevent;
    }
    final url = request.url;
    if (_logout || !_authenticated) {
      return WebShellPolicy.isBootstrap(url)
          ? NavigationDecision.navigate
          : NavigationDecision.prevent;
    }
    if (WebShellPolicy.isRoot(url)) {
      unawaited(_controller.loadRequest(WebShellPolicy.discovery));
      return NavigationDecision.prevent;
    }
    if (WebShellPolicy.isLogin(url)) {
      // The hosted app redirects here when its session ends.
      unawaited(_finishLogout());
      return NavigationDecision.prevent;
    }
    // No embedded external browsers, custom schemes, arbitrary JS URLs or
    // redirects to external payment processors in the Android shell.
    return WebShellPolicy.isProductPage(url)
        ? NavigationDecision.navigate
        : NavigationDecision.prevent;
  }

  void _pageStarted(String url) {
    if (!mounted) return;
    ++_documentGeneration;
    unawaited(_releaseStagedMedia());
    if (_logout) {
      if (!WebShellPolicy.isBootstrap(url)) unawaited(_finishLogout());
      return;
    }
    if (_authenticated && WebShellPolicy.isLogin(url)) {
      unawaited(_finishLogout());
      return;
    }
    if ((!_authenticated && !WebShellPolicy.isBootstrap(url)) ||
        (_authenticated && !WebShellPolicy.isProductPage(url))) {
      _fail();
      return;
    }
    setState(() => _progress = 0);
  }

  Future<void> _pageFinished(String url) async {
    final generation = _generation;
    if (!_current(generation) ||
        !_authenticated ||
        !WebShellPolicy.isProductPage(url)) {
      return;
    }
    try {
      final activeUrl = await _controller.currentUrl();
      if (!_current(generation) ||
          !_authenticated ||
          !WebShellPolicy.isProductPage(activeUrl)) {
        return;
      }
      _deadline?.cancel();
      if (!_ready) setState(() => _ready = true);
      _pushChanged();
    } catch (_) {
      if (_current(generation)) _fail();
    }
  }

  bool _mediaCurrent(int document) =>
      _ready &&
      _authenticated &&
      !_logout &&
      !_failed &&
      mounted &&
      _sameUser &&
      document == _documentGeneration;

  Future<void> _releaseStagedMedia() async {
    final files = _stagedMedia.toList();
    _stagedMedia.clear();
    for (final file in files) {
      await widget.mediaPicker?.release(file);
    }
  }

  Future<List<String>> _selectMedia(FileSelectorParams params) async {
    final picker = widget.mediaPicker;
    final document = _documentGeneration;
    if (picker == null || _mediaOpen || !_mediaCurrent(document)) return [];
    _mediaOpen = true;
    File? file;
    try {
      final url = await _controller.currentUrl();
      if (!_mediaCurrent(document) || !WebShellPolicy.isProductPage(url)) {
        return [];
      }
      final request = MediaRequest.fromForm(
        path: WebShellPolicy.trustedUri(url)!.path,
        acceptTypes: params.acceptTypes,
        singleFile: params.mode == FileSelectorMode.open,
        capture: params.isCaptureEnabled,
      );
      if (request == null || !mounted) return [];
      file = await Navigator.of(context).push<File>(
        MaterialPageRoute(
          builder: (_) => MediaPickerPage(
            request: request,
            picker: picker,
            current: () => _mediaCurrent(document),
          ),
        ),
      );
      if (file == null ||
          !_mediaCurrent(document) ||
          await _controller.currentUrl() != url ||
          !_mediaCurrent(document)) {
        return [];
      }
      final uri = file.uri.toString();
      _stagedMedia.add(file);
      file = null;
      // The standard WebView file chooser attaches this explicit selection to
      // the current file input; file/content navigation stays disabled.
      return [uri];
    } catch (_) {
      return [];
    } finally {
      if (file != null) await picker.release(file);
      _mediaOpen = false;
    }
  }

  Future<void> _verifyMedia(String message) async {
    final service = widget.liveness;
    final request = LivenessRequest.parse(message);
    final document = _documentGeneration;
    if (service == null ||
        request == null ||
        _mediaOpen ||
        !_mediaCurrent(document)) {
      return;
    }
    _mediaOpen = true;
    try {
      final url = await _controller.currentUrl();
      if (!_mediaCurrent(document) ||
          !WebShellPolicy.isProductPage(url) ||
          WebShellPolicy.trustedUri(url)?.path !=
              '/features/accounts/profile_management/pages/profile/profile.html' ||
          !mounted) {
        return;
      }
      final outcome =
          await Navigator.of(context).push<LivenessOutcome>(
            MaterialPageRoute(
              builder: (_) => LivenessPage(
                photoId: request.photoId,
                service: service,
                current: () => _mediaCurrent(document),
              ),
            ),
          ) ??
          LivenessOutcome.cancelled;
      if (!_mediaCurrent(document) ||
          await _controller.currentUrl() != url ||
          !_mediaCurrent(document)) {
        return;
      }
      final payload = jsonEncode({
        'requestId': request.requestId,
        'status': outcome.name,
      });
      await _controller.runJavaScript(
        'window.dispatchEvent(new CustomEvent("dateline-native-liveness-result", {detail: $payload}));',
      );
    } catch (_) {
      // A lost document or session cannot receive a result.
    } finally {
      _mediaOpen = false;
    }
  }

  Future<void> _checkInLocation(String message) async {
    final gateway = widget.location;
    final request = CheckInLocationRequest.parse(message);
    final document = _documentGeneration;
    final generation = _generation;
    if (gateway == null ||
        request == null ||
        _mediaOpen ||
        !_mediaCurrent(document) ||
        _openingNotice ||
        WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    _mediaOpen = true;
    final requestClock = Stopwatch()..start();
    bool current() =>
        _mediaCurrent(document) &&
        generation == _generation &&
        requestClock.elapsed < const Duration(seconds: 110);
    try {
      final url = await _controller.currentUrl();
      if (!current() ||
          !WebShellPolicy.isProductPage(url) ||
          !CheckInLocationPolicy.allowsPath(
            WebShellPolicy.trustedUri(url)?.path,
          ) ||
          !mounted) {
        return;
      }
      final result =
          await Navigator.of(context).push<CheckInLocationResult>(
            MaterialPageRoute(
              builder: (_) =>
                  CheckInLocationPage(gateway: gateway, current: current),
            ),
          ) ??
          const CheckInLocationResult.failure(LocationFailure.cancelled);
      if (!current() ||
          await _controller.currentUrl() != url ||
          !current() ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      final payload = jsonEncode(
        result.payload(request.requestId, DateTime.now()),
      );
      // Check again inside the exact document before exposing any coordinates.
      // No data in URL, cache, logs, or other screens.
      await _controller.runJavaScript('''
(() => {
  if (window.top !== window || window.location.href !== ${jsonEncode(url)} ||
      window.sessionStorage.getItem('dateline:native-shell') !== '1') return;
  window.dispatchEvent(new CustomEvent('dateline-native-location-result', {detail: $payload}));
})();
''');
    } catch (_) {
      // Lost documents and sessions must never receive a location.
    } finally {
      _mediaOpen = false;
    }
  }

  Future<void> _onMessage(String raw) async {
    final event = BridgeEvent.parse(raw);
    if (event == null || !mounted || !_sameUser) return;
    final generation = _generation;
    String? currentUrl;
    try {
      currentUrl = await _controller.currentUrl();
    } catch (_) {
      return;
    }
    if (!mounted || generation != _generation || !_sameUser) return;
    final isBootstrap = WebShellPolicy.isBootstrap(currentUrl);
    if (_logout) {
      if (isBootstrap &&
          (event.type == BridgeEventType.challenge ||
              event.type == BridgeEventType.signedOut)) {
        // Bootstrap clears its previous Firebase JS auth state before posting a
        // challenge. No new grant is minted when signing out.
        await _finishLogout();
      }
      return;
    }
    if (_failed) return;
    if (_authenticated) {
      if (event.type == BridgeEventType.signedOut &&
          WebShellPolicy.isProductPage(currentUrl)) {
        await _finishLogout();
      }
      return;
    }
    if (!isBootstrap) return;
    switch (event.type) {
      case BridgeEventType.challenge:
        final challenge = event.challenge!;
        if (!_handshake.begin(challenge)) return;
        try {
          final grant = await widget.issuer.issue(challenge);
          // Async handoff must never cross an account change or navigation.
          if (!_current(generation) ||
              !WebShellPolicy.isBootstrap(await _controller.currentUrl()) ||
              !_current(generation) ||
              !_handshake.markIssued(challenge)) {
            return;
          }
          final payload = jsonEncode(grant.toBootstrapPayload());
          // No URL/query parameter or JS channel ever transports a credential.
          // Exact top-frame checks are repeated within the page at execution.
          await _controller.runJavaScript('''
(() => {
  if (window.top !== window ||
      window.location.href !== "https://dateline-bb0ff.web.app/native/session.html" ||
      typeof window.DatelineNativeSession?.accept !== "function") return;
  window.DatelineNativeSession.accept($payload);
})();
''');
        } catch (_) {
          if (_current(generation)) _fail();
        }
        break;
      case BridgeEventType.ready:
        if (!_handshake.ready(event) || !_current(generation)) return;
        _deadline?.cancel();
        setState(() {
          _authenticated = true;
          _progress = 0;
        });
        _deadline = Timer(const Duration(seconds: 25), () {
          if (_current(generation) && !_ready) _fail();
        });
        // Replace bootstrap history: the Android back button cannot reopen it.
        try {
          await _controller.runJavaScript('''
if (window.top === window &&
    window.location.href === "https://dateline-bb0ff.web.app/native/session.html") {
  window.location.replace(${jsonEncode(WebShellPolicy.discovery.toString())});
}
''');
        } catch (_) {
          _fail();
        }
        break;
      case BridgeEventType.error:
        _fail();
        break;
      case BridgeEventType.signedOut:
        await _finishLogout();
        break;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_logout) {
      if (_notificationsStarted) {
        unawaited(_push?.refresh() ?? Future.value());
      }
      unawaited(_refreshBadge());
    }
  }

  void _pushChanged() {
    if (!mounted || _logout) return;
    setState(() {});
    final notice = _push?.notice;
    if (_ready && notice != null && notice.ref != _lastBadgeRef) {
      _lastBadgeRef = notice.ref;
      unawaited(_refreshBadge());
    }
    final pending = _push?.pending;
    if (_ready && pending != null && !_openingNotice) {
      unawaited(_openNotice(pending));
    }
  }

  Future<void> _refreshBadge() async {
    if (!_ready || !_sameUser || _logout) return;
    try {
      if (!WebShellPolicy.isProductPage(await _controller.currentUrl())) return;
      if (!_ready || !_sameUser || _logout) return;
      await _controller.runJavaScript('''
if (window.top === window && window.location.origin === 'https://dateline-bb0ff.web.app') {
  window.dispatchEvent(new Event('dateline:native-update'));
}
''');
    } catch (_) {}
  }

  Future<void> _openNotice(PushNotice notice) async {
    if (!_ready || !_sameUser || _logout || _openingNotice) return;
    _openingNotice = true;
    _push?.consume(notice);
    try {
      final dateId = await _push?.resolve(notice);
      if (!mounted || !_ready || !_sameUser || _logout) return;
      if (dateId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This update is no longer available.')),
        );
        return;
      }
      await _controller.loadRequest(WebShellPolicy.dateDetail(dateId));
    } catch (_) {
      if (mounted && !_logout) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the update.')),
        );
      }
    } finally {
      _openingNotice = false;
      _pushChanged();
    }
  }

  Future<void> _toggleNotifications() async {
    final push = _push;
    if (push == null || !_ready || _logout || !_notificationsStarted) return;
    if (push.enabled) {
      await push.disable();
      return;
    }
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Date updates'),
        content: const Text(
          'Allow brief notifications for date activity and reminders. Notifications never show names, messages or locations. You can turn them off at any time.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Enable'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted || _logout) return;
    final enabled = await push.enable();
    if (!enabled && mounted && !_logout) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are unavailable. Check permission or try again.',
          ),
        ),
      );
    }
  }

  void _fail() {
    if (!mounted || _logout) return;
    _deadline?.cancel();
    ++_generation;
    setState(() {
      _failed = true;
      _authenticated = false;
      _ready = false;
    });
  }

  Future<void> _beginLogout() async {
    if (_logout || !mounted) return;
    _logout = true;
    ++_generation;
    _deadline?.cancel();
    setState(() {
      _authenticated = false;
      _ready = false;
    });
    // Clear the web SDK's session first; if offline, the isolated WebView is
    // discarded and storage cleared before returning to the native login.
    _deadline = Timer(const Duration(seconds: 8), () {
      unawaited(_finishLogout());
    });
    try {
      await _controller.loadRequest(WebShellPolicy.bootstrap);
    } catch (_) {
      await _finishLogout();
    }
  }

  Future<void> _finishLogout() async {
    if (!mounted || _finishingLogout) return;
    _finishingLogout = true;
    _logout = true;
    ++_generation;
    _deadline?.cancel();
    setState(() {
      _authenticated = false;
      _ready = false;
    });
    for (final clear in <Future<void> Function()>[
      _controller.clearLocalStorage,
      _controller.clearCache,
      () async {
        await WebViewCookieManager().clearCookies();
      },
    ]) {
      try {
        await clear().timeout(const Duration(seconds: 4));
      } catch (_) {
        // Best-effort cleanup; WebView session is discarded on native logout.
      }
    }
    if (!mounted || !_sameUser) return;
    try {
      await _push?.disable();
      await widget.onSignOut();
    } catch (_) {
      if (mounted) {
        setState(() {
          _finishingLogout = false;
          _logout = false;
          _failed = true;
        });
      }
    }
  }

  Future<void> _back() async {
    if (_ready && !_logout && await _controller.canGoBack()) {
      await _controller.goBack();
    }
  }

  @override
  void dispose() {
    ++_generation;
    _deadline?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _push?.removeListener(_pushChanged);
    _push?.dispose();
    unawaited(_releaseStagedMedia());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_back());
    },
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Seven for Two'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: _ready && !_logout ? _back : null,
        ),
        actions: [
          if (_push != null)
            IconButton(
              tooltip: _push!.enabled
                  ? 'Turn off notifications'
                  : 'Enable notifications',
              icon: Icon(
                _push!.enabled
                    ? Icons.notifications_active_outlined
                    : Icons.notifications_off_outlined,
              ),
              onPressed:
                  _ready && !_logout && _notificationsStarted && !_push!.busy
                  ? _toggleNotifications
                  : null,
            ),
          IconButton(
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
            onPressed: _logout ? null : _beginLogout,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_ready && _push?.notice != null)
              NotificationBanner(
                open: () => unawaited(_openNotice(_push!.notice!)),
                dismiss: _push!.dismiss,
              ),
            if (_ready && _progress < 100)
              LinearProgressIndicator(value: _progress / 100),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    ignoring: !_ready,
                    child: Opacity(
                      opacity: _ready ? 1 : 0,
                      child: WebViewWidget(controller: _controller),
                    ),
                  ),
                  if (!_ready)
                    ColoredBox(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 420),
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (!_failed) const CircularProgressIndicator(),
                                const SizedBox(height: 20),
                                Text(
                                  _logout
                                      ? 'Signing out…'
                                      : _failed
                                      ? 'Could not connect to your secure web session.'
                                      : 'Opening your dates…',
                                  textAlign: TextAlign.center,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                if (_failed) ...[
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Retry, or sign in again if your session has expired.',
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 16),
                                  FilledButton(
                                    onPressed: _configured
                                        ? _start
                                        : _configure,
                                    child: const Text('Retry'),
                                  ),
                                  TextButton(
                                    onPressed: _beginLogout,
                                    child: const Text('Sign in again'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
