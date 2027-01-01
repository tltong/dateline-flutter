import 'dart:io';

import '../../../utils/platform/media_picker.dart';
import '../domain/media_picker.dart';
import '../domain/media_request.dart';

class NativeMediaPicker implements MediaPicker {
  NativeMediaPicker({DeviceMediaPicker? device})
    : _device = device ?? DeviceMediaPicker();

  final DeviceMediaPicker _device;

  @override
  Future<File?> pick(MediaKind kind, MediaSource source) => _device.select(
    video: kind == MediaKind.video,
    camera: source == MediaSource.camera,
  );

  @override
  Future<void> release(File file) => DeviceMediaPicker.release(file);
}
