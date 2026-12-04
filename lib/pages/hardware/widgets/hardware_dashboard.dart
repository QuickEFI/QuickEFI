import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:quickefi/pages/hardware/hardware_usage_sampler.dart';
import 'package:quickefi/pages/hardware/widgets/gpu_display_name.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';

/// 硬件信息仪表盘：Bento 卡片 + 使用率饼图 + 进度条。
///
/// 排版约定（全页统一，不要再引入 11 以下的字号）：
/// - 卡片标题 14，设备名/正文 13，辅助说明与数值 12，状态胶囊 11。
/// - 同一行的卡片等高（由内容撑开，不再写死高度），避免内容被裁切或大片留白。
/// - 键值行固定标签列、值左对齐，不让值漂在卡片中间。
/// - 饼图只表示实时使用率，仅处理器、内存、存储、显卡在有采样数据时显示。
class HardwareDashboard extends StatefulWidget {
  const HardwareDashboard({
    super.key,
    required this.data,
    this.usage,

    /// 页面可视高度；已知时把指标卡片行撑高，避免高窗口下方整块留白。
    this.minHeight,
  });

  final Map<String, dynamic> data;

  /// 本机实时使用率；导入外部报告或采集失败时为 null，此时不画饼图。
  final HardwareUsage? usage;

  final double? minHeight;

  @override
  State<HardwareDashboard> createState() => _HardwareDashboardState();
}

class _HardwareDashboardState extends State<HardwareDashboard> {
  final GlobalKey _heroKey = GlobalKey();
  double? _heroHeight;

  /// 身份卡下方的指标卡数量（CPU/内存/显卡/存储/网络/音频/蓝牙/显示器）。
  static const int _metricCardCount = 8;

