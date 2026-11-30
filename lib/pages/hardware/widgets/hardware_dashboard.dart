import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quickefi/pages/hardware/widgets/gpu_display_name.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';

/// 硬件信息仪表盘：Bento 卡片 + 兼容度环/饼图/进度条。
///
/// 排版约定（全页统一，不要再引入 11 以下的字号）：
/// - 卡片标题 14，设备名/正文 13，辅助说明与数值 12，状态胶囊 11。
/// - 同一行的卡片等高（由内容撑开，不再写死高度），避免内容被裁切或大片留白。
/// - 键值行固定标签列、值左对齐，不让值漂在卡片中间。
class HardwareDashboard extends StatelessWidget {
  const HardwareDashboard({
    super.key,
    required this.data,
    this.detailed = false,
  });

  final Map<String, dynamic> data;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1180 ? 3 : (width >= 760 ? 2 : 1);
        final summary = _compatibilitySummary(data);

        final items = <_BentoItem>[
          _BentoItem(
            span: 2,
            child: _HeroCard(
              data: data,
              summary: summary,
              compact: width < 560,
            ),
          ),
          _BentoItem(child: _CompatibilityCard(summary: summary)),
          _BentoItem(child: _CpuCard(data: data, detailed: detailed)),
          _BentoItem(child: _MemoryCard(data: data)),
          _BentoItem(child: _GpuCard(data: data)),
          _BentoItem(child: _StorageCard(data: data)),
          _BentoItem(child: _NetworkCard(data: data)),
          _BentoItem(child: _AudioCard(data: data)),
          _BentoItem(child: _BluetoothCard(data: data)),
          _BentoItem(child: _BiosCard(data: data)),
          _BentoItem(child: _MonitorCard(data: data)),
        ];

        return _BentoGrid(
          columns: columns,
          gap: AppSpacing.md,
          items: items,
        );
      },
    );
  }
}

class _BentoItem {
  const _BentoItem({required this.child, this.span = 1});

  final Widget child;
  final int span;
}

/// 按列数把卡片排成行；每行用 [IntrinsicHeight] 等高，高度由内容决定。
class _BentoGrid extends StatelessWidget {
  const _BentoGrid({
    required this.columns,
    required this.gap,
    required this.items,
  });

  final int columns;
  final double gap;
  final List<_BentoItem> items;

  @override
  Widget build(BuildContext context) {
    final rows = <List<_BentoItem>>[];
    var current = <_BentoItem>[];
    var used = 0;

    for (final item in items) {
      final span = item.span.clamp(1, columns);
      if (used + span > columns && current.isNotEmpty) {
        rows.add(current);
        current = [];
        used = 0;
      }
      current.add(_BentoItem(span: span, child: item.child));
      used += span;
    }
    if (current.isNotEmpty) rows.add(current);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) ...[
          if (rowIndex > 0) SizedBox(height: gap),
          _buildRow(rows[rowIndex]),
        ],
      ],
    );
  }

  Widget _buildRow(List<_BentoItem> row) {
    final used = row.fold<int>(0, (sum, item) => sum + item.span);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < row.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(flex: row[i].span, child: row[i].child),
          ],
          if (used < columns) ...[
            SizedBox(width: gap),
            Expanded(
              flex: columns - used,
              child: const SizedBox.shrink(),
            ),
          ],
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 排版与基础组件
// ─────────────────────────────────────────────────────────────────────────────

TextStyle _text(
  BuildContext context,
  double size, {
  FontWeight weight = FontWeight.w400,
  Color? color,
  double height = 1.35,
  double? letterSpacing,
}) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyMedium!.copyWith(
    fontSize: size,
    fontWeight: weight,
    color: color ?? theme.colorScheme.onSurface,
    height: height,
    letterSpacing: letterSpacing,
  );
}

TextStyle _muted(
  BuildContext context, {
  double size = 12,
  FontWeight weight = FontWeight.w400,
}) {
  return _text(
    context,
    size,
    weight: weight,
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );
}

TextStyle _mono(BuildContext context, {double size = 12, Color? color}) {
  return monoStyle(context, fontSize: size).copyWith(
    color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
  );
}

List<Widget> _spaced(List<Widget> children, double gap) {
  return [
    for (var i = 0; i < children.length; i++) ...[
      if (i > 0) SizedBox(height: gap),
      children[i],
    ],
  ];
}

class _DashboardCard extends StatelessWidget {
  const _DashboardCard({
    required this.icon,
    required this.title,
    required this.accent,
    required this.child,
    this.note,
    this.info,
  });

  final IconData icon;
  final String title;
  final Color accent;
  final Widget child;
  final CompatibilityNote? note;
  final String? info;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg + 2),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: palette.soft(accent),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(width: AppSpacing.md - 2),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(context, 14, weight: FontWeight.w600),
                ),
              ),
              if (info != null) InfoDot(message: info!, size: 15),
              if (note != null) ...[
                const SizedBox(width: AppSpacing.xs),
                _LevelPill(note!, showIcon: true),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          child,
        ],
      ),
    );
  }
}

/// 兼容状态胶囊；有补充说明时悬浮展示。
class _LevelPill extends StatelessWidget {
  const _LevelPill(this.note, {this.showIcon = false});

  final CompatibilityNote note;
  final bool showIcon;

