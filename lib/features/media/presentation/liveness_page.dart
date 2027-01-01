import 'package:flutter/material.dart';
import '../domain/liveness.dart';

class LivenessPage extends StatefulWidget {
  const LivenessPage({
    super.key,
    required this.photoId,
    required this.service,
    required this.current,
  });
  final String photoId;
  final LivenessService service;
  final bool Function() current;

  @override
  State<LivenessPage> createState() => _LivenessPageState();
}

class _LivenessPageState extends State<LivenessPage> {
  bool _busy = false;

  Future<void> _start() async {
    if (_busy || !widget.current()) return;
    setState(() => _busy = true);
    final outcome = await widget.service.verify(
      widget.photoId,
      () => mounted && widget.current(),
    );
    if (mounted) Navigator.of(context).pop(outcome);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Verify a profile photo')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const Icon(Icons.verified_user_outlined, size: 64),
                const SizedBox(height: 24),
                Text(
                  'Live selfie check',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Follow the camera instructions to check that your saved photo looks like you. This is not a full identity or safety check.',
                ),
                const SizedBox(height: 16),
                if (_busy) const LinearProgressIndicator(),
                FilledButton(
                  onPressed: _busy ? null : _start,
                  child: const Text('Start live check'),
                ),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(
                          context,
                        ).pop(LivenessOutcome.cancelled),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
