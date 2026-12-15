import '../models/models.dart';

/// 本研平台（byjxyt.hzau.edu.cn）课程补充。
///
/// 读取考核方式（khfsmc）、学分（xf）及无固定时间的课程。
class TeachingPlatform {
  static const host = 'byjxyt.hzau.edu.cn';
  static const timetablePath = '/kbcx/xskbcx_cxXskbcxIndex.html';
  static const timetableUrl =
      'http://$host$timetablePath?gnmkdm=N2151&layout=default';

  /// 平台返回的学期必须与已导入课表一致，否则拒绝，避免把别的学期的考核方式写进来。
  static List<CourseMetadata> parse(Map<String, dynamic> root, Term expected) {
    if (root['error'] != null) {
      throw PlatformException(root['error'].toString());
    }
    if (_int(root['year']) != expected.year ||
        _int(root['semester']) != expected.semester) {
      throw const PlatformException('平台课程学期与已导入课表不一致，请选择正确学期');
    }
    final rows = root['courses'];
    if (rows is! List) throw const PlatformException('没有读取到平台课程，请登录后进入学生课表查询');
    if (rows.isEmpty) throw const PlatformException('平台没有返回本学期课程，请核对学期和访问权限');
    final result = <CourseMetadata>[];
    for (final raw in rows) {
      if (raw is! Map) continue;
      final r = raw.cast<String, dynamic>();
      String value(String key) =>
          r[key] == null ? '' : r[key].toString().trim();
      final name = value('name').isNotEmpty
          ? value('name')
          : normalizedCourseName(value('details'));
      if (name.isEmpty) throw const PlatformException('平台课程缺少名称，无法安全匹配');
      final credit = double.tryParse(value('credit'));
      final m = CourseMetadata(
        name: name,
        teacher: value('teacher'),
        assessment: value('assessment'),
        credit: credit != null && credit.isFinite && credit >= 0
            ? credit
            : null,
        courseCode: value('courseCode'),
        unscheduled: r['unscheduled'] == true,
        details: value('details'),
      );
      if (!result.any((e) => _same(e, m))) result.add(m);
    }
    return result;
  }

  /// 按课程代码，再按规范化课程名（同名时用教师区分）匹配；
  /// 候选记录的考核方式或学分互相矛盾时不填，宁缺毋错。
  static MergeResult merge(Snapshot snapshot, List<CourseMetadata> records) {
    CourseMetadata? find(String name, String code, String teacher) {
      var candidates = code.isNotEmpty
          ? records.where((r) => r.courseCode == code).toList()
          : <CourseMetadata>[];
      if (candidates.isEmpty) {
        candidates = records
            .where(
              (r) =>
                  normalizedCourseName(r.name) == normalizedCourseName(name) &&
                  (code.isEmpty || r.courseCode.isEmpty),
            )
            .toList();
      }
      final byTeacher = candidates
          .where(
            (r) =>
                teacher.trim().isNotEmpty && r.teacher.trim() == teacher.trim(),
          )
          .toList();
      if (byTeacher.isNotEmpty) candidates = byTeacher;
      if (candidates.isEmpty) return null;
      final forms = candidates
          .map((r) => r.assessment)
          .where((a) => a.isNotEmpty)
          .toSet();
      final credits = candidates
          .map((r) => r.credit)
          .whereType<double>()
          .toSet();
      if (forms.length > 1 || credits.length > 1) return null;
      return CourseMetadata(
        name: candidates.first.name,
        teacher: candidates.first.teacher,
        assessment: forms.isEmpty ? '' : forms.first,
        credit: credits.isEmpty ? null : credits.first,
        courseCode: candidates.first.courseCode,
      );
    }

    var changed = 0;
    var matched = 0;
    final courses = snapshot.courses.map((c) {
      final m = find(c.name, c.courseCode, c.teacher);
      if (m == null) return c;
      matched++;
      final updated = c.copyWith(
        assessment: m.assessment.isNotEmpty ? m.assessment : c.assessment,
        credit: m.credit ?? c.credit,
      );
      if (updated != c) changed++;
      return updated;
    }).toList();
    final others = snapshot.unscheduledCourses.map((c) {
      final m = find(c.name, c.courseCode, c.teacher);
      if (m == null) return c;
      matched++;
      final updated = c.copyWith(
        assessment: m.assessment.isNotEmpty ? m.assessment : c.assessment,
        credit: m.credit ?? c.credit,
      );
      if (updated != c) changed++;
      return updated;
    }).toList();
    var added = 0;
    for (final m in records.where((r) => r.unscheduled)) {
      final key = normalizedCourseName(m.name);
      if (others.any((o) => normalizedCourseName(o.name) == key) ||
          courses.any((c) => normalizedCourseName(c.name) == key)) {
        continue;
      }
      others.add(
        UnscheduledCourse(
          name: m.name,
          teacher: m.teacher,
          assessment: m.assessment,
          courseCode: m.courseCode,
          details: m.details,
          credit: m.credit,
        ),
      );
      added++;
    }
    final names = {
      ...courses.map((c) => normalizedCourseName(c.name)),
      ...others.map((c) => normalizedCourseName(c.name)),
    };
    final assessed = {
      ...courses
          .where((c) => c.assessment.isNotEmpty)
          .map((c) => normalizedCourseName(c.name)),
      ...others
          .where((c) => c.assessment.isNotEmpty)
          .map((c) => normalizedCourseName(c.name)),
    };
    final missing = names.difference(assessed).length;
    return MergeResult(
      snapshot.copyWith(
        courses: courses,
        unscheduledCourses: others,
        courseMetadata: records,
        metadataAt: DateTime.now().millisecondsSinceEpoch,
      ),
      changed: changed + added,
      matched: matched,
      added: added,
      withoutAssessment: missing,
    );
  }