  @override
  Widget build(BuildContext context) {
    final pill = AppPill(
      _shortNote(note),
      tone: _levelTone(note.level),
      icon: showIcon ? _levelIcon(note.level) : null,
    );
    final detail = note.detailText;
    if (detail.isEmpty) return pill;
    return Tooltip(
      message: detail,
      constraints: const BoxConstraints(maxWidth: 360),
      child: pill,
    );
  }
}

/// 环形图 + 主指标：每张指标卡的概览行。
class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.donut,
    required this.metric,
    required this.unit,
    this.sub,
  });

  final Widget donut;
  final String metric;
  final String unit;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final subText = sub;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        donut,
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  metric,
                  maxLines: 1,
                  style: _text(
                    context,
                    30,
                    weight: FontWeight.w700,
                    height: 1.1,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(unit, maxLines: 1, style: _muted(context, size: 13)),
              if (subText != null && subText.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  subText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _muted(context),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md + 2),
      child: Divider(
        height: 1,
        thickness: 1,
        color: AppPalette.of(context).hairline,
      ),
    );
  }
}

/// 带进度条的指标行：左名称、右数值、下方进度。
class _MeterRow extends StatelessWidget {
  const _MeterRow({
    required this.label,
    required this.value,
    required this.fraction,
    required this.color,
  });

  final String label;
  final String value;
  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _text(context, 13, weight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(value, maxLines: 1, style: _mono(context)),
          ],
        ),
        const SizedBox(height: 6),
        _ProgressTrack(
          value: fraction,
          color: color,
          trackColor: palette.surfaceMuted,
          height: 6,
        ),
      ],
    );
  }
}

class _ProgressTrack extends StatelessWidget {
  const _ProgressTrack({
    required this.value,
    required this.color,
    required this.trackColor,
    required this.height,
  });

  final double value;
  final Color color;
  final Color trackColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final factor = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: DecoratedBox(
          decoration: BoxDecoration(color: trackColor.withValues(alpha: 0.7)),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: factor,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 键值行：固定标签列，值左对齐并允许换行。
class _KeyValueRow extends StatelessWidget {
  const _KeyValueRow({
    required this.label,
    required this.value,
    this.mono = false,
  });

  final String label;
  final String value;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 52,
          child: Text(label, maxLines: 1, style: _muted(context)),
        ),
        Expanded(
          child: Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: mono
                ? _mono(context, color: theme.colorScheme.onSurface)
                : _text(context, 13),
          ),
        ),
      ],
    );
  }
}

/// 设备行：名称 + 说明（含等宽 ID）+ 右侧状态。
class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.name,
    this.meta = '',
    this.id = '',
    this.trailing,
  });

  final String name;
  final String meta;
  final String id;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final hasDetail = meta.isNotEmpty || id.isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: _text(context, 13, weight: FontWeight.w600),
              ),
              if (hasDetail)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text.rich(
                    TextSpan(
                      children: [
                        if (meta.isNotEmpty) TextSpan(text: meta),
                        if (meta.isNotEmpty && id.isNotEmpty)
                          const TextSpan(text: '  ·  '),
                        if (id.isNotEmpty)
                          TextSpan(text: id, style: _mono(context)),
                      ],
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: _muted(context),
                  ),
                ),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AppSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Text(message, style: _muted(context)),
    );
  }
}

