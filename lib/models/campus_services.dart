import 'models.dart';

String serviceText(Map<String, dynamic> row, String key) =>
    row[key]?.toString().trim() ?? '';
Map<String, dynamic> serviceObject(dynamic row) {
  if (row is! Map<String, dynamic>) throw ApiException('服务返回的记录格式不符合预期');
  return row;
}

const roomPeriods = ['1–2节', '3–4节', '5–6节', '7–8节', '9–11节'];

enum RoomStatus { free, busy, exam, borrowed, unknown }

String roomStatusLabel(RoomStatus status) => switch (status) {
  RoomStatus.free => '空闲',
  RoomStatus.busy => '上课',
  RoomStatus.exam => '考试',
  RoomStatus.borrowed => '借用',
  RoomStatus.unknown => '未知',
};

class FreeRoomQuery {
  final DateTime date;
  final int building, floor;
  final String block;
  FreeRoomQuery({
    required DateTime date,
    this.building = 2,
    this.block = 'B',
    this.floor = 1,
  }) : date = DateTime(date.year, date.month, date.day) {
    if (building < 0 ||
        building > 3 ||
        !['A', 'B', 'C'].contains(block) ||
        !availableFloors(building, block).contains(floor)) {
      throw ApiException('请选择有效的教学楼和楼层');
    }
  }
  static const buildings = ['一教', '二教', '三教', '四教'];
  static List<int> availableFloors(int building, String block) => [
    1,
    2,
    3,
    4,
    if (building != 1 && (building != 3 || block == 'B')) 5,
  ];
  bool get hasBlock => building >= 2;
  String get site => '${buildings[building]}${hasBlock ? block : ''}$floor';
  String get dateText =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  Map<String, String> get parameters => {'dateStr': dateText, 'siteName': site};
  String get label =>
      '$dateText · ${buildings[building]}${hasBlock ? '$block座' : ''} · $floor 楼';
}

class FreeRoom {
  final int number;
  final List<RoomStatus> periods;
  const FreeRoom(this.number, this.periods);
  bool freeFor(Set<int> slots) =>
      (slots.isEmpty ? {0, 1, 2, 3, 4} : slots).every(
        (i) => i >= 0 && i < periods.length && periods[i] == RoomStatus.free,
      );
}

List<FreeRoom> parseFreeRooms(
  Map<String, dynamic> response,
  FreeRoomQuery query,
) {
  final nested = response['data'];
  if (nested is Map<String, dynamic> &&
      nested['code'] != null &&
      nested['code'] != 2) {
    throw ApiException(
      serviceText(nested, 'msg').isEmpty
          ? '空教室查询失败'
          : serviceText(nested, 'msg'),
    );
  }
  final rows = Protocol.dataArray(response);
  return List.generate(rows.length, (i) {
    final row = rows[i];
    if (row != null && row is! List) throw ApiException('空教室状态矩阵格式不正确');
    return FreeRoom(
      query.floor * 100 + i + 1,
      List.generate(5, (j) {
        final raw = row is List && j < row.length ? row[j] : null;
        final value = raw is int ? raw : int.tryParse(raw?.toString() ?? '');
        return value != null && value >= 0 && value < 4
            ? RoomStatus.values[value]
            : RoomStatus.unknown;
      }),
    );
  });
}

class RubCourse {
  final String code,
      name,
      teacher,
      classroom,
      room,
      weeks,
      weekday,
      time,
      year,
      semester,
      courseNumber;
  final List<RubArrangement> arrangements;
  final String sourceSchedule;
  const RubCourse({
    required this.code,
    required this.name,
    this.teacher = '',
    this.classroom = '',
    this.room = '',
    this.weeks = '',
    this.weekday = '',
    this.time = '',
    this.year = '',
    this.semester = '',
    this.courseNumber = '',
    this.arrangements = const [],
    this.sourceSchedule = '',
  });
  factory RubCourse.fromJson(Map<String, dynamic> row) {
    final code = serviceText(row, 'classCode'),
        name = serviceText(row, 'cname');
    if (code.isEmpty || name.isEmpty) throw ApiException('课程记录缺少课程名称或教学班代码');
    return RubCourse(
      code: code,
      name: name,
      teacher: serviceText(row, 'tname'),
      classroom: serviceText(row, 'className'),
      room: serviceText(row, 'siteName'),
      weeks: serviceText(row, 'week'),
      weekday: serviceText(row, 'weekday'),
      time: serviceText(row, 'classTime'),
      year: serviceText(row, 'schoolYear'),
      semester: serviceText(row, 'schoolTerm'),
      courseNumber: serviceText(row, 'cno'),
    );
  }
  String get dayLabel {
    final day = int.tryParse(weekday);
    return day != null && day >= 1 && day <= 7
        ? '周${'一二三四五六日'[day - 1]}'
        : weekday;
  }

