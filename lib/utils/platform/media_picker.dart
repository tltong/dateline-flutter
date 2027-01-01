import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Plugin boundary; all files returned by the picker are copied into a dedicated
/// app-cache directory before being handed back to the requesting form.
class DeviceMediaPicker {
  DeviceMediaPicker({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  static const _channel = MethodChannel('dateline/media');

  Future<bool> cameraAllowed() async =>
      await _channel.invokeMethod<bool>('cameraPermission') == true;

  Future<File?> select({required bool video, required bool camera}) async {
    if (camera && !await cameraAllowed()) {
      throw const MediaSelectionException('Camera permission was not granted.');
    }
    final source = camera ? ImageSource.camera : ImageSource.gallery;
    final selected = video
        ? await _picker.pickVideo(
            source: source,
            maxDuration: const Duration(seconds: 15),
          )
        : await _picker.pickImage(
            source: source,
            maxWidth: 1600,
            maxHeight: 1600,
            imageQuality: 90,
            requestFullMetadata: false,
          );
    if (selected == null) return null;
    final cache = await getTemporaryDirectory();
    try {
      final length = await selected.length();
      final maxLength = video ? 100 * 1024 * 1024 : 25 * 1024 * 1024;
      if (length <= 0 || length > maxLength) {
        throw const MediaSelectionException('Choose a smaller media file.');
      }
      final ext = selected.name.split('.').last.toLowerCase();
      final allowed = video
          ? {'mp4', 'mov', 'webm'}
          : {'jpg', 'jpeg', 'png', 'webp'};
      if (!allowed.contains(ext)) {
        throw MediaSelectionException(
          video
              ? 'Choose an MP4, MOV, or WebM video.'
              : 'Choose a JPEG, PNG, or WebP photo.',
        );
      }
      final dir = await cache.createTemp('dateline-media-');
      try {
        final target = File('${dir.path}/selected.$ext');
        await selected.saveTo(target.path);
        return target;
      } catch (_) {
        await dir.delete(recursive: true);
        rethrow;
      }
    } finally {
      // image_picker copies into the application cache. Never delete a
      // gallery original or follow a symlink outside our private cache.
      await _discardPickerCache(selected, cache);
    }
  }

  static Future<void> _discardPickerCache(
    XFile selected,
    Directory cache,
  ) async {
    try {
      final root = await cache.resolveSymbolicLinks();
      final source = File(selected.path);
      final resolved = await source.resolveSymbolicLinks();
      if (resolved.startsWith('$root/') &&
          await FileSystemEntity.type(selected.path, followLinks: false) ==
              FileSystemEntityType.file) {
        await source.delete();
      }
    } on FileSystemException {
      // Reclaimable system cache, best effort only.
    }
  }

  /// A restarted process cannot safely reattach files selected by an earlier
  /// signed-in user. Clear only our own staging folders before opening a shell.
  static Future<void> discardStale() async {
    try {
      final cache = await getTemporaryDirectory();
      // Android can kill the process while a camera intent is open. A recovered
      // file must never be silently attached to a different account or form.
      try {
        final lost = await ImagePicker().retrieveLostData();
        for (final file in lost.files ?? <XFile>[]) {
          await _discardPickerCache(file, cache);
        }
      } catch (_) {
        // No usable lost data on this platform/session.
      }
      await for (final item in cache.list(followLinks: false)) {
        if (item is Directory &&
            item.uri.pathSegments
                .where((s) => s.isNotEmpty)
                .last
                .startsWith('dateline-media-')) {
          await item.delete(recursive: true);
        }
      }
    } catch (_) {
      // A failed cleanup must not block sign-in; never log media paths.
    }
  }

  static Future<void> release(File file) async {
    final parent = file.parent;
    Directory cache;
    try {
      cache = await getTemporaryDirectory();
    } catch (_) {
      return;
    }
    if (parent.parent.path != cache.path) return;
    // Only delete files from our own dedicated staging directory.
    if (!parent.uri.pathSegments
        .where((s) => s.isNotEmpty)
        .last
        .startsWith('dateline-media-')) {
      return;
    }
    try {
      await parent.delete(recursive: true);
    } on FileSystemException {
      // System cache is reclaimable. Do not expose local paths.
    }
  }
}

class MediaSelectionException implements Exception {
  const MediaSelectionException(this.message);
  final String message;
}