class _MoreHint extends StatelessWidget {
  const _MoreHint(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    return Text('另有 $count 项未显示', style: _muted(context));
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 顶部身份卡
// ─────────────────────────────────────────────────────────────────────────────

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.data,
    required this.summary,
    required this.compact,
  });

  final Map<String, dynamic> data;
  final _CompatibilitySummary summary;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);
    final system = safeMap(data['System']);
    final board = safeMap(data['Motherboard']);
    final cpus = safeList(data['CPU']);
    final cpu = cpus.isEmpty ? <String, dynamic>{} : safeMap(cpus.first);
    final gpus = _gpuInfos(data);
    final modules = safeList(data['Memory']);
    final disks = safeList(data['Disk']);

    final os = safeStr(system['Caption'], fallback: 'Windows');
    final cpuName = safeStr(cpu['Name'], fallback: '未知处理器');
    final boardName = [
      safeStr(board['Manufacturer']),
      safeStr(board['Product'], fallback: safeStr(board['Model'])),
    ].where((item) => item.isNotEmpty).join(' ');
    final cores = _intValue(cpu['NumberOfCores']);
    final threads = _intValue(cpu['NumberOfLogicalProcessors']);
    final memory = modules.fold<int>(
      0,
      (sum, item) => sum + _intValue(safeMap(item)['Capacity']),
    );
    final diskBytes = disks.fold<int>(
      0,
      (sum, item) => sum + _intValue(safeMap(item)['Size']),
    );
    final compatibleGpus = gpus
        .where((gpu) => gpu.note.level == CompatibilityLevel.supported)
        .length;
    final monitorCount = hardwareDevices(data['Monitor']).length;
    final isLaptop = safeStr(board['Platform']).toLowerCase() == 'laptop';

    final stats = <Widget>[
      _HeroStat(
        icon: Icons.memory_rounded,
        label: '核心',
        value: cores > 0 ? '$cores' : '-',
        sub: threads > 0 ? '$threads 线程' : '',
        accent: palette.accent,
      ),
      _HeroStat(
        icon: Icons.dns_rounded,
        label: '内存',
        value: memory > 0 ? fmtMem(memory) : '-',
        sub: modules.isEmpty ? '' : '${modules.length} 条',
        accent: palette.info,
      ),
      _HeroStat(
        icon: Icons.display_settings_rounded,
        label: '显卡',
        value: '${gpus.length}',
        sub: gpus.isEmpty ? '未检测' : '$compatibleGpus 块兼容',
        accent: palette.success,
      ),
      _HeroStat(
        icon: Icons.storage_rounded,
        label: '存储',
        value: diskBytes > 0 ? fmtDisk(diskBytes) : '-',
        sub: disks.isEmpty ? '' : '${disks.length} 块',
        accent: palette.warning,
      ),
    ];

    const statGap = AppSpacing.sm + 2;
    final Widget statsLayout = compact
        ? Column(
            children: [
              Row(
                children: [
                  Expanded(child: stats[0]),
                  const SizedBox(width: statGap),
                  Expanded(child: stats[1]),
                ],
              ),
              const SizedBox(height: statGap),
              Row(
                children: [
                  Expanded(child: stats[2]),
                  const SizedBox(width: statGap),
                  Expanded(child: stats[3]),
                ],
              ),
            ],
          )
        : Row(
            children: [
              for (var i = 0; i < stats.length; i++) ...[
                if (i > 0) const SizedBox(width: statGap),
                Expanded(child: stats[i]),
              ],
            ],
          );

    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: palette.hairline),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: palette.isDark ? 0.22 : 0.10),
            palette.surface,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: palette.soft(palette.accent),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: palette.hairline),
                ),
                child: Icon(
                  isLaptop
                      ? Icons.laptop_mac_rounded
                      : Icons.desktop_windows_rounded,
                  size: 28,
                  color: palette.accentStrong,
                ),
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      os,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _muted(context),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cpuName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: _text(
                        context,
                        compact ? 18 : 22,
                        weight: FontWeight.w700,
                        height: 1.25,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (boardName.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        boardName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: _muted(context, size: 13),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              AppPill(
                summary.label,
                tone: _summaryTone(summary),
                icon: _summaryIcon(summary),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          statsLayout,
          const SizedBox(height: AppSpacing.lg),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _MetaChip(
                icon: Icons.computer_rounded,
                text: safeStr(system['CSName'], fallback: '本机'),
              ),
              _MetaChip(
                icon: Icons.monitor_rounded,
                text: '$monitorCount 台显示器',
              ),
              _MetaChip(
                icon: Icons.architecture_rounded,
                text: safeStr(system['OSArchitecture'], fallback: 'x64'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final String sub;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md + 2,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: palette.isDark ? 0.55 : 0.72),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accent),
              const SizedBox(width: 6),
              Text(label, maxLines: 1, style: _muted(context)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              maxLines: 1,
              style: _text(
                context,
                26,
                weight: FontWeight.w700,
                height: 1.1,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            sub.isEmpty ? ' ' : sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _muted(context),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: palette.isDark ? 0.45 : 0.6),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: palette.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: muted),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _muted(context),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 兼容度卡
// ─────────────────────────────────────────────────────────────────────────────

class _CompatibilityCard extends StatelessWidget {
  const _CompatibilityCard({required this.summary});

  final _CompatibilitySummary summary;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final scoreColor = _summaryColor(summary, palette);
    final supported = summary.items
        .where((item) => item.note?.level == CompatibilityLevel.supported)
        .length;

    return _DashboardCard(
      icon: Icons.verified_rounded,
      title: '兼容概览',
      accent: scoreColor,
      info: '由 CPU、显卡、存储、网络、音频、蓝牙的检测结论汇总，仅用于快速判断整体状态。',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _DonutChart(
                size: 88,
                thickness: 10,
                center: summary.hasData
                    ? '${(summary.score * 100).round()}%'
                    : '--',
                caption: '兼容度',
                slices: [
                  _DonutSlice(
                    value: summary.hasData ? summary.score : 1,
                    color: scoreColor,
                  ),
                  _DonutSlice(
                    value: summary.hasData ? 1 - summary.score : 0,
                    color: palette.surfaceMuted,
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      summary.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(
                        context,
                        18,
                        weight: FontWeight.w700,
                        color: scoreColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      summary.hasData
                          ? '$supported/${summary.items.length} 项兼容'
                          : '等待硬件扫描',
                      style: _muted(context, size: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const _Rule(),
          ..._spaced([
            for (final item in summary.items)
              _CompatLine(
                label: item.label,
                level: item.note?.level,
                color: _levelColor(item.note?.level, palette),
              ),
          ], AppSpacing.md - 2),
        ],
      ),
    );
  }
}

class _CompatLine extends StatelessWidget {
  const _CompatLine({
    required this.label,
    required this.level,
    required this.color,
  });

  final String label;
  final CompatibilityLevel? level;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Row(
      children: [
        SizedBox(
          width: 48,
          child: Text(label, maxLines: 1, style: _text(context, 13)),
        ),
        Expanded(
          child: _ProgressTrack(
            value: _levelScore(level),
            color: color,
            trackColor: palette.surfaceMuted,
            height: 6,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        SizedBox(
          width: 56,
          child: Text(
            level == null ? '未检测' : _levelLabel(level!),
            maxLines: 1,
            textAlign: TextAlign.right,
            style: level == null
                ? _muted(context)
                : _text(context, 12, weight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 指标卡
// ─────────────────────────────────────────────────────────────────────────────

class _CpuCard extends StatelessWidget {
  const _CpuCard({required this.data, required this.detailed});

  final Map<String, dynamic> data;
  final bool detailed;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final cpus = safeList(data['CPU']);
    final cpu = cpus.isEmpty ? <String, dynamic>{} : safeMap(cpus.first);
    final name = safeStr(cpu['Name'], fallback: '未知处理器');
    final cores = _intValue(cpu['NumberOfCores']);
    final threads = _intValue(cpu['NumberOfLogicalProcessors']);
    final clock = _intValue(cpu['MaxClockSpeed']);
    final codename = safeStr(cpu['Codename']);
    final socket = safeStr(cpu['SocketDesignation']);
    final simd = safeStr(cpu['SIMD Features']);
    final note = cpuCompatibility(data);

    return _DashboardCard(
      icon: Icons.memory_rounded,
      title: '处理器',
      accent: _levelColor(note?.level, palette),
      note: note,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: cores > 0 ? '$cores' : '--',
              caption: '物理核心',
              slices: [
                _DonutSlice(value: cores.toDouble(), color: palette.accent),
                _DonutSlice(
                  value: math.max(0, threads - cores).toDouble(),
                  color: palette.accent.withValues(alpha: 0.32),
                ),
              ],
            ),
            metric: threads > 0 ? '$threads' : '--',
            unit: '线程',
            sub: codename,
          ),
          const _Rule(),
          ..._spaced([
            _MeterRow(
              label: '核心 / 线程',
              value: '$cores / $threads',
              fraction: threads <= 0 ? 0 : (cores / threads).clamp(0, 1),
              color: palette.accent,
            ),
            if (clock > 0)
              _MeterRow(
                label: '最大频率',
                value: _formatClock(clock),
                fraction: (clock / 6000).clamp(0, 1),
                color: palette.info,
              ),
          ], AppSpacing.md),
          const SizedBox(height: AppSpacing.md + 2),
          ..._spaced([
            _KeyValueRow(label: '型号', value: name),
            if (detailed && socket.isNotEmpty)
              _KeyValueRow(label: '插槽', value: socket),
            if (detailed && simd.isNotEmpty)
              _KeyValueRow(label: '指令集', value: simd, mono: true),
          ], AppSpacing.xs + 2),
        ],
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final modules = safeList(data['Memory']);
    final capacities = modules
        .map((item) => _intValue(safeMap(item)['Capacity']))
        .toList();
    final total = capacities.fold<int>(0, (sum, item) => sum + item);
    final maxCapacity =
        capacities.isEmpty ? 0 : capacities.reduce((a, b) => a > b ? a : b);
    final colors = _seriesColors(palette);
    final speeds = <String>{
      for (final item in modules)
        if (_memorySpeed(safeMap(item)).isNotEmpty)
          '${_memorySpeed(safeMap(item))} MHz',
    };

    return _DashboardCard(
      icon: Icons.dns_rounded,
      title: '内存',
      accent: palette.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: modules.isEmpty ? '--' : '${modules.length}',
              caption: '内存条',
              slices: [
                for (var i = 0; i < modules.length; i++)
                  _DonutSlice(
                    value: capacities[i].toDouble(),
                    color: colors[i % colors.length],
                  ),
                if (modules.isEmpty)
                  _DonutSlice(value: 1, color: palette.surfaceMuted),
              ],
            ),
            metric: total > 0 ? fmtMem(total) : '--',
            unit: '总容量',
            sub: speeds.isEmpty ? null : speeds.join(' / '),
          ),
          const _Rule(),
          if (modules.isEmpty)
            const _EmptyHint('未检测到内存条')
          else
            ..._spaced([
              for (var i = 0; i < modules.length && i < 4; i++)
                _MeterRow(
                  label: safeStr(
                    safeMap(modules[i])['DeviceLocator'],
                    fallback: '内存 ${i + 1}',
                  ),
                  value: fmtMem(capacities[i]),
                  fraction: maxCapacity <= 0 ? 0 : capacities[i] / maxCapacity,
                  color: colors[i % colors.length],
                ),
              if (modules.length > 4) _MoreHint(modules.length - 4),
            ], AppSpacing.md),
        ],
      ),
    );
  }
}

class _GpuCard extends StatelessWidget {
  const _GpuCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final gpus = _gpuInfos(data);
    final notes = gpus.map((gpu) => gpu.note).toList();
    final supported = notes
        .where((note) => note.level == CompatibilityLevel.supported)
        .length;
    final worst = _worst(notes);

    return _DashboardCard(
      icon: Icons.display_settings_rounded,
      title: '显卡',
      accent: worst == null ? palette.surfaceMuted : _levelColor(worst, palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: gpus.isEmpty ? '--' : '$supported/${gpus.length}',
              caption: '兼容',
              slices: _statusSlices(notes, palette),
            ),
            metric: '${gpus.length}',
            unit: '个显卡',
            sub: gpus.isEmpty ? null : _statusSummary(notes),
          ),
          const _Rule(),
          if (gpus.isEmpty)
            const _EmptyHint('未检测到显卡')
          else
            ..._spaced([
              for (final gpu in gpus.take(4))
                _DeviceRow(
                  name: gpu.name,
                  meta: gpu.meta,
                  id: gpu.id,
                  trailing: _LevelPill(gpu.note),
                ),
              if (gpus.length > 4) _MoreHint(gpus.length - 4),
            ], AppSpacing.md + 2),
        ],
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final disks = safeList(data['Disk']);
    final sizes =
        disks.map((item) => _intValue(safeMap(item)['Size'])).toList();
    final total = sizes.fold<int>(0, (sum, item) => sum + item);
    final maxSize = sizes.isEmpty ? 0 : sizes.reduce((a, b) => a > b ? a : b);
    final colors = _seriesColors(palette);
    final note = diskCompatibility(data);

    return _DashboardCard(
      icon: Icons.storage_rounded,
      title: '存储',
      accent: _levelColor(note?.level, palette),
      note: note,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: total > 0 ? fmtDisk(total) : '--',
              caption: '总容量',
              slices: [
                for (var i = 0; i < disks.length; i++)
                  _DonutSlice(
                    value: sizes[i].toDouble(),
                    color: colors[i % colors.length],
                  ),
                if (disks.isEmpty)
                  _DonutSlice(value: 1, color: palette.surfaceMuted),
              ],
            ),
            metric: '${disks.length}',
            unit: '块硬盘',
            sub: _diskKinds(disks),
          ),
          const _Rule(),
          if (disks.isEmpty)
            const _EmptyHint('未检测到硬盘')
          else
            ..._spaced([
              for (var i = 0; i < disks.length && i < 4; i++)
                _MeterRow(
                  label: safeStr(
                    safeMap(disks[i])['Model'],
                    fallback: '硬盘 ${i + 1}',
                  ),
                  value: fmtDiskCap(safeMap(disks[i])),
                  fraction: maxSize <= 0 ? 0 : sizes[i] / maxSize,
                  color: colors[i % colors.length],
                ),
              if (disks.length > 4) _MoreHint(disks.length - 4),
            ], AppSpacing.md),
        ],
      ),
    );
  }
}

