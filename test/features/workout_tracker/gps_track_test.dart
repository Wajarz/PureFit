import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/workout_tracker/data/workout_repository.dart';
import 'package:purefit/features/workout_tracker/domain/gps_track.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _t0 = DateTime.utc(2026, 1, 1);

TrackPoint _p(
  double lat,
  int sec, {
  double lng = 100,
  double acc = 3,
  double? alt,
}) => TrackPoint(
  lat: lat,
  lng: lng,
  altitude: alt,
  accuracy: acc,
  time: _t0.add(Duration(seconds: sec)),
);

// 1 derajat lintang ~ 111194.9 m.
const _degPerM = 1 / 111194.9;

void main() {
  test('haversine 0.001 derajat lintang ~111.2 m', () {
    expect(haversineMeters(0, 100, 0.001, 100), closeTo(111.2, 1));
  });

  test('diam dengan jitter 3-8 m: jarak < 15 m', () {
    final t = GpsTrack('running');
    for (var i = 0; i < 60; i++) {
      final off = (3 + (i % 6)) * _degPerM * (i.isEven ? 1 : -1);
      t.add(_p(off, i, acc: 8));
    }
    expect(t.distanceMeters, lessThan(15));
  });

  test('titik teleport dibuang, titik berikut lanjut dari titik terakhir', () {
    final t = GpsTrack('running');
    t.add(_p(0, 0));
    t.add(_p(10 * _degPerM, 3));
    t.add(_p(1000 * _degPerM, 4)); // ~990 m dalam 1 detik
    expect(t.distanceMeters, closeTo(10, 0.5));
    t.add(_p(20 * _degPerM, 6));
    expect(t.distanceMeters, closeTo(20, 0.5));
    expect(t.points, hasLength(3));
  });

  test('akurasi 50 m dilewati', () {
    final t = GpsTrack('running');
    t.add(_p(0, 0));
    t.add(_p(50 * _degPerM, 20, acc: 50));
    expect(t.points, hasLength(1));
    expect(t.distanceMeters, 0);
  });

  test('lari 2.5 km pada 3 m/s: 2 split ~333 s', () {
    final t = GpsTrack('running');
    // Titik tiap 30 m / 10 detik.
    for (var i = 0; i <= 83; i++) {
      t.add(_p(i * 30 * _degPerM, i * 10));
    }
    expect(t.distanceMeters, closeTo(2490, 5));
    expect(t.splitSeconds, hasLength(2));
    for (final s in t.splitSeconds) {
      expect(s, closeTo(333, 2));
    }
  });

  test('elevasi: noise +-4 m = 0; naik 10 m ~10; turun tidak dihitung', () {
    final t = GpsTrack('walking');
    var sec = 0;
    var lat = 0.0;
    void step(double alt) {
      lat += 10 * _degPerM;
      t.add(_p(lat, sec += 5, alt: alt));
    }

    for (final a in <double>[100, 104, 97, 101, 96, 100]) {
      step(a);
    }
    expect(t.elevationGainMeters, 0);
    for (var a = 101.0; a <= 110; a++) {
      step(a);
    }
    expect(t.elevationGainMeters, inInclusiveRange(9, 10));
    final gain = t.elevationGainMeters;
    for (var a = 109.0; a >= 100; a--) {
      step(a);
    }
    expect(t.elevationGainMeters, gain);
  });

  test('simplifiedRoute membatasi titik dan menjaga ujung', () {
    final t = GpsTrack('running');
    for (var i = 0; i < 100; i++) {
      t.add(_p(i * 20 * _degPerM, i * 10));
    }
    final r = t.simplifiedRoute(maxPoints: 10);
    expect(r.length, lessThanOrEqualTo(10));
    expect(r.first, [0.0, 100.0]);
    expect(r.last[0], closeTo(99 * 20 * _degPerM, 1e-5));
  });

  test('pace dan kecepatan', () {
    expect(paceMinPerKm(5000, 25), 5.0);
    expect(paceMinPerKm(5, 1), isNull);
    expect(speedKmh(5000, 30), 10.0);
  });

  test('isMissingColumnError', () {
    expect(
      isMissingColumnError(
        const PostgrestException(message: 'x', code: 'PGRST204'),
      ),
      isTrue,
    );
    expect(
      isMissingColumnError(
        const PostgrestException(message: 'column workouts.route does not exist'),
      ),
      isTrue,
    );
    expect(
      isMissingColumnError(const PostgrestException(message: 'timeout')),
      isFalse,
    );
  });
}
