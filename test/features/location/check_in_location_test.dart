import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sevenfortwo/features/location/location_module.dart';
import 'package:sevenfortwo/utils/platform/device_location.dart';

const requestId = '12345678-1234-1234-1234-123456789abc';
LocationFix fix(
  DateTime capturedAt, {
  double latitude = 3.12,
  double accuracy = 10,
}) => LocationFix(
  latitude: latitude,
  longitude: 101.7,
  accuracy: accuracy,
  capturedAt: capturedAt,
);

class FakeLocation implements LocationGateway {
  int calls = 0;
  bool Function()? guard;
  final result = Completer<LocationFix>();
  @override
  Future<LocationFix> currentFix(bool Function() current) {
    calls++;
    guard = current;
    return result.future;
  }
}

void main() {
  test('location request is bounded, exact and path-restricted', () {
    expect(
      CheckInLocationRequest.parse(
        '{"type":"checkInLocation","requestId":"$requestId"}',
      )?.requestId,
      requestId,
    );
    for (final raw in [
      'not json',
      '{"type":"checkInLocation","requestId":"invalid"}',
      '{"type":"checkInLocation","requestId":"$requestId","latitude":1}',
      List.filled(257, 'x').join(),
    ]) {
      expect(CheckInLocationRequest.parse(raw), isNull);
    }
    expect(
      CheckInLocationPolicy.allowsPath(
        '/features/dating/date_objects/pages/my-dates/my-dates.html',
      ),
      isTrue,
    );
    expect(
      CheckInLocationPolicy.allowsPath(
        '/features/dating/date_lifecycle/pages/date/date.html',
      ),
      isTrue,
    );
    expect(
      CheckInLocationPolicy.allowsPath(
        '/features/safety/share_my_date/pages/dashboard/dashboard.html',
      ),
      isTrue,
    );
    expect(CheckInLocationPolicy.allowsPath('/share/'), isFalse);
    expect(
      CheckInLocationPolicy.allowsPath(
        '/features/accounts/profile_management/pages/profile/profile.html',
      ),
      isFalse,
    );
  });
  test('only finite fresh measured positions are serialized', () {
    final now = DateTime.utc(2027, 1, 2);
    final fresh = fix(now);
    expect(CheckInLocationResult.success(fresh).payload(requestId, now), {
      'requestId': requestId,
      'status': 'success',
      'location': {
        'latitude': 3.12,
        'longitude': 101.7,
        'accuracy': 10.0,
        'capturedAt': now.millisecondsSinceEpoch,
      },
    });
    for (final invalid in [
      fix(now.subtract(const Duration(seconds: 31))),
      fix(now.add(const Duration(seconds: 11))),
      fix(now, latitude: 91),
      fix(now, accuracy: -1),
      fix(now, accuracy: double.nan),
    ]) {
      expect(CheckInLocationResult.success(invalid).payload(requestId, now), {
        'requestId': requestId,
        'status': 'unavailable',
      });
    }
    expect(
      CheckInLocationResult.failure(
        LocationFailure.deniedForever,
      ).payload(requestId, now),
      {'requestId': requestId, 'status': 'deniedForever'},
    );
  });

  Future<void> open(
    WidgetTester tester,
    FakeLocation gateway,
    bool Function() current,
    void Function(CheckInLocationResult?) returned,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () async {
                returned(
                  await Navigator.of(context).push<CheckInLocationResult>(
                    MaterialPageRoute(
                      builder: (_) => CheckInLocationPage(
                        gateway: gateway,
                        current: current,
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Open check-in'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open check-in'));
    await tester.pumpAndSettle();
  }

  testWidgets('no GPS until explicit consent; success returns one fresh fix', (
    tester,
  ) async {
    final gateway = FakeLocation();
    CheckInLocationResult? result;
    await open(tester, gateway, () => true, (value) => result = value);
    expect(gateway.calls, 0);
    expect(
      find.textContaining('anyone holding your safety link'),
      findsOneWidget,
    );
    await tester.tap(find.text('Share location and check in'));
    await tester.pump();
    expect(gateway.calls, 1);
    gateway.result.complete(fix(DateTime.now()));
    await tester.pumpAndSettle();
    expect(result?.fix?.latitude, 3.12);
    expect(result?.failure, isNull);
  });
  testWidgets('cancel invalidates late native fix without returning it', (
    tester,
  ) async {
    final gateway = FakeLocation();
    CheckInLocationResult? result;
    await open(tester, gateway, () => true, (value) => result = value);
    await tester.tap(find.text('Share location and check in'));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(gateway.guard?.call(), isFalse);
    gateway.result.complete(fix(DateTime.now()));
    await tester.pumpAndSettle();
    expect(result?.failure, LocationFailure.cancelled);
    expect(result?.fix, isNull);
    expect(find.text('Open check-in'), findsOneWidget);
  });
  testWidgets(
    'session changes discard results and permission denial contains no fix',
    (tester) async {
      var current = true;
      final gateway = FakeLocation();
      CheckInLocationResult? result;
      await open(tester, gateway, () => current, (value) => result = value);
      await tester.tap(find.text('Share location and check in'));
      await tester.pump();
      current = false;
      gateway.result.complete(fix(DateTime.now()));
      await tester.pumpAndSettle();
      expect(result?.failure, LocationFailure.cancelled);
      expect(result?.fix, isNull);
      final denied = FakeLocation();
      await open(tester, denied, () => true, (value) => result = value);
      await tester.tap(find.text('Share location and check in'));
      await tester.pump();
      denied.result.completeError(
        const LocationAccessException(LocationFailure.denied),
      );
      await tester.pumpAndSettle();
      expect(result?.failure, LocationFailure.denied);
      expect(result?.fix, isNull);
    },
  );
}