class _NetworkCard extends StatelessWidget {
  const _NetworkCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final entries = networkEntries(data);
    final notes = entries.map((entry) => entry.compatibility).toList();
    final supported = notes
        .where((note) => note.level == CompatibilityLevel.supported)
        .length;
    final wireless = entries.where((entry) => entry.isWireless).length;
    final wired = entries.length - wireless;

    return _DashboardCard(
      icon: Icons.lan_rounded,
      title: '网络',
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: entries.isEmpty ? '--' : '$supported/${entries.length}',
              caption: '兼容',
              slices: _statusSlices(notes, palette),
            ),
            metric: '${entries.length}',
            unit: '个适配器',
            sub: entries.isEmpty ? null : '有线 $wired  ·  无线 $wireless',
          ),
          const _Rule(),
          if (entries.isEmpty)
            const _EmptyHint('未检测到网络适配器')
          else
            ..._spaced([
              for (final entry in entries.take(4))
                _DeviceRow(
                  name: entry.name,
                  meta: [entry.displayType, entry.kext]
                      .where((item) => item.isNotEmpty)
                      .join('  ·  '),
                  id: entry.deviceId,
                  trailing: _LevelPill(entry.compatibility),
                ),
              if (entries.length > 4) _MoreHint(entries.length - 4),
            ], AppSpacing.md + 2),
        ],
      ),
    );
  }
}

