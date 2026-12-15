import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' show LatLng;

/// Pre-project once in the same Web Mercator space used by the bus markers.
class CampusGeometry {
  final paths = <String, List<(Rect, Path)>>{};
  final labels = <String, Offset>{};
  static const origin = LatLng(30.476, 114.35);
  CampusGeometry(String raw, MapCamera camera) {
    final data = jsonDecode(raw) as Map;
    final center = camera.projectAtZoom(origin, 16);
    Offset point(num x, num y) =>
        camera.projectAtZoom(LatLng(y.toDouble(), x.toDouble()), 16) - center;
    for (final entry in (data['layers'] as Map).entries) {
      final items = <(Rect, Path)>[];
      for (final List coords in entry.value) {
        final path = Path()
          ..addPolygon([
            for (int i = 0; i < coords.length; i += 2)
              point(coords[i], coords[i + 1]),
          ], false);
        items.add((path.getBounds(), path));
      }
      paths[entry.key] = items;
    }
    for (final entry in (data['labels'] as Map).entries) {
      labels[entry.key] = point(entry.value[0], entry.value[1]);
    }
  }
}

class CampusLayer extends StatelessWidget {
  const CampusLayer({super.key});
  static CampusGeometry? _ready;
  static final source = rootBundle
      .loadString('assets/campus.json')
      .then(
        (raw) => _ready = CampusGeometry(
          raw,
          MapCamera.initialCamera(const MapOptions()),
        ),
      );
  @override
  Widget build(BuildContext context) {
    final camera = MapCamera.of(context);
    Widget render(CampusGeometry data) =>
        CustomPaint(size: Size.infinite, painter: _Painter(data, camera));
    if (_ready != null) return IgnorePointer(child: render(_ready!));
    return IgnorePointer(
      child: FutureBuilder<CampusGeometry>(
        future: source,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Align(
              alignment: Alignment.topLeft,
              child: Text('离线底图读取失败'),
            );
          }
          if (!snapshot.hasData) return const SizedBox.expand();
          return render(snapshot.requireData);
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  final CampusGeometry data;
  final MapCamera camera;
  _Painter(this.data, this.camera);
  static const styles = {
    'green': (0xffcce6bd, 0.0),
    'water': (0xffa6d9ed, 0.0),
    'sport': (0xff9dd7bd, 0.0),
    'building': (0xffd4d3ca, 0.0),
    'path': (0xfffafbf7, 1.5),
    'road': (0xffffffff, 3.5),
    'main': (0xffffd88d, 5.5),
  };
  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.pow(2, camera.zoom - 16).toDouble();
    final offset = camera.latLngToScreenOffset(CampusGeometry.origin);
    final bounds = Offset.zero & size;
    final visible = Rect.fromPoints(
      -offset / scale,
      (bounds.bottomRight - offset) / scale,
    ).inflate(12);
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawColor(const Color(0xffedf1e7), BlendMode.srcOver);
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    for (final entry in styles.entries) {
      final (color, width) = entry.value;
      if (entry.key == 'path' && camera.zoom < 15) continue;
      final paint = Paint()
        ..color = Color(color)
        ..style = width == 0 ? PaintingStyle.fill : PaintingStyle.stroke
        ..strokeWidth = width / math.sqrt(scale)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (final (box, path) in data.paths[entry.key]!) {
        if (visible.overlaps(box)) canvas.drawPath(path, paint);
      }
    }
    canvas.restore();
    final occupied = <Rect>[Rect.fromLTWH(size.width - 60, 0, 60, 60)];
    for (final entry in data.labels.entries) {
      final p = offset + entry.value * scale;
      if (!bounds.contains(p)) continue;
      if (camera.zoom < 15.5 &&
          !const {
            '南湖',
            '狮子山',
            '图书馆',
            '校医院',
            '博物馆',
            '南湖大道',
            '行政楼',
            '体育馆',
            '华中农业大学西大门',
          }.contains(entry.key)) {
        continue;
      }
      final text = TextPainter(
        text: TextSpan(
          text: entry.key,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xff395450),
            shadows: [
              Shadow(blurRadius: 3, color: Colors.white),
              Shadow(blurRadius: 2, color: Colors.white),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final r = Rect.fromCenter(
        center: p,
        width: text.width,
        height: text.height,
      );
      if (bounds.contains(r.topLeft) &&
          bounds.contains(r.bottomRight) &&
          !occupied.any(r.overlaps)) {
        text.paint(canvas, r.topLeft);
        occupied.add(r.inflate(10));
      }
      text.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter oldDelegate) =>
      camera != oldDelegate.camera || data != oldDelegate.data;
}
