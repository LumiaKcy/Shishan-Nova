import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';
import '../models/exams.dart';
import '../models/home_layout.dart';
import '../models/service_catalog.dart';

class StorageService {
  static const _storage = FlutterSecureStorage(aOptions: AndroidOptions());

  static const _keySession = 'campus_session';
  static const _keySnapshot = 'campus_snapshot';
  static const _keyStartDate = 'campus_start_date';
  static const _keyDynamicColor = 'campus_dynamic_color';
  static const _keyGlassNavBar = 'campus_glass_nav_bar';
  static const _keyScheduleBgPath = 'campus_schedule_bg_path';
  static const _keyCourseColors = 'campus_course_colors';
  static const _keyCourseOpacity = 'campus_course_opacity';
  // A hint to recheck on startup, never proof of a valid login.
  static Future<bool> hasPortalHistory() async =>
      await _storage.read(key: 'portal_history') == '1';
  static Future<void> rememberPortal() =>
      _storage.write(key: 'portal_history', value: '1');
  static Future<void> forgetPortal() => _storage.delete(key: 'portal_history');
  /// 上次登录成功的学校账号，只用来预填，不含密码。
  static Future<String?> loadSchoolAccount() =>
      _storage.read(key: 'school_login_account');
  static Future<void> saveSchoolAccount(String value) =>
      _storage.write(key: 'school_login_account', value: value);
  static Future<bool> hasEntered() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('campus_entered') ??
        prefs.getBool('campus_independent_mode') ??
        false;
  }

  static Future<void> rememberEntry() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('campus_entered', true);
    await prefs.remove('campus_independent_mode');
  }

  static Future<String?> migrateProfile() async {
    final local = await loadLocalUsername();
    final raw = await _storage.read(key: _keySession);
    if (raw == null) return local;
    String? username = local;
    if (local == null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map && decoded['username'] is String) {
          final id = (decoded['username'] as String).trim();
          if (id.isNotEmpty) username = id;
        }
      } on FormatException {
        /* Discard unreadable legacy credentials. */
      }
      if (username != null) {
        await saveLocalUsername(username);
      }
    }
    await _storage.delete(key: _keySession);
    return username;
  }

  static Future<String?> loadLocalUsername() =>
      _storage.read(key: 'campus_local_username');
  static Future<void> saveLocalUsername(String value) =>
      _storage.write(key: 'campus_local_username', value: value);
  static Future<void> clearLocalUsername() =>
      _storage.delete(key: 'campus_local_username');

  static Future<Set<HomeModule>> hiddenModules() async {
    final saved = (await SharedPreferences.getInstance()).get(
      'campus_hidden_modules',
    );
    return {
      for (final m in HomeModule.values)
        if (saved is List &&
            saved.contains(m.name) &&
            m != HomeModule.shortcuts)
          m,
    };
  }

  static Future<void> saveHiddenModules(Set<HomeModule> hidden) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setStringList(
      'campus_hidden_modules',
      hidden.map((m) => m.name).toList(),
    )) {
      throw StateError('首页设置保存失败');
    }
  }

  static Future<void> saveSnapshot(Snapshot snapshot) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keySnapshot, jsonEncode(snapshot.toJson()));
  }

  static Future<Snapshot?> loadSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keySnapshot);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return Snapshot.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  static Future<void> clearSnapshot() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keySnapshot);
  }

  static Future<void> saveStartDate(DateTime? date) async {
    final prefs = await SharedPreferences.getInstance();
    if (date == null) {
      await prefs.remove(_keyStartDate);
    } else {
      await prefs.setString(_keyStartDate, date.toIso8601String());
    }
  }

  static Future<DateTime?> loadStartDate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyStartDate);
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  static Future<List<HomeModule>> loadHomeOrder() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.get('campus_home_order');
    return normalizeHomeOrder(raw is List ? raw.whereType<String>() : null);
  }

  static Future<void> saveHomeOrder(List<HomeModule> order) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setStringList(
      'campus_home_order',
      order.map((m) => m.name).toList(),
    );
    if (!saved) throw StateError('Home order was not saved');
  }

  static Future<List<ServiceEntry>> loadHomeServices() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.get('campus_home_services');
    return normalizeHomeServices(raw is List ? raw.whereType<String>() : null);
  }

  static Future<void> saveHomeServices(List<ServiceEntry> services) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setStringList(
      'campus_home_services',
      services.map((s) => s.name).toList(),
    );
    if (!saved) throw StateError('Home services were not saved');
  }

  static Future<void> setDynamicColorEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDynamicColor, enabled);
  }

  static Future<bool> isDynamicColorEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDynamicColor) ?? false;
  }

  static Future<void> setGlassNavBarEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyGlassNavBar, enabled);
  }

  static Future<bool> isGlassNavBarEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyGlassNavBar) ?? false;
  }

  static Future<ExamResult?> loadExams(String username) async {
    final raw = await _storage.read(key: 'campus_exams');
    if (raw == null) return null;
    try {
      final root = jsonDecode(raw) as Map<String, dynamic>;
      if (root['username'] != username) return null;
      return ExamResult.fromJson(Map<String, dynamic>.from(root['result']));
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveExams(String username, ExamResult result) =>
      _storage.write(
        key: 'campus_exams',
        value: jsonEncode({'username': username, 'result': result.toJson()}),
      );

  static Future<void> clearExams() => _storage.delete(key: 'campus_exams');

  static Future<Map<String, dynamic>?> loadServiceData(
    String kind,
    String username,
  ) async {
    final raw = await _storage.read(key: 'campus_service_$kind');
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return data['username'] == username ? data : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveServiceData(
    String kind,
    String username,
    Map<String, dynamic> payload,
  ) => _storage.write(
    key: 'campus_service_$kind',
    value: jsonEncode({
      'username': username,
      'at': DateTime.now().millisecondsSinceEpoch,
      'data': payload,
    }),
  );
  static Future<void> clearPrivateServices() async {
    for (final kind in [
      'dorm',
      'power',
      'southlake',
      'southlake_direct',
      'sports',
    ]) {
      await _storage.delete(key: 'campus_service_$kind');
    }
  }

  static Future<String?> loadScheduleBgPath() async {
    final prefs = await SharedPreferences.getInstance();
    final path = prefs.getString(_keyScheduleBgPath);
    if (path == null || path.isEmpty) return null;
    return File(path).existsSync() ? path : null;
  }

  static Future<void> saveScheduleBgPath(String? path) async {
    final prefs = await SharedPreferences.getInstance();
    if (path == null || path.isEmpty) {
      await prefs.remove(_keyScheduleBgPath);
    } else {
      await prefs.setString(_keyScheduleBgPath, path);
    }
  }

  static Future<Map<String, int>> loadCourseColors() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_keyCourseColors);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final map = <String, int>{};
      for (final entry in decoded.entries) {
        final v = entry.value;
        if (entry.key is String && v is int) {
          map[entry.key as String] = v;
        }
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveCourseColors(Map<String, int> colors) async {
    final prefs = await SharedPreferences.getInstance();
    if (colors.isEmpty) {
      await prefs.remove(_keyCourseColors);
    } else {
      await prefs.setString(_keyCourseColors, jsonEncode(colors));
    }
  }

  static Future<double> loadCourseOpacity() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getDouble(_keyCourseOpacity);
    if (v == null || !v.isFinite) return 1.0;
    return v.clamp(0.45, 1.0).toDouble();
  }

  static Future<void> saveCourseOpacity(double opacity) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(
      _keyCourseOpacity,
      opacity.clamp(0.45, 1.0).toDouble(),
    );
  }

  static Future<void> clearAll() async {
    await _storage.deleteAll();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('courseAlerts');
    await prefs.remove('examAlerts');
    await prefs.remove(_keySnapshot);
    await prefs.remove(_keyStartDate);
  }
}
