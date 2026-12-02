import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/settings/setting_page.dart';
import 'package:quickefi/pages/settings/theme_widget.dart';
import 'package:quickefi/pages/shared/widgets/config_deck.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

Future<void> _pumpSettings(
  WidgetTester tester, {
  Size size = const Size(1400, 1900),
}) async {
  SharedPreferences.setMockInitialValues({});
  await SpUtil.getInstance();

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppMaterialTheme(
        accent: Colors.blue,
        brightness: Brightness.light,
        glass: true,
      ),
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<AppTheme>(create: (_) => AppTheme()),
        ],
        child: const SettingPage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('外观四项合并为一个面板，色板与字体列表内联展开', (tester) async {
    await _pumpSettings(tester);

    expect(tester.takeException(), isNull);
    // 外观分组（四个设置行）+ 系统分组各一个面板。
    expect(find.byType(ConfigDeck), findsNWidgets(2));
    // 主题色板与字体选项不再收进弹窗，而是在行下方直接展开。
    expect(find.byType(ThemeWidget), findsOneWidget);
    // 一处是当前字体值，一处是展开列表中的选项。
    expect(find.text('Maple Mono SC NF'), findsNWidgets(2));
  });

  testWidgets('资源 URL 宽屏两列、窄屏单列', (tester) async {
    await _pumpSettings(tester);

    final wideThemeUrl = tester.getRect(
      find.widgetWithText(TitleCard, '主题列表 URL'),
    );
    final wideImageUrl = tester.getRect(
      find.widgetWithText(TitleCard, '镜像列表 URL'),
    );
    expect(wideThemeUrl.top, closeTo(wideImageUrl.top, 1));
    expect(wideImageUrl.left, greaterThan(wideThemeUrl.right));

    await _pumpSettings(tester, size: const Size(700, 1900));

    final narrowThemeUrl = tester.getRect(
      find.widgetWithText(TitleCard, '主题列表 URL'),
    );
    final narrowImageUrl = tester.getRect(
      find.widgetWithText(TitleCard, '镜像列表 URL'),
    );
    expect(narrowImageUrl.top, greaterThan(narrowThemeUrl.bottom));
  });
}
