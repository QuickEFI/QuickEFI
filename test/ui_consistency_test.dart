import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 全局 UI 一致性防线。
///
/// 防止后续开发把风格重新写散：
/// - 页面内禁止硬编码字号（白名单：设计系统组件与数据密集型页面）
/// - 页面内禁止裸写 TabBar（只允许共享组件）
/// - 页面内禁止 Fluent 内容控件
/// - 已退役的胶囊/单选/开关组件禁止回流
void main() {
  final projectRoot = Directory.current.path;

  List<String> sourceFiles(String path) {
    final dir = Directory(path);
    if (!dir.existsSync()) return const [];
    return dir
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .map((f) => f.path.replaceAll('\\', '/'))
        .toList();
  }

  bool allowed(String path, List<String> allowlist) {
    return allowlist.any((entry) => path.endsWith(entry));
  }

  const fontSizeAllowlist = [
    'lib/pages/shared/widgets/app_card.dart',
    'lib/pages/shared/widgets/app_tabs.dart',
    'lib/pages/shared/widgets/title_card.dart',
    'lib/pages/shared/widgets/custom_textfield.dart',
    'lib/pages/shared/widgets/markdown_tab_page.dart',
    'lib/pages/shared/widgets/markdown_viewer.dart',
    'lib/pages/update_check.dart',
    'lib/pages/hardware/hardware_page.dart',
    'lib/pages/hardware/widgets/bios_section.dart',
    'lib/pages/hardware/widgets/bluetooth_section.dart',
    'lib/pages/hardware/widgets/efi_build_progress_dialog.dart',
    'lib/pages/hardware/widgets/gpu_section.dart',
    'lib/pages/hardware/widgets/hardware_dashboard.dart',
    'lib/pages/hardware/widgets/hardware_shared.dart',
    'lib/pages/hardware/widgets/monitor_section.dart',
    'lib/pages/hardware/widgets/network_section.dart',
    'lib/pages/manual/advanced/advanced_config_view.dart',
    'lib/pages/manual/widgets/graphics/igpu_base.dart',
    'lib/pages/manual/widgets/usb/usb_mapping_dialog.dart',
    'lib/pages/guide/widgets/edid_details_view.dart',
    'lib/pages/guide/widgets/edid_mode_tags.dart',
    'lib/widgets/flutter_picker/picker.dart',
  ];

  test('页面内不再硬编码字号', () {
    final offenders = <String>[];
    for (final file in sourceFiles('$projectRoot/lib/pages')) {
      if (allowed(file, fontSizeAllowlist)) continue;
      final content = File(file).readAsStringSync();
      if (content.contains('fontSize:')) offenders.add(file);
    }
    expect(
      offenders,
      isEmpty,
      reason: '这些页面仍在硬编码字号，请改用 textTheme/monoStyle：\n'
          '${offenders.join('\n')}',
    );
  });

  test('页面内禁止裸写 TabBar', () {
    final offenders = <String>[];
    for (final file in sourceFiles('$projectRoot/lib/pages')) {
      if (file.endsWith('lib/pages/shared/widgets/app_tabs.dart')) continue;
      // 密集编辑器保留自己的导航条，暂不强制迁移。
      if (file.endsWith(
          'lib/pages/manual/advanced/advanced_config_view.dart')) {
        continue;
      }
      final content = File(file).readAsStringSync();
      if (content.contains('TabBar(')) offenders.add(file);
    }
    expect(
      offenders,
      isEmpty,
      reason: '这些页面仍在裸写 TabBar，请使用 AppTabs：\n'
          '${offenders.join('\n')}',
    );
  });

  test('页面内禁止 Fluent 内容控件', () {
    final offenders = <String>[];
    for (final file in sourceFiles('$projectRoot/lib/pages')) {
      final content = File(file).readAsStringSync();
      if (content.contains("import 'package:fluent_ui")) {
        offenders.add(file);
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: '内容页不应再使用 Fluent 控件：\n${offenders.join('\n')}',
    );
  });

  test('已退役组件不得回流', () {
    const retired = [
      'ChoiceChipTile',
      'SettingsChoiceCard',
      'ButtonSegmentWidget',
      'CheckboxTile',
      'RadioOptionGroup',
      'RadioOptionItem',
      'TipSwitch',
      'KextSelectDropdown',
    ];
    final offenders = <String>[];
    for (final file in [
      ...sourceFiles('$projectRoot/lib/pages'),
      ...sourceFiles('$projectRoot/lib/widgets'),
    ]) {
      final content = File(file).readAsStringSync();
      for (final symbol in retired) {
        if (content.contains(symbol)) {
          offenders.add('$file → $symbol');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: '已退役的控件被重新引用：\n${offenders.join('\n')}',
    );
  });
}