class _AudioCard extends StatelessWidget {
  const _AudioCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final entries = audioEntries(data);
    final notes = entries.map(audioEntryCompatibility).toList();
    final supported = notes
        .where((note) => note.level == CompatibilityLevel.supported)
        .length;

    return _DashboardCard(
      icon: Icons.graphic_eq_rounded,
      title: '音频',
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: entries.isEmpty ? '--' : '$supported/${entries.length}',
              caption: '兼容',
              slices: _statusSlices(notes, palette),
            ),
            metric: '${entries.length}',
            unit: '个设备',
            sub: entries.isEmpty ? null : _statusSummary(notes),
          ),
          const _Rule(),
          if (entries.isEmpty)
            const _EmptyHint('未检测到音频设备')
          else
            ..._spaced([
              for (var i = 0; i < entries.length && i < 4; i++)
                _DeviceRow(
                  name: entries[i].name,
                  meta: entries[i].model.isEmpty
                      ? 'Codec 未识别'
                      : 'Codec ${entries[i].model}',
                  id: entries[i].deviceId,
                  trailing: _LevelPill(notes[i]),
                ),
              if (entries.length > 4) _MoreHint(entries.length - 4),
            ], AppSpacing.md + 2),
        ],
      ),
    );
  }
}

class _BluetoothCard extends StatelessWidget {
  const _BluetoothCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final entries = bluetoothEntries(data);
    final notes = entries.map((entry) => entry.compatibility).toList();
    final supported = notes
        .where((note) => note.level == CompatibilityLevel.supported)
        .length;

    return _DashboardCard(
      icon: Icons.bluetooth_rounded,
      title: '蓝牙',
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: entries.isEmpty ? '--' : '$supported/${entries.length}',
              caption: '兼容',
              slices: _statusSlices(notes, palette),
            ),
            metric: '${entries.length}',
            unit: '个设备',
            sub: entries.isEmpty ? null : _statusSummary(notes),
          ),
          const _Rule(),
          if (entries.isEmpty)
            const _EmptyHint('未检测到蓝牙设备')
          else
            ..._spaced([
              for (final entry in entries.take(4))
                _DeviceRow(
                  name: entry.name,
                  meta: [entry.busType, entry.supportedType]
                      .where((item) => item.isNotEmpty)
                      .join('  ·  '),
                  id: entry.deviceId,
                  trailing: _LevelPill(entry.compatibility),
                ),
              if (entries.length > 4) _MoreHint(entries.length - 4),
            ], AppSpacing.md + 2),
        ],
      ),
    );
  }
}

