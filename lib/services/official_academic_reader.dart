import 'dart:convert';

import '../models/exams.dart';
import '../models/models.dart';

enum OfficialAcademicPage {
  scores(
    '成绩',
    'jwgl.hzau.edu.cn',
    '/cjcx/cjcx_cxDgXscj.html',
    'https://jwgl.hzau.edu.cn/sso/hnyyxyiotlogin?url=cjcx%2Fcjcx_cxDgXscj.html%3Fgnmkdm%3DN305005%26layout%3Ddefault',
  ),
  exams(
    '考试',
    'byjxyt.hzau.edu.cn',
    '/kwgl/kscx_cxXsksxxIndex.html',
    'http://byjxyt.hzau.edu.cn/swlogin?url=kwgl%2Fkscx_cxXsksxxIndex.html%3Fgnmkdm%3DN358105%26layout%3Ddefault',
  );

  const OfficialAcademicPage(this.label, this.host, this.path, this.entryUrl);
  final String label, host, path, entryUrl;

  String script(Term term) {
    final config = jsonEncode({
      ...term.toJson(),
      'host': host,
      'path': path,
      'scores': this == scores,
    });
    return '''
(() => {
  try {
    return JSON.stringify(($_readGrid)($config));
  } catch (error) {
    const reason = String(error.message || '');
    const property = reason.match(/(?:reading|property) ['"]([a-zA-Z0-9_]+)['"]/);
    const method = reason.match(/([A-Za-z0-9_.]+) is not a function/);
    const detail = method ? ' · ' + method[1] :
        property ? ' · ' + property[1] :
        reason.includes('not iterable') ? ' · 表格集合' : '';
    return JSON.stringify({error: '学校结果页读取失败（' + error.name + detail + '）'});
  }
})()
''';
  }

  List<Map<String, dynamic>> rows(
    Map<String, dynamic> root,
    Term term,
    String? account,
  ) {
    if (root['error'] is String) throw ApiException(root['error'] as String);
    final id = root['studentId'], data = root['rows'];
    if (root['year'] != term.year ||
        root['semester'] != term.semester ||
        root['complete'] != true ||
        data is! List ||
        data.isEmpty ||
        data.length > 5000) {
      throw ApiException('官方结果未完整返回，请重新查询');
    }
    if (id is! String ||
        !RegExp(r'^\d{5,20}$').hasMatch(id) ||
        (account != null && id != account)) {
      throw ApiException('官方教务账号与本机档案不一致');
    }
    return data
        .map((row) {
          if (row is! Map<String, dynamic> ||
              row['xh'] != id ||
              row[this == scores ? 'xnmmc' : 'xnmc'] !=
                  '${term.year}-${term.year + 1}' ||
              row['xqmmc'] != '${term.semester}' ||
              row['kcmc'] is! String ||
              (row['kcmc'] as String).trim().isEmpty) {
            throw ApiException('官方结果的学期、账号或课程信息不完整');
          }
          return row;
        })
        .toList(growable: false);
  }

  List<Score> parseScores(
    Map<String, dynamic> root,
    Term term,
    String? account,
  ) {
    double? number(Object? value) {
      final n = double.tryParse(value?.toString() ?? '');
      return n != null && n.isFinite && n >= 0 ? n : null;
    }

    return rows(root, term, account)
        .where((row) => row['cjsfzf'] != '是')
        .map((row) {
          final value = row['cj'];
          if (value is! String || value.isEmpty) {
            throw ApiException('官方成绩字段未完整返回');
          }
          return Score(
            name: row['kcmc'] as String,
            value: value,
            credit: number(row['xf']),
            gpa: number(row['jd']),
            category: row['kcxzmc']?.toString() ?? '',
          );
        })
        .toList(growable: false);
  }

  ExamResult parseExams(
    Map<String, dynamic> root,
    Term term,
    String? account,
    int now,
  ) => ExamResult.fromResponse(
    ExamScope(term.year, term.semester),
    {'data': rows(root, term, account)},
    now,
    source: 'official',
  );
}

