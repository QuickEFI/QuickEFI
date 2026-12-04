import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/pages/docs/docs_page.dart';

void main() {
  testWidgets('使用文档从内置资源加载指南', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: DocsPage()),
    );
    await tester.pumpAndSettle();

    expect(find.text('指南总览'), findsWidgets);
    expect(find.textContaining('QuickEFI'), findsWidgets);
  });

  testWidgets('侧边栏目录统一四字标题，OCLP 与补丁无空格', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: DocsPage()),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final toc = find.byType(ListView);
    for (final label in [
      '使用指南',
      '指南总览',
      '快速开始',
      '完整流程',
      '硬件信息',
      '设置向导',
      '定制SSDT',
      '定制USB',
      '定制EDID',
      '生成引导',
      '历史记录',
      '主题管理',
      '镜像管理',
      'OCLP补丁',
      '资源更新',
      '分区挂载',
      '引导管理',
      '常见问题',
      '参考资料',
      '索引格式',
      '源码构建',
      '注意事项',
      '关于应用',
      '更新日志',
    ]) {
      expect(
        find.descendant(of: toc, matching: find.text(label)),
        findsOneWidget,
        reason: '侧边栏应显示 $label',
      );
    }
    expect(
      find.descendant(of: toc, matching: find.text('OCLP 补丁')),
      findsNothing,
    );
  });
}
