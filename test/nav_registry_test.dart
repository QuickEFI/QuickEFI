import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/application/nav_registry.dart';
import 'package:quickefi/utils/i18n.dart';

void main() {
  // 标题断言固定用中文，避免测试机系统语言影响结果。
  setUp(() => L10n.setLanguage(AppLanguage.zh, persist: false));

  test('侧栏标题宽度不超过 8（中文 2、其它 1）', () {
    for (final title in allNavTitles) {
      expect(
        navTitleWidth(title),
        lessThanOrEqualTo(navTitleMaxWidth),
        reason: '「$title」显示宽度为 ${navTitleWidth(title)}',
      );
    }
  });

  test('宽度计算符合约定', () {
    expect(navTitleWidth('定制SSDT'), 8);
    expect(navTitleWidth('显示接口'), 8);
    expect(navTitleWidth('定制XHCI'), 8);
    expect(navTitleWidth('OCLP补丁'), 8);
    expect(navTitleWidth('设置向导'), 8);
  });

  test('路径唯一且 branch 下标稳定', () {
    final paths = allNavEntries().map((entry) => entry.path).toList();
    expect(paths.toSet().length, paths.length);
    for (var i = 0; i < paths.length; i++) {
      expect(navBranchIndex(paths[i]), i);
    }
  });

  test('可见叶子顺序与 NavigationPane.selected 一致', () {
    final visible = visibleNavEntries().map((entry) => entry.path).toList();
    expect(visible, isNotEmpty);
    for (var i = 0; i < visible.length; i++) {
      expect(navSelectedIndex(visible[i]), i);
    }
    expect(navSelectedIndex('/tools/oclp'), -1);
  });

  test('标题栏显示“分组 · 页面”', () {
    expect(navTitleBarLabel('/guide/generate'), '生成引导 · 生成引导');
    expect(navTitleBarLabel('/guide/advanced'), '生成引导 · 高级配置');
    expect(navTitleBarLabel('/tools/faq'), '实用工具 · 常见问题');
    expect(navTitleBarLabel('/hardware'), '硬件信息');
    expect(navTitleBarLabel('/settings'), '偏好设置');
  });

  test('高级配置排在主题管理之后，历史记录并入生成引导', () {
    final paths = guideNavGroup.entries.map((entry) => entry.path).toList();
    expect(
      paths.indexOf('/guide/theme'),
      lessThan(paths.indexOf('/guide/advanced')),
    );
    expect(
      paths.indexOf('/guide/advanced'),
      lessThan(paths.indexOf('/guide/generate')),
    );
    expect(paths, isNot(contains('/guide/history')));
  });
}