  @override
  Widget build(BuildContext context) {
    final minHeight = widget.minHeight;
    if (minHeight != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureHero());
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // 一屏放得下：宽屏排成 4 列，两行铺满 8 张卡；窄一点时 3 列，卡片内明细改双列。
        final columns = width >= 1100
            ? 4
            : width >= 820
                ? 3
                : width >= 600
                    ? 2
                    : 1;
        final gap = AppSpacing.sm;
        final cardWidth = (width - gap * (columns - 1)) / columns;
        final compactCard = cardWidth < 420;
        final summary = _compatibilitySummary(widget.data);
        final metricRows = (_metricCardCount / columns).ceil();
        final rowMinHeight = _resolveRowMinHeight(minHeight, metricRows, gap);

        final items = <_BentoItem>[
          _BentoItem(
            span: columns,
            child: KeyedSubtree(
              key: _heroKey,
              child: _HeroCard(
                data: widget.data,
                summary: summary,
                compact: width < 560,
                factColumns: width >= 1280
                    ? 4
                    : width >= 900
                        ? 3
                        : width >= 600
                            ? 2
                            : 1,
              ),
            ),
          ),
          _BentoItem(
            child: _CpuCard(
              data: widget.data,
              usage: widget.usage?.cpu,
              compact: compactCard,
            ),
          ),
          _BentoItem(
            child: _MemoryCard(
              data: widget.data,
              usage: widget.usage,
              dense: cardWidth >= 400,
            ),
          ),
          _BentoItem(
            child: _GpuCard(data: widget.data, usage: widget.usage?.gpu),
          ),
          _BentoItem(
            child: _StorageCard(data: widget.data, usage: widget.usage),
          ),
          _BentoItem(child: _NetworkCard(data: widget.data)),
          _BentoItem(child: _AudioCard(data: widget.data)),
          _BentoItem(child: _BluetoothCard(data: widget.data)),
          _BentoItem(child: _MonitorCard(data: widget.data)),
        ];

        return _BentoGrid(
          columns: columns,
          gap: gap,
          items: items,
          metricRowMinHeight: rowMinHeight,
        );
      },
    );
  }

  double? _resolveRowMinHeight(
    double? minHeight,
    int metricRows,
    double gap,
  ) {
    if (minHeight == null || _heroHeight == null || metricRows <= 0) {
      return null;
    }
    // 卡片行共享身份卡之外的剩余高度；内容更高的行仍按内容撑开。
    final available = minHeight - _heroHeight! - gap * metricRows;
    if (available <= 0) return null;
    return (available / metricRows).clamp(0.0, 420.0).toDouble();
  }

  void _measureHero() {
    if (!mounted) return;
    final heroSize = _heroKey.currentContext?.size;
    if (heroSize == null) return;
    if (_heroHeight == null || (heroSize.height - _heroHeight!).abs() > 0.5) {
      setState(() => _heroHeight = heroSize.height);
    }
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
    this.metricRowMinHeight,
  });

  final int columns;
  final double gap;
  final List<_BentoItem> items;

  /// 指标卡行的最小高度（第一行身份卡不受影响）。
  final double? metricRowMinHeight;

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
          _buildRow(
            rows[rowIndex],
            minHeight: rowIndex == 0 ? null : metricRowMinHeight,
          ),
        ],
      ],
    );
  }

  Widget _buildRow(List<_BentoItem> row, {double? minHeight}) {
    final used = row.fold<int>(0, (sum, item) => sum + item.span);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < row.length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(
              flex: row[i].span,
              child: minHeight == null
                  ? row[i].child
                  : ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minHeight),
                      child: row[i].child,
                    ),
            ),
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
  });

  final IconData icon;
  final String title;
  final Color accent;
  final Widget child;
  final CompatibilityNote? note;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md + 2),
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
                child: Icon(icon, size: 16, color: accent),
              ),
              const SizedBox(width: AppSpacing.sm + 2),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _text(context, 14, weight: FontWeight.w600),
                ),
              ),
              if (note != null) ...[
                const SizedBox(width: AppSpacing.xs),
                _LevelPill(note!, showIcon: true),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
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

/// 指标卡正文：饼图在左、指标与明细在右；没有饼图时退化为单列。
///
/// 这样一张卡只占「饼图高度」或「明细高度」中较高的一边，比上下堆叠更紧凑。
/// [stacked] 为 true 时把明细放到整行下方，给较长的设备名留出宽度。
class _MetricBody extends StatelessWidget {
  const _MetricBody({
    this.donut,
    required this.metric,
    required this.unit,
    this.sub,
    this.children = const <Widget>[],
    this.stacked = false,
  });

  final Widget? donut;
  final String metric;
  final String unit;
  final String? sub;

  /// 饼图右侧的明细行（进度条、设备行等）。
  final List<Widget> children;

  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final subText = sub;
    final chart = donut;

    final header = Column(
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
              22,
              weight: FontWeight.w700,
              height: 1.1,
              letterSpacing: -0.4,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(unit, maxLines: 1, style: _muted(context, size: 13)),
        if (subText != null && subText.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            subText,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _muted(context),
          ),
        ],
      ],
    );

    final details = children.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced(children, AppSpacing.sm),
          );

    if (chart == null) {
      if (children.isEmpty) return header;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [header, const SizedBox(height: AppSpacing.md), details],
      );
    }

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              chart,
              const SizedBox(width: AppSpacing.md),
              Expanded(child: header),
            ],
          ),
          if (children.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm + 2),
            details,
          ],
        ],
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        chart,
        const SizedBox(width: AppSpacing.md + 2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              header,
              if (children.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                details,
              ],
            ],
          ),
        ),
      ],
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
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _text(context, 12.5, weight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(value, maxLines: 1, style: _mono(context)),
          ],
        ),
        const SizedBox(height: 4),
        _ProgressTrack(
          value: fraction,
          color: color,
          trackColor: palette.surfaceMuted,
          height: 5,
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
    this.color,
  });

  final String label;
  final String value;
  final bool mono;
  final Color? color;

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
                : _text(
                    context,
                    13,
                    color: color,
                    weight: color == null ? FontWeight.w400 : FontWeight.w600,
                  ),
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
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _text(context, 13, weight: FontWeight.w600),
              ),
              if (hasDetail)
                Text.rich(
                  TextSpan(
                    children: [
                      if (meta.isNotEmpty) TextSpan(text: meta),
                      if (meta.isNotEmpty && id.isNotEmpty)
                        const TextSpan(text: ' · '),
                      if (id.isNotEmpty)
                        TextSpan(text: id, style: _mono(context)),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _muted(context, size: 11.5),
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
    required this.factColumns,
  });

  final Map<String, dynamic> data;
  final _CompatibilitySummary summary;
  final bool compact;
  final int factColumns;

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
    final bios = safeMap(data['BIOS']);
    final firstModule =
        modules.isEmpty ? <String, dynamic>{} : safeMap(modules.first);
    final memKind = memType(
      firstModule['SMBIOSMemoryType'] ?? firstModule['MemoryType'],
    );
    final memSpeed = _memorySpeed(firstModule);

    final facts = <_HeroFact>[
      _HeroFact(
        icon: Icons.window_rounded,
        label: L10n.t('hero.system'),
        parts: [
          os,
          safeStr(system['BuildNumber']).isEmpty
              ? ''
              : 'Build ${safeStr(system['BuildNumber'])}',
        ],
        accent: palette.accent,
      ),
      _HeroFact(
        icon: Icons.developer_board_rounded,
        label: L10n.t('hero.bios'),
        parts: [
          safeStr(bios['Version'], fallback: safeStr(bios['Name'])),
          safeStr(bios['Release Date']),
          safeStr(bios['Firmware Type']),
        ],
        accent: palette.info,
      ),
      _HeroFact(
        icon: Icons.memory_rounded,
        label: L10n.t('hero.cpu'),
        parts: [cores > 0 ? '$cores 核 / $threads 线程' : ''],
        accent: palette.accent,
      ),
      _HeroFact(
        icon: Icons.dns_rounded,
        label: L10n.t('hero.memory'),
        parts: memory > 0
            ? [
                fmtMem(memory),
                '${modules.length} 条',
                memKind == 'Unknown' ? '' : memKind,
                memSpeed.isEmpty ? '' : '$memSpeed MHz',
              ]
            : const [],
        accent: palette.info,
      ),
      _HeroFact(
        icon: Icons.display_settings_rounded,
        label: L10n.t('hero.gpu'),
        parts: gpus.isEmpty
            ? const []
            : ['${gpus.length} 块', '$compatibleGpus 块兼容'],
        accent: palette.success,
      ),
      _HeroFact(
        icon: Icons.storage_rounded,
        label: L10n.t('hero.storage'),
        parts: diskBytes > 0
            ? [fmtDisk(diskBytes), '${disks.length} 块']
            : const [],
        accent: palette.warning,
      ),
      _HeroFact(
        icon: Icons.monitor_rounded,
        label: L10n.t('hero.monitor'),
        parts: ['$monitorCount 台'],
        accent: palette.info,
      ),
      _HeroFact(
        icon: Icons.computer_rounded,
        label: L10n.t('hero.host'),
        parts: [
          safeStr(system['CSName']),
          safeStr(system['OSArchitecture']).isEmpty
              ? ''
              : '${safeStr(system['OSArchitecture'])} 位',
        ],
        accent: palette.accent,
      ),
    ];

    final biosSettings = _biosSettings(bios);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: palette.soft(palette.accent),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: palette.hairline),
                ),
                child: Icon(
                  isLaptop
                      ? Icons.laptop_mac_rounded
                      : Icons.desktop_windows_rounded,
                  size: 24,
                  color: palette.accentStrong,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cpuName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _text(
                        context,
                        compact ? 18 : 21,
                        weight: FontWeight.w700,
                        height: 1.2,
                        letterSpacing: -0.3,
                      ),
                    ),
                    if (boardName.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.xxs),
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
          const SizedBox(height: AppSpacing.md),
          _HeroFactGrid(facts: facts, columns: factColumns),
          if (biosSettings.any((item) => item.known)) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(L10n.t('bios.settings'), style: _muted(context)),
                for (final item in biosSettings)
                  Tooltip(
                    message: item.hint,
                    child: AppPill(
                      '${item.label} ${item.labelValue}',
                      tone: _biosTone(item),
                      icon: _biosIcon(item),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _HeroFact {
  const _HeroFact({
    required this.icon,
    required this.label,
    required this.parts,
    required this.accent,
  });

  final IconData icon;
  final String label;

  /// 依次展示的取值片段，片段之间用紧凑的分隔点连接。
  final List<String> parts;
  final Color accent;

  List<String> get visibleParts =>
      parts.where((part) => part.trim().isNotEmpty).toList();

  String get value => visibleParts.join(' · ');
}

/// 身份卡里的紧凑信息表：图标 + 固定宽标签 + 值，按列平铺在一个面板里。
class _HeroFactGrid extends StatelessWidget {
  const _HeroFactGrid({required this.facts, required this.columns});

  final List<_HeroFact> facts;
  final int columns;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final visible = facts.where((fact) => fact.value.isNotEmpty).toList();
    final rows = <List<_HeroFact>>[
      for (var i = 0; i < visible.length; i += columns)
        visible.sublist(i, math.min(i + columns, visible.length)),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: palette.isDark ? 0.55 : 0.72),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spaced([
          for (final row in rows)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < columns; i++) ...[
                  if (i > 0) const SizedBox(width: AppSpacing.xl),
                  Expanded(
                    child: i < row.length
                        ? _HeroFactRow(fact: row[i])
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
        ], AppSpacing.sm),
      ),
    );
  }
}