// Read the official jqGrid after the user has run its own query. Checking
// displayed totals prevents a first page or an unfinished load replacing a cache.
const _readGrid = r'''
q => {
  const fail = error => ({error});
  const get = id => document.getElementById(id);
  const text = node => String(node ? node.textContent || '' : '').trim();
  if ((location.protocol !== 'http:' && location.protocol !== 'https:') ||
      location.hostname !== q.host || location.pathname !== q.path) {
    return fail('请打开学校的查询结果页');
  }
  const prefix = q.scores ? '' : 'cx_';
  const year = get(prefix + 'xnm');
  const semester = get(prefix + 'xqm');
  if (!year || year.value !== String(q.year) || !semester || !semester.options ||
      text(semester.options[semester.selectedIndex]) !== String(q.semester)) {
    return fail('请在官方页面选择对应学年学期并点击查询');
  }
  const tables = document.getElementsByTagName('table');
  let grid;
  for (let i = 0; i < tables.length; i++) {
    if (tables[i].id === 'tabGrid' && tables[i].rows) {
      grid = tables[i];
      break;
    }
  }
  const button = get('search_go');
  if (!grid || (button && button.disabled)) {
    return fail('请等官方查询加载完成后再读取');
  }
  const scoreType = get('kcbjdm_cx');
  if (q.scores && (!scoreType || scoreType.value !== '')) {
    return fail('请将课程标记设为全部后查询');
  }
  if (!q.scores) {
    const filters = ['cx_ksmcdmb_id', 'cx_ksrq', 'cx_kch', 'kc_cx'];
    for (let i = 0; i < filters.length; i++) {
      const control = get(filters[i]);
      if (control && String(control.value || '').trim()) {
        return fail('请清除考试名称、日期、课程和地点的附加筛选后查询');
      }
    }
  }
  const keys = q.scores
    ? ['xh', 'xnmmc', 'xqmmc', 'kcmc', 'cj', 'xf', 'jd', 'kcxzmc', 'cjsfzf']
    : ['xh', 'xnmc', 'xqmmc', 'kcmc', 'ksmc', 'kssj', 'cdmc', 'zwh', 'xm', 'bj'];
  // Prefer the grid's structured records when all rows are available.
  // Server-paged grids can leave data empty or omit hidden columns.
  const p = grid.p;
  if (p && !grid.grid?.hDiv?.loading && Array.isArray(p.data) &&
      p.data.length > 0 && p.data.length <= 5000 &&
      Number(p.records) === p.data.length && Number(p.lastpage) === 1 &&
      Number(p.page) === 1 && p.data.every(r => r &&
        keys.every(k => Object.prototype.hasOwnProperty.call(r,k) &&
          (r[k] == null || ['string','number'].includes(typeof r[k])) &&
          !/[<>]/.test(String(r[k]))) &&
        String(r[q.scores ? 'xnmmc' : 'xnmc']) === q.year + '-' + (q.year+1) &&
        String(r.xqmmc) === String(q.semester) && /^\d{5,20}$/.test(String(r.xh)) &&
        String(r.xh) === String(p.data[0].xh) && String(r.kcmc || '').trim() &&
        (!q.scores || String(r.cj ?? '').trim()))) {
    const rows = p.data.map(r => Object.fromEntries(keys.map(k=>[k,String(r[k] ?? '').trim()])));
    return {studentId:rows[0].xh, year:q.year, semester:q.semester, complete:true, rows};
  }
  const nodes = [];
  for (let i = 0; i < grid.rows.length; i++) {
    if (/(^|\s)jqgrow(\s|$)/.test(grid.rows[i].className || '')) {
      nodes.push(grid.rows[i]);
    }
  }
  if (!nodes.length) {
    if (q.scores && !grid.grid?.hDiv?.loading &&
        (p?.records == null || Number(p.records) === 0) &&
        /没有符合条件的?记录|暂无成绩|未查询到成绩|暂无数据|无符合条件的?记录|共\s*0\s*条/.test(text(grid)+' '+text(get('pager_right')))) {
      return {noScores:true,year:q.year,semester:q.semester};
    }
    return fail(/没有符合条件记录/.test(text(grid))
      ? '官方页面显示未查到记录，已保留上次缓存'
      : '请先在官方页面点击查询');
  }
  const pages = text(get('sp_1_pager'));
  const total = /共\s*(\d+)\s*条/.exec(text(get('pager_right')));
  if (pages !== '1' || !total || Number(total[1]) !== nodes.length || nodes.length > 5000) {
    return fail('结果有多页或仍在加载，请调大网页每页条数，待全部记录显示后再读取');
  }
  const rows = [];
  for (let i = 0; i < nodes.length; i++) {
    const row = {};
    const cells = nodes[i].cells;
    for (let j = 0; j < keys.length; j++) {
      const key = keys[j];
      row[key] = '';
      for (let k = 0; k < cells.length; k++) {
        if (cells[k].getAttribute('aria-describedby') === 'tabGrid_' + key) {
          row[key] = text(cells[k]);
          break;
        }
      }
    }
    rows.push(row);
  }
  return {
    studentId: rows[0].xh,
    year: q.year,
    semester: q.semester,
    complete: true,
    rows,
  };
}
''';
