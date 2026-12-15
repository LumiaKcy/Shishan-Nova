import 'dart:convert';

import '../models/models.dart';

/// Uses the official page's own read-only query button and its term options.
String officialQueryFormScript({
  required String host,
  required String path,
  required Term term,
  required bool exams,
}) {
  final query = jsonEncode({
    ...term.toJson(),
    'host': host,
    'path': path,
    'prefix': exams ? '#cx_' : '#',
  });
  return '($_form)($query)';
}

const _form = r'''
query => {
  if (location.hostname !== query.host || location.pathname !== query.path ||
      !['https:', 'http:'].includes(location.protocol)) return 'waiting';
  const year = document.querySelector(query.prefix + 'xnm');
  const term = document.querySelector(query.prefix + 'xqm');
  const button = document.querySelector('#search_go');
  if (!year || !term || !button || button.disabled) return 'waiting';
  // The exam page binds its click handler after jqGrid initialization.
  // A button can already exist in the DOM while its click is still a no-op.
  if (query.prefix === '#cx_' && !document.getElementById('gbox_tabGrid')) {
    return 'waiting';
  }
  const yearOption = [...year.options].find(option =>
    option.value === String(query.year) && !option.disabled);
  const termOption = [...term.options].find(option =>
    option.textContent.trim() === String(query.semester) && !option.disabled);
  if (!yearOption || !termOption) return 'missing';
  for (const [field, option] of [[year, yearOption], [term, termOption]]) {
    if (field.value === option.value) continue;
    field.value = option.value;
    field.dispatchEvent(new Event('change', {bubbles: true}));
    if (window.jQuery) window.jQuery(field).trigger('chosen:updated');
  }
  if (year.value !== yearOption.value || term.value !== termOption.value ||
      button.disabled) return 'waiting';
  button.click();
  return 'queried';
}
''';

// The existing result reader still checks the total after the pager refreshes.
String expandOfficialResultPage(String host, String path) =>
    '($_expandPage)(${jsonEncode(host)},${jsonEncode(path)})';

const _expandPage = r'''
(host, path) => {
  if (location.hostname !== host || location.pathname !== path) return false;
  const pager = document.querySelector('#pager select');
  const pages = document.querySelector('#sp_1_pager');
  const total = document.querySelector('#pager_right')?.textContent.match(/共\s*(\d+)\s*条/);
  if (!pager || !pages || Number(pages.textContent) < 2 || !total) return false;
  const needed = Number(total[1]);
  if (needed > 5000) return false;
  const sizes = [...pager.options].map(option => Number(option.value))
    .filter(size => size >= needed && size <= 5000).sort((a, b) => a - b);
  if (!sizes.length || String(sizes[0]) === pager.value) return false;
  pager.value = String(sizes[0]);
  pager.dispatchEvent(new Event('change', {bubbles: true}));
  return true;
}
''';
