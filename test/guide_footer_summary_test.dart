import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/manual/manual_page.dart';
import 'package:quickefi/pages/shared/widgets/guide_step_bar.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

void main() {
  testWidgets('设置向导切换安装版本后，底部摘要同步更新', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();

    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
        ),
        home: ManualPage(
          configModel: ConfigModel(),
          headerBuilder: (context, actions) => const SizedBox.shrink(),
          onNextStep: () {},
          onPreviousStep: () {},
        ),
      ),
    );

    // 初始化会读取平台资源，需要真实事件循环推进异步加载。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();

    final footer = find.byType(GuideStepBar);
    expect(footer, findsOneWidget);
    expect(
      find.descendant(of: footer, matching: find.text('Sequoia 15')),
      findsOneWidget,
    );
    // 首次进入向导就应有一个默认 SMBIOS，而不是等用户手动选择或切换页面。
    expect(
      find.descendant(of: footer, matching: find.textContaining('SMBIOS ')),
      findsOneWidget,
    );

    // 打开「安装 macOS 版本」下拉，选择 Tahoe 26。
    final versionDropdown = find.byWidgetPredicate(
      (widget) => widget is DropdownButton<String> && widget.value == 'Sequoia 15',
    );
    expect(versionDropdown, findsOneWidget);
    await tester.tap(versionDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tahoe 26').last);
    await tester.pumpAndSettle();

    // 底部摘要应跟随当前配置，而不是停留在进入页面时的旧值。
    expect(
      find.descendant(of: footer, matching: find.text('Tahoe 26')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: footer, matching: find.text('Sequoia 15')),
      findsNothing,
    );
  });
}
