import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shishan_campus/services/live_bus.dart';

Future<void> main() async {
  final api = LiveBus(http.Client());
  try {
    final lines = await api.lines();
    final vehicles = await api.vehicles();
    for (final line in lines) {
      final rows = vehicles[line.id] ?? [];
      stdout.writeln(
        '${line.name}: ${line.stops.length} stations, ${rows.length} vehicles, ${rows.where((v) => v.fresh(DateTime.now())).length} fresh',
      );
    }
  } finally {
    api.client.close();
  }
}
