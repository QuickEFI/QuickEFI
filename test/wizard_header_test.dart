import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/guide/wizard_page.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';

void main() {
  Future<void> pumpHeader(
    WidgetTester tester, {
    bool resetting = false,
    VoidCallback? onReset,
  }) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: Scaffold(
          body: WizardPageHeader(
            resetting: resetting,
            onReset: onReset,
          ),
        ),
      ),
    );
    // 读取中会显示无限循环的进度圈，pumpAndSettle 会超时，这里固定推进几帧。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('设置向导标题行带图标，且不再显示说明文字', (tester) async {
    await pumpHeader(tester);

    expect(find.byType(AppIconBadge), findsOneWidget);
    expect(find.byIcon(Icons.edit_rounded), findsOneWidget);
    expect(find.text('设置向导'), findsOneWidget);

    // 标题下的说明文字已删除，标题行只保留图标、标题与右侧动作。
    expect(
      find.textContaining('按平台与驱动逐步确认后生成 EFI'),
      findsNothing,
    );
    expect(find.byType(AppPageHeader), findsOneWidget);
  });

  testWidgets('「读取本机配置」与标题在同一行且靠右', (tester) async {
    var taps = 0;
    await pumpHeader(tester, onReset: () => taps++);

    final titleRect = tester.getRect(find.text('设置向导'));
    final button = find.widgetWithText(OutlinedButton, '读取本机配置');
    expect(button, findsOneWidget);

    final buttonRect = tester.getRect(button);
    // 同一行：垂直中心基本对齐。
    expect(
      buttonRect.center.dy,
      closeTo(titleRect.center.dy, 12),
      reason: '按钮应与标题同一行',
    );
    // 靠右：按钮在标题右侧，且贴近页面右边距。
    expect(buttonRect.left, greaterThan(titleRect.right));
    expect(buttonRect.right, greaterThan(1280 - AppSpacing.pageGutter - 4));

    await tester.tap(button);
    expect(taps, 1);
  });

  testWidgets('读取过程中按钮显示进度并禁用', (tester) async {
    await pumpHeader(tester, resetting: true);

    final button = find.widgetWithText(OutlinedButton, '读取中…');
    expect(button, findsOneWidget);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