class _HeroFactRow extends StatelessWidget {
  const _HeroFactRow({required this.fact});

  final _HeroFact fact;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(fact.icon, size: 15, color: fact.accent),
        const SizedBox(width: 6),
        SizedBox(
          width: 46,
          child: Text(fact.label, maxLines: 1, style: _muted(context)),
        ),
        Expanded(
          child: Tooltip(
            message: fact.value,
            waitDuration: const Duration(milliseconds: 600),
            child: Text.rich(
              _dotSeparated(context, fact.visibleParts),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _text(context, 13, weight: FontWeight.w500),
            ),
          ),
        ),
      ],
    );
  }
}

/// 把取值片段用紧凑的「·」串起来。
///
/// 应用默认字体是等宽字体，普通空格会占一个完整字宽；
/// 这里改用固定内边距的 [WidgetSpan]，保证换字体后间距也一致。
TextSpan _dotSeparated(BuildContext context, List<String> parts) {
  final style = _muted(context, size: 12).copyWith(height: 1);
  return TextSpan(
    children: [
      for (var i = 0; i < parts.length; i++) ...[
        if (i > 0)
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text('·', style: style),
            ),
          ),
        TextSpan(text: parts[i]),
      ],
    ],
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 指标卡
// ─────────────────────────────────────────────────────────────────────────────