  String get termLabel {
    final y = int.tryParse(year);
    return '${y != null
        ? '$y–${y + 1}'
        : year.isEmpty
        ? '学年暂未提供'
        : year} · ${semester.isEmpty ? '学期暂未提供' : '第 $semester 学期'}';
  }

  Term? get parsedTerm {
    final y = int.tryParse(year);
    final s = int.tryParse(semester);
    return (y != null && s != null && s >= 1 && s <= 3) ? Term(y, s) : null;
  }

  Course? toCourse() {
    final d = int.tryParse(weekday);
    if (d == null || d < 1 || d > 7) return null;
    final rangeMatch = RegExp(r'(\d+)\s*[-–~至—]\s*(\d+)').firstMatch(time);
    int? start;
    int? length;
    if (rangeMatch != null) {
      start = int.tryParse(rangeMatch.group(1)!);
      final end = int.tryParse(rangeMatch.group(2)!);
      if (start != null && end != null && end >= start) {
        length = end - start + 1;
      }
    } else {
      final singleMatch = RegExp(r'(\d+)').firstMatch(time);
      if (singleMatch != null) {
        start = int.tryParse(singleMatch.group(1)!);
        length = 1;
      }
    }
    if (start == null ||
        length == null ||
        start < 1 ||
        start > 12 ||
        length < 1) {
      return null;
    }
    final clampedLength = (start + length - 1 > 12) ? (12 - start + 1) : length;
    return Course(
      name: name,
      room: room,
      teacher: teacher,
      day: d,
      start: start,
      length: clampedLength,
      weeks: parseWeeks(weeks),
      courseCode: courseNumber,
      manual: true,
    );
  }
}

List<RubCourse> parseRubCourses(Map<String, dynamic> root) =>
    Protocol.dataArray(root)
        .map((r) => RubCourse.fromJson(serviceObject(r)))
        .toList();

class RubArrangement {
  final String name, teacher, room, weeks;
  final int? day, period, length;
  const RubArrangement(
    this.name,
    this.teacher,
    this.room,
    this.weeks,
    this.day,
    this.period,
    this.length,
  );
  factory RubArrangement.fromJson(Map<String, dynamic> r) {
    final list = r['weekList'];
    final weeks = serviceText(r, 'week');
    return RubArrangement(
      serviceText(r, 'name'),
      serviceText(r, 'teacher'),
      serviceText(r, 'room'),
      weeks.isNotEmpty
          ? weeks
          : list is List
          ? list.join('、')
          : '',
      int.tryParse(serviceText(r, 'day')),
      int.tryParse(serviceText(r, 'period')),
      int.tryParse(serviceText(r, 'length')),
    );
  }
  String get schedule {
    final d = day, p = period, n = length;
    return d != null &&
            d >= 1 &&
            d <= 7 &&
            p != null &&
            p >= 1 &&
            n != null &&
            n > 0
        ? '周${'一二三四五六日'[d - 1]} · 第 $p–${p + n - 1} 节'
        : '固定节次暂未提供';
  }

  Course? toCourse({RubCourse? fallback}) {
    final resolvedName = name.isNotEmpty ? name : (fallback?.name ?? '');
    final d = day;
    final p = period;
    final n = length;
    if (resolvedName.isEmpty ||
        d == null ||
        d < 1 ||
        d > 7 ||
        p == null ||
        p < 1 ||
        p > 12 ||
        n == null ||
        n < 1) {
      return null;
    }
    final clampedLength = (p + n - 1 > 12) ? (12 - p + 1) : n;
    final resolvedWeeks = weeks.isNotEmpty ? weeks : (fallback?.weeks ?? '');
    return Course(
      name: resolvedName,
      room: room.isNotEmpty ? room : (fallback?.room ?? ''),
      teacher: teacher.isNotEmpty ? teacher : (fallback?.teacher ?? ''),
      day: d,
      start: p,
      length: clampedLength,
      weeks: parseWeeks(resolvedWeeks),
      courseCode: fallback?.courseNumber ?? '',
      manual: true,
    );
  }
}

class RubDetail {
  final List<RubCourse> courses;
  final List<RubArrangement> arrangements;
  const RubDetail(this.courses, this.arrangements);
  factory RubDetail.fromResponse(
    Map<String, dynamic> root,
    String expectedCode,
  ) {
    final data = Protocol.dataObject(root);
    if (!data.containsKey('rubList') && !data.containsKey('tableRes')) {
      throw ApiException('平台未返回课程安排字段');
    }
    List<dynamic> list(String key) {
      final value = data[key];
      if (value == null) return [];
      if (value is! List) throw ApiException('课程安排格式不正确');
      return value;
    }

    final courses = list('rubList')
        .map((r) => RubCourse.fromJson(serviceObject(r)))
        .toList();
    if (courses.any((c) => c.code != expectedCode)) {
      throw ApiException('返回的教学班与所选课程不一致，请重新搜索');
    }
    return RubDetail(
      courses,
      list('tableRes')
          .map((r) => RubArrangement.fromJson(serviceObject(r)))
          .toList(),
    );
  }
}

