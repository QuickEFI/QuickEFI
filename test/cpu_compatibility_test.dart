import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';

Map<String, dynamic> _cpu(String simd) => {
      'CPU': [
        {'Name': 'Test CPU', 'SIMD Features': simd},
      ],
    };

void main() {
  group('cpuCompatibility', () {
    test('AVX2 完整支持', () {
      final note = cpuCompatibility(
        _cpu('SSE3, SSSE3, SSE4.1, SSE4.2, AVX, AVX2'),
      );
      expect(note!.level, CompatibilityLevel.supported);
    });

    test('缺少 AVX2 时最高 macOS 12', () {
      final note = cpuCompatibility(_cpu('SSE3, SSSE3, SSE4.1, SSE4.2, AVX'));
      expect(note!.level, CompatibilityLevel.limited);
      expect(note.text, contains('macOS 12'));
      expect(note.text, contains('AVX2'));
    });

    test('只有 SSE4.1 时最高 macOS 10.13', () {
      final note = cpuCompatibility(_cpu('SSE3, SSSE3, SSE4.1'));
      expect(note!.level, CompatibilityLevel.limited);
      expect(note.text, contains('10.13'));
      expect(note.text, contains('SSE4.2'));
    });

    test('SSE4.2 不会被 SSE4 误判', () {
      final onlySse42 = cpuCompatibility(_cpu('SSE3, SSSE3, SSE4.2'));
      expect(onlySse42!.level, CompatibilityLevel.limited);
      expect(onlySse42.text, isNot(contains('10.13')));
      expect(onlySse42.text, contains('macOS 12'));
    });

    test('只有 SSSE3 时不兼容', () {
      final note = cpuCompatibility(_cpu('SSE3, SSSE3'));
      expect(note!.level, CompatibilityLevel.unsupported);
      expect(note.text, contains('10.11'));
    });

    test('没有 SSE3 时不兼容', () {
      final note = cpuCompatibility(_cpu('MMX, SSE, SSE2'));
      expect(note!.level, CompatibilityLevel.unsupported);
      expect(note.text, contains('SSE3'));
    });
  });

  test('cpuSimdFeatures 解析逗号分隔列表', () {
    final features = cpuSimdFeatures({
      'SIMD Features': 'sse3, ssse3, sse4.1, sse4.2, avx, avx2',
    });
    expect(features, containsAll(['SSE3', 'SSSE3', 'SSE4.1', 'SSE4.2', 'AVX2']));
  });
}
