import 'dart:async';

import '../services/school_portal.dart';

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' as flutter_services;

import '../models/models.dart';
import '../models/exams.dart';
import '../models/home_layout.dart';
import '../models/service_catalog.dart';
import '../models/sports_scores.dart';
import '../models/direct_running.dart';
import '../models/official_timetable.dart';
import '../services/official_academic_reader.dart';
import '../services/teaching_platform.dart';

import '../services/secure_storage.dart';
import '../theme/theme.dart';
import 'score_controller.dart';

class UiState {
  final bool restoring;
  final bool demo;

  final Snapshot? snapshot;
  final bool busy;
  final String? message;

  const UiState({
    this.restoring = true,
    this.demo = false,

    this.snapshot,
    this.busy = false,
    this.message,
  });

  UiState copyWith({
    bool? restoring,
    bool? demo,

    Snapshot? snapshot,
    bool clearSnapshot = false,
    bool? busy,
    String? message,
    bool clearMessage = false,
  }) {
    return UiState(
      restoring: restoring ?? this.restoring,
      demo: demo ?? this.demo,

      snapshot: clearSnapshot ? null : (snapshot ?? this.snapshot),
      busy: busy ?? this.busy,
      message: clearMessage ? null : (message ?? this.message),
    );
  }
}

class CampusController extends ChangeNotifier {
  UiState state = const UiState();
  ScoreTools scoreTools = const ScoreTools();
  bool dynamicColorEnabled = false;
  bool glassNavBarEnabled = false;
  bool hasEntered = false;
  final portal = SchoolPortal();
  bool get schoolPortalConnected => portal.phase == PortalPhase.connected;
  void markSchoolPortalConnected() {
    if (!schoolPortalConnected) portal.confirm();
    unawaited(StorageService.rememberPortal());
    notifyListeners();
  }

  @override
  void dispose() {
    portal.dispose();
    super.dispose();
  }

  String? scheduleBgPath;
  Map<String, int> courseColorOverrides = const {};
  double courseBlockOpacity = 1.0;
  String? localUsername;
  String? get accountUsername => localUsername;

  CourseTone toneForCourse(String name) {
    final key = normalizedCourseName(name);
    final idx = courseColorOverrides[key] ?? courseColorOverrides[name.trim()];
    return getCourseTone(name, overrideIndex: idx);
  }

  Future<void> enterApp() async {
    await StorageService.rememberEntry();
    hasEntered = true;
    notifyListeners();
  }

  Set<HomeModule> hiddenModules = const {};
  List<HomeModule> homeOrder = List.unmodifiable(defaultHomeOrder);

  /// 首页常用入口。本机偏好：重启、重新登录与清除账号数据都保留。
  List<ServiceEntry> homeServices = List.unmodifiable(defaultHomeServices);

  Future<void> setHomeServices(List<ServiceEntry> services) async {
    final normalized = normalizeHomeServices(services.map((s) => s.name));
    await StorageService.saveHomeServices(normalized);
    homeServices = normalized;
    notifyListeners();
  }

  Future<void> setHomeOrder(
    List<HomeModule> order, {
    Set<HomeModule>? hidden,
  }) async {
    if (hidden != null) {
      await StorageService.saveHiddenModules(hidden);
      hiddenModules = Set.unmodifiable(hidden);
    }
    final normalized = normalizeHomeOrder(order.map((m) => m.name));
    await StorageService.saveHomeOrder(normalized);
    homeOrder = normalized;
    notifyListeners();
  }

  ExamScope examScope = ExamScope.current();
  ExamResult? examResult;

  void _resetExams() {
    examScope = ExamScope.current();
    examResult = null;
  }

  void selectExamScope(ExamScope scope) {
    if (state.busy) return;
    examScope = scope;
    notifyListeners();
  }

  Future<void> queryExams() async {
    if (!state.demo || state.busy || state.restoring) return;
    examResult = demoExams(examScope);
    notifyListeners();
  }

