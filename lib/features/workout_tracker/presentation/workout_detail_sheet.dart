import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:purefit/features/workout_tracker/domain/gps_track.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

String typeLabel(String type) {
  switch (type) {
    case 'running':
      return 'Lari';
    case 'walking':
      return 'Jalan';
    case 'cycling':
      return 'Sepeda';
    case 'yoga':
      return 'Yoga';
    case 'swimming':
      return 'Renang';
    case 'gym':
    default:
      return 'Gym';
  }
}

IconData typeIcon(String type) {
  switch (type) {
    case 'running':
      return Icons.directions_run;
    case 'walking':
      return Icons.directions_walk;
    case 'cycling':
      return Icons.directions_bike;
    case 'yoga':
      return Icons.self_improvement;
    case 'swimming':
      return Icons.pool;
    case 'gym':
    default:
      return Icons.fitness_center;
  }
}

String formatDuration(double minutes) {
  final totalSeconds = (minutes * 60).round();
  final hours = totalSeconds ~/ 3600;
  final mins = (totalSeconds % 3600) ~/ 60;
  final secs = totalSeconds % 60;
  final mm = mins.toString().padLeft(2, '0');
  final ss = secs.toString().padLeft(2, '0');
  if (hours > 0) {
    return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
  }
  return '$mm:$ss';
}

String formatDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

/// Detik per km -> m'ss".
String formatSplit(int seconds) =>
    "${seconds ~/ 60}'${(seconds % 60).toString().padLeft(2, '0')}\"";

/// Pace (lari/jalan) atau kecepatan (sepeda) dari jarak dan durasi.
String paceText(String type, double km, double minutes) {
  if (type == 'cycling') {
    return '${formatDecimal(speedKmh(km * 1000, minutes), 1)} km/j';
  }
  final pace = paceMinPerKm(km * 1000, minutes);
  return pace == null ? '--:--' : '${formatSplit((pace * 60).round())}/km';
}

Widget _osmTiles() => TileLayer(
  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  userAgentPackageName: 'com.example.purefit',
);

Widget _osmAttribution() => const SimpleAttributionWidget(
  source: Text('OpenStreetMap contributors'),
);

const _noRotate = InteractionOptions(
  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
);

Widget _polyline(BuildContext context, List<LatLng> points) => PolylineLayer(
  polylines: [
    Polyline(
      points: points,
      strokeWidth: 4,
      color: Theme.of(context).colorScheme.primary,
    ),
  ],
);

/// Peta rute tersimpan, dipasang pas ke seluruh rute.
class RouteMap extends StatelessWidget {
  final List<List<double>> route;
  const RouteMap({super.key, required this.route});

  @override
  Widget build(BuildContext context) {
    final points = [for (final p in route) LatLng(p[0], p[1])];
    return SizedBox(
      height: 220,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FlutterMap(
          options: MapOptions(
            initialCameraFit: CameraFit.coordinates(
              coordinates: points,
              padding: const EdgeInsets.all(24),
              maxZoom: 17,
            ),
            interactionOptions: _noRotate,
          ),
          children: [_osmTiles(), _polyline(context, points), _osmAttribution()],
        ),
      ),
    );
  }
}

/// Peta sesi berjalan: kamera mengikuti titik terakhir, zoom tetap milik user.
class LiveRouteMap extends StatefulWidget {
  final List<TrackPoint> points;
  const LiveRouteMap({super.key, required this.points});

  @override
  State<LiveRouteMap> createState() => _LiveRouteMapState();
}

class _LiveRouteMapState extends State<LiveRouteMap> {
  final _controller = MapController();
  bool _ready = false; // controller baru boleh dipakai setelah peta siap

  LatLng get _last => LatLng(widget.points.last.lat, widget.points.last.lng);

  @override
  void didUpdateWidget(LiveRouteMap old) {
    super.didUpdateWidget(old);
    // Geser setelah frame: move() memicu setState di dalam peta.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _ready && widget.points.isNotEmpty) {
        _controller.move(_last, _controller.camera.zoom);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 180,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: FlutterMap(
          mapController: _controller,
          options: MapOptions(
            initialCenter: _last,
            initialZoom: 16,
            interactionOptions: _noRotate,
            onMapReady: () => _ready = true,
          ),
          children: [
            _osmTiles(),
            _polyline(context, [
              for (final p in widget.points) LatLng(p.lat, p.lng),
            ]),
            _osmAttribution(),
          ],
        ),
      ),
    );
  }
}

void showWorkoutDetail(BuildContext context, WorkoutSession s) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SizedBox(
      width: double.infinity,
      child: _WorkoutDetail(session: s),
    ),
  );
}

class _WorkoutDetail extends StatelessWidget {
  final WorkoutSession session;
  const _WorkoutDetail({required this.session});

  @override
  Widget build(BuildContext context) {
    final s = session;
    final scheme = Theme.of(context).colorScheme;
    final route = s.route;
    final splits = s.splitSeconds ?? const <int>[];
    final stats = <(String, String)>[
      ('Durasi', formatDuration(s.durationMinutes)),
      if (s.distanceKm > 0) ('Jarak', '${formatDecimal(s.distanceKm, 2)} km'),
      ('Kalori', '${s.calories.round()} kkal'),
      if (s.distanceKm > 0 &&
          (s.type == 'running' || s.type == 'walking' || s.type == 'cycling'))
        (
          s.type == 'cycling' ? 'Kecepatan' : 'Pace',
          paceText(s.type, s.distanceKm, s.durationMinutes),
        ),
      if (s.elevationGainM != null)
        ('Naik', '${s.elevationGainM!.round()} m'),
    ];
    final small = TextStyle(fontSize: 11, color: scheme.onSurfaceVariant);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${typeLabel(s.type)} · ${formatDate(s.date)}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              for (final (label, value) in stats)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: small),
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          if (route != null && route.length >= 2) ...[
            const SizedBox(height: 16),
            RouteMap(route: route),
          ],
          if (splits.isNotEmpty) ...[
            const SizedBox(height: 16),
            const Text(
              'Split per km',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            for (var i = 0; i < splits.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    SizedBox(width: 56, child: Text('Km ${i + 1}')),
                    Text(formatSplit(splits[i])),
                  ],
                ),
              ),
          ],
          if (s.source != 'gps') ...[
            const SizedBox(height: 16),
            Text(
              s.source == 'demo'
                  ? 'Diperkirakan dari durasi.'
                  : 'Dicatat manual.',
              style: small,
            ),
          ],
        ],
      ),
    );
  }
}
