import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:purefit/features/workout_tracker/domain/gps_track.dart';

abstract class LocationSource {
  /// Null bila siap; selain itu pesan untuk user.
  Future<String?> ensurePermission();
  Stream<TrackPoint> positions();
}

/// Pesan untuk user saat aliran GPS gagal.
String gpsErrorMessage(Object error) {
  if (error is LocationServiceDisabledException) {
    return 'Lokasi HP mati. Nyalakan lokasi supaya jarak terekam.';
  }
  if (error is PermissionDeniedException) {
    return 'Izin lokasi dicabut. Jarak tidak terekam.';
  }
  return 'GPS bermasalah, jarak belum terekam. Coba Stop lalu Mulai lagi.';
}

class GeolocatorLocationSource implements LocationSource {
  @override
  Future<String?> ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return 'GPS mati. Nyalakan lokasi di HP lalu coba lagi.';
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      return 'Izin lokasi ditolak. Aktifkan di pengaturan aplikasi.';
    }
    if (permission == LocationPermission.denied) {
      return 'Izin lokasi diperlukan untuk merekam rute.';
    }
    return null;
  }

  @override
  Stream<TrackPoint> positions() {
    final LocationSettings settings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Foreground service menjaga rekaman tetap jalan saat layar mati.
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        // LocationManager: tidak bergantung pada "Akurasi Lokasi Google" (DECISIONS #57).
        forceLocationManager: true,
        distanceFilter: 5,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'PureFit merekam aktivitas',
          notificationText: 'Rute dan jarak tetap direkam saat layar mati.',
          enableWakeLock: true,
        ),
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.best,
        activityType: ActivityType.fitness,
        distanceFilter: 5,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    } else {
      settings = const LocationSettings(distanceFilter: 5);
    }
    return Geolocator.getPositionStream(locationSettings: settings).map(
      (p) => TrackPoint(
        lat: p.latitude,
        lng: p.longitude,
        altitude: p.altitude,
        accuracy: p.accuracy,
        time: p.timestamp,
      ),
    );
  }
}

class FakeLocationSource implements LocationSource {
  /// Isi untuk mensimulasikan izin ditolak.
  String? permissionMessage;
  final controller = StreamController<TrackPoint>.broadcast();

  FakeLocationSource({this.permissionMessage});

  @override
  Future<String?> ensurePermission() async => permissionMessage;

  @override
  Stream<TrackPoint> positions() => controller.stream;
}

final locationSourceProvider = Provider<LocationSource>(
  (ref) => GeolocatorLocationSource(),
);
