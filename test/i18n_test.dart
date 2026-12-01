import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/i18n.dart';

void main() {
  test('支持 12 种语言', () {
    expect(AppLanguage.values.length, 12);
    expect(
      AppLanguage.values.map((item) => item.code).toSet(),
      containsAll([
        'zh',
        'zh_Hant',
        'en',
        'ja',
        'ko',
        'de',
        'fr',
        'it',
        'es',
        'pt',
        'ru',
        'ar',
      ]),
    );
  });

  test('阿拉伯语为从右到左', () {
    expect(AppLanguage.ar.textDirection, TextDirection.rtl);
    expect(AppLanguage.en.textDirection, TextDirection.ltr);
  });

  test('每种语言都覆盖全部键，没有回落中文', () {
    const keys = [
      'hardware.title',
      'card.cpu',
      'card.gpu',
      'hero.biosSettings',
      'metric.usage',
      'common.export',
      'settings.language',
    ];
    for (final language in AppLanguage.values) {
      L10n.setLanguage(language, persist: false);
      for (final key in keys) {
        expect(
          L10n.t(key),
          isNot(key),
          reason: '${language.code} 缺少 $key',
        );
      }
    }
    L10n.setLanguage(AppLanguage.zh, persist: false);
  });

  test('未知语言回落中文', () {
    expect(AppLanguage.fromCode('xx'), AppLanguage.zh);
    expect(AppLanguage.fromCode(null), AppLanguage.zh);
  });

  test('切换语言后取到对应文案', () {
    L10n.setLanguage(AppLanguage.de, persist: false);
    expect(L10n.t('hardware.title'), 'Hardware');
    expect(L10n.t('card.memory'), 'Arbeitsspeicher');
    L10n.setLanguage(AppLanguage.ja, persist: false);
    expect(L10n.t('card.cpu'), 'プロセッサ');
    L10n.setLanguage(AppLanguage.zh, persist: false);
    expect(L10n.t('card.cpu'), '处理器');
  });
}
