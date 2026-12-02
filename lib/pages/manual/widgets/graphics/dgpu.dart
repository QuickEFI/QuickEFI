import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/graphics/amd_gpu.dart';
import 'package:quickefi/pages/manual/widgets/graphics/fake_gpu.dart';
import 'package:quickefi/pages/manual/widgets/graphics/nvidia_gpu.dart';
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
      return SizedBox(
        height: 520,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: CategorizedTabView(
                controller: _tabController,
                tabs: tabs,
                padding: EdgeInsets.zero,
                children: pages,
              ),
            ),
          ],
        ),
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

/// AMD 独显：驱动参数与仿冒放在同一个 Tab 内，用子页区分。
class _AmdPage extends StatefulWidget {
  const _AmdPage({
    this.nootRXSelected = false,
    this.onNootRXChanged,
    this.onGarnetChanged,
    this.onFakeGPUChanged,
  });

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
    return CategorizedTabView(
      controller: _tabs,
      tabs: const [Tab(text: '驱动参数'), Tab(text: '仿冒参数')],
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
      children: [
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
      ],
    );
  }
}
