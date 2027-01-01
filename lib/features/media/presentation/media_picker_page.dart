import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../utils/platform/media_picker.dart';
import '../domain/media_picker.dart';
import '../domain/media_request.dart';

class MediaPickerPage extends StatefulWidget {
  const MediaPickerPage({
    super.key,
    required this.request,
    required this.picker,
    required this.current,
  });
  final MediaRequest request;
  final MediaPicker picker;
  final bool Function() current;

  @override
  State<MediaPickerPage> createState() => _MediaPickerPageState();
}

class _MediaPickerPageState extends State<MediaPickerPage> {
  File? _selected;
  VideoPlayerController? _video;
  String? _error;
  bool _busy = false;
  bool _committed = false;
  bool get _isVideo => widget.request.kind == MediaKind.video;

  Future<void> _choose(MediaSource source) async {
    if (_busy || !widget.current()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    File? file;
    VideoPlayerController? preview;
    try {
      file = await widget.picker.pick(widget.request.kind, source);
      if (file == null) return;
      if (!mounted || !widget.current()) return;
      if (_isVideo) {
        preview = VideoPlayerController.file(file);
        await preview.initialize();
        if (preview.value.duration <= Duration.zero) {
          throw const MediaSelectionException('This video cannot be played.');
        }
      } else {
        // Decode a thumbnail before offering confirmation, rejecting bad files.
        final bytes = await file.readAsBytes();
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: 720,
          allowUpscaling: false,
        );
        final frame = await codec.getNextFrame();
        frame.image.dispose();
        codec.dispose();
      }
      if (!mounted || !widget.current()) return;
      final previous = _selected;
      final previousVideo = _video;
      setState(() {
        _selected = file;
        _video = preview;
      });
      file = null;
      preview = null;
      await previousVideo?.dispose();
      if (previous != null) await widget.picker.release(previous);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is MediaSelectionException
              ? e.message
              : 'Could not open this media. Check permissions and try again.',
        );
      }
    } finally {
      await preview?.dispose();
      if (file != null) await widget.picker.release(file);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    final video = _video;
    final file = _selected;
    if (video != null) unawaited(video.dispose());
    if (!_committed && file != null) unawaited(widget.picker.release(file));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final file = _selected;
    return Scaffold(
      appBar: AppBar(title: Text(widget.request.title)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  _isVideo
                      ? 'Record or choose a video. You can trim and prepare it to 15 seconds in your profile editor.'
                      : 'Take a photo or choose one from your gallery. Review it before returning to your form.',
                ),
                const SizedBox(height: 12),
                if (file != null)
                  if (_video case final video?)
                    Column(
                      children: [
                        AspectRatio(
                          aspectRatio: video.value.aspectRatio,
                          child: VideoPlayer(video),
                        ),
                        IconButton(
                          tooltip: video.value.isPlaying ? 'Pause' : 'Play',
                          icon: Icon(
                            video.value.isPlaying
                                ? Icons.pause
                                : Icons.play_arrow,
                          ),
                          onPressed: () async {
                            if (video.value.isPlaying) {
                              await video.pause();
                            } else {
                              await video.play();
                            }
                            if (mounted) setState(() {});
                          },
                        ),
                      ],
                    )
                  else
                    Image.file(file, height: 260, fit: BoxFit.contain),
                if (_busy) const LinearProgressIndicator(),
                if (_error case final error?)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _choose(MediaSource.camera),
                  icon: Icon(_isVideo ? Icons.videocam : Icons.photo_camera),
                  label: Text(_isVideo ? 'Record video' : 'Take photo'),
                ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _choose(MediaSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Choose from gallery'),
                ),
                FilledButton(
                  onPressed: _busy || file == null || !widget.current()
                      ? null
                      : () {
                          _committed = true;
                          Navigator.of(context).pop(file);
                        },
                  child: Text(_isVideo ? 'Use this video' : 'Use this photo'),
                ),
                TextButton(
                  onPressed: _busy ? null : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
                const Text(
                  'Nothing is uploaded until you submit the existing form.',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
