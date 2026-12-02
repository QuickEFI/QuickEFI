import 'package:flutter/widgets.dart';
import 'package:quickefi/pages/manual/sections/connectivity_section.dart';
import 'package:quickefi/pages/manual/sections/graphics_section.dart';
import 'package:quickefi/pages/manual/sections/motherboard_section.dart';
import 'package:quickefi/pages/manual/sections/other_section.dart';
import 'package:quickefi/pages/manual/sections/platform_base_section.dart';

/// 创建配置的一个分类页。
class ManualSectionTab {
  const ManualSectionTab({
    required this.label,
    required this.title,
    required this.content,
    this.carded = true,
  });

  final String label;

  /// 卡片内的分组标题（与平台页的「01 设备身份」同一套）。
  final String title;
  final Widget content;

  /// 是否由页面统一套一层整体卡片。
  ///
  /// 平台页自身就是一个包含多行的 ConfigDeck，避免出现卡片套卡片。
  final bool carded;
}

class ManualSections {
  const ManualSections._();

  static const List<ManualSectionTab> tabs = [
    ManualSectionTab(
      label: '平台',
      title: '设备身份',
      content: PlatformBaseSectionView(),
      carded: false,
    ),
    ManualSectionTab(
      label: '预设',
      title: '主板预设',
      content: MotherboardSectionView(),
    ),
    ManualSectionTab(
      label: '核显',
      title: '核显配置',
      content: IgpuSectionView(embedded: true),
    ),
    ManualSectionTab(
      label: '独显',
      title: '独显配置',
      content: DgpuSectionView(embedded: true),
    ),
    ManualSectionTab(
      label: '声卡',
      title: '声卡',
      content: SoundSectionView(),
    ),
    ManualSectionTab(
      label: '有线网卡',
      title: '有线网卡',
      content: EthernetSectionView(),
    ),
    ManualSectionTab(
      label: '无线网卡',
      title: '无线网卡',
      content: WifiSectionView(),
    ),
    ManualSectionTab(
      label: 'USB',
      title: 'USB',
      content: UsbSectionView(),
    ),
    ManualSectionTab(
      label: '引导',
      title: '启动参数',
      content: BootSectionView(),
    ),
    ManualSectionTab(
      label: 'KEXT',
      title: '可选驱动',
      content: KextSectionView(),
    ),
    ManualSectionTab(
      label: '内核',
      title: '内核设置',
      content: KernelSectionView(),
    ),
    ManualSectionTab(
      label: '其它',
      title: '系统与其它',
      content: MiscSectionView(),
    ),
  ];
}