class _CpuCard extends StatelessWidget {
  const _CpuCard({required this.data, this.usage, this.compact = false});

  final Map<String, dynamic> data;
  final double? usage;
  final bool compact;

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
    final features = cpuSimdFeatures(cpu);
    final missing = <String>[
      if (!features.contains('SSE4.2') && !features.contains('SSE42')) 'SSE4.2',
      if (!features.contains('AVX2')) 'AVX2',
    ];
    final note = cpuCompatibility(data);

    return _DashboardCard(
      icon: Icons.memory_rounded,
      title: L10n.t('card.cpu'),
      accent: _levelColor(note?.level, palette),
      note: note,
      child: _MetricBody(
        donut: _usageDonut(usage, palette.accent, palette),
        metric: threads > 0 ? '$threads' : '--',
        unit: '线程',
        sub: codename,
        children: [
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
          // 处理器型号在顶部身份卡已突出显示，窄卡片里不再重复。
          if (!compact) _KeyValueRow(label: '型号', value: name),
          if (socket.isNotEmpty) _KeyValueRow(label: '插槽', value: socket),
          if (simd.isNotEmpty)
            _KeyValueRow(label: '指令集', value: simd, mono: true),
          if (missing.isNotEmpty)
            _KeyValueRow(
              label: '缺少',
              value: missing.join(' / '),
              color: palette.warning,
            ),
        ],
      ),
    );
  }
}

