import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../controllers/campus_controller.dart';
import 'calendar_export.dart';

/// 桌面课程表小部件的数据：只含显示所需字段（课程名、教室、星期、起止时间、周次、开学日期），
/// 不含账号、令牌、成绩。小部件在原生侧按当前时间自行计算“今天上到哪”，应用不必常驻。
///
/// 演示模式不写入：桌面上不应长期显示示例课表。未登录、未导入或退出清除后写入空状态。
String scheduleWidgetPayload(UiState state) {
  final snapshot = state.snapshot;

  if (state.demo || snapshot == null || snapshot.tableAt == 0) {
    return jsonEncode({'v': 1, 'ready': false});
  }
  String? date(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  final courses = <Map<String, Object?>>[];
  for (final c in snapshot.courses) {
    final t = courseTime(c);
    if (t == null || c.day < 1 || c.day > 7) continue;
    courses.add({
      'n': c.name,
      'r': c.room,
      'd': c.day,
      's': c.start,
      'f': t[0],
      't': t[1],
      'w': c.weeks,
    });
  }
  courses.sort(
    (a, b) => (a['d'] as int) != (b['d'] as int)
        ? (a['d'] as int).compareTo(b['d'] as int)
        : (a['f'] as String).compareTo(b['f'] as String),
  );
  return jsonEncode({
    'v': 1,
    'ready': true,
    'term': snapshot.term.label,
    'start': date(snapshot.startDate),
    'courses': courses,
  });
}

enum ScheduleWidgetSize { small, medium }

class ScheduleWidgetStatus {
  final bool canPin;
  final int smallCount;
  final int mediumCount;

  const ScheduleWidgetStatus({
    this.canPin = false,
    this.smallCount = 0,
    this.mediumCount = 0,
  });

  int countFor(ScheduleWidgetSize size) =>
      size == ScheduleWidgetSize.small ? smallCount : mediumCount;
}

/// 监听课表状态，内容变化时推送给原生小部件；相同内容不重复推送。
class ScheduleWidgetSync {
  static const channel = MethodChannel('dev.shishan.campus/schedule_widget');
  final CampusController controller;
  String? _last;

  ScheduleWidgetSync(this.controller) {
    controller.addListener(_sync);
    _sync();
  }

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  void _sync() {
    if (controller.state.restoring) return;
    final payload = scheduleWidgetPayload(controller.state);
    if (payload == _last) return;
    _last = payload;
    if (!_isAndroid) return;
    channel.invokeMethod<void>('update', {'json': payload}).catchError((
      Object _,
    ) {
      // 小部件只是附加展示，失败时下次变化重试。
      _last = null;
    });
  }

  /// 强制把当前应用课表状态同步给原生小部件存储。
  static Future<bool> syncState(UiState state) async {
    if (!_isAndroid) return false;
    try {
      await channel.invokeMethod<void>('update', {
        'json': scheduleWidgetPayload(state),
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 查询系统桌面固定支持情况及各尺寸小部件当前在桌面放置数量。
  static Future<ScheduleWidgetStatus> fetchStatus() async {
    if (!_isAndroid) return const ScheduleWidgetStatus();
    try {
      final raw = await channel.invokeMapMethod<String, dynamic>('status');
      if (raw == null) return const ScheduleWidgetStatus();
      return ScheduleWidgetStatus(
        canPin: raw['canPin'] == true,
        smallCount: (raw['smallCount'] as num?)?.toInt() ?? 0,
        mediumCount: (raw['mediumCount'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return const ScheduleWidgetStatus();
    }
  }

  /// 先确保课表载荷为最新，再请求系统桌面固定指定尺寸小部件。
  static Future<bool> pinWidget(
    ScheduleWidgetSize size, {
    UiState? state,
  }) async {
    if (!_isAndroid) return false;
    if (state != null) {
      await syncState(state);
    }
    try {
      return await channel.invokeMethod<bool>('pin', {'size': size.name}) ==
          true;
    } catch (_) {
      return false;
    }
  }

  /// 打开系统「应用信息」页面，便于小米/澎湃 OS 用户开启桌面快捷方式与自启动权限。
  static Future<bool> openAppSettings() async {
    if (!_isAndroid) return false;
    try {
      return await channel.invokeMethod<bool>('openSettings') == true;
    } catch (_) {
      return false;
    }
  }

  void dispose() => controller.removeListener(_sync);
}
