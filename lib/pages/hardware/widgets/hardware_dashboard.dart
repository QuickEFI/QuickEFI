import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rapidefi/pages/shared/widgets/app_ui.dart';
import 'package:rapidefi/utils/app_design.dart';
import 'package:rapidefi/utils/hardware/analysis/hardware_analysis.dart';

/// 硬件信息仪表盘：Bento 卡片 + 兼容度环/饼图/进度条。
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
        final gap = AppSpacing.md;
        final cardHeight = columns == 1 ? 300.0 : 260.0;

        final items = <_BentoItem>[
          _BentoItem(
            span: 2,
            child: _HeroCard(
              data: data,
              summary: _compatibilitySummary(data),
            ),
          ),
          _BentoItem(
            span: 1,
            child: _CompatibilityCard(summary: _compatibilitySummary(data)),
          ),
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
          gap: gap,
          itemHeight: cardHeight,
          items: items,
        );
      },
    );
  }
}

class _BentoGrid extends StatelessWidget {
  const _BentoGrid({
    required this.columns,
    required this.gap,
    required this.itemHeight,
    required this.items,
  });

  final int columns;
  final double gap;
  final double itemHeight;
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
          SizedBox(
            height: itemHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows[rowIndex].length; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  Expanded(
                    flex: rows[rowIndex][i].span,
                    child: rows[rowIndex][i].child,
                  ),
                ],
                if (rows[rowIndex].fold<int>(
                      0,
                      (sum, item) => sum + item.span,
                    ) <
                    columns)
                  Expanded(
                    flex: columns -
                        rows[rowIndex].fold<int>(
                          0,
                          (sum, item) => sum + item.span,
                        ),
                    child: const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _BentoItem {
  const _BentoItem({required this.child, this.span = 1});

  final Widget child;
  final int span;
}

// ─────────────────────────────────────────────────────────────────────────────
// 顶部身份卡
// ─────────────────────────────────────────────────────────────────────────────

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.data, required this.summary});

  final Map<String, dynamic> data;
  final _CompatibilitySummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final system = safeMap(data['System']);
    final board = safeMap(data['Motherboard']);
    final cpus = safeList(data['CPU']);
    final cpu = cpus.isEmpty ? <String, dynamic>{} : safeMap(cpus.first);
    final gpus = safeList(data['GPU']);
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
    final compatibleGpus = gpus.where((item) {
      final gpu = safeMap(item);
      final note = gpuEntryCompatibility(
        data,
        safeStr(gpu['Name'], fallback: 'GPU'),
        gpu,
      );
      return note.level == CompatibilityLevel.supported;
    }).length;
    final isLaptop = safeStr(board['Platform']).toLowerCase() == 'laptop';

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg + 2),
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
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: palette.soft(palette.accent),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: palette.hairline),
                ),
                child: Icon(
                  isLaptop
                      ? Icons.laptop_mac_rounded
                      : Icons.desktop_windows_rounded,
                  size: 26,
                  color: palette.accentStrong,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      os,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      cpuName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (boardName.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        boardName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: monoStyle(context, fontSize: 10.5).copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              _StatusPill(summary: summary),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Expanded(
            child: Row(
              children: [
                _HeroStat(
                  label: '核心',
                  value: cores > 0 ? '$cores' : '-',
                  sub: threads > 0 ? '$threads 线程' : '',
                  accent: palette.accent,
                ),
                _HeroDivider(color: palette.hairline),
                _HeroStat(
                  label: '内存',
                  value: memory > 0 ? fmtMem(memory) : '-',
                  sub: '${modules.length} 条',
                  accent: palette.info,
                ),
                _HeroDivider(color: palette.hairline),
                _HeroStat(
                  label: '显卡',
                  value: '${gpus.length}',
                  sub: gpus.isEmpty ? '未检测' : '$compatibleGpus 兼容',
                  accent: palette.success,
                ),
                _HeroDivider(color: palette.hairline),
                _HeroStat(
                  label: '存储',
                  value: diskBytes > 0 ? fmtDisk(diskBytes) : '-',
                  sub: '${disks.length} 块',
                  accent: palette.warning,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              _MiniMeta(
                icon: Icons.memory_rounded,
                text: safeStr(system['CSName'], fallback: '本机'),
              ),
              const SizedBox(width: AppSpacing.md),
              _MiniMeta(
                icon: Icons.monitor_rounded,
                text: '${safeList(data['Monitor']).length} 台显示器',
              ),
              const SizedBox(width: AppSpacing.md),
              _MiniMeta(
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
    required this.label,
    required this.value,
    required this.sub,
    required this.accent,
  });

  final String label;
  final String value;
  final String sub;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Row(
              children: [
                Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontSize: 21,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            if (sub.isNotEmpty)
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: monoStyle(context, fontSize: 9.5).copyWith(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.75,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _HeroDivider extends StatelessWidget {
  const _HeroDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 34, color: color);
  }
}

class _MiniMeta extends StatelessWidget {
  const _MiniMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 12,
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
        ),
        const SizedBox(width: 4),
        Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: monoStyle(context, fontSize: 9.5).copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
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
    final theme = Theme.of(context);
    final scoreColor = _summaryColor(summary, palette);

    return _DashboardCard(
      icon: Icons.verified_rounded,
      title: '兼容概览',
      accent: scoreColor,
      info: '由 CPU、显卡、存储、网络、音频、蓝牙的检测结论汇总，仅用于快速判断整体状态。',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _DonutChart(
            size: 80,
            thickness: 9,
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
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  summary.label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scoreColor,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  summary.hasData
                      ? '${summary.items.where((item) => item.note?.level == CompatibilityLevel.supported).length}/${summary.items.length} 项原生支持'
                      : '等待硬件扫描',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final item in summary.items) ...[
                  _StatusLine(
                    label: item.label,
                    score: _levelScore(item.note?.level),
                    color: _levelColor(item.note?.level, palette),
                  ),
                  if (item != summary.items.last) const SizedBox(height: 5),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusLine extends StatelessWidget {
  const _StatusLine({
    required this.label,
    required this.score,
    required this.color,
  });

  final String label;
  final double score;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
              ),
            ),
            Text(
              '${(score * 100).round()}%',
              style: monoStyle(context, fontSize: 9.5).copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        _ProgressTrack(
          value: score,
          color: color,
          trackColor: palette.surfaceMuted,
          height: 3,
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.summary});

  final _CompatibilitySummary summary;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final color = _summaryColor(summary, palette);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: palette.soft(color),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: color.withValues(alpha: 0.24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            summary.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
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
    final note = cpuCompatibility(data);

    return _DashboardCard(
      icon: Icons.memory_rounded,
      title: '处理器',
      accent: _levelColor(note?.level, palette),
      note: note,
      child: _MetricBody(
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
        bars: [
          _MiniBar(
            label: '核心 / 线程',
            fraction: threads <= 0 ? 0 : (cores / threads).clamp(0, 1),
            value: '$cores / $threads',
            color: palette.accent,
          ),
          if (clock > 0)
            _MiniBar(
              label: '最大频率',
              fraction: (clock / 6000).clamp(0, 1),
              value: '$clock MHz',
              color: palette.info,
            ),
        ],
        rows: [
          _InfoRow(label: '型号', value: name),
          if (detailed)
            _InfoRow(
              label: '插槽',
              value: safeStr(cpu['SocketDesignation'], fallback: '-'),
            ),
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
    final total = modules.fold<int>(
      0,
      (sum, item) => sum + _intValue(safeMap(item)['Capacity']),
    );
    final capacities = modules
        .map((item) => _intValue(safeMap(item)['Capacity']))
        .toList();
    final maxCapacity = capacities.isEmpty
        ? 0
        : capacities.reduce((a, b) => a > b ? a : b);
    final colors = [
      palette.accent,
      palette.info,
      palette.success,
      palette.warning,
    ];

    final bars = <Widget>[];
    for (var i = 0; i < modules.length && i < 4; i++) {
      final module = safeMap(modules[i]);
      final capacity = _intValue(module['Capacity']);
      bars.add(
        _MiniBar(
          label: safeStr(module['DeviceLocator'], fallback: '内存 ${i + 1}'),
          fraction: maxCapacity <= 0 ? 0 : capacity / maxCapacity,
          value: fmtMem(capacity),
          color: colors[i % colors.length],
        ),
      );
    }

    return _DashboardCard(
      icon: Icons.straighten_rounded,
      title: '内存',
      accent: palette.info,
      child: _MetricBody(
        donut: _DonutChart(
          center: modules.isEmpty ? '--' : '${modules.length}',
          caption: '条',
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
        bars: bars,
        rows: [
          if (modules.isNotEmpty && modules.length <= 3)
            _InfoRow(
              label: '频率',
              value:
                  '${safeStr(safeMap(modules.first)['Speed'], fallback: safeStr(safeMap(modules.first)['ConfiguredClockSpeed'], fallback: '-'))} MHz',
            ),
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
    final gpus = safeList(data['GPU']);
    final notes = <CompatibilityNote>[];
    final bars = <Widget>[];
    var supported = 0;

    for (var i = 0; i < gpus.length && i < 4; i++) {
      final gpu = safeMap(gpus[i]);
      final name = safeStr(gpu['Name'], fallback: '未知显卡');
      final note = gpuEntryCompatibility(data, name, gpu);
      notes.add(note);
      if (note.level == CompatibilityLevel.supported) supported++;
      bars.add(
        _MiniBar(
          label: name,
          fraction: _levelScore(note.level),
          value: _shortNote(note),
          color: _levelColor(note.level, palette),
        ),
      );
    }

    final total = notes.length;
    final segments = <_DonutSlice>[
      _DonutSlice(
        value: notes
            .where((note) => note.level == CompatibilityLevel.supported)
            .length
            .toDouble(),
        color: palette.success,
      ),
      _DonutSlice(
        value: notes
            .where((note) => note.level == CompatibilityLevel.limited)
            .length
            .toDouble(),
        color: palette.warning,
      ),
      _DonutSlice(
        value: notes
            .where((note) => note.level == CompatibilityLevel.unsupported)
            .length
            .toDouble(),
        color: palette.danger,
      ),
    ];

    return _DashboardCard(
      icon: Icons.desktop_mac_rounded,
      title: '显卡',
      accent: total == 0 ? palette.surfaceMuted : _levelColor(_worst(notes), palette),
      child: _MetricBody(
        donut: _DonutChart(
          center: total == 0 ? '--' : '$supported/$total',
          caption: '兼容',
          slices: segments.any((item) => item.value > 0)
              ? segments
              : [_DonutSlice(value: 1, color: palette.surfaceMuted)],
        ),
        metric: '$total',
        unit: '个显示设备',
        bars: gpus.length > 2 ? bars : bars.take(2).toList(),
        rows: [
          if (gpus.isNotEmpty && gpus.length <= 2) ...[
            if (safeStr(safeMap(gpus.first)['Device ID']).isNotEmpty)
              _InfoRow(
                label: '设备 ID',
                value: safeStr(safeMap(gpus.first)['Device ID']),
              ),
            if (safeStr(safeMap(gpus.first)['Device Type']).isNotEmpty)
              _InfoRow(
                label: '设备类型',
                value: safeStr(safeMap(gpus.first)['Device Type']),
              ),
          ],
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
    final sizes = disks
        .map((item) => _intValue(safeMap(item)['Size']))
        .toList();
    final total = sizes.fold<int>(0, (sum, item) => sum + item);
    final maxSize = sizes.isEmpty
        ? 0
        : sizes.reduce((a, b) => a > b ? a : b);
    final colors = [
      palette.accent,
      palette.info,
      palette.success,
      palette.warning,
    ];

    final bars = <Widget>[];
    for (var i = 0; i < disks.length && i < 4; i++) {
      final disk = safeMap(disks[i]);
      bars.add(
        _MiniBar(
          label: safeStr(disk['Model'], fallback: '硬盘 ${i + 1}'),
          fraction: maxSize <= 0 ? 0 : sizes[i] / maxSize,
          value: fmtDiskCap(disk),
          color: colors[i % colors.length],
        ),
      );
    }

    return _DashboardCard(
      icon: Icons.storage_rounded,
      title: '存储',
      accent: _levelColor(diskCompatibility(data)?.level, palette),
      note: diskCompatibility(data),
      child: _MetricBody(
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
        bars: bars,
        rows: [
          if (disks.isNotEmpty && disks.length <= 2)
            _InfoRow(
              label: '接口',
              value: disks
                  .map((item) => safeStr(safeMap(item)['BusType']))
                  .where((item) => item.isNotEmpty)
                  .toSet()
                  .join(' / '),
            ),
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
      child: _MetricBody(
        donut: _DonutChart(
          center: entries.isEmpty ? '--' : '$supported/${entries.length}',
          caption: '兼容',
          slices: _statusSlices(notes, palette),
        ),
        metric: '${entries.length}',
        unit: '个适配器',
        bars: [
          for (final entry in entries.take(4))
            _MiniBar(
              label: entry.name,
              fraction: _levelScore(entry.compatibility.level),
              value: entry.kext.isEmpty
                  ? _shortNote(entry.compatibility)
                  : entry.kext,
              color: _levelColor(entry.compatibility.level, palette),
            ),
        ],
        rows: [
          _InfoRow(label: '有线 / 无线', value: '$wired / $wireless'),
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
    final models = entries
        .map((entry) => entry.model)
        .where((model) => model.isNotEmpty)
        .toSet();

    return _DashboardCard(
      icon: Icons.graphic_eq_rounded,
      title: '音频',
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: _MetricBody(
        donut: _DonutChart(
          center: entries.isEmpty
              ? '--'
              : '${notes.where((note) => note.level == CompatibilityLevel.supported).length}/${entries.length}',
          caption: '兼容',
          slices: _statusSlices(notes, palette),
        ),
        metric: '${entries.length}',
        unit: '个设备',
        bars: [
          for (var i = 0; i < entries.length && i < 4; i++)
            _MiniBar(
              label: entries[i].name,
              fraction: _levelScore(notes[i].level),
              value: entries[i].model.isEmpty
                  ? _shortNote(notes[i])
                  : entries[i].model,
              color: _levelColor(notes[i].level, palette),
            ),
        ],
        rows: [
          if (models.isNotEmpty)
            _InfoRow(label: 'Codec', value: models.join(' / ')),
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
    final buses = entries
        .map((entry) => entry.busType)
        .where((bus) => bus.isNotEmpty)
        .toSet();

    return _DashboardCard(
      icon: Icons.bluetooth_rounded,
      title: '蓝牙',
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: _MetricBody(
        donut: _DonutChart(
          center: entries.isEmpty
              ? '--'
              : '${notes.where((note) => note.level == CompatibilityLevel.supported).length}/${entries.length}',
          caption: '兼容',
          slices: _statusSlices(notes, palette),
        ),
        metric: '${entries.length}',
        unit: '个设备',
        bars: [
          for (final entry in entries.take(4))
            _MiniBar(
              label: entry.name,
              fraction: _levelScore(entry.compatibility.level),
              value: entry.deviceId.isEmpty
                  ? _shortNote(entry.compatibility)
                  : entry.deviceId,
              color: _levelColor(entry.compatibility.level, palette),
            ),
        ],
        rows: [
          if (buses.isNotEmpty)
            _InfoRow(label: '总线', value: buses.join(' / ')),
          if (entries.isNotEmpty)
            _InfoRow(
              label: '设备 ID',
              value: entries.first.deviceId.isEmpty
                  ? '-'
                  : entries.first.deviceId,
            ),
          if (entries.isNotEmpty && entries.first.supportedType.isNotEmpty)
            _InfoRow(
              label: '支持类型',
              value: entries.first.supportedType,
            ),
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

    return _DashboardCard(
      icon: Icons.tune_rounded,
      title: 'BIOS 状态',
      accent: bad > 0 ? palette.warning : palette.success,
      info: '绿色为推荐设置，红色需要在 BIOS 中调整。',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _DonutChart(
                size: 76,
                thickness: 8,
                center: '$good/${settings.length}',
                caption: '推荐',
                slices: [
                  _DonutSlice(value: good.toDouble(), color: palette.success),
                  _DonutSlice(value: bad.toDouble(), color: palette.danger),
                  _DonutSlice(value: unknown.toDouble(), color: palette.warning),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  children: [
                    for (final item in settings)
                      AppPill(
                        '${item.label} ${item.labelValue}',
                        tone: !item.known
                            ? AppTone.neutral
                            : item.ok
                                ? AppTone.success
                                : AppTone.danger,
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          _MiniBar(
            label: '推荐达成',
            fraction: settings.isEmpty ? 0 : good / settings.length,
            value: '$good/${settings.length}',
            color: bad > 0 ? palette.warning : palette.success,
          ),
        ],
      ),
    );
  }
}

class _MonitorCard extends StatelessWidget {
  const _MonitorCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final monitors = hardwareDevices(data['Monitor']).toList();
    var internal = 0;
    for (final entry in monitors) {
      final monitor = safeMap(entry.value);
      final connector = safeStr(monitor['Connector Type']).toLowerCase();
      if (entry.key.toLowerCase().contains('built-in') ||
          entry.key.contains('内置') ||
          connector.contains('edp') ||
          connector.contains('internal')) {
        internal++;
      }
    }
    final external = monitors.length - internal;

    return _DashboardCard(
      icon: Icons.monitor_rounded,
      title: '显示器',
      accent: palette.info,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _DonutChart(
                size: 76,
                thickness: 8,
                center: '${monitors.length}',
                caption: '台',
                slices: [
                  _DonutSlice(value: internal.toDouble(), color: palette.accent),
                  _DonutSlice(value: external.toDouble(), color: palette.info),
                  if (monitors.isEmpty)
                    _DonutSlice(value: 1, color: palette.surfaceMuted),
                ],
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      monitors.isEmpty ? '未检测到显示器' : '内置 $internal / 外接 $external',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 6),
                    for (final entry in monitors.take(3))
                      _InfoRow(
                        label: entry.key,
                        value: [
                          safeStr(safeMap(entry.value)['Resolution']),
                          safeStr(safeMap(entry.value)['Connector Type']),
                        ].where((item) => item.isNotEmpty).join(' · '),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 基础组件
// ─────────────────────────────────────────────────────────────────────────────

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
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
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
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: palette.soft(accent),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(icon, size: 15, color: accent),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (info != null) InfoDot(message: info!, size: 12),
              if (note != null) ...[
                const SizedBox(width: 2),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _MetricBody extends StatelessWidget {
  const _MetricBody({
    required this.donut,
    required this.metric,
    required this.unit,
    required this.bars,
    required this.rows,
  });

  final Widget donut;
  final String metric;
  final String unit;
  final List<Widget> bars;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            donut,
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      metric,
                      maxLines: 1,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  Text(
                    unit,
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm + 2),
        for (final bar in bars) ...[
          bar,
          const SizedBox(height: 4),
        ],
        if (rows.isNotEmpty) ...[
          const SizedBox(height: 2),
          for (final row in rows) row,
        ],
      ],
    );
  }
}

class _MiniBar extends StatelessWidget {
  const _MiniBar({
    required this.label,
    required this.fraction,
    required this.value,
    required this.color,
  });

  final String label;
  final double fraction;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: monoStyle(context, fontSize: 9.5).copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        _ProgressTrack(
          value: fraction.clamp(0, 1),
          color: color,
          trackColor: palette.surfaceMuted,
          height: 4,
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: LinearProgressIndicator(
          value: value.clamp(0, 1),
          minHeight: height,
          backgroundColor: trackColor.withValues(alpha: 0.6),
          valueColor: AlwaysStoppedAnimation<Color>(color),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: monoStyle(context, fontSize: 9.5).copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

List<_DonutSlice> _statusSlices(
  List<CompatibilityNote> notes,
  AppPalette palette,
) {
  final supported = notes
      .where((note) => note.level == CompatibilityLevel.supported)
      .length;
  final limited = notes
      .where((note) => note.level == CompatibilityLevel.limited)
      .length;
  final unsupported = notes.length - supported - limited;
  if (notes.isEmpty) {
    return [_DonutSlice(value: 1, color: palette.surfaceMuted)];
  }
  return [
    _DonutSlice(value: supported.toDouble(), color: palette.success),
    _DonutSlice(value: limited.toDouble(), color: palette.warning),
    _DonutSlice(value: unsupported.toDouble(), color: palette.danger),
  ];
}

class _DonutChart extends StatelessWidget {
  const _DonutChart({
    required this.slices,
    required this.center,
    required this.caption,
    this.size = 76,
    this.thickness = 8,
  });

  final List<_DonutSlice> slices;
  final String center;
  final String caption;
  final double size;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final visible = slices.where((slice) => slice.value > 0).toList();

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
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: size >= 80 ? 16 : 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              Text(
                caption,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 9,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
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

  bool get known {
    final value = _biosBool(rawValue);
    return value != null;
  }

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

_CompatibilitySummary _compatibilitySummary(Map<String, dynamic> data) {
  final paletteNotes = <_CompatItem>[
    _CompatItem(label: '处理器', note: cpuCompatibility(data)),
    _CompatItem(label: '显卡', note: _worstEntry(_gpuNotes(data))),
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

  final valid = paletteNotes.where((item) => item.note != null).toList();
  final score = valid.isEmpty
      ? 0.0
      : valid
              .map((item) => _levelScore(item.note!.level))
              .reduce((a, b) => a + b) /
          valid.length;
  final worst = _worst(paletteNotes
      .where((item) => item.note != null)
      .map((item) => item.note!));
  final label = valid.isEmpty
      ? '待检测'
      : worst == CompatibilityLevel.unsupported
          ? '部分不兼容'
          : worst == CompatibilityLevel.limited || score < 0.85
              ? '部分兼容'
              : '兼容良好';

  return _CompatibilitySummary(
    items: paletteNotes,
    score: score,
    label: label,
    worst: worst,
  );
}

Iterable<CompatibilityNote> _gpuNotes(Map<String, dynamic> data) sync* {
  for (final entry in hardwareDevices(data['GPU'])) {
    final gpu = safeMap(entry.value);
    yield gpuEntryCompatibility(
      data,
      safeStr(gpu['Name'], fallback: entry.key),
      gpu,
    );
  }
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

Color _scoreColor(double score, AppPalette palette) {
  if (score >= 0.85) return palette.success;
  if (score >= 0.6) return palette.warning;
  if (score > 0) return palette.danger;
  return palette.surfaceMuted;
}

Color _summaryColor(_CompatibilitySummary summary, AppPalette palette) {
  if (summary.worst == CompatibilityLevel.unsupported) {
    return summary.score >= 0.6 ? palette.warning : palette.danger;
  }
  if (summary.worst == CompatibilityLevel.limited) return palette.warning;
  return _scoreColor(summary.score, palette);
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
