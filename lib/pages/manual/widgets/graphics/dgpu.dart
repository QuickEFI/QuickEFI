import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/graphics/amd_gpu.dart';
import 'package:quickefi/pages/manual/widgets/graphics/fake_gpu.dart';
import 'package:quickefi/pages/manual/widgets/graphics/nvidia_gpu.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/shared/widgets/categorized_tab_view.dart';
import 'package:quickefi/pages/shared/widgets/tabbed_title_card.dart';
import 'package:quickefi/widgets/state_keep_container.dart';

class DgpuWidget extends StatefulWidget {
  const DgpuWidget({
    super.key,
    this.onNootRXChanged,
    this.onGarnetChanged,
    this.onNvidiaChanged,
    this.onFakeGPUChanged,
    this.nootRXSelected = false,
    this.nvidiaSelected = false,
    this.onApplyNvidiaDriver,
    this.embedded = false,
    this.darwinMajorVersion = 0,
  });

  final ValueChanged<bool>? onNootRXChanged;
  final ValueChanged<bool>? onGarnetChanged;
  final ValueChanged<bool>? onNvidiaChanged;
  final Function(String, String)? onFakeGPUChanged;
  final bool nootRXSelected;
  final bool nvidiaSelected;
  final ValueChanged<bool>? onApplyNvidiaDriver;
  final bool embedded;

  /// 当前目标的 Darwin 主版本，用来挑选主驱动包或旧系统套件。
  final int darwinMajorVersion;

  @override
  State<DgpuWidget> createState() => _DgpuWidgetState();
}

class _DgpuWidgetState extends State<DgpuWidget> with TickerProviderStateMixin {
  late final TabController _tabController;
  late final List<String> tabName;

  @override
  void initState() {
    super.initState();
    tabName = ['Nvidia独显', 'AMD独显'];
    _tabController = TabController(vsync: this, length: tabName.length);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<Widget> get pages => [
        StateKeepContainer(
          child: NvidiaGPU(
            selected: widget.nvidiaSelected,
            onChanged: widget.onNvidiaChanged,
            onApplyDriverConfig: widget.onApplyNvidiaDriver,
            darwinMajorVersion: widget.darwinMajorVersion,
          ),
        ),
        StateKeepContainer(
          child: _AmdPage(
            embedded: widget.embedded,
            nootRXSelected: widget.nootRXSelected,
            onNootRXChanged: widget.onNootRXChanged,
            onGarnetChanged: widget.onGarnetChanged,
            onFakeGPUChanged: widget.onFakeGPUChanged,
          ),
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final tabs = tabName.map((name) => Tab(text: name)).toList();

    if (widget.embedded) {
      // 向导外层已有整页滚动，这里按内容自然撑开，避免嵌套固定高度把
      // 驱动镜像列表等较高的内容裁掉。
      return _DgpuTabSection(
        controller: _tabController,
        tabs: tabs,
        children: pages,
      );
    }

    return TabbedTitleCard(
      title: '独显配置:',
      subTitle: '(可选项-对应则勾选)',
      initiallyExpanded: false,
      controller: _tabController,
      tabs: tabs,
      children: pages,
    );
  }
}

/// 按内容自适应高度的子 Tab 区域。
///
/// 用于 embedded 模式：不创建 [TabBarView] 的固定视口，只保留当前页参与布局，
/// 隐藏页用 [Offstage] 留在树上以保持状态，滚动交给外层页面。
class _DgpuTabSection extends StatelessWidget {
  const _DgpuTabSection({
    required this.controller,
    required this.tabs,
    required this.children,
    this.padding = EdgeInsets.zero,
  });

  final TabController controller;
  final List<Widget> tabs;
  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTabs(
          variant: AppTabVariant.segmented,
          controller: controller,
          tabs: tabs,
          padding: padding,
        ),
        AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < children.length; i++)
                  Offstage(
                    offstage: controller.index != i,
                    child: TickerMode(
                      enabled: controller.index == i,
                      child: children[i],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// AMD 独显：驱动参数与仿冒放在同一个 Tab 内，用子页区分。
class _AmdPage extends StatefulWidget {
  const _AmdPage({
    this.embedded = false,
    this.nootRXSelected = false,
    this.onNootRXChanged,
    this.onGarnetChanged,
    this.onFakeGPUChanged,
  });

  final bool embedded;
  final bool nootRXSelected;
  final ValueChanged<bool>? onNootRXChanged;
  final ValueChanged<bool>? onGarnetChanged;
  final Function(String, String)? onFakeGPUChanged;

  @override
  State<_AmdPage> createState() => _AmdPageState();
}

class _AmdPageState extends State<_AmdPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = const [Tab(text: '驱动参数'), Tab(text: '仿冒参数')];
    final children = [
      AMDGPU(
        nootRXSelected: widget.nootRXSelected,
        onNootRXChanged: widget.onNootRXChanged,
        onGarnetChanged: widget.onGarnetChanged,
      ),
      FakeGPU(
        onChanged: (dgpuPath, dgpuFakeID) {
          widget.onFakeGPUChanged?.call(dgpuPath, dgpuFakeID);
        },
      ),
    ];

    if (widget.embedded) {
      return _DgpuTabSection(
        controller: _tabs,
        tabs: tabs,
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        children: children,
      );
    }

    return CategorizedTabView(
      controller: _tabs,
      tabs: tabs,
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      children: children,
    );
  }
}
