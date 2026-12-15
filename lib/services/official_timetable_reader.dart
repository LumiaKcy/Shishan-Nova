import 'dart:convert';

import '../models/models.dart';
import '../models/official_timetable.dart';

/// Verified on the school's rendered student timetable, 2026-11-18.
/// Reads DOM only; no credentials, page globals or hidden session fields.
class OfficialTimetableReader {
  static const portalUrl = 'https://jyjx.hzau.edu.cn/';
  static const host = 'byjxyt.hzau.edu.cn';
  static const path = '/kbcx/xskbcx_cxXskbcxIndex.html';
  static const entryUrl =
      'http://byjxyt.hzau.edu.cn/swlogin?url=kbcx%2Fxskbcx_cxXskbcxIndex.html%3Fgnmkdm%3DN2151%26layout%3Ddefault';

  static String script(Term q) =>
      'JSON.stringify(($_reader)(${jsonEncode(q.toJson())}))';

  static Map<String, dynamic> normalize(
    Map<String, dynamic> raw,
    Term term,
    String? account,
  ) {
    if (raw['error'] != null) throw ApiException('${raw['error']}');
    final blocks = raw['blocks'], other = raw['other'];
    if (blocks is! List ||
        other is! List ||
        blocks.length > 2000 ||
        other.length > 50) {
      throw ApiException('官方课表内容未完整返回');
    }
    final courses = <Map<String, dynamic>>[],
        unscheduled = <Map<String, dynamic>>[];
    for (final item in blocks) {
      if (item is! Map) throw ApiException('课程格式变化，未覆盖旧课表');
      final r = Map<String, dynamic>.from(item);
      final timeline = _text(r, 'timeline');
      final time = RegExp(r'^\s*\((\d+)-(\d+)节\)\s*(.+)$').firstMatch(timeline);
      if (time == null) throw ApiException('无法识别课程节次，未覆盖旧课表');
      final start = int.parse(time[1]!), end = int.parse(time[2]!);
      final creditText = _text(r, 'credit');
      final credit = creditText.isEmpty ? null : double.tryParse(creditText);
      if (creditText.isNotEmpty &&
          (credit == null || !credit.isFinite || credit < 0)) {
        throw ApiException('课程学分格式变化，未覆盖旧课表');
      }
      courses.add(
        Course(
          name: _text(r, 'name').replaceFirst(RegExp(r'[☆○□△◇]+$'), '').trim(),
          day: r['day'] is int ? r['day'] as int : 0,
          start: start,
          length: end - start + 1,
          weeks: parseWeeks(time[3]!),
          room: _text(r, 'room'),
          teacher: _text(r, 'teacher'),
          assessment: _text(r, 'assessment'),
          credit: credit,
        ).toJson(),
      );
    }
    for (final group in other) {
      if (group is! String) throw ApiException('其他课程格式变化');
      for (final detail
          in group.split(';').map((s) => s.trim()).where((s) => s.isNotEmpty)) {
        final match = RegExp(r'^(.+?)[☆○□△◇](.*)$').firstMatch(detail);
        if (match == null) throw ApiException('无法完整识别无固定时间课程，未覆盖旧课表');
        final teacher = RegExp(r'^(.*?)[（(]共\d+周[）)]').firstMatch(match[2]!);
        unscheduled.add(
          UnscheduledCourse(
            name: match[1]!.trim(),
            teacher: teacher?[1]?.trim() ?? '',
            details: detail,
          ).toJson(),
        );
      }
    }
    final root = <String, dynamic>{
      'studentId': raw['studentId'],
      'year': raw['year'],
      'semester': raw['semester'],
      'complete': true,
      'courses': courses,
      'unscheduled': unscheduled,
    };
    // Empty/closed/unidentifiable timetable never clears an existing cache.
    OfficialTimetable.parse(root, term, account);
    return root;
  }

  static String _text(Map<String, dynamic> r, String key) {
    final v = r[key];
    if (v is! String) throw ApiException('官方课程字段格式变化，未覆盖旧课表');
    return v.trim();
  }

  static List<int> parseWeeks(String raw) {
    final values = <int>{};
    for (final part
        in raw
            .replaceAll('（', '(')
            .replaceAll('）', ')')
            .replaceAll('，', ',')
            .split(',')) {
      final match = RegExp(r'^(\d+)(?:-(\d+))?周(?:\(([单双])\))?$')
          .firstMatch(part.trim());
      if (match == null) throw ApiException('无法完整识别课程周次，未覆盖旧课表');
      final start = int.parse(match[1]!),
          end = int.parse(match[2] ?? match[1]!);
      if (start < 1 || end < start || end > 60) {
        throw ApiException('课程周次超出支持范围');
      }
      for (var week = start; week <= end; week++) {
        if (match[3] == '单' && week.isEven || match[3] == '双' && week.isOdd) {
          continue;
        }
        values.add(week);
      }
    }
    return values.toList()..sort();
  }
}

const _reader = r'''
q => {
 const clean=e=>(e?.textContent||'').replace(/\s+/g,' ').trim(),fail=error=>({error});
 if(!['http:','https:'].includes(location.protocol)||location.hostname!=='byjxyt.hzau.edu.cn'||location.pathname!=='/kbcx/xskbcx_cxXskbcxIndex.html')return fail('请进入官方学生课表查询');
 const y=document.querySelector('#xnm'),s=document.querySelector('#xqm');
 if(y?.value!==String(q.year)||clean(s?.selectedOptions[0])!==String(q.semester))return fail('请在官方页面查询所选学期后再读取');
 const tables=[...document.querySelectorAll('table[id^="kbgrid_table_"]')];
 if(!tables.length)return fail('课表尚未加载或本学期未开放，已保留旧课表');
 const ids=new Set(),blocks=[],other=[];
 for(const table of tables){
  const header=clean(table.querySelector('.timetable_title')),id=header.match(/学号[：:]\s*(\d{5,20})(?!\d)/),term=header.match(/(20\d\d)-(20\d\d)学年第([12])学期/);
  if(!id||!term||Number(term[1])!==q.year||Number(term[2])!==q.year+1||Number(term[3])!==q.semester)return fail('课表身份或学期未能确认，已保留旧课表');
  ids.add(id[1]);
  for(const b of table.querySelectorAll('.timetable_con')){
   const cell=b.closest('td'),day=Number(cell?.id?.split('-')[0]),fields={};
   for(const p of b.querySelectorAll('p')){const label=p.querySelector('[title]')?.getAttribute('title');if(label)fields[label]=clean(p);}
   blocks.push({name:clean(b.querySelector('.title')),day,timeline:fields['节/周']||'',room:fields['上课地点']||'',teacher:fields['教师']||'',assessment:fields['考核方式']||'',credit:fields['学分']||''});
  }
  for(const t of table.querySelectorAll('.timetable_title')){const text=clean(t);if(/^其它课程[：:]/.test(text))other.push(text.replace(/^其它课程[：:]\s*/,''));}
 }
 if(ids.size!==1)return fail('课表包含不同账号，已保留旧课表');
 return {studentId:[...ids][0],year:q.year,semester:q.semester,blocks,other};
}
''';
