const sportsScorePageUrl =
    'https://tygl.hzau.edu.cn/main.php?module=stu&title=stu_pe_score';

/// 结构根据已登录健康云体育成绩页核对。只展开成绩明细，不触碰其他操作。
const sportsExtractionScript = r'''
(() => {
  window.__campusSportsRead = null;
  const fail = message => window.__campusSportsRead = {error: message};
  if (location.protocol !== 'https:' || location.hostname !== 'tygl.hzau.edu.cn' || location.pathname !== '/main.php') {
    fail('请先登录健康云，进入体育课 → 体育成绩页面'); return;
  }
  const clean = e => (e?.textContent || '').replace(/\s+/g, ' ').trim();
  const table = [...document.querySelectorAll('table')].find(t => {
    const h = [...(t.rows[0]?.cells || [])].map(clean);
    return h.length === 10 && h[0] === '学年' && h[2] === '体育课程' && h[9] === '详情';
  });
  if (!table) { fail('没有识别到体育成绩表，请进入体育课 → 体育成绩页面'); return; }
  const rows = [...table.rows].filter(r => r.closest('table') === table && r.cells.length === 10 && /^20\d{2}-20\d{2}$/.test(clean(r.cells[0])));
  if (!rows.length || rows.length > 80) { fail('平台没有返回可读取的体育课程，请核对成绩页面'); return; }
  const links = rows.map(r => r.cells[9].querySelector('a'));
  const parts = links.map(a => a?.id?.split('@@'));
  if (parts.some(p => !p || p.length !== 4 || !/^\d+$/.test(p[3])) || new Set(parts.map(p => p[3])).size !== 1) {
    fail('未能核对健康云账号，请刷新成绩页面后重试'); return;
  }
  if (links.some(a => !/^javascript:getresult\(/.test(a.getAttribute('href') || ''))) {
    fail('成绩展开方式已变化，请打开官方页面核对'); return;
  }
  const courses = [];
  const deadline = Date.now() + 57000;
  const detailHeaders = '项目名称|成绩|得分|补考成绩|补考得分|折合分|成绩录入时间';

  function readCourse(index) {
    if (index === links.length) {
      window.__campusSportsRead = {studentId: parts[0][3], courses};
      return;
    }
    const link = links[index];
    if (clean(link).includes('展开')) link.click();
    waitForCourse(index, 0);
  }

  function waitForCourse(index, round) {
    const link = links[index];
    const detail = document.getElementById(link.id + '@@td')?.querySelector('table');
    const columns = [...(detail?.rows[0]?.cells || [])].map(clean).join('|');
    const rowsWithValues = [...(detail?.rows || [])].slice(1)
      .filter(row => row.cells.length === 7 && clean(row.cells[0]));
    if (columns !== detailHeaders || !rowsWithValues.length) {
      if (round >= 60 || Date.now() >= deadline) {
        fail('第 ' + (index + 1) + ' 门体育课明细加载未完成，已保留原成绩。可重试同步。');
        return;
      }
      setTimeout(() => waitForCourse(index, round + 1), 350);
      return;
    }
    const items = rowsWithValues.map(row => {
      const d = [...row.cells].map(clean);
      return {name:d[0], result:d[1], score:d[2], makeupResult:d[3], makeupScore:d[4], converted:d[5], recordedAt:d[6]};
    });
    const c = [...rows[index].cells].map(clean);
    courses.push({year:c[0], semester:Number(c[1]), course:c[2], actualScore:c[3], actualGrade:c[4], termScore:c[5], termGrade:c[6], special:c[7], teacher:c[8], items});
    setTimeout(() => readCourse(index + 1), 150);
  }

  readCourse(0);
})();
''';
