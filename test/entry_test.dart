import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shishan_campus/services/secure_storage.dart';
import 'package:shishan_campus/models/home_layout.dart';

void main() {
  test(
    'entry preference survives upgrades and hidden modules persist',
    () async {
      SharedPreferences.setMockInitialValues({'campus_independent_mode': true});
      expect(await StorageService.hasEntered(), isTrue);
      await StorageService.rememberEntry();
      await StorageService.saveHiddenModules({HomeModule.arrangements});
      expect(await StorageService.hiddenModules(), {HomeModule.arrangements});
      expect(await StorageService.hasEntered(), isTrue);
    },
  );
}
