import 'package:flutter/material.dart';

import '../../../utils/platform/device_location.dart';
import '../domain/check_in_location.dart';

/// A native confirmation before any location request, even when Android
/// permission has already been granted. The web form still saves the check-in.
class CheckInLocationPage extends StatefulWidget {
  const CheckInLocationPage({
    super.key,
    required this.gateway,
    required this.current,
  });
  final LocationGateway gateway;
  final bool Function() current;

  @override
  State<CheckInLocationPage> createState() => _CheckInLocationPageState();
}

class _CheckInLocationPageState extends State<CheckInLocationPage>
    with WidgetsBindingObserver {
  bool _busy = false;
  bool _backgrounded = false;
  bool _cancelled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Android's permission dialog can make the app inactive temporarily.
    // A real departure from the app invalidates the pending fix.
    if (_busy &&
        (state == AppLifecycleState.paused ||
            state == AppLifecycleState.detached ||
            state == AppLifecycleState.hidden)) {
      _backgrounded = true;
    }
  }

  Future<void> _capture() async {
    if (_busy || !widget.current()) return;
    setState(() => _busy = true);
    CheckInLocationResult result;
    bool current() =>
        mounted && !_cancelled && !_backgrounded && widget.current();
    try {
      final fix = await widget.gateway.currentFix(current);
      result = current() && fix.isFresh(DateTime.now())
          ? CheckInLocationResult.success(fix)
          : const CheckInLocationResult.failure(LocationFailure.cancelled);
    } on LocationAccessException catch (e) {
      result = CheckInLocationResult.failure(e.reason);
    } catch (_) {
      result = const CheckInLocationResult.failure(LocationFailure.unavailable);
    }
    if (mounted && !_cancelled && ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(result);
    }
  }

  void _cancel() {
    _cancelled = true;
    Navigator.of(
      context,
    ).pop(const CheckInLocationResult.failure(LocationFailure.cancelled));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) _cancelled = true;
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Date safety check-in')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.location_on_outlined, size: 64),
                const SizedBox(height: 24),
                Text(
                  'Share your current location',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'This check-in shares your current location with anyone holding your safety link. Location is collected only when you choose to check in, not in the background.',
                ),
                const SizedBox(height: 16),
                if (_busy) ...[
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  const Text('Getting your location…'),
                ],
                FilledButton(
                  onPressed: _busy ? null : _capture,
                  child: const Text('Share location and check in'),
                ),
                TextButton(onPressed: _cancel, child: const Text('Cancel')),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
