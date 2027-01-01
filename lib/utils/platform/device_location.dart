import 'package:geolocator/geolocator.dart';

/// A single position with its actual measurement time and accuracy. Never
/// persist, log, reverse-geocode or automatically share this value here.
class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracy,
    required this.capturedAt,
  });

  final double latitude;
  final double longitude;
  final double accuracy;
  final DateTime capturedAt;

  bool isFresh(DateTime now) {
    final age = now.difference(capturedAt);
    return latitude.isFinite &&
        latitude.abs() <= 90 &&
        longitude.isFinite &&
        longitude.abs() <= 180 &&
        accuracy.isFinite &&
        accuracy >= 0 &&
        age >= const Duration(seconds: -10) &&
        age <= const Duration(seconds: 30);
  }

  Map<String, Object> toPayload() => {
    'latitude': latitude,
    'longitude': longitude,
    'accuracy': accuracy,
    'capturedAt': capturedAt.millisecondsSinceEpoch,
  };
}

enum LocationFailure { cancelled, disabled, denied, deniedForever, unavailable }

class LocationAccessException implements Exception {
  const LocationAccessException(this.reason);
  final LocationFailure reason;
}

abstract interface class LocationGateway {
  Future<LocationFix> currentFix(bool Function() current);
}

/// Foreground-only, bounded single-fix capture. The caller must obtain consent
/// and supply a live document/session guard. Never use last-known location.
class DeviceLocation implements LocationGateway {
  @override
  Future<LocationFix> currentFix(bool Function() current) async {
    void guard() {
      if (!current()) {
        throw const LocationAccessException(LocationFailure.cancelled);
      }
    }

    guard();
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      guard();
      if (!enabled) {
        throw const LocationAccessException(LocationFailure.disabled);
      }
      var permission = await Geolocator.checkPermission();
      guard();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        guard();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationAccessException(LocationFailure.deniedForever);
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        throw const LocationAccessException(LocationFailure.denied);
      }
      guard();
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      guard();
      final fix = LocationFix(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
        capturedAt: position.timestamp,
      );
      if (!fix.isFresh(DateTime.now())) {
        throw const LocationAccessException(LocationFailure.unavailable);
      }
      return fix;
    } on LocationAccessException {
      rethrow;
    } catch (_) {
      throw const LocationAccessException(LocationFailure.unavailable);
    }
  }
}
