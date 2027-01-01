import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/features/media/media_module.dart';

class Picker implements MediaPicker {
  MediaSource? source;
  bool failing = false;
  @override
  Future<File?> pick(MediaKind kind, MediaSource source) async {
    this.source = source;
    if (failing) throw Exception('private local path');
    return null;
  }

  @override
  Future<void> release(File file) async {}
}

void main() {
  testWidgets('user explicitly starts camera; cancellation returns to picker', (
    tester,
  ) async {
    final picker = Picker();
    await tester.pumpWidget(
      MaterialApp(
        home: MediaPickerPage(
          request: const MediaRequest(MediaPurpose.profilePhoto),
          picker: picker,
          current: () => true,
        ),
      ),
    );
    expect(find.text('Choose a profile photo'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Use this photo'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();
    expect(picker.source, MediaSource.camera);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Use this photo'),
          )
          .onPressed,
      isNull,
    );
  });
  testWidgets(
    'permission or picker failure is sanitized and gallery retry remains available',
    (tester) async {
      final picker = Picker()..failing = true;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaPickerPage(
            request: const MediaRequest(MediaPurpose.checkInPhoto),
            picker: picker,
            current: () => true,
          ),
        ),
      );
      await tester.tap(find.text('Take photo'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Check permissions'), findsOneWidget);
      expect(find.textContaining('private local path'), findsNothing);
      picker.failing = false;
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(picker.source, MediaSource.gallery);
    },
  );
}