  Future<void> saveOfficialAcademic(
    OfficialAcademicPage page,
    Map<String, dynamic> root,
    Term term,
  ) async {
    if (state.demo || state.busy || state.restoring) {
      throw ApiException('正在处理其他操作，请稍后导入');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final scores = page == OfficialAcademicPage.scores
        ? page.parseScores(root, term, accountUsername)
        : null;
    final exams = page == OfficialAcademicPage.exams
        ? page.parseExams(root, term, accountUsername, now)
        : null;
    final user = root['studentId'] as String;
    state = state.copyWith(busy: true);
    notifyListeners();
    try {
      await StorageService.saveLocalUsername(user);
      localUsername = user;
      markSchoolPortalConnected();
      if (exams != null) {
        await StorageService.saveExams(user, exams);
        examResult = exams;
        examScope = exams.scope;
      } else {
        final old = state.snapshot ?? Snapshot(term: Term.current());
        final updated = old.copyWith(
          scores: scores,
          scoresAt: now,
          scoreTerm: term,
          scoreSource: 'official',
        );
        await StorageService.saveSnapshot(updated);
        scoreTools = const ScoreTools();
        state = state.copyWith(snapshot: updated);
      }
    } finally {
      state = state.copyWith(busy: false);
      notifyListeners();
    }
  }

  CampusController() {
    _init();
  }

  Future<void> _init() async {
    try {
      localUsername = await StorageService.migrateProfile();
      hasEntered = await StorageService.hasEntered();
      dynamicColorEnabled = await StorageService.isDynamicColorEnabled();
      glassNavBarEnabled = await StorageService.isGlassNavBarEnabled();
      scheduleBgPath = await StorageService.loadScheduleBgPath();
      courseColorOverrides = await StorageService.loadCourseColors();
      courseBlockOpacity = await StorageService.loadCourseOpacity();
      hiddenModules = await StorageService.hiddenModules();
      homeOrder = await StorageService.loadHomeOrder();
      homeServices = await StorageService.loadHomeServices();

      final snapshot = await StorageService.loadSnapshot();
      final startDate = await StorageService.loadStartDate();
      final examOwner = localUsername;
      examResult = examOwner == null
          ? null
          : await StorageService.loadExams(examOwner);
      if (examResult != null) examScope = examResult!.scope;

      final updatedSnapshot = snapshot?.copyWith(startDate: startDate);
      if (!kIsWeb &&
          Platform.isAndroid &&
          (localUsername != null || await StorageService.hasPortalHistory())) {
        unawaited(portal.start());
      }

      state = UiState(restoring: false, snapshot: updatedSnapshot);
    } catch (_) {
      state = const UiState(restoring: false, message: '本地加密数据无法恢复，请重新连接账号');
    }
    notifyListeners();
  }

  void updateScoreTools(ScoreTools value) {
    scoreTools = value;
    notifyListeners();
  }

  void dismissMessage() {
    state = state.copyWith(clearMessage: true);
    notifyListeners();
  }

  void demo() {
    if (state.busy) return;
    _resetExams();
    examResult = demoExams(examScope);
    scoreTools = const ScoreTools();
    state = state.copyWith(
      restoring: false,
      demo: true,
      snapshot: Demo.snapshot(),

      busy: false,
      clearMessage: true,
    );
    notifyListeners();
  }

  Future<void> leaveDemo() async {
    if (state.busy) return;
    _resetExams();
    scoreTools = const ScoreTools();
    state = const UiState(restoring: true);
    notifyListeners();

    try {
      final snapshot = await StorageService.loadSnapshot();
      final startDate = await StorageService.loadStartDate();
      final examOwner = localUsername;
      examResult = examOwner == null
          ? null
          : await StorageService.loadExams(examOwner);
      if (examResult != null) examScope = examResult!.scope;

      state = UiState(
        restoring: false,

        snapshot: snapshot?.copyWith(startDate: startDate),
      );
    } catch (_) {
      state = const UiState(restoring: false);
    }
    notifyListeners();
  }

  Future<void> _runOperation(Future<void> Function() block) async {
    if (state.busy || state.restoring) return;
    state = state.copyWith(busy: true, clearMessage: true);
    notifyListeners();

    try {
      await block();
    } catch (e) {
      final msg = e is ApiException ? e.message : '操作未完成，请稍后重试';
      state = state.copyWith(message: msg);
    } finally {
      state = state.copyWith(busy: false);
      notifyListeners();
    }
  }

  void query(Term term, bool table, {bool overwriteManual = false}) {
    state = state.copyWith(
      message: state.demo ? '当前为演示模式，请退出演示后导入真实数据' : '请在对应页面从官方教务导入',
    );
    notifyListeners();
  }

  /// 合并本研平台读取到的课程信息（考核方式、学分、其他课程）。返回给界面的提示文字。
  Future<String> applyPlatformImport(Map<String, dynamic> root) async {
    final snapshot = state.snapshot;
    if (snapshot == null || snapshot.tableAt == 0) return '请先导入课表，再补充考核方式';
    if (state.demo) return '请退出演示后再读取真实平台信息';
    if (state.busy || state.restoring) return '请稍后重试，当前正在处理其他操作';
    if (accountUsername == null) return '请先从官方教务导入课表以确认本机账号';
    if (root['studentId'] != accountUsername) return '平台账号与本机档案不一致，未覆盖课程信息';
    state = state.copyWith(busy: true);
    notifyListeners();
    try {
      final records = TeachingPlatform.parse(root, snapshot.term);
      final result = TeachingPlatform.merge(snapshot, records);
      if (!state.demo) {
        await StorageService.saveSnapshot(result.snapshot);
      }
      state = state.copyWith(snapshot: result.snapshot);
      notifyListeners();
      final parts = ['读取到 ${records.length} 条平台课程，匹配 ${result.matched} 门'];
      if (result.added > 0) parts.add('新增 ${result.added} 门无固定时间课程');
      if (result.withoutAssessment > 0) {
        parts.add('${result.withoutAssessment} 门仍无考核方式（平台未提供或记录有冲突）');
      }
      return parts.join('；');
    } on PlatformException catch (e) {
      return e.message;
    } finally {
      state = state.copyWith(busy: false);
      notifyListeners();
    }
  }

  Future<void> addManualCourses(
    List<Course> items, {
    Term? term,
    String? message,
  }) async {
    final valid = items
        .where(
          (c) =>
              c.name.trim().isNotEmpty &&
              c.day >= 1 &&
              c.day <= 7 &&
              c.start >= 1 &&
              c.length >= 1,
        )
        .map((c) => c.copyWith(name: c.name.trim(), manual: true))
        .toList();
    if (valid.isEmpty) return;

    await _runOperation(() async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final savedStart =
          state.snapshot?.startDate ?? await StorageService.loadStartDate();
      final old =
          state.snapshot ??
          Snapshot(term: term ?? Term.current(), startDate: savedStart);
      final updated = old.copyWith(
        term: old.tableAt == 0 && term != null ? term : old.term,
        courses: [...old.courses, ...valid],
        tableAt: old.tableAt != 0 ? old.tableAt : now,
        tableSource: old.tableAt == 0 ? 'local' : old.tableSource,
      );
      if (!state.demo) {
        await StorageService.saveSnapshot(updated);
      }
      state = state.copyWith(
        snapshot: updated,
        message: message ?? '已添加 ${valid.length} 条课程安排',
      );
    });
  }

