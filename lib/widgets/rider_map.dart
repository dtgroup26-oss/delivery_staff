import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../theme.dart';

class MapPin {
  const MapPin({required this.position, required this.text, required this.color, required this.label});
  final Point position;

  /// Shown inside the pin: S, C or the stop number.
  final String text;
  final Color color;

  /// Shown when the pin is tapped.
  final String label;
}

/// OpenStreetMap with pins, the route and the rider. No map key is needed.
class RiderMap extends StatefulWidget {
  const RiderMap({super.key, required this.height, required this.pins, this.line = const [], this.rider});

  final double height;
  final List<MapPin> pins;
  final List<Point> line;
  final Point? rider;

  @override
  State<RiderMap> createState() => _RiderMapState();
}

class _RiderMapState extends State<RiderMap> {
  final _controller = MapController();

  /// Once the rider has moved the map, it is left alone.
  bool _touched = false;

  static LatLng _latLng(Point p) => LatLng(p.lat, p.lng);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<LatLng> _points(RiderMap w) => [
    for (final p in w.pins) _latLng(p.position),
    for (final p in w.line) _latLng(p),
    if (w.rider != null) _latLng(w.rider!),
  ];

  /// Left space for the zoom buttons, top space for the pins (they stand above their point).
  CameraFit? _fit(List<LatLng> points) => points.toSet().length < 2
      ? null
      : CameraFit.coordinates(
          coordinates: points,
          padding: const EdgeInsets.fromLTRB(76, 64, 32, 36),
          maxZoom: 16,
        );

  /// The route and the rider's position arrive after the map: zoom out so that everything is visible.
  @override
  void didUpdateWidget(RiderMap old) {
    super.didUpdateWidget(old);
    final routeChanged = old.line.length != widget.line.length;
    final riderFound = old.rider == null && widget.rider != null;
    if (_touched || !(routeChanged || riderFound)) return;
    final fit = _fit(_points(widget));
    if (fit == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _controller.fitCamera(fit);
    });
  }

  void _zoom(double change) {
    _touched = true;
    final camera = _controller.camera;
    _controller.move(camera.center, camera.zoom + change);
  }

  @override
  Widget build(BuildContext context) {
    final points = _points(widget);
    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: points.isEmpty ? const LatLng(10, 76.3) : points.first,
              initialZoom: points.isEmpty ? 13 : 15,
              initialCameraFit: _fit(points),
              onPositionChanged: (_, byHand) => _touched = _touched || byHand,
              minZoom: 3,
              maxZoom: 19,
              backgroundColor: const Color(0xFFE9EEF1),
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
              ),
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.freshandsafe.rider',
                maxNativeZoom: 19,
              ),
              if (widget.line.length > 1)
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: widget.line.map(_latLng).toList(),
                      strokeWidth: 6,
                      color: AppColors.brand,
                    ),
                  ],
                ),
              MarkerLayer(
                markers: [
                  for (final pin in widget.pins)
                    Marker(
                      point: _latLng(pin.position),
                      width: 40,
                      height: 48,
                      alignment: Alignment.topCenter, // the tip points at the place
                      child: _Pin(pin),
                    ),
                  if (widget.rider != null)
                    Marker(point: _latLng(widget.rider!), width: 24, height: 24, child: const _RiderDot()),
                ],
              ),
              SimpleAttributionLayer(
                builder: (_) => const Text('© OpenStreetMap contributors', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          Positioned(
            left: Space.sm,
            top: Space.sm,
            child: Column(
              spacing: Space.xs,
              children: [
                _ZoomButton(Icons.add, 'Zoom in', () => _zoom(1)),
                _ZoomButton(Icons.remove, 'Zoom out', () => _zoom(-1)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ZoomButton extends StatelessWidget {
  const _ZoomButton(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.white,
    elevation: 2,
    borderRadius: BorderRadius.circular(8),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, size: 24, semanticLabel: label),
      ),
    ),
  );
}

class _Pin extends StatelessWidget {
  const _Pin(this.pin);
  final MapPin pin;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: pin.label,
    triggerMode: TooltipTriggerMode.tap,
    showDuration: const Duration(seconds: 4),
    child: Align(
      alignment: Alignment.topCenter,
      child: Transform.rotate(
        angle: pi / 4,
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: pin.color,
            border: Border.all(color: AppColors.white, width: 3),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(17),
              topRight: Radius.circular(17),
              bottomLeft: Radius.circular(17),
            ),
            boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black45)],
          ),
          child: Transform.rotate(
            angle: -pi / 4,
            child: Text(
              pin.text,
              style: textStyle(FontSize.sm, weight: FontWeight.w800, color: AppColors.white),
            ),
          ),
        ),
      ),
    ),
  );
}

class _RiderDot extends StatelessWidget {
  const _RiderDot();

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xFF1A73E8),
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.white, width: 4),
      boxShadow: const [BoxShadow(spreadRadius: 1, blurRadius: 4, color: Color(0xFF1A73E8))],
    ),
  );
}
