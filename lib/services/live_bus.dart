import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;

class BusPoint {
  final String name;
  final double x, y;
  final DateTime? time;
  final double? speed, heading;
  const BusPoint(
    this.name,
    this.x,
    this.y,
    this.time, {
    this.speed,
    this.heading,
  });
  static BusPoint? read(Map row, {required bool vehicle}) {
    final name = row[vehicle ? 'vi' : 'stationName'];
    final lon = double.tryParse('${row[vehicle ? 'mlng' : 'longitude']}');
    final lat = double.tryParse('${row[vehicle ? 'mlat' : 'latitude']}');
    if (name is! String ||
        name.trim().isEmpty ||
        lon == null ||
        lat == null ||
        !(lon > 114.29 && lon < 114.4 && lat > 30.42 && lat < 30.53)) {
      return null;
    }
    final raw = row['tm']?.toString() ?? '';
    final time = DateTime.tryParse(
      RegExp(r'^\d{4}-\d\d-\d\d[T ]\d\d:\d\d:\d\d(\.\d+)?$').hasMatch(raw)
          ? '$raw+08:00'
          : raw,
    );
    return BusPoint(
      name,
      (lon - 114.34) * 95900,
      (30.48 - lat) * 111200,
      time,
      speed: double.tryParse('${row['speed']}'),
      heading: double.tryParse('${row['directionDegree']}'),
    );
  }

  double distance(BusPoint b) =>
      math.sqrt(math.pow(x - b.x, 2) + math.pow(y - b.y, 2));
  bool fresh(DateTime now) =>
      time != null && now.difference(time!).inSeconds.abs() <= 120;
}

class BusLine {
  final String id, name;
  final List<BusPoint> stops;
  const BusLine(this.id, this.name, this.stops);
  BusPoint nearest(BusPoint p) =>
      stops.reduce((a, b) => a.distance(p) <= b.distance(p) ? a : b);
}

class LiveBus {
  final http.Client client;
  LiveBus(this.client);
  Future<List> _query(String path, {bool post = false}) async {
    final url = Uri.https('car.hzau.edu.cn', '/api/$path');
    final req = http.Request(post ? 'POST' : 'GET', url)
      ..followRedirects = false;
    req.headers['Content-Type'] = 'application/json';
    final response = await client.send(req);
    if (response.statusCode != 200) {
      await response.stream.listen(null).cancel();
      throw const FormatException();
    }
    final data = jsonDecode(utf8.decode(await response.stream.toBytes()));
    if (data is! Map ||
        data['data'] is! List ||
        (data['code'] != null && data['code'] != 200)) {
      throw const FormatException();
    }
    return data['data'] as List;
  }

  Future<List<BusLine>> lines() async {
    final data = await _query('routeStation/getAllStation');
    return parseLines(data);
  }

  static List<BusLine> parseLines(List data) {
    final result = <BusLine>[];
    for (final row in data.whereType<Map>()) {
      if (row['routeStationVOS'] is! List || row['routeId'] == null) continue;
      final stops = (row['routeStationVOS'] as List)
          .whereType<Map>()
          .map((s) => BusPoint.read(s, vehicle: false))
          .whereType<BusPoint>()
          .toList();
      if (stops.length >= 2) {
        result.add(BusLine('${row['routeId']}', '${row['routeName']}', stops));
      }
    }
    if (result.isEmpty) throw const FormatException();
    return result;
  }

  Future<Map<String, List<BusPoint>>> vehicles() async {
    final data = await _query('base/homeMap/statOnlineVehicles', post: true);
    final result = <String, List<BusPoint>>{};
    for (final group in data) {
      if (group is! Map ||
          group['routeId'] == null ||
          group['positions'] is! List) {
        throw const FormatException();
      }
      final rows = group['positions'] as List;
      final points = rows
          .whereType<Map>()
          .map((p) => BusPoint.read(p, vehicle: true))
          .whereType<BusPoint>()
          .toList();
      if (rows.isNotEmpty && points.isEmpty) throw const FormatException();
      result['${group['routeId']}'] = points;
    }
    return result;
  }
}

/// Project onto the closest station chord. Reject ambiguous headings, distant
/// fixes and parked buses. Distances are approximate, not road-network lengths.
typedef Arrival = ({BusPoint car, String toward, int minutes});

extension Predictions on BusLine {
  List<Arrival> arrivals(int target, List<BusPoint> cars, DateTime now) {
    final lengths = [0.0];
    for (int i = 1; i < stops.length; i++) {
      lengths.add(lengths.last + stops[i].distance(stops[i - 1]));
    }
    final results = <Arrival>[];
    for (final car in cars) {
      final speed = car.speed, heading = car.heading;
      if (!car.fresh(now) ||
          now.difference(car.time!).inSeconds.abs() > 60 ||
          speed == null ||
          !(speed >= 3 && speed <= 55) ||
          heading == null ||
          !(heading >= 0 && heading <= 360)) {
        continue;
      }
      double best = 120, progress = 0, alignment = 0;
      int segment = 0;
      final angle = heading * math.pi / 180;
      for (int i = 1; i < stops.length; i++) {
        final a = stops[i - 1], b = stops[i], len = lengths[i] - lengths[i - 1];
        if (len < 1) continue;
        final dx = (b.x - a.x) / len, dy = (b.y - a.y) / len;
        final offset = ((car.x - a.x) * dx + (car.y - a.y) * dy).clamp(
          0.0,
          len,
        );
        final error = car.distance(
          BusPoint('', a.x + offset * dx, a.y + offset * dy, null),
        );
        if (error >= best) continue;
        best = error;
        segment = i;
        progress = lengths[i - 1] + offset;
        alignment = math.sin(angle) * dx - math.cos(angle) * dy;
      }
      final delta = lengths[target] - progress;
      if (alignment.abs() < .55 || delta * alignment <= 0) continue;
      final count = delta > 0 ? target - segment : segment - 1 - target;
      // Assumptions: modest detour, speed limited to campus travel and 20s per stop.
      final seconds =
          delta.abs() * 1.12 * 3.6 / speed.clamp(8, 25) + count * 20;
      results.add((
        car: car,
        toward: (delta > 0 ? stops.last : stops.first).name,
        minutes: math.max(1, (seconds / 60).ceil()),
      ));
    }
    return results..sort((a, b) => a.minutes.compareTo(b.minutes));
  }
}
