import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/app_frame.dart';
import 'package:quickefi/pages/shared/widgets/app_tabs.dart';
import 'package:quickefi/pages/tools/boot_page.dart';
import 'package:quickefi/pages/tools/partitions_page.dart';
import 'package:quickefi/utils/app_design.dart';

/// 分区挂载与引导管理合并页：两个 Tab 共用同一导航入口。
class StorageBootPage extends StatefulWidget {
  const StorageBootPage({super.key});

  @override
  State<StorageBootPage> createState() => _StorageBootPageState();
}

class _StorageBootPageState extends State<StorageBootPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppPageShell(
      title: '磁盘引导',
      icon: Icons.storage_rounded,
      tabs: AppTabs(
        variant: AppTabVariant.underline,
        controller: _tabs,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.pageGutter),
        tabs: const [
          Tab(text: '分区挂载'),
          Tab(text: '引导管理'),
        ],
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          PartitionsPage(embedded: true),
          BootPage(embedded: true),
        ],
      ),
    );
  }
}
