import 'dart:convert';

import '../models/sports.dart';
import 'official_academic_reader.dart';
import 'official_classrooms.dart';
import 'official_timetable_reader.dart';

/// Matches the CAS password component used by the school's registered services.
bool supportsSchoolPasswordLogin(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host != 'cas-paas.hzau.edu.cn' ||
      uri.port != 443 ||
      uri.userInfo.isNotEmpty ||
      uri.path != '/cas/login') {
    return false;
  }
  final services = uri.queryParametersAll['service'];
  if (services == null || services.length != 1) return false;
  final service = Uri.tryParse(services.single);
  return [
    OfficialTimetableReader.portalUrl,
    OfficialTimetableReader.entryUrl,
    OfficialAcademicPage.exams.entryUrl,
    OfficialClassrooms.entryUrl,
    OfficialAcademicPage.scores.entryUrl,
    Uri.parse(sportsLoginUrl).queryParameters['service']!,
  ].any((registered) => service == Uri.parse(registered));
}

String schoolPasswordLoginStatus(String url) =>
    '($_passwordComponent)(${jsonEncode(url)})';

String schoolPasswordLoginSubmit(String url, String account, String password) =>
    '($_passwordComponent)(${jsonEncode(url)},${jsonEncode([account, password])})';

// Use the school's existing mobile button or desktop Vue callback. Both run
// the CAS page's own encryption, form submission and MFA handling.
const _passwordComponent = r'''
(expected, credentials) => {
  const expectedService = new URL(expected).searchParams.get('service');
  const actualService = new URL(location.href).searchParams.getAll('service');
  if (location.origin !== 'https://cas-paas.hzau.edu.cn' ||
      location.pathname !== '/cas/login') return 'waiting';
  if (actualService.length !== 1 || actualService[0] !== expectedService) {
    return 'waiting';
  }
  const form = document.getElementById('fm1');
  const component = window.passwordLoginCom;
  const parent = window.vm;
  const mobile = document.getElementById('fm1Input');
  const username = mobile?.querySelector('input[name="username"]');
  const password = mobile?.querySelector('input[name="password"][type="password"]');
  const button = mobile?.querySelector('[name="button"]');
  const mobileReady = username && password && button &&
    window.jQuery?._data?.(button, 'events')?.click?.length;
  const desktopReady = typeof component?.passwordLogin === 'function';
  if (!form || !parent || (!mobileReady && !desktopReady) ||
      typeof window.mfaDetect !== 'function' || window.encryptEnabled !== true ||
      typeof window.encrypt?.encrypt !== 'function' || !window.encrypt.key?.n) {
    return 'waiting';
  }
  const action = new URL(form.action);
  if (form.method !== 'post' || action.origin !== location.origin ||
      action.pathname !== location.pathname ||
      !form.querySelector('input[name="execution"]')?.value) {
    return 'unavailable';
  }
  if (action.search !== location.search || document.readyState === 'loading') {
    return 'waiting';
  }
  if (window.casServerCaptchaShow !== false ||
      (!mobileReady && component.isCaptchaShow !== false) ||
      parent.guardDialogVisible || window.loginError?.hasErrors) {
    return 'challenge';
  }
  if (credentials) {
    if (mobileReady) {
      const remember = mobile.querySelector('[name="rememberPassword"]');
      if (remember) remember.checked = false;
      const rememberMe = form.elements.namedItem('rememberMe');
      if (rememberMe) rememberMe.checked = false;
      username.value = credentials[0];
      password.value = credentials[1];
      try {
        button.click();
      } finally {
        password.value = '';
      }
    } else {
      component.passwordLogin(credentials[0], credentials[1], '', false);
    }
    return 'submitted';
  }
  return 'ready';
}
''';