  Future<void> updateCourse(Course oldCourse, Course updatedCourse) async {
    final snapshot = state.snapshot;
    if (snapshot == null) return;
    final idx = snapshot.courses.indexOf(oldCourse);
    if (idx < 0) return;
    await _runOperation(() async {
      final next = [...snapshot.courses];
      next[idx] = updatedCourse.copyWith(name: updatedCourse.name.trim());
      final updated = snapshot.copyWith(courses: next);
      if (!state.demo) {
        await StorageService.saveSnapshot(updated);
      }
      state = state.copyWith(snapshot: updated, message: '课程已更新');
    });
  }

  Future<void> deleteCourse(Course target) async {
    final snapshot = state.snapshot;
    if (snapshot == null) return;
    final idx = snapshot.courses.indexOf(target);
    if (idx < 0) return;
    await _runOperation(() async {
      final next = [...snapshot.courses]..removeAt(idx);
      final updated = snapshot.copyWith(courses: next);
      if (!state.demo) {
        await StorageService.saveSnapshot(updated);
      }
      state = state.copyWith(snapshot: updated, message: '已删除课程安排');
    });
  }

  Future<void> clearManualCourses() async {
    final snapshot = state.snapshot;
    if (snapshot == null) return;
    await _runOperation(() async {
      final next = snapshot.courses.where((c) => !c.manual).toList();
      final updated = snapshot.copyWith(courses: next);
      if (!state.demo) {
        await StorageService.saveSnapshot(updated);
      }
      state = state.copyWith(snapshot: updated, message: '已清空所有手动添加的课程');
    });
  }

  Future<void> clearAllCourses() async {
    final snapshot = state.snapshot;
    if (snapshot == null) return;
    await _runOperation(() async {
      final updated = snapshot.copyWith(
        courses: const [],
        unscheduledCourses: const [],
        courseMetadata: const [],
        metadataAt: 0,
        tableAt: 0,
      );
      if (!state.demo) {
        await StorageService.saveSnapshot(updated);
      }
      state = state.copyWith(snapshot: updated, message: '已清空所有课程数据');
    });
  }

  Future<void> setScheduleBackground(String? path) async {
    scheduleBgPath = (path == null || path.isEmpty) ? null : path;
    await StorageService.saveScheduleBgPath(scheduleBgPath);
    notifyListeners();
  }

  Future<void> setCourseColor(String courseName, int? toneIndex) async {
    final key = normalizedCourseName(courseName);
    if (key.isEmpty) return;
    final next = Map<String, int>.from(courseColorOverrides);
    if (toneIndex == null) {
      next.remove(key);
      next.remove(courseName.trim());
    } else {
      next[key] = toneIndex;
    }
    courseColorOverrides = next;
    await StorageService.saveCourseColors(next);
    notifyListeners();
  }

  Future<void> setCourseBlockOpacity(double opacity) async {
    courseBlockOpacity = opacity.clamp(0.45, 1.0).toDouble();
    notifyListeners();
    await StorageService.saveCourseOpacity(courseBlockOpacity);
  }

