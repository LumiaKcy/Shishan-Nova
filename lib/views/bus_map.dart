import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/live_bus.dart';
import 'campus_layer.dart';

LatLng _point(BusPoint p) => LatLng(30.48 - p.y / 111200, 114.34 + p.x / 95900);

class BusMap extends StatefulWidget {
  final BusLine line;
  final List<BusPoint> cars;
  final Color color;
  final int target;
  final String? focus;
  final ValueChanged<int> select;
  const BusMap({
    super.key,
    required this.line,
    required this.cars,
    required this.color,
    required this.target,
    required this.focus,
    required this.select,
  });
  @override
  State<BusMap> createState() => _BusMapState();
}

class _BusMapState extends State<BusMap> {
  final controller = MapController();
  late final fit = CameraFit.coordinates(
    coordinates: widget.line.stops.map(_point).toList(),
    padding: const EdgeInsets.all(40),
    maxZoom: 17,
  );
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(BusMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    final selected = widget.cars
        .where((p) => p.name == widget.focus)
        .firstOrNull;
    if (oldWidget.target != widget.target || oldWidget.focus != widget.focus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (selected == null && oldWidget.target == widget.target) {
          controller.fitCamera(fit);
          return;
        }
        controller.move(
          _point(selected ?? widget.line.stops[widget.target]),
          16,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final points = widget.line.stops.map(_point).toList();
    final color = widget.color;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 310,
        child: Stack(
          children: [
            FlutterMap(
              mapController: controller,
              options: MapOptions(
                initialCameraFit: fit,
                initialCenter: CampusGeometry.origin,
                initialZoom: 15,
                minZoom: 13,
                cameraConstraint: CameraConstraint.containCenter(
                  bounds: LatLngBounds(
                    const LatLng(30.463, 114.328),
                    const LatLng(30.489, 114.369),
                  ),
                ),
                maxZoom: 19,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                const CampusLayer(),
                PolylineLayer(
                  polylines: [
                    Polyline(
                      points: points,
                      color: color.computeLuminance() > 0.5
                          ? const Color(0xff00675a)
                          : color,
                      strokeWidth: 4,
                      borderColor: Colors.white,
                      borderStrokeWidth: 2,
                    ),
                  ],
                ),
                MarkerLayer(
                  markers: [
                    for (final (i, p) in points.indexed)
                      Marker(
                        point: p,
                        width: 30,
                        height: 30,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => widget.select(i),
                          child: Center(
                            child: Container(
                              width: widget.target == i ? 24 : 14,
                              height: widget.target == i ? 24 : 14,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: widget.target == i
                                    ? Colors.deepOrange
                                    : Colors.white,
                                border: Border.all(
                                  color: widget.target == i
                                      ? Colors.white
                                      : color,
                                  width: 3,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    for (final p in widget.cars)
                      Marker(
                        point: _point(p),
                        width: 66,
                        height: 32,
                        alignment: Alignment.topCenter,
                        child: Material(
                          elevation: 3,
                          color: p.name == widget.focus
                              ? Colors.deepOrange.shade900
                              : const Color(0xff113d35),
                          borderRadius: BorderRadius.circular(12),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.directions_bus_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                              Text(
                                p.name.length > 3
                                    ? p.name.substring(p.name.length - 3)
                                    : p.name,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                                textScaler: TextScaler.noScaling,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            Positioned(
              top: 8,
              right: 8,
              child: IconButton.filledTonal(
                tooltip: '全线视图',
                onPressed: () => controller.fitCamera(fit),
                icon: const Icon(Icons.zoom_out_map),
              ),
            ),
            const Positioned(
              bottom: 0,
              right: 0,
              child: ColoredBox(
                color: Colors.white,
                child: Text(
                  ' © OpenStreetMap contributors · ODbL ',
                  style: TextStyle(fontSize: 11, color: Colors.black),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
