import 'package:flutter/material.dart';
import 'package:rapidefi/pages/hardware/models/hardware_models.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';
import 'package:rapidefi/utils/app_design.dart';

class HardwareToolbar extends StatelessWidget {
  final bool isLoading;
  final bool detailed;
  final VoidCallback onRefresh;
  final VoidCallback onImport;
  final VoidCallback onExport;
  final VoidCallback onExportAcpi;
  final VoidCallback onOutputEfi;
  final VoidCallback onPersonalizedEfi;
  final ValueChanged<bool> onDetailedChanged;
  final String importedHardwarePath;
  final String importedAcpiTablesPath;
  final bool showHardwareActions;
  final bool showAcpiExportAction;
  final bool hasHardwareInfo;
  final String outputDirectory;

  const HardwareToolbar({
    super.key,
    required this.isLoading,
    required this.detailed,
    required this.onRefresh,
    required this.onImport,
    required this.onExport,
    required this.onExportAcpi,
    required this.onOutputEfi,
    required this.onPersonalizedEfi,
    required this.onDetailedChanged,
    this.importedHardwarePath = '',
    this.importedAcpiTablesPath = '',
    this.showHardwareActions = true,
    this.showAcpiExportAction = false,
    this.hasHardwareInfo = true,
    this.outputDirectory = '',
  });

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      Tooltip(
        message: '生成推荐配置并应用到「创建配置」',
        child: FilledButton.icon(
          onPressed: hasHardwareInfo ? onOutputEfi : null,
          icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
          label: const Text('生成配置'),
        ),
      ),
      OutlinedButton.icon(
        onPressed: hasHardwareInfo ? onPersonalizedEfi : null,
        icon: const Icon(Icons.tune_rounded, size: 17),
        label: const Text('配置选项'),
      ),
      OutlinedButton.icon(
        onPressed: onImport,
        icon: const Icon(Icons.file_open_outlined, size: 17),
        label: const Text('导入硬件资料'),
      ),
      if (importedHardwarePath.isNotEmpty)
        Tooltip(
          message: importedAcpiTablesPath.isEmpty
              ? '当前使用导入的硬件报告：$importedHardwarePath\n未导入 ACPI 表，定制 SSDT 不可用。'
              : '当前使用导入的硬件报告：$importedHardwarePath\nACPI 表：$importedAcpiTablesPath',
          child: const AppPill(
            '外部报告',
            tone: AppTone.warning,
            icon: Icons.upload_file_rounded,
          ),
        ),
      if (showHardwareActions)
        IconButton(
          tooltip: '重新扫描本机硬件',
          onPressed: isLoading ? null : onRefresh,
          icon: isLoading
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh_rounded, size: 18),
        ),
      if (showHardwareActions || showAcpiExportAction)
        _buildMoreMenu(context),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        0,
        AppSpacing.pageGutter,
        AppSpacing.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 820;

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
                const SizedBox(height: AppSpacing.sm),
                _segmentedSwitch(context),
              ],
            );
          }

          return Row(
            children: [
              ...actions.expand(
                (action) => [action, const SizedBox(width: AppSpacing.sm)],
              ),
              const Spacer(),
              _segmentedSwitch(context),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMoreMenu(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '更多操作',
      icon: const Icon(Icons.more_horiz_rounded, size: 18),
      onSelected: (value) {
        switch (value) {
          case 'refresh':
            onRefresh();
            break;
          case 'export':
            onExport();
            break;
          case 'exportAcpi':
            onExportAcpi();
            break;
        }
      },
      itemBuilder: (context) => [
        if (showHardwareActions) ...[
          const PopupMenuItem(
            value: 'refresh',
            child: _MenuRow(
              icon: Icons.refresh_rounded,
              label: '重新扫描硬件信息',
            ),
          ),
          if (importedHardwarePath.isEmpty)
            const PopupMenuItem(
              value: 'export',
              child: _MenuRow(
                icon: Icons.file_download_outlined,
                label: '导出硬件报告',
              ),
            ),
        ],
        if (showAcpiExportAction)
          const PopupMenuItem(
            value: 'exportAcpi',
            child: _MenuRow(
              icon: Icons.table_chart_outlined,
              label: '导出 ACPI 表',
            ),
          ),
      ],
    );
  }

  Widget _segmentedSwitch(BuildContext context) {
    final colors = hardwareThemeColors(context);

    return Container(
      height: 34,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.buttonColor,
        border: Border.all(color: colors.borderColor),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _segment(context, '简要', !detailed, () => onDetailedChanged(false)),
        _segment(context, '详细', detailed, () => onDetailedChanged(true)),
      ]),
    );
  }

  Widget _segment(
      BuildContext context, String text, bool selected, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    final colors = hardwareThemeColors(context);
    final palette = AppPalette.of(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: AppMotion.fast,
        width: 62,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? palette.accentStrong : colors.textColor,
          ),
        ),
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: AppSpacing.sm),
        Text(label),
      ],
    );
  }
}
