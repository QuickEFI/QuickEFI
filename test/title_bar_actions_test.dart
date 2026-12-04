import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/application/title_bar_actions.dart';
import 'package:quickefi/utils/i18n.dart';

void main() {
  setUp(() => L10n.setLanguage(AppLanguage.zh, persist: false));

  Future<void> pumpActions(
    WidgetTester tester, {
    required bool collapsed,
    VoidCallback? onToggle,
    ValueChanged<bool>? onDarkModeChanged,
    bool dark = false,
  }) async {
    tester.view.physicalSize = const Size(1200, 120);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      FluentApp(
        themeMode: dark ? ThemeMode.dark : ThemeMode.light,
        home: ScaffoldPage(
          content: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppTitleBarActions(
              paneCollapsed: collapsed,
              onTogglePane: onToggle ?? () {},
              darkMode: dark,
              onDarkModeChanged: onDarkModeChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('折叠按钮位于标题栏、紧挨深色切换左侧', (tester) async {
    await pumpActions(tester, collapsed: false);

    final collapseButton = find.widgetWithIcon(
      IconButton,
      FluentIcons.double_chevron_left,
    );
    expect(collapseButton, findsOneWidget);

    final darkSwitch = find.byType(ToggleSwitch);
    expect(darkSwitch, findsOneWidget);
    expect(find.text('深色'), findsOneWidget);

    final buttonRect = tester.getRect(collapseButton);
    final switchRect = tester.getRect(darkSwitch);

    // 同一行：垂直中心对齐。
    expect(buttonRect.center.dy, closeTo(switchRect.center.dy, 4));
    // 相邻：按钮在深色切换左侧，间距不超过 24。
    expect(buttonRect.right, lessThanOrEqualTo(switchRect.left));
    expect(switchRect.left - buttonRect.right, lessThanOrEqualTo(24));
  });

  testWidgets('点击折叠按钮回调一次；折叠后显示展开图标', (tester) async {
    var toggles = 0;
    await pumpActions(tester, collapsed: false, onToggle: () => toggles++);

    await tester.tap(find.byType(IconButton));
    expect(toggles, 1);

    await pumpActions(tester, collapsed: true);
    expect(find.byIcon(FluentIcons.double_chevron_right), findsOneWidget);
    expect(find.byIcon(FluentIcons.double_chevron_left), findsNothing);
    expect(
      tester
          .widget<Tooltip>(
            find.ancestor(
              of: find.byType(IconButton),
              matching: find.byType(Tooltip),
            ),
          )
          .message,
      '展开侧边栏',
    );
  });

  testWidgets('深色切换仍可用', (tester) async {
    bool? changed;
    await pumpActions(
      tester,
      collapsed: false,
      onDarkModeChanged: (value) => changed = value,
    );

    await tester.tap(find.byType(ToggleSwitch));
    await tester.pumpAndSettle();
    expect(changed, isNotNull);
  });
}
