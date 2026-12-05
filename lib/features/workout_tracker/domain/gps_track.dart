import 'dart:math' as math;

class TrackPoint {
  final double lat, lng;
  final double? altitude;
  final double accuracy;
  final DateTime time;

  const TrackPoint({
    required this.lat,
    required this.lng,
    this.altitude,
    required this.accuracy,
    required this.time,
  });
}

double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
  return 2 * r * math.asin(math.sqrt(a));
}

/// Pelacak jarak dari titik GPS: menyaring titik kurang akurat, lompatan,
/// dan jitter saat diam.
class GpsTrack {
  final String activityType;
  GpsTrack(this.activityType);

  static const _maxAccuracy = 25.0;
  static const _elevationHysteresis = 5.0;

  final List<TrackPoint> _points = [];
  final List<int> _splits = [];
  double _distance = 0;
  double _gain = 0;
  double? _refAlt;
  DateTime? _splitStart;

  double get distanceMeters => _distance;
  double get elevationGainMeters => _gain;
  List<int> get splitSeconds => List.unmodifiable(_splits);
  List<TrackPoint> get points => List.unmodifiable(_points);

  double get _maxSpeed => switch (activityType) {
    'walking' => 3.5,
    'cycling' => 20.0,
    _ => 7.0,
  };

  void add(TrackPoint p) {
    if (p.accuracy > _maxAccuracy) return;
    if (_points.isEmpty) {
      _points.add(p);
      _splitStart = p.time;
      _refAlt = p.altitude;
      return;
    }
    final last = _points.last;
    final d = haversineMeters(last.lat, last.lng, p.lat, p.lng);
    final seconds = p.time.difference(last.time).inMilliseconds / 1000;
    // Titik loncat tidak masuk akal dibuang; jalur lanjut dari titik terakhir.
    if (seconds <= 0 || d / seconds > _maxSpeed) return;
    // Jitter saat diam: gerak baru dihitung bila keluar dari kedua lingkaran akurasi.
    if (d < math.max(5, last.accuracy + p.accuracy)) return;

    final before = _distance;
    _distance += d;
    _points.add(p);
    _trackElevation(p.altitude);

    // Waktu lintas tiap 1000 m diinterpolasi linear di antara dua titik.
    var next = (_splits.length + 1) * 1000.0;
    while (_distance >= next) {
      final frac = (next - before) / d;
      final cross = last.time.add(
        Duration(
          microseconds: (p.time.difference(last.time).inMicroseconds * frac)
              .round(),
        ),
      );
      _splits.add(cross.difference(_splitStart!).inMilliseconds ~/ 1000);
      _splitStart = cross;
      next += 1000;
    }
  }

  void _trackElevation(double? alt) {
    if (alt == null) return;
    final ref = _refAlt;
    if (ref == null) {
      _refAlt = alt;
    } else if (alt - ref >= _elevationHysteresis) {
      _gain += alt - ref;
      _refAlt = alt;
    } else if (ref - alt >= _elevationHysteresis) {
      _refAlt = alt;
    }
  }

  List<List<double>> simplifiedRoute({int maxPoints = 1000}) {
    double r5(double v) => (v * 1e5).roundToDouble() / 1e5;
    final n = _points.length;
    final count = n <= maxPoints ? n : maxPoints;
    return [
      for (var i = 0; i < count; i++)
        () {
          final p = _points[count == 1 ? 0 : (i * (n - 1) / (count - 1)).round()];
          return [r5(p.lat), r5(p.lng)];
        }(),
    ];
  }
}

double? paceMinPerKm(double meters, double minutes) =>
    meters < 10 ? null : minutes / (meters / 1000);

double speedKmh(double meters, double minutes) =>
    minutes <= 0 ? 0 : (meters / 1000) / (minutes / 60);
