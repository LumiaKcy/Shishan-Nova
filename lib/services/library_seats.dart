import 'dart:convert';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

import '../models/models.dart';

const readingRooms = {
  1: '社科图书借阅室',
  2: '自科图书借阅室',
  4: '样本图书阅览室',
  7: '教材教参阅览专区',
  9: '期刊报纸阅览室',
};
typedef Seat = ({String id, String number, bool power, bool window});
typedef Slot = ({String value, String label});

class SeatService {
  final http.Client client;
  final Future<String?> Function() connect;
  SeatService({http.Client? client, Future<String?> Function()? connect})
    : client = client ?? http.Client(),
      connect = connect ?? _connect;
  static Future<String?> _connect() =>
      const MethodChannel('dev.shishan.campus/library_seats')
          .invokeMethod<String>('connect');
  String? _cookie;
  void dispose() {
    client.close();
    _cookie = null;
  }

  Never _login() {
    _cookie = null;
    throw ApiException('请连接学校账号后查询座位。', expired: true);
  }

  Future<String> _request(
    String path, {
    Map<String, String>? query,
    Map<String, String>? form,
  }) async {
    final req = http.Request(
      form == null ? 'GET' : 'POST',
      Uri.https('libseat.hzau.edu.cn', path, query),
    )..followRedirects = false;
    if (_cookie == null || _cookie!.isEmpty) _login();
    req.headers.addAll({
      'Cookie': _cookie!,
      'Referer': 'https://libseat.hzau.edu.cn/self',
      if (query != null) 'X-Requested-With': 'XMLHttpRequest',
    });
    if (form != null) req.bodyFields = form;
    final r = await client
        .send(req)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 14));
    if (r.statusCode == 401 || r.isRedirect && form == null) _login();
    if (r.statusCode != 200) throw ApiException('学校选座服务未返回结果。');
    final text = utf8.decode(r.bodyBytes);
    if (text.contains('从统一平台登录') || text.contains('<title>登录 - 智慧狮山')) _login();
    return text;
  }

  Future<List<Seat>> search(String date, int room) async {
    _cookie = await connect().timeout(const Duration(seconds: 22));
    final raw = await _request(
      '/freeBook/ajaxSearch',
      query: {
        'onDate': date,
        'building': 'null',
        'room': '$room',
        'hour': 'null',
        'startMin': 'null',
        'endMin': 'null',
        'power': 'null',
        'window': 'null',
      },
    );
    final data = jsonDecode(raw);
    if (data is! Map || data['seatStr'] is! String) {
      throw ApiException('学校未提供座位列表，请稍后再试。');
    }
    final nodes = html
        .parseFragment(data['seatStr'])
        .querySelectorAll('li[id^="seat_"]');
    if (nodes.isEmpty) throw ApiException('该区域暂未返回座位，请更换日期或阅览室。');
    final seats = <Seat>[];
    for (final node in nodes) {
      final id = node.id.substring(5);
      final status = node.attributes['title'] ?? '';
      final number = node.querySelector('dt')?.text.trim() ?? '';
      if (!RegExp(r'^\d+$').hasMatch(id) ||
          number.isEmpty ||
          !status.contains('座位空闲')) {
        continue;
      }
      seats.add((
        id: id,
        number: number,
        power: node.classes.contains('power'),
        window: node.classes.contains('window'),
      ));
    }
    return seats;
  }

  Future<List<Slot>> times(String date, Seat seat, [Slot? start]) async {
    final raw = await _request(
      start == null ? '/freeBook/ajaxGetTime' : '/freeBook/ajaxGetEndTime',
      query: {
        if (start != null) 'start': start.value,
        start == null ? 'id' : 'seat': seat.id,
        'date': date,
      },
    );
    final decoded = raw.trimLeft().startsWith('{') ? jsonDecode(raw) : raw;
    final text = decoded is Map
        ? decoded.values.whereType<String>().join(' ')
        : decoded as String;
    final links = html.parseFragment(text).querySelectorAll('a[time]');
    return [
      for (final link in links)
        if (link.attributes['time']!.isNotEmpty &&
            link.text.trim().isNotEmpty &&
            !link.classes.contains('disabled'))
          (value: link.attributes['time']!, label: link.text.trim()),
    ];
  }

  Future<String> book(String date, Seat seat, Slot start, Slot end) async {
    final page = html.parse(await _request('/self'));
    final form = page.querySelector('form#reserveForm');
    if (form == null) throw ApiException('预约表单已失效，请重新查询。', expired: true);
    final fields = {
      for (final input in form.querySelectorAll('input[type=hidden][name]'))
        input.attributes['name']!: input.attributes['value'] ?? '',
    };
    if ((fields['SYNCHRONIZER_TOKEN'] ?? '').isEmpty ||
        (fields['SYNCHRONIZER_URI'] ?? '').isEmpty) {
      throw ApiException('预约信息不完整，未提交。请重新查询。');
    }
    const uncertain = '无法确认预约结果，请先在图书馆核对预约记录，勿重复提交。';
    String raw;
    try {
      raw = await _request(
        '/selfRes',
        form: {
          ...fields,
          'date': date,
          'seat': seat.id,
          'start': start.value,
          'end': end.value,
          'authid': '-1',
        },
      );
    } catch (_) {
      throw ApiException(uncertain);
    }
    final message = html.parse(raw).body?.text ?? '';
    if (message.contains('系统已经为您预定好了座位') ||
        RegExp(r'凭证号\s*[：:]\s*\d+').hasMatch(message)) {
      return '预约成功';
    }
    if (raw.contains('Invalid CSRF')) throw ApiException('预约会话已失效，请重新查询。');
    if (message.contains('验证码')) throw ApiException('学校要求额外验证，请在官方选座系统核对。');
    throw ApiException(uncertain);
  }
}
