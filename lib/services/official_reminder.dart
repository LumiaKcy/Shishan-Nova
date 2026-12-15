import '../models/official_services.dart';
import 'calendar_export.dart';

String officialReminderIcs(OfficialItem item, DateTime start, DateTime end) {
  if (!end.isAfter(start)) throw ArgumentError('结束时间应晚于开始时间');
  String date(DateTime d) =>
      '${d.toUtc().toIso8601String().replaceAll(RegExp('[-:]'), '').split('.').first}Z';
  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Shishan//Official Events//ZH',
    'BEGIN:VEVENT',
    'UID:${Uri.parse(item.url).path.replaceAll('/', '-')}-${start.millisecondsSinceEpoch}@shishan',
    'DTSTAMP:${date(DateTime.now())}',
    'DTSTART:${date(start)}',
    'DTEND:${date(end)}',
    'SUMMARY:${icsEscape(item.title)}',
    'LOCATION:${icsEscape(item.place)}',
    'DESCRIPTION:${icsEscape('用户确认的时间，请以官方通知为准。\n${item.url}')}',
    'URL:${item.url}',
    'BEGIN:VALARM',
    'TRIGGER:-PT15M',
    'ACTION:DISPLAY',
    'DESCRIPTION:活动或截止事项提醒',
    'END:VALARM',
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  return '${lines.map(icsFold).join('\r\n')}\r\n';
}
