import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Each query owns its result generation; superseded responses and disposed
/// pages can never publish stale data or errors.
class ServiceRequest<T> extends ChangeNotifier {
  T? value;
  String? error;
  bool busy = false;
  bool requested = false;
  int? updatedAt;
  int _generation = 0;
  bool _disposed = false;
  void invalidate() {
    _generation++;
    value = null;
    error = null;
    busy = false;
    requested = false;
    updatedAt = null;
    if (!_disposed) notifyListeners();
  }

  void restore(T data, int? time) {
    if (_disposed || busy) return;
    value = data;
    updatedAt = time;
    requested = true;
    notifyListeners();
  }

  Future<void> run(Future<T> Function() operation) async {
    if (_disposed) return;
    final generation = ++_generation;
    busy = true;
    requested = true;
    error = null;
    notifyListeners();
    try {
      final data = await operation();
      if (!_disposed && generation == _generation) {
        value = data;
        updatedAt = DateTime.now().millisecondsSinceEpoch;
      }
    } catch (e) {
      if (!_disposed && generation == _generation) {
        error = e is ApiException ? e.message : '查询未完成，请检查网络后重试';
      }
    } finally {
      if (!_disposed && generation == _generation) {
        busy = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
