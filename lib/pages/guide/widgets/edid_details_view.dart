import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oktoast/oktoast.dart';
import 'package:quickefi/pages/shared/widgets/app_ui.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/support/edid_utils.dart';

/// EDID 详情：身份、信号、物理尺寸、支持的模式与刷新率范围。
///
/// 接口卡片展开、显示器详情弹窗共用同一套展示，避免两处信息不一致。
class EdidDetailsView extends StatelessWidget {
  const EdidDetailsView({
    super.key,
    required this.details,
    required this.hex,
    this.showRaw = false,
  });

  final EdidDetails details;
  final String hex;

  /// 是否显示原始十六进制（接口卡片内默认用更紧凑的摘要）。
  final bool showRaw;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final summary = details.summary;
    final features = <String>[
      if (details.srgb) 'sRGB',
      if (details.preferredTiming) '首选时序',
      if (details.continuousFrequency) '连续频率',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _group(
          context,
          '身份',
          [
            _field(context, '制造商', _orUnknown(summary.manufacturer)),
            _field(context, '产品码', _orUnknown(summary.productCode)),
            if (summary.serial != 0)
              _field(context, '序列号', '${summary.serial}'),
            if (details.serialText.isNotEmpty)
              _field(context, '序列号文本', details.serialText),
            _field(
              context,
              '生产日期',
              details.manufactureLabel.isEmpty ? '未知' : details.manufactureLabel,
            ),
            _field(context, 'EDID 版本', details.versionLabel),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _group(
          context,
          '信号与尺寸',
          [
            _field(context, '输入', details.inputLabel),
            _field(context, '色彩格式', details.colorFormat),
            _field(
              context,
              'Gamma',
              details.gamma == null ? '未定义' : details.gamma!.toStringAsFixed(2),
            ),
            if (details.sizeLabel.isNotEmpty)
              _field(context, '物理尺寸', details.sizeLabel),
            _field(context, '特性', features.isEmpty ? '—' : features.join(' · ')),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Text(
              '支持的模式',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${details.timings.length} 项',
              style: monoStyle(context, fontSize: 10).copyWith(
                color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
            ),
            if (details.hdr) ...[
              const SizedBox(width: AppSpacing.sm),
              AppPill('HDR', tone: AppTone.accent, icon: Icons.hdr_on_rounded),
            ],
          ],
        ),
        const SizedBox(height: 6),
        if (details.timings.isEmpty)
          Text(
            'EDID 未声明可用的分辨率与刷新率',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final timing in details.timings)
                Tooltip(
                  message: timing.tooltip,
                  waitDuration: const Duration(milliseconds: 400),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: timing.preferred
                          ? palette.soft(palette.accent)
                          : palette.surfaceMuted.withValues(
                              alpha: palette.isDark ? 0.5 : 0.4,
                            ),
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                      border: Border.all(
                        color: timing.preferred
                            ? palette.accent.withValues(alpha: 0.35)
                            : palette.hairline,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (timing.preferred) ...[
                          Icon(
                            Icons.star_rounded,
                            size: 11,
                            color: palette.accentStrong,
                          ),
                          const SizedBox(width: 3),
                        ],
                        Text(
                          timing.label,
                          style: monoStyle(context, fontSize: 11).copyWith(
                            color: timing.preferred
                                ? palette.accentStrong
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        if (details.hasVerticalRange || details.hasHorizontalRange) ...[
          const SizedBox(height: AppSpacing.md),
          _group(
            context,
            '刷新率范围',
            [
              if (details.hasVerticalRange)
                _field(context, '垂直', details.verticalRangeLabel),
              if (details.hasHorizontalRange)
                _field(context, '水平', details.horizontalRangeLabel),
              if (details.pixelClockLabel.isNotEmpty)
                _field(context, '最大像素时钟', details.pixelClockLabel),
            ],
          ),
        ],
        if (details.extensionBlocks > 0) ...[
          const SizedBox(height: AppSpacing.md),
          _group(
            context,
            '扩展块',
            [
              _field(context, '数量', '${details.extensionBlocks}'),
              _field(context, '类型', details.ctaExtension ? 'CTA-861' : '厂商自定义'),
            ],
          ),
        ],
        if (showRaw) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Text(
                '原始 EDID',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '${hex.length ~/ 2} 字节',
                style: monoStyle(context, fontSize: 10).copyWith(
                  color:
                      theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: hex));
                  showToast('已复制 EDID');
                },
                icon: const Icon(Icons.copy_rounded, size: 14),
                label: const Text('复制'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 28),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: palette.surfaceMuted.withValues(
                alpha: palette.isDark ? 0.5 : 0.35,
              ),
              borderRadius: BorderRadius.circular(AppRadius.xs),
              border: Border.all(color: palette.hairline),
            ),
            child: SelectableText(
              hex,
              maxLines: 3,
              style: monoStyle(context, fontSize: 10).copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _group(BuildContext context, String title, List<Widget> fields) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: 6,
          children: fields,
        ),
      ],
    );
  }

  Widget _field(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.85),
          ),
        ),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 240),
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  static String _orUnknown(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? '未知' : trimmed;
  }
}