class _BiosCard extends StatelessWidget {
  const _BiosCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final bios = safeMap(data['BIOS']);
    final settings = <_BiosSetting>[
      _BiosSetting('安全启动', bios['Secure Boot'], goodWhen: false),
      _BiosSetting('CSM', bios['CSM'], goodWhen: false),
      _BiosSetting('AHCI', bios['AHCI'], goodWhen: true),
      _BiosSetting('Resizable BAR', bios['Resizable BAR'], goodWhen: false),
      _BiosSetting('Above 4G', bios['Above 4G Decoding'], goodWhen: true),
    ];
    final good = settings.where((item) => item.ok).length;
    final bad = settings.where((item) => item.known && !item.ok).length;
    final unknown = settings.length - good - bad;
    final barColor = bad > 0 ? palette.warning : palette.success;

    return _DashboardCard(
      icon: Icons.tune_rounded,
      title: 'BIOS 设置',
      accent: barColor,
      info: '绿色为推荐设置，红色需要在 BIOS 中调整。',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _DonutChart(
                center: '$good/${settings.length}',
                caption: '推荐',
                slices: [
                  _DonutSlice(value: good.toDouble(), color: palette.success),
                  _DonutSlice(value: bad.toDouble(), color: palette.danger),
                  _DonutSlice(
                    value: unknown.toDouble(),
                    color: palette.surfaceMuted,
                  ),
                ],
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _spaced([
                    for (final item in settings) _BiosRow(setting: item),
                  ], AppSpacing.sm),
                ),
              ),
            ],
          ),
          const _Rule(),
          _MeterRow(
            label: '推荐达成',
            value: '$good/${settings.length}',
            fraction: settings.isEmpty ? 0 : good / settings.length,
            color: barColor,
          ),
        ],
      ),
    );
  }
}

class _BiosRow extends StatelessWidget {
  const _BiosRow({required this.setting});

  final _BiosSetting setting;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            setting.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _text(context, 13),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        AppPill(
          setting.labelValue,
          tone: !setting.known
              ? AppTone.neutral
              : setting.ok
                  ? AppTone.success
                  : AppTone.danger,
        ),
      ],
    );
  }
}

class _MonitorCard extends StatelessWidget {
  const _MonitorCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final monitors = hardwareDevices(data['Monitor'])
        .map((entry) => MapEntry(entry.key, safeMap(entry.value)))
        .toList();
    final internalFlags = [
      for (final entry in monitors) _isInternalMonitor(entry.key, entry.value),
    ];
    final internal = internalFlags.where((flag) => flag).length;
    final external = monitors.length - internal;