  /// 只在平台学生课表页执行；调用平台页面自身的查询，不读取密码框或 Cookie。
  static String extractionScript(Term term) =>
      '''
(function(){
  if(location.hostname!=='$host'||location.pathname.indexOf('$timetablePath')!==0)return false;
  window.__campusCourseImport=null;
  var year=document.querySelector('#xnm'),sem=document.querySelector('#xqm');
  var yo=year&&Array.from(year.options).find(function(o){return parseInt(o.value,10)===${term.year};});
  var so=sem&&Array.from(sem.options).find(function(o){return o.textContent.trim()==='${term.semester}'||o.textContent.replace(/\\s/g,'')==='第${term.semester}学期';});
  if(!yo||!so){window.__campusCourseImport={error:'找不到课表对应的学年学期，请确认平台已开放该学期'};return false;}
  fetch('/kbcx/xskbcx_cxXsKb.html?gnmkdm=N2151',{method:'POST',credentials:'same-origin',
    headers:{'Content-Type':'application/x-www-form-urlencoded;charset=UTF-8','X-Requested-With':'XMLHttpRequest'},
    body:'xnm='+encodeURIComponent(yo.value)+'&xqm='+encodeURIComponent(so.value)})
  .then(function(r){if(!r.ok)throw Error();return r.json();}).then(function(data){
    if(!data.xsxx||String(data.xsxx.XNM)!==String(yo.value)||String(data.xsxx.XQM)!==String(so.value))throw Error();
    var text=function(v){return v==null?'':String(v).replace(/<[^>]*>/g,'').trim();};
    var row=function(r,other){return {name:text(r.kcmc),teacher:text(r.xm),assessment:text(r.khfsmc),credit:r.xf==null?null:r.xf,
      courseCode:text(r.kch),unscheduled:other,details:text(r.qtkcgs||r.sjkcgs||r.jxhjkcgs)};};
    var list=(data.kbList||[]).map(function(r){return row(r,false);});
    (data.sjkList||[]).concat(data.jxhjkcList||[]).forEach(function(r){
      var m=row(r,true);if(!m.name&&m.details)m.name=m.details.split(/[◇☆○□△]/)[0];if(m.name)list.push(m);
    });
    window.__campusCourseImport={studentId:text(data.xsxx.XH),year:${term.year},semester:${term.semester},courses:list};
  }).catch(function(){window.__campusCourseImport={error:'读取失败，请确认已登录本研平台并可查询本学期课表'};});
  return true;
})()''';

  static int? _int(Object? v) => v is int ? v : int.tryParse('${v ?? ''}');
  static bool _same(CourseMetadata a, CourseMetadata b) =>
      a.name == b.name &&
      a.teacher == b.teacher &&
      a.assessment == b.assessment &&
      a.credit == b.credit &&
      a.courseCode == b.courseCode &&
      a.unscheduled == b.unscheduled &&
      a.details == b.details;
}

class MergeResult {
  final Snapshot snapshot;
  final int changed;
  final int matched;
  final int added;
  final int withoutAssessment;
  const MergeResult(
    this.snapshot, {
    required this.changed,
    required this.matched,
    required this.added,
    required this.withoutAssessment,
  });
}

class PlatformException implements Exception {
  final String message;
  const PlatformException(this.message);
  @override
  String toString() => message;
}
