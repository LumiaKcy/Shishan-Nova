import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';

class SchoolCalendarImage {
  final String id, label, url;
  const SchoolCalendarImage(this.id, this.label, this.url);
}

const schoolCalendarSource = 'https://bksy.hzau.edu.cn/info/1120/12624.htm';

/// The Monday in the first numbered week of the published calendar.
/// In autumn 2026 teaching starts in week two for returning students.
DateTime? recommendedTeachingStart(Term term) =>
    switch ((term.year, term.semester)) {
      (2026, 1) => DateTime(2026, 8, 31),
      (2026, 2) => DateTime(2027, 2, 22),
      _ => null,
    };
const schoolCalendarImages = [
  SchoolCalendarImage(
    '2026-2027',
    '学年校历',
    'https://bksy.hzau.edu.cn/__local/3/03/62/A0BEBEF9D338B9DB26E67A44EA8_E172D4DC_55B30.jpg',
  ),
  SchoolCalendarImage(
    'timetable-2026',
    '作息时间',
    'https://bksy.hzau.edu.cn/__local/5/5E/D6/DBBCA32A56754099618DDC101AA_3BF683A6_38E9D.jpg',
  ),
];

/// 校历图片版权归学校所有，不随应用分发：首次查看时从官网下载，之后可离线查看。
class SchoolCalendarStore {
  final http.Client client;
  final Future<Directory> Function() directory;
  SchoolCalendarStore({
    http.Client? client,
    Future<Directory> Function()? directory,
  }) : client = client ?? http.Client(),
       directory = directory ?? getApplicationSupportDirectory;

  Future<File> _file(SchoolCalendarImage image) async =>
      File('${(await directory()).path}/school-calendar-${image.id}.jpg');

  Future<void> _validate(Uint8List bytes) async {
    if (bytes.isEmpty || bytes.length > 8 * 1024 * 1024) {
      throw const FormatException('图片大小异常');
    }
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
  }

  Future<(Uint8List, DateTime)> load(SchoolCalendarImage image) async {
    try {
      final file = await _file(image);
      final bytes = await file.readAsBytes();
      await _validate(bytes);
      return (bytes, await file.lastModified());
    } catch (_) {
      return refresh(image);
    }
  }

  Future<(Uint8List, DateTime)> refresh(SchoolCalendarImage image) async {
    final response = await client
        .get(Uri.parse(image.url))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) throw const HttpException('无法获取校历图片');
    final bytes = response.bodyBytes;
    await _validate(
      bytes,
    ); // A captcha/error document must never replace a valid image.
    final file = await _file(image);
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
    return (bytes, await file.lastModified());
  }

  void dispose() => client.close();
}
