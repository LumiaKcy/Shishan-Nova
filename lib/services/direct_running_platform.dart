import 'dart:convert';

import '../models/direct_running.dart';

const runningPageUrl =
    'https://tygl.hzau.edu.cn/main.php?module=stu&title=stu_sun_score';
String runningExtractionScript(RunningQuery q) {
  if (!q.valid) throw ArgumentError('Invalid running query');
  return _script.replaceFirst('__QUERY__', jsonEncode(q.toJson()));
}

// 来源：已登录官方页面的可见统计表和 getRecordDetail 函数。仅查询，不打卡或提交申请。
const _script = r'''
(async () => {
 const q=__QUERY__;
 window.__campusSportsRead=null;
 const fail=message=>window.__campusSportsRead={error:message};
 try {
  if(location.protocol!=='https:'||location.hostname!=='tygl.hzau.edu.cn'||location.pathname!=='/main.php'||new URLSearchParams(location.search).get('title')!=='stu_sun_score') {fail('请登录后进入课外锻炼页面');return;}
  const clean=e=>(e?.textContent||'').replace(/\s+/g,' ').trim();
  const tables=[...document.querySelectorAll('table')];
  const profile=tables.find(t=>t.rows[0]&&[...t.rows[0].cells].some(c=>clean(c)==='学号'));
  const fields={};
  for(const row of [...(profile?.rows||[])]){const cells=[...row.cells];for(let i=0;i+1<cells.length;i+=2)fields[clean(cells[i])]=clean(cells[i+1]);}
  const studentId=fields['学号'];
  if(!studentId||!/^\d{5,20}$/.test(studentId)){fail('无法从课外锻炼页面确认学号，请重新登录');return;}
  const table=tables.find(t=>[...(t.rows[0]?.cells||[])].map(clean).join('|')==='学年|学期|环湖跑(801)/次');
  if(!table){fail('未识别到官方环湖跑统计表，请确认已进入课外锻炼');return;}
  const terms=[...table.rows].slice(1).filter(r=>r.closest('table')===table&&r.cells.length===3&&/^20\d\d-20\d\d$/.test(clean(r.cells[0]))).map(r=>({year:clean(r.cells[0]),semester:Number(clean(r.cells[1])),count:clean(r.cells[2]).replace(/\(?\s*查看明细\s*\)?/g,'').trim()}));
  if(!terms.length||terms.length>80){fail('官方页面没有返回可读取的学期统计，未覆盖旧缓存');return;}
  const rows=[]; let total=null,kind=null,property=null;
  const deadline=Date.now()+45000;
  for(let page=1;page<=10;page++){
   const body=new URLSearchParams({stuNo:studentId,eventNo:'801',detailDate:q.date,detailYearTerm:`${q.year}-${q.year+1}-${q.semester}`,trgtPage:String(page),pageSize:'20'});
   const left=deadline-Date.now();if(left<=0)throw Error('timeout');
   const abort=new AbortController(),timer=setTimeout(()=>abort.abort(),Math.min(left,12000));
   let response,data;
   try { response=await fetch('/api.php?module=stu&file=ajax_stu&title=stu_sun_score&action=getRecordDetail&isAjax=1',{method:'POST',credentials:'same-origin',signal:abort.signal,headers:{'Content-Type':'application/x-www-form-urlencoded; charset=UTF-8'},body:body.toString()});if(!response.ok)throw Error('http');data=await response.json(); }
   finally {clearTimeout(timer);}
   if(Number(data.status)!==1)throw Error('status');
   if(data.count==null||data.count==='')throw Error('count');
   const count=Number(data.count),type=data.infoType==='app'?'app':'attendance';
   if(!Number.isInteger(count)||count<0||!type)throw Error('schema');
   const nextProperty=data.infoProperty==null?null:Number(data.infoProperty);
   if(nextProperty!==null&&!Number.isInteger(nextProperty))throw Error('property');
   if(total!==null&&(count!==total||kind!==type||property!==nextProperty))throw Error('changed');
   total=count;kind=type;property=nextProperty;
   const list=data.infoList===''?[]:data.infoList;
   if(!Array.isArray(list)||list.length>20)throw Error('list');
   for(const item of list){const out={};for(const key of ['id','eventname','swaptime','times','location','distrname','costtime','mark','nomark','notmarkreason','dates','distances','runspeed','servresp']){const v=item[key];if(v!=null&&typeof v!=='string'&&typeof v!=='number')throw Error('field');out[key]=v==null?'':String(v);}rows.push(out);}
   if(rows.length>=Math.min(total,200))break;
   if(!list.length)throw Error('partial');
  }
  if(rows.length!==Math.min(total,200))throw Error('partial');
  window.__campusSportsRead={studentId,name:fields['姓名']||'',className:fields['行政班']||'',college:fields['学院']||'',terms,day:{...q,total,kind,property,rows}};
 } catch(e) {fail('官方考勤查询未完成或登录已失效，请确认日期、学期并重试；保留上次缓存');}
})();
''';
