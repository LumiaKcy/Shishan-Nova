import '../models/exams.dart';
import '../models/models.dart';
import 'calendar_export.dart';

/// 一场考试在课表里的位置。[start]、[length] 是吸附后的节次，真实时间以 [time] 为准。
class ExamSlot {
  final Exam exam;
  final int week;
  final int day;
  final int start;
  final int length;

  /// 起止时间与节次完全一致；为 false 时说明格子是就近吸附的。
  final bool aligned;

  const ExamSlot({
    required this.exam,
    required this.week,
    required this.day,
    required this.start,
    required this.length,
    required this.aligned,
  });

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String get from => _clock(exam.start!);
  String? get to => exam.end == null ? null : _clock(exam.end!);

  /// 学校没给结束时间时只写开始，不推测。
  String get time => to == null ? '$from 开始' : '$from–$to';

  String get periods =>
      length == 1 ? '第 $start 节' : '第 $start–${start + length - 1} 节';

  bool overlaps(int otherDay, int otherStart, int otherLength) =>
      day == otherDay &&
      start < otherStart + (otherLength > 0 ? otherLength : 1) &&
      otherStart < start + length;
}

int _minutes(String clock) {
  final parts = clock.split(':');
  return int.parse(parts[0]) * 60 + int.parse(parts[1]);
}

/// [side] 为 0 比较上课时刻，为 1 比较下课时刻；距离相同取较早的一节。
int _nearestPeriod(DateTime time, int side) {
  final target = time.hour * 60 + time.minute;
  var best = 0;
  for (var i = 1; i < periodTimes.length; i++) {
    if ((_minutes(periodTimes[i][side]) - target).abs() <
        (_minutes(periodTimes[best][side]) - target).abs()) {
      best = i;
    }
  }
  return best + 1;
}

/// 把日期明确的考试放进课表。时间待定、或不在本学期教学周内的考试不放。
List<ExamSlot> examSlots(Iterable<Exam> exams, DateTime? teachingStart) {
  final result = <ExamSlot>[];
  for (final exam in exams) {
    final begin = exam.start;
    if (begin == null) continue;
    final week = currentWeek(teachingStart, begin);
    if (week == null) continue;
    final end = exam.end;
    final first = _nearestPeriod(begin, 0);
    var last = end == null ? first : _nearestPeriod(end, 1);
    if (last < first) last = first;
    final aligned =
        ExamSlot._clock(begin) == periodTimes[first - 1][0] &&
        (end == null || ExamSlot._clock(end) == periodTimes[last - 1][1]);
    result.add(
      ExamSlot(
        exam: exam,
        week: week,
        day: begin.weekday,
        start: first,
        length: last - first + 1,
        aligned: aligned,
      ),
    );
  }
  return result;
}