class DormRoom {
  final String name, code;
  const DormRoom(this.name, this.code);
  factory DormRoom.fromJson(Map<String, dynamic> row) {
    final name = serviceText(row, 'text'), code = serviceText(row, 'value');
    if (name.isEmpty || code.isEmpty) throw ApiException('寝室记录缺少名称或查询代码');
    return DormRoom(name, code);
  }
  Map<String, dynamic> toJson() => {'text': name, 'value': code};
}

List<DormRoom> parseDormRooms(Map<String, dynamic> root) =>
    Protocol.dataArray(root)
        .map((r) => DormRoom.fromJson(serviceObject(r)))
        .toList();
const dormBuildings = <String, List<String>>{
  '博园': [
    '博01栋',
    '博02栋',
    '博03栋',
    '博04栋',
    '博05栋',
    '博06栋',
    '博07栋',
    '博08栋',
    '博09栋',
    '博10栋',
    '博11栋',
    '博12栋A',
    '博12栋B',
    '博13栋',
    '博14栋',
    '博15栋',
  ],
  '荟园': [
    '荟01栋',
    '荟02栋',
    '荟03栋',
    '荟04栋',
    '荟05栋',
    '荟06栋',
    '荟07栋',
    '荟08栋',
    '荟09栋',
    '荟10栋',
    '荟11栋',
    '荟12栋',
    '荟13栋',
    '荟14栋',
    '荟15栋',
    '荟16栋',
    '荟17栋',
    '荟18栋',
    '荟19栋',
    '荟20栋',
    '荟21栋A',
    '荟21栋B',
  ],
};

class PowerBalance {
  final String name, code, lastTime;
  final double? balance;
  const PowerBalance(this.name, this.code, this.lastTime, this.balance);
  factory PowerBalance.fromResponse(
    Map<String, dynamic> root,
    String expectedCode,
  ) {
    final data = Protocol.dataObject(root),
        code = serviceText(Protocol.dataObject(root), 'code');
    if (code.isNotEmpty && code != expectedCode) {
      throw ApiException('返回的寝室与所选寝室不一致，请重新选择');
    }
    final raw = serviceText(data, 'value');
    final value = double.tryParse(raw);
    if (raw.isNotEmpty && (value == null || !value.isFinite)) {
      throw ApiException('余额格式不正确，请稍后重试');
    }
    return PowerBalance(
      serviceText(data, 'name'),
      code,
      serviceText(data, 'lastTime'),
      value,
    );
  }
  Map<String, dynamic> toJson() => {
    'name': name,
    'code': code,
    'lastTime': lastTime,
    'value': balance,
  };
}

class RunRecord {
  final String term, count, concession, noConcession, plus;
  const RunRecord(
    this.term,
    this.count,
    this.concession,
    this.noConcession,
    this.plus,
  );
  factory RunRecord.fromJson(Map<String, dynamic> r) => RunRecord(
    serviceText(r, 'term'),
    serviceText(r, 'num'),
    serviceText(r, 'concession'),
    serviceText(r, 'noConcession'),
    serviceText(r, 'plus'),
  );
  Map<String, dynamic> toJson() => {
    'term': term,
    'num': count,
    'concession': concession,
    'noConcession': noConcession,
    'plus': plus,
  };
}

class SouthLakeRecords {
  final String name, studentId, className, college;
  final List<RunRecord> records;
  const SouthLakeRecords(
    this.name,
    this.studentId,
    this.className,
    this.college,
    this.records,
  );
  factory SouthLakeRecords.fromResponse(Map<String, dynamic> root) {
    final r = Protocol.dataObject(root),
        items = Protocol.dataObject(root)['items'];
    if (items is! List) throw ApiException('平台未返回有效的南湖跑学期记录');
    return SouthLakeRecords(
      serviceText(r, 'name'),
      serviceText(r, 'schoolId'),
      serviceText(r, 'className'),
      serviceText(r, 'college'),
      items.map((r) => RunRecord.fromJson(serviceObject(r))).toList(),
    );
  }
  Map<String, dynamic> toJson() => {
    'name': name,
    'schoolId': studentId,
    'className': className,
    'college': college,
    'items': records.map((r) => r.toJson()).toList(),
  };
}
