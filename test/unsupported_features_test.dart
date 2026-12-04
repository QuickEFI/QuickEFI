import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/device_util.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SpUtil.getInstance();
  });

  test('默认不显示当前平台不支持的功能', () {
    expect(unsupportedFeaturesVisible(), isFalse);
  });

  test('旧版本的两个开关会迁移到新开关', () {
    SpUtil.putBool(Constant.allowUnsupportedDisplayInterfaces, true);
    expect(unsupportedFeaturesVisible(), isTrue);
    SpUtil.putBool(Constant.allowUnsupportedDisplayInterfaces, false);
  });

  test('新开关控制 OCLP 与显示接口入口', () {
    SpUtil.putBool(Constant.showUnsupportedFeatures, false);
    expect(unsupportedFeaturesVisible(), isFalse);
    if (!Device.isMacOS) {
      expect(oclpPageAvailable(), isFalse);
    }

    SpUtil.putBool(Constant.showUnsupportedFeatures, true);
    expect(unsupportedFeaturesVisible(), isTrue);
    expect(displayInterfacesPageAvailable(), isTrue);
    if (!Device.isMacOS) {
      expect(oclpPageAvailable(), isTrue);
    }

    SpUtil.putBool(Constant.showUnsupportedFeatures, false);
  });
}
