import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'brand_colors.dart';

/// On-demand playback of public application-owned media. No user credentials
/// or private media are handled here. The caller supplies a trusted HTTPS URL.
class PublicVideoPage extends StatefulWidget {
  const PublicVideoPage({
    super.key,
    required this.title,
    required this.source,
    required this.captionAsset,
  });

  final String title;
  final Uri source;
  final String captionAsset;

  @override
  State<PublicVideoPage> createState() => _PublicVideoPageState();
}

class _PublicVideoPageState extends State<PublicVideoPage> {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _captions = true;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    setState(() => _failed = false);
    final old = _controller;
    _controller = null;
    if (old != null) {
      old.removeListener(_changed);
      await old.dispose();
    }
    if (!mounted) return;
    final controller = VideoPlayerController.networkUrl(
      widget.source,
      closedCaptionFile: rootBundle
          .loadString(widget.captionAsset)
          .then(WebVTTCaptionFile.new),
    );
    _controller = controller;
    controller.addListener(_changed);
    try {
      await controller.initialize().timeout(const Duration(seconds: 25));
      if (!mounted || _controller != controller) return;
      await controller.play();
    } catch (_) {
      if (mounted && _controller == controller) {
        setState(() => _failed = true);
      }
    } finally {
      _loading = false;
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    final controller = _controller;
    _controller = null;
    controller?.removeListener(_changed);
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final value = controller?.value;
    final failed = _failed || (value?.hasError ?? false);
    final initialized = value?.isInitialized ?? false;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title),
        actions: [
          if (initialized)
            IconButton(
              tooltip: _captions ? 'Hide captions' : 'Show captions',
              icon: Icon(
                _captions
                    ? Icons.closed_caption
                    : Icons.closed_caption_disabled,
              ),
              onPressed: () => setState(() => _captions = !_captions),
            ),
        ],
      ),
      body: SafeArea(
        child: failed
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Video could not load.',
                      style: TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: _load, child: const Text('Retry')),
                  ],
                ),
              )
            : !initialized || controller == null || value == null
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: BrandColors.champagne),
                    SizedBox(height: 14),
                    Text(
                      'Loading video…',
                      style: TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: Center(
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          AspectRatio(
                            aspectRatio: value.aspectRatio,
                            child: VideoPlayer(controller),
                          ),
                          if (value.isBuffering)
                            const CircularProgressIndicator(
                              color: BrandColors.champagne,
                              semanticsLabel: 'Buffering video',
                            ),
                          if (_captions && value.caption.text.isNotEmpty)
                            Positioned(
                              bottom: 12,
                              left: 12,
                              right: 12,
                              child: Center(
                                child: ClosedCaption(text: value.caption.text),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        IconButton(
                          color: Colors.white,
                          tooltip: value.isPlaying ? 'Pause' : 'Play',
                          icon: Icon(
                            value.isPlaying ? Icons.pause : Icons.play_arrow,
                          ),
                          onPressed: () async {
                            if (value.isPlaying) {
                              await controller.pause();
                            } else {
                              if (value.position >= value.duration) {
                                await controller.seekTo(Duration.zero);
                              }
                              await controller.play();
                            }
                          },
                        ),
                        Expanded(
                          child: VideoProgressIndicator(
                            controller,
                            allowScrubbing: true,
                            colors: const VideoProgressColors(
                              playedColor: BrandColors.champagne,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