    return _DashboardCard(
      icon: Icons.monitor_rounded,
      title: '显示器',
      accent: palette.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SummaryRow(
            donut: _DonutChart(
              center: '${monitors.length}',
              caption: '台',
              slices: [
                _DonutSlice(value: internal.toDouble(), color: palette.accent),
                _DonutSlice(value: external.toDouble(), color: palette.info),
                if (monitors.isEmpty)
                  _DonutSlice(value: 1, color: palette.surfaceMuted),
              ],
            ),
            metric: '${monitors.length}',
            unit: '台显示器',
            sub: monitors.isEmpty ? null : '内置 $internal  ·  外接 $external',
          ),
          const _Rule(),
          if (monitors.isEmpty)
            const _EmptyHint('未检测到显示器')
          else
            ..._spaced([
              for (var i = 0; i < monitors.length && i < 4; i++)
                _DeviceRow(
                  name: monitors[i].key,
                  meta: [
                    safeStr(monitors[i].value['Resolution']),
                    safeStr(monitors[i].value['Connector Type']),
                  ].where((item) => item.isNotEmpty).join('  ·  '),
                  trailing: AppPill(
                    internalFlags[i] ? '内置' : '外接',
                    tone: internalFlags[i] ? AppTone.accent : AppTone.neutral,
                  ),
                ),
              if (monitors.length > 4) _MoreHint(monitors.length - 4),
            ], AppSpacing.md + 2),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 环形图
// ─────────────────────────────────────────────────────────────────────────────

class _DonutChart extends StatelessWidget {
  const _DonutChart({
    required this.slices,
    required this.center,
    required this.caption,
    this.size = 88,
    this.thickness = 10,
  });

  final List<_DonutSlice> slices;
  final String center;
  final String caption;
  final double size;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final visible = slices.where((slice) => slice.value > 0).toList();
    final inner = size - thickness * 2 - 4;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _DonutPainter(
              slices: visible,
              thickness: thickness,
              trackColor: palette.surfaceMuted.withValues(alpha: 0.55),
            ),
          ),
          SizedBox(
            width: inner,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    center,
                    maxLines: 1,
                    style: _text(
                      context,
                      18,
                      weight: FontWeight.w700,
                      height: 1.15,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    caption,
                    maxLines: 1,
                    style: _muted(context, size: 11),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutSlice {
  const _DonutSlice({required this.value, required this.color});

  final double value;
  final Color color;
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({
    required this.slices,
    required this.thickness,
    required this.trackColor,
  });

  final List<_DonutSlice> slices;
  final double thickness;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - thickness) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness;
    canvas.drawCircle(center, radius, track);

    final total = slices.fold<double>(0, (sum, slice) => sum + slice.value);
    if (total <= 0) return;

    var start = -math.pi / 2;
    for (final slice in slices) {
      if (slice.value <= 0) continue;
      final sweep = math.pi * 2 * (slice.value / total);
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = thickness
        ..strokeCap = StrokeCap.round;
      final gap = slices.length > 1 ? 0.045 : 0.0;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0.02, sweep - gap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.slices != slices ||
        oldDelegate.thickness != thickness ||
        oldDelegate.trackColor != trackColor;
  }
}

List<_DonutSlice> _statusSlices(
  List<CompatibilityNote> notes,
  AppPalette palette,
) {
  if (notes.isEmpty) {
    return [_DonutSlice(value: 1, color: palette.surfaceMuted)];
  }
  final supported = notes
      .where((note) => note.level == CompatibilityLevel.supported)
      .length;
  final limited = notes
      .where((note) => note.level == CompatibilityLevel.limited)
      .length;
  final unsupported = notes.length - supported - limited;
  return [
    _DonutSlice(value: supported.toDouble(), color: palette.success),
    _DonutSlice(value: limited.toDouble(), color: palette.warning),
    _DonutSlice(value: unsupported.toDouble(), color: palette.danger),
  ];
}

List<Color> _seriesColors(AppPalette palette) {
  return [palette.accent, palette.info, palette.success, palette.warning];
}

// ─────────────────────────────────────────────────────────────────────────────
// 数据与兼容性
// ─────────────────────────────────────────────────────────────────────────────

class _CompatibilitySummary {
  const _CompatibilitySummary({
    required this.items,
    required this.score,
    required this.label,
    required this.worst,
  });

  final List<_CompatItem> items;
  final double score;
  final String label;
  final CompatibilityLevel? worst;

  bool get hasData => items.any((item) => item.note != null);
}

class _CompatItem {
  const _CompatItem({required this.label, required this.note});

  final String label;
  final CompatibilityNote? note;
}

class _BiosSetting {
  const _BiosSetting(
    this.label,
    this.rawValue, {
    required this.goodWhen,
  });

  final String label;
  final Object? rawValue;
  final bool goodWhen;

  bool get known => _biosBool(rawValue) != null;

  bool get ok {
    final value = _biosBool(rawValue);
    return value != null && value == goodWhen;
  }

  String get labelValue {
    final value = _biosBool(rawValue);
    if (value == null) return '未知';
    return value ? '开' : '关';
  }
}

class _GpuInfo {
  const _GpuInfo({
    required this.name,
    required this.meta,
    required this.id,
    required this.note,
  });

  final String name;
  final String meta;
  final String id;
  final CompatibilityNote note;
}

/// 读取显卡列表。真实报告里 `GPU` 是「名称 -> 设备」的 Map，
/// 兼容旧数据中以 List（含 `Name` 字段）表示的写法。
List<_GpuInfo> _gpuInfos(Map<String, dynamic> data) {
  final raw = data['GPU'];
  final entries = <MapEntry<String, Map<String, dynamic>>>[];

  if (raw is Map) {
    for (final entry in hardwareDevices(raw)) {
      entries.add(MapEntry(entry.key, safeMap(entry.value)));
    }
  } else if (raw is List) {
    for (final item in raw) {
      final gpu = safeMap(item);
      if (gpu.isEmpty) continue;
      entries.add(MapEntry(safeStr(gpu['Name'], fallback: '未知显卡'), gpu));
    }
  }

  return [
    for (final entry in entries)
      _GpuInfo(
        name: hardwareGpuDisplayName(entry.key, entry.value),
        meta: [
          safeStr(entry.value['Device Type']),
          gpuCodename(entry.value),
        ].where((item) => item.isNotEmpty).join('  ·  '),
        id: safeStr(entry.value['Device ID']),
        note: gpuEntryCompatibility(data, entry.key, entry.value),
      ),
  ];
}

_CompatibilitySummary _compatibilitySummary(Map<String, dynamic> data) {
  final items = <_CompatItem>[
    _CompatItem(label: '处理器', note: cpuCompatibility(data)),
    _CompatItem(
      label: '显卡',
      note: _worstEntry(_gpuInfos(data).map((gpu) => gpu.note)),
    ),
    _CompatItem(label: '存储', note: diskCompatibility(data)),
    _CompatItem(
      label: '网络',
      note: _bestEntry(networkEntries(data).map((e) => e.compatibility)),
    ),
    _CompatItem(
      label: '音频',
      note: _bestEntry(audioEntries(data).map(audioEntryCompatibility)),
    ),
    _CompatItem(
      label: '蓝牙',
      note: _bestEntry(bluetoothEntries(data).map((e) => e.compatibility)),
    ),
  ];

  final valid = items.where((item) => item.note != null).toList();
  final score = valid.isEmpty
      ? 0.0
      : valid
              .map((item) => _levelScore(item.note!.level))
              .reduce((a, b) => a + b) /
          valid.length;
  final worst = _worst(valid.map((item) => item.note!));
  final label = valid.isEmpty
      ? '待检测'
      : worst == CompatibilityLevel.unsupported
          ? '部分不兼容'
          : worst == CompatibilityLevel.limited || score < 0.85
              ? '部分兼容'
              : '兼容良好';

  return _CompatibilitySummary(
    items: items,
    score: score,
    label: label,
    worst: worst,
  );
}

CompatibilityLevel? _worst(Iterable<CompatibilityNote> notes) {
  CompatibilityLevel? result;
  for (final note in notes) {
    if (result == null || note.level.index > result.index) {
      result = note.level;
    }
  }
  return result;
}

CompatibilityNote? _worstEntry(Iterable<CompatibilityNote> notes) {
  CompatibilityNote? result;
  for (final note in notes) {
    if (result == null || note.level.index > result.level.index) {
      result = note;
    }
  }
  return result;
}

CompatibilityNote? _bestEntry(Iterable<CompatibilityNote> notes) {
  CompatibilityNote? result;
  for (final note in notes) {
    if (result == null || note.level.index < result.level.index) {
      result = note;
    }
  }
  return result;
}

double _levelScore(CompatibilityLevel? level) {
  return switch (level) {
    CompatibilityLevel.supported => 1.0,
    CompatibilityLevel.limited => 0.55,
    CompatibilityLevel.unsupported => 0.15,
    null => 0.0,
  };
}

Color _levelColor(CompatibilityLevel? level, AppPalette palette) {
  return switch (level) {
    CompatibilityLevel.supported => palette.success,
    CompatibilityLevel.limited => palette.warning,
    CompatibilityLevel.unsupported => palette.danger,
    null => palette.surfaceMuted,
  };
}

AppTone _levelTone(CompatibilityLevel level) {
  return switch (level) {
    CompatibilityLevel.supported => AppTone.success,
    CompatibilityLevel.limited => AppTone.warning,
    CompatibilityLevel.unsupported => AppTone.danger,
  };
}

IconData _levelIcon(CompatibilityLevel level) {
  return switch (level) {
    CompatibilityLevel.supported => Icons.check_circle_outline_rounded,
    CompatibilityLevel.limited => Icons.error_outline_rounded,
    CompatibilityLevel.unsupported => Icons.cancel_outlined,
  };
}

String _levelLabel(CompatibilityLevel level) {
  return switch (level) {
    CompatibilityLevel.supported => '兼容',
    CompatibilityLevel.limited => '有限',
    CompatibilityLevel.unsupported => '不兼容',
  };
}

AppTone _summaryTone(_CompatibilitySummary summary) {
  if (!summary.hasData) return AppTone.neutral;
  if (summary.worst == CompatibilityLevel.unsupported) {
    return summary.score >= 0.6 ? AppTone.warning : AppTone.danger;
  }
  if (summary.worst == CompatibilityLevel.limited) return AppTone.warning;
  if (summary.score >= 0.85) return AppTone.success;
  if (summary.score >= 0.6) return AppTone.warning;
  return summary.score > 0 ? AppTone.danger : AppTone.neutral;
}

IconData _summaryIcon(_CompatibilitySummary summary) {
  return switch (_summaryTone(summary)) {
    AppTone.success => Icons.check_circle_outline_rounded,
    AppTone.warning => Icons.error_outline_rounded,
    AppTone.danger => Icons.cancel_outlined,
    _ => Icons.hourglass_empty_rounded,
  };
}

Color _summaryColor(_CompatibilitySummary summary, AppPalette palette) {
  return switch (_summaryTone(summary)) {
    AppTone.success => palette.success,
    AppTone.warning => palette.warning,
    AppTone.danger => palette.danger,
    _ => palette.surfaceMuted,
  };
}

/// 卡片概览里的一句话：例如「2 项兼容 · 1 项有限」。
String _statusSummary(List<CompatibilityNote> notes) {
  final supported = notes
      .where((note) => note.level == CompatibilityLevel.supported)
      .length;
  final limited = notes
      .where((note) => note.level == CompatibilityLevel.limited)
      .length;
  final unsupported = notes.length - supported - limited;
  return [
    if (supported > 0) '$supported 项兼容',
    if (limited > 0) '$limited 项有限',
    if (unsupported > 0) '$unsupported 项不兼容',
  ].join('  ·  ');
}

String _shortNote(CompatibilityNote note) {
  final text = note.text;
  if (text.contains('NootedRed')) return 'NootedRed';
  if (text.contains('NootRX')) return 'NootRX';
  if (text.contains('免驱') || text.contains('原生')) return '原生支持';
  return switch (note.level) {
    CompatibilityLevel.supported => '兼容',
    CompatibilityLevel.limited => '有限兼容',
    CompatibilityLevel.unsupported => '不兼容',
  };
}

bool _isInternalMonitor(String name, Map<String, dynamic> monitor) {
  final connector = safeStr(monitor['Connector Type']).toLowerCase();
  return name.toLowerCase().contains('built-in') ||
      name.contains('内置') ||
      connector.contains('edp') ||
      connector.contains('internal');
}

String _diskKinds(List<dynamic> disks) {
  final kinds = <String>{
    for (final item in disks)
      if (safeStr(safeMap(item)['BusType']).isNotEmpty)
        safeStr(safeMap(item)['BusType']),
  };
  return kinds.join('  ·  ');
}

String _memorySpeed(Map<String, dynamic> module) {
  return safeStr(
    module['Speed'],
    fallback: safeStr(module['ConfiguredClockSpeed']),
  );
}

String _formatClock(int mhz) {
  if (mhz >= 1000) return '${(mhz / 1000).toStringAsFixed(2)} GHz';
  return '$mhz MHz';
}

bool? _biosBool(Object? value) {
  if (value is bool) return value;
  final text = value?.toString().trim().toLowerCase() ?? '';
  if (text == 'true' || text == 'enabled' || text == 'on' || text == '开') {
    return true;
  }
  if (text == 'false' || text == 'disabled' || text == 'off' || text == '关') {
    return false;
  }
  return null;
}

int _intValue(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