class _MemoryCard extends StatelessWidget {
  const _MemoryCard({required this.data, this.usage, this.dense = false});

  final Map<String, dynamic> data;
  final HardwareUsage? usage;

  /// 卡片够宽时把内存条排成两列，纵向更省。
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final modules = safeList(data['Memory']);
    final capacities =
        modules.map((item) => _intValue(safeMap(item)['Capacity'])).toList();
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
      title: L10n.t('card.memory'),
      accent: palette.info,
      child: _MetricBody(
        donut: _usageDonut(usage?.memory, palette.info, palette),
        metric: total > 0 ? fmtMem(total) : '--',
        unit: '总容量',
        sub: _joinDot([
          if (usage?.memoryUsed != null) '已用 ${fmtMem(usage!.memoryUsed)}',
          speeds.join(' / '),
        ]),
        children: modules.isEmpty
            ? const [_EmptyHint('未检测到内存条')]
            : [
                _moduleList(
                  [
                    for (var i = 0; i < modules.length && i < 4; i++)
                      _MeterRow(
                        label: safeStr(
                          safeMap(modules[i])['DeviceLocator'],
                          fallback: '内存 ${i + 1}',
                        ),
                        value: fmtMem(capacities[i]),
                        fraction:
                            maxCapacity <= 0 ? 0 : capacities[i] / maxCapacity,
                        color: colors[i % colors.length],
                      ),
                  ],
                ),
                if (modules.length > 4) _MoreHint(modules.length - 4),
              ],
      ),
    );
  }

  Widget _moduleList(List<Widget> rows) {
    if (!dense || rows.length < 3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _spaced(rows, AppSpacing.sm),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i += 2)
          Padding(
            padding: EdgeInsets.only(
              bottom: i + 2 < rows.length ? AppSpacing.sm : 0,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: rows[i]),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: i + 1 < rows.length
                      ? rows[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _GpuCard extends StatelessWidget {
  const _GpuCard({required this.data, this.usage});

  final Map<String, dynamic> data;
  final double? usage;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final gpus = _gpuInfos(data);
    final notes = gpus.map((gpu) => gpu.note).toList();
    final worst = _worst(notes);

    return _DashboardCard(
      icon: Icons.display_settings_rounded,
      title: L10n.t('card.gpu'),
      accent:
          worst == null ? palette.surfaceMuted : _levelColor(worst, palette),
      child: _MetricBody(
        donut: _usageDonut(usage, palette.success, palette),
        metric: '${gpus.length}',
        unit: '个显卡',
        sub: gpus.isEmpty ? null : _statusSummary(notes),
        stacked: true,
        children: gpus.isEmpty
            ? const [_EmptyHint('未检测到显卡')]
            : [
                for (final gpu in gpus.take(4))
                  _DeviceRow(
                    name: gpu.name,
                    meta: gpu.meta,
                    id: gpu.id,
                    trailing: _LevelPill(gpu.note),
                  ),
                if (gpus.length > 4) _MoreHint(gpus.length - 4),
              ],
      ),
    );
  }
}

class _StorageCard extends StatelessWidget {
  const _StorageCard({required this.data, this.usage});

  final Map<String, dynamic> data;
  final HardwareUsage? usage;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final disks = safeList(data['Disk']);
    final sizes =
        disks.map((item) => _intValue(safeMap(item)['Size'])).toList();
    final maxSize = sizes.isEmpty ? 0 : sizes.reduce((a, b) => a > b ? a : b);
    final colors = _seriesColors(palette);
    final note = diskCompatibility(data);

    return _DashboardCard(
      icon: Icons.storage_rounded,
      title: L10n.t('card.storage'),
      accent: _levelColor(note?.level, palette),
      note: note,
      child: _MetricBody(
        donut: _usageDonut(usage?.disk, palette.warning, palette),
        metric: '${disks.length}',
        unit: '块硬盘',
        sub: _joinDot([
          if (usage?.diskUsed != null && usage?.diskTotal != null)
            '已用 ${fmtDisk(usage!.diskUsed)} / ${fmtDisk(usage!.diskTotal)}',
          _diskKinds(disks),
        ]),
        stacked: true,
        children: disks.isEmpty
            ? const [_EmptyHint('未检测到硬盘')]
            : [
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
      title: L10n.t('card.network'),
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: _MetricBody(
        metric: '${entries.length}',
        unit: '个适配器',
        sub: entries.isEmpty
            ? null
            : '有线 $wired · 无线 $wireless · $supported 项兼容',
        children: entries.isEmpty
            ? const [_EmptyHint('未检测到网络适配器')]
            : [
                for (final entry in entries.take(4))
                  _DeviceRow(
                    name: entry.name,
                    meta: [entry.displayType, entry.kext]
                        .where((item) => item.isNotEmpty)
                        .join(' · '),
                    id: entry.deviceId,
                    trailing: _LevelPill(entry.compatibility),
                  ),
                if (entries.length > 4) _MoreHint(entries.length - 4),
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

    return _DashboardCard(
      icon: Icons.graphic_eq_rounded,
      title: L10n.t('card.audio'),
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: _MetricBody(
        metric: '${entries.length}',
        unit: '个设备',
        sub: entries.isEmpty ? null : _statusSummary(notes),
        children: entries.isEmpty
            ? const [_EmptyHint('未检测到音频设备')]
            : [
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

    return _DashboardCard(
      icon: Icons.bluetooth_rounded,
      title: L10n.t('card.bluetooth'),
      accent: _levelColor(_bestEntry(notes)?.level, palette),
      child: _MetricBody(
        metric: '${entries.length}',
        unit: '个设备',
        sub: entries.isEmpty ? null : _statusSummary(notes),
        children: entries.isEmpty
            ? const [_EmptyHint('未检测到蓝牙设备')]
            : [
                for (final entry in entries.take(4))
                  _DeviceRow(
                    name: entry.name,
                    meta: [entry.busType, entry.supportedType]
                        .where((item) => item.isNotEmpty)
                        .join(' · '),
                    id: entry.deviceId,
                    trailing: _LevelPill(entry.compatibility),
                  ),
                if (entries.length > 4) _MoreHint(entries.length - 4),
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
      title: L10n.t('card.monitor'),
      accent: palette.info,
      child: _MetricBody(
        metric: '${monitors.length}',
        unit: '台显示器',
        sub: monitors.isEmpty ? null : '内置 $internal · 外接 $external',
        children: monitors.isEmpty
            ? const [_EmptyHint('未检测到显示器')]
            : [
                for (var i = 0; i < monitors.length && i < 4; i++)
                  _DeviceRow(
                    name: monitors[i].key,
                    meta: [
                      safeStr(monitors[i].value['Resolution']),
                      safeStr(monitors[i].value['Connector Type']),
                    ].where((item) => item.isNotEmpty).join(' · '),
                    trailing: AppPill(
                      internalFlags[i] ? '内置' : '外接',
                      tone: internalFlags[i] ? AppTone.accent : AppTone.neutral,
                    ),
                  ),
                if (monitors.length > 4) _MoreHint(monitors.length - 4),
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
  });

  final List<_DonutSlice> slices;
  final String center;
  final String caption;

  static const double size = 64;
  static const double thickness = 7;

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

List<Color> _seriesColors(AppPalette palette) {
  return [palette.accent, palette.info, palette.success, palette.warning];
}

/// 使用率饼图；没有采样数据时返回 null，卡片就不画饼图。
Widget? _usageDonut(double? usage, Color color, AppPalette palette) {
  if (usage == null || usage.isNaN) return null;
  final value = usage.clamp(0.0, 1.0);
  final tint = value >= 0.9
      ? palette.danger
      : value >= 0.75
          ? palette.warning
          : color;
  return _DonutChart(
    center: '${(value * 100).round()}%',
    caption: L10n.t('metric.usage'),
    slices: [
      _DonutSlice(value: value, color: tint),
      _DonutSlice(value: 1 - value, color: palette.surfaceMuted),
    ],
  );
}

String _joinDot(List<String> parts) {
  return parts.where((item) => item.trim().isNotEmpty).join(' · ');
}

List<_BiosSetting> _biosSettings(Map<String, dynamic> bios) {
  return [
    _BiosSetting(
      '安全启动',
      bios['Secure Boot'],
      goodWhen: false,
      hint: '必须关闭，否则无法启动未签名的 OpenCore 引导。',
    ),
    _BiosSetting(
      'CSM',
      bios['CSM'],
      goodWhen: false,
      hint: '大多数机器建议关闭；少数老平台或显卡需要开启。',
    ),
    _BiosSetting(
      'AHCI',
      bios['AHCI'],
      goodWhen: true,
      hint: '必须开启，否则可能识别不到硬盘。',
    ),
    _BiosSetting(
      'Resizable BAR',
      bios['Resizable BAR'],
      goodWhen: false,
      hint: '建议关闭；未关闭时需将 ResizeAppleGpuBars 设为 0。',
    ),
    _BiosSetting(
      'Above 4G',
      bios['Above 4G Decoding'],
      goodWhen: true,
      hint: '建议开启；BIOS 没有此项时改用 npci=0x2000 启动参数。',
    ),
  ];
}

AppTone _biosTone(_BiosSetting setting) {
  if (!setting.known) return AppTone.neutral;
  return setting.ok ? AppTone.success : AppTone.danger;
}

IconData _biosIcon(_BiosSetting setting) {
  if (!setting.known) return Icons.help_outline_rounded;
  return setting.ok
      ? Icons.check_circle_outline_rounded
      : Icons.cancel_outlined;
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
    required this.hint,
  });

  final String label;
  final Object? rawValue;
  final bool goodWhen;
  final String hint;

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
        ].where((item) => item.isNotEmpty).join(' · '),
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

/// 卡片概览里的一句话：例如「2 项兼容 · 1 项有限」。
String _statusSummary(List<CompatibilityNote> notes) {
  final supported =
      notes.where((note) => note.level == CompatibilityLevel.supported).length;
  final limited =
      notes.where((note) => note.level == CompatibilityLevel.limited).length;
  final unsupported = notes.length - supported - limited;
  return [
    if (supported > 0) '$supported 项兼容',
    if (limited > 0) '$limited 项有限',
    if (unsupported > 0) '$unsupported 项不兼容',
  ].join(' · ');
}

String _shortNote(CompatibilityNote note) {
  final text = note.text;
  if (text.contains('NootedRed')) return 'NootedRed';
  if (text.contains('NootRX')) return 'NootRX';
  if (text.contains('NullMoth')) return 'NullMoth';
  if (text.contains('WhateverXe')) return 'WhateverXe';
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
  return kinds.join(' · ');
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
