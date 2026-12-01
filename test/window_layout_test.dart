import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/window_layout.dart';

void main() {
  group('computeWindowSize', () {
    test('大屏用设计尺寸 1400 × 1080', () {
      expect(computeWindowSize(const Size(2560, 1440)),
          const Size(1400, 1080));
      // 1080 高的屏幕去掉上下留白后不到 1080，按工作区收缩。
      expect(computeWindowSize(const Size(1920, 1080)),
          const Size(1400, 1048));
    });

    test('1080p 扣掉任务栏后高度自适应', () {
      // 任务栏 40，工作区 1040；上下各留 16。
      expect(computeWindowSize(const Size(1920, 1040)),
          const Size(1400, 1008));
    });

    test('低分辨率等比缩小，不超出工作区', () {
      final size = computeWindowSize(const Size(1366, 728));
      expect(size.width, 1366 - kWindowScreenMargin * 2);
      expect(size.height, 728 - kWindowScreenMargin * 2);
      expect(size.width, lessThan(kDesignWindowSize.width));
      expect(size.height, lessThan(kDesignWindowSize.height));
    });

    test('小屏宽度也会收缩', () {
      final size = computeWindowSize(const Size(900, 600));
      expect(size.width, 900 - kWindowScreenMargin * 2);
      expect(size.height, 600 - kWindowScreenMargin * 2);
      expect(size.width, lessThan(kDesignWindowSize.width));
    });

    test('工作区异常时退回设计尺寸', () {
      expect(computeWindowSize(Size.zero), kDesignWindowSize);
      expect(computeWindowSize(const Size(20, 20)), kDesignWindowSize);
    });
  });

  group('computeMinimumWindowSize', () {
    test('正常窗口用最小尺寸', () {
      expect(computeMinimumWindowSize(const Size(1400, 1008)),
          kMinWindowSize);
    });

    test('窗口比最小尺寸还小时不放大', () {
      expect(computeMinimumWindowSize(const Size(860, 520)),
          const Size(860, 520));
    });
  });
}
