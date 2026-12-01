import 'dart:math' as math;
import 'dart:ui';

/// 默认窗口尺寸：1400 × 1080。
///
/// 1400 宽在 200px 侧栏 + 页面留白后仍有 4 列卡片的宽度，
/// 1080 高刚好一屏放完硬件信息页，方便直接截图。
const Size kDesignWindowSize = Size(1400, 1080);

/// 允许收缩到的最小窗口尺寸。
const Size kMinWindowSize = Size(940, 600);

/// 与屏幕工作区边缘的留白，避免窗口贴边或被任务栏遮挡。
const double kWindowScreenMargin = 16;

/// 按主屏工作区计算默认窗口大小。
///
/// - 工作区放得下时使用 [kDesignWindowSize]；
/// - 分辨率不足时按工作区收缩（不再强行撑到设计尺寸）；
/// - 留出 [kWindowScreenMargin] 的边距。
Size computeWindowSize(Size workArea) {
  final availableWidth = workArea.width - kWindowScreenMargin * 2;
  final availableHeight = workArea.height - kWindowScreenMargin * 2;
  if (availableWidth <= 0 || availableHeight <= 0) return kDesignWindowSize;

  return Size(
    math.min(kDesignWindowSize.width, availableWidth),
    math.min(kDesignWindowSize.height, availableHeight),
  );
}

/// 最小尺寸不能超过初始窗口，否则小屏上会被强制放大。
Size computeMinimumWindowSize(Size windowSize) {
  return Size(
    math.min(kMinWindowSize.width, windowSize.width),
    math.min(kMinWindowSize.height, windowSize.height),
  );
}
