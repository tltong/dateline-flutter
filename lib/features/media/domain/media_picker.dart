import 'dart:io';
import 'media_request.dart';

abstract interface class MediaPicker {
  Future<File?> pick(MediaKind kind, MediaSource source);
  Future<void> release(File file);
}