  Future<SportsReport> saveSportsImport(Map<String, dynamic> root) async {
    return _saveOfficialImport(
      root,
      'sports',
      SportsReport.parse,
      (r) => r.toJson(),
    );
  }

  Future<DirectRunningReport> saveRunningImport(
    Map<String, dynamic> root,
    RunningQuery expected,
  ) => _saveOfficialImport(
    root,
    'southlake_direct',
    (r, user) => DirectRunningReport.parse(r, user, expected: expected),
    (r) => r.toJson(),
  );

  /// Receives an already verified, normalized official-page payload. The UI
  /// reader is enabled only after its actual platform fields are verified.
  Future<void> saveOfficialTimetable(
    Map<String, dynamic> root,
    Term term, {
    bool overwriteManual = false,
  }) async {
    if (state.demo || state.busy || state.restoring) {
      throw ApiException('正在处理其他操作，请稍后导入');
    }
    final report = OfficialTimetable.parse(root, term, accountUsername);
    state = state.copyWith(busy: true);
    notifyListeners();
    try {
      final savedStart = await StorageService.loadStartDate();
      final updated = report.merge(
        state.snapshot,
        overwriteManual: overwriteManual,
        savedStart: savedStart,
        now: DateTime.now().millisecondsSinceEpoch,
      );
      await StorageService.saveSnapshot(updated);
      await StorageService.saveStartDate(updated.startDate);
      await StorageService.saveLocalUsername(report.studentId);
      localUsername = report.studentId;
      markSchoolPortalConnected();
      state = state.copyWith(snapshot: updated, message: '已从官方平台导入课表');
    } finally {
      state = state.copyWith(busy: false);
      notifyListeners();
    }
  }

  Future<T> _saveOfficialImport<T>(
    Map<String, dynamic> root,
    String kind,
    T Function(Map<String, dynamic>, String) parse,
    Map<String, dynamic> Function(T) encode,
  ) async {
    if (state.demo) throw ApiException('演示模式不能保存真实成绩');
    if (state.busy || state.restoring) throw ApiException('正在处理其他查询，请稍后再试');
    final user = accountUsername ?? root['studentId'];
    if (user is! String ||
        user.isEmpty ||
        (accountUsername == null && !RegExp(r'^\d{5,20}$').hasMatch(user))) {
      throw ApiException('未能从官方成绩页确认学号');
    }
    final report = parse(root, user);
    // 与退出/换号共用操作锁，避免清空缓存后又被迟到的读取写回。
    state = state.copyWith(busy: true);
    notifyListeners();
    try {
      await StorageService.saveServiceData(kind, user, encode(report));
      await StorageService.saveLocalUsername(user);
      localUsername = user;
      return report;
    } finally {
      state = state.copyWith(busy: false);
      notifyListeners();
    }
  }

  void setTeachingStart(DateTime? date) {
    final snapshot = state.snapshot;
    if (snapshot == null) return;
    if (date != null && date.weekday != DateTime.monday) {
      state = state.copyWith(message: '请填写第 1 教学周的周一日期，不是报到日期');
      notifyListeners();
      return;
    }

    _runOperation(() async {
      final updated = snapshot.copyWith(
        startDate: date,
        clearStartDate: date == null,
      );
      if (!state.demo) {
        await StorageService.saveSnapshot(updated);
        await StorageService.saveStartDate(date);
      }
      state = state.copyWith(
        snapshot: updated,
        message: date == null ? '开学日期已清除，仍可手动选周查看课表' : '已设置第 1 教学周日期',
      );
    });
  }

  Future<void> toggleDynamicColor(bool enabled) async {
    dynamicColorEnabled = enabled;
    await StorageService.setDynamicColorEnabled(enabled);
    notifyListeners();
  }

  Future<void> toggleGlassNavBar(bool enabled) async {
    glassNavBarEnabled = enabled;
    notifyListeners();
    await StorageService.setGlassNavBarEnabled(enabled);
  }

  Future<void> _clearOfficialWebSession() async {
    portal.reset();
    await StorageService.forgetPortal();
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await const flutter_services.MethodChannel(
        'dev.shishan.campus/official_session',
      ).invokeMethod<void>('clear');
    } on flutter_services.PlatformException {
      throw ApiException('学校登录状态未能清除，请重试');
    }
  }

  void logout() {
    if (state.busy) return;
    _runOperation(() async {
      await _clearOfficialWebSession();
      portal.reset();
      await StorageService.clearAll();
      localUsername = null;
      _resetExams();
      scoreTools = const ScoreTools();
      state = const UiState(
        restoring: false,
        message: '已退出，应用内的学校登录状态与离线数据已清除',
      );
    });
  }
}
