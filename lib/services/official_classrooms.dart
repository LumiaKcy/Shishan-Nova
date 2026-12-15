import 'dart:convert';

class OfficialClassrooms {
  static const host = 'byjxyt.hzau.edu.cn';
  static const path = '/cdjy/cdjy_cxKxcdlb.html';
  static const entryUrl =
      'http://byjxyt.hzau.edu.cn/swlogin?url=cdjy%2Fcdjy_cxKxcdlb.html%3Fgnmkdm%3DN2155%26layout%3Ddefault';

  static String script({
    required String term,
    required int week,
    required int weekday,
    required List<int> periods,
    required String building,
  }) {
    final config = jsonEncode({
      'term': term,
      'week': week,
      'day': weekday,
      'periods': periods,
      'building': building,
    });
    return 'JSON.stringify(($_query)($config))';
  }
}

const _query = r'''
q => {
  const waiting = {state:'waiting'};
  const fail = message => ({state:'error', message});
  if (location.hostname !== 'byjxyt.hzau.edu.cn' ||
      location.pathname !== '/cdjy/cdjy_cxKxcdlb.html') return waiting;
  const get = id => document.getElementById(id);
  const term = get('dm_cx'), building = get('lh'), grid = get('tabGrid');
  const button = get('search_go'), campus = get('xqh_id'), $ = window.jQuery;
  if (!term || !building || !grid || !campus || !button ||
      !$ || !get('gbox_tabGrid')) return waiting;
  const stored = window.shishanOfficialRoomRead;
  if (!stored) {
    if (term.value !== q.term) {
      let exists = false;
      for (let i=0; i<term.options.length; i++) {
        if (term.options[i].value === q.term) exists = true;
      }
      if (!exists) return fail('学校尚未开放所选学期');
      term.value = q.term;
      $(term).trigger('change').trigger('chosen:updated');
      return waiting;
    }
    if (campus.value !== '1') return fail('请选择本部教学区');
    let hasBuilding = false;
    for (let i=0; i<building.options.length; i++) {
      if (building.options[i].value === q.building) hasBuilding = true;
    }
    if (!hasBuilding) return fail('学校页面未提供所选教学楼');
    building.value = q.building;
    $(building).trigger('chosen:updated');
    const select = (id, values) => {
      const table = get(id);
      if (!table) return false;
      const items = table.getElementsByClassName('selectTH');
      let found = 0;
      for (let i=0; i<items.length; i++) {
        const item = items[i], value = Number(item.getAttribute('value'));
        let requested = false;
        for (let j=0; j<values.length; j++) {
          if (value === values[j]) requested = true;
        }
        const usable = requested && !item.classList.contains('displaynone');
        item.classList.toggle('ui-selected', usable);
        if (usable) found++;
      }
      return found === values.length;
    };
    if (!select('selectTR_ZC',[q.week])) return fail('学校未开放所选日期所在的教学周');
    if (!select('selectTR_XQJ',[q.day]) || !select('selectTR_JC',q.periods)) {
      return fail('学校未开放所选节次');
    }
    const state = {ready:false,failed:false,rows:[],page:1,total:null};
    window.shishanOfficialRoomRead = state;
    // Observe the real grid after the school's own read-only query button runs.
    $(grid).on('jqGridLoadComplete.shishanRooms', function (event, data) {
      if (!data || !Array.isArray(data.items)) {
        state.failed = true;
        return;
      }
      const page = Number(data.currentPage);
      const total = Number(data.totalResult);
      if (page !== state.page || !Number.isInteger(total) || total < 0 ||
          total > 2000 || (state.total !== null && total !== state.total)) {
        state.failed = true;
        return;
      }
      state.total = total;
      for (let i=0; i<data.items.length; i++) {
        const row = data.items[i];
        state.rows.push({
          name:String(row.cdmc || '').trim(),code:String(row.cdbh || '').trim(),
          floor:String(row.lch || '').trim(),seats:String(row.zws ?? '').trim(),
          building:String(row.jxlmc || '').trim()
        });
      }
      state.ready = true;
    });
    $(grid).on('jqGridLoadError.shishanRooms', function () {state.failed = true;});
    button.click();
    return waiting;
  }
  if (term.value !== q.term || building.value !== q.building) {
    return fail('学校页面的查询条件已变更，请返回后重试');
  }
  if (stored.failed) return fail('学校没有完整返回教室查询结果');
  if (!stored.ready) return waiting;
  if (stored.rows.length === stored.total) {
    return {state:'done',rows:stored.rows};
  }
  const pager = get('next_pager');
  if (!pager || pager.classList.contains('ui-state-disabled') ||
      stored.rows.length > stored.total || stored.page >= 140) {
    return fail('学校的教室分页未完整返回');
  }
  stored.ready = false;
  stored.page++;
  pager.click();
  return waiting;
}
''';
