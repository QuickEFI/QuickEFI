import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:rapidefi/utils/hardware/ssdt/ssdt_selection.dart';
import 'package:rapidefi/utils/log/log.dart';
import 'package:rapidefi/utils/ssdttool/config.dart';
import 'package:rapidefi/utils/ssdttool/manager.dart';

/// 在项目内生成 SSDT：提取/读取 ACPI 表 → 运行补丁引擎 → 输出 .aml 文件。
class SsdtGenerationService {
  const SsdtGenerationService._();

  static Future<List<File>> generate({
    required SsdtSelection selection,
    required String outputDirectory,
    String acpiTablesPath = '',
  }) async {
    if (selection.isEmpty) {
      throw StateError('请至少选择一个 SSDT');
    }

    final workDir = await Directory.systemTemp.createTemp('rapidefi_ssdt_');
    try {
      final manager = ACPIToolManager(
        acpiConfig: AcpiConfig(
          outputDirectory: workDir.path,
          acpiDirectory: workDir.path,
          overwriteEFI: false,
        ),
      );

      final sourcePath = acpiTablesPath.trim().isNotEmpty
          ? acpiTablesPath.trim()
          : await manager.dumpTables(workDir.path);
      if (sourcePath == null || sourcePath.isEmpty) {
        throw StateError('ACPI 提取失败：请确认已以管理员身份运行，或手动选择 ACPI 表目录');
      }

      final loadedPath = await manager.loadTables(sourcePath);
      if (loadedPath == null || loadedPath.isEmpty) {
        throw StateError('ACPI 表加载失败');
      }

      final rawDevs = await manager.ssdt.listIrqs();
      final devs = rawDevs.map(
        (key, value) => MapEntry(key, Map<String, dynamic>.from(value)),
      );
      final (targetIrqs, _) = manager.ssdt.getIrqChoice(
        devs,
        selectedOption: 'C',
      );

      final context = PatchContext(
        devs: devs,
        targetIrqs: targetIrqs,
        prebuilt: false,
      );

      const outputFolder = 'CustomSSDT';
      await manager.runPatchBatch(() async {
        await manager.runPatches(
          selection.actions,
          context: context,
          outputFolder: outputFolder,
          copyToResults: false,
          onError: (message) => Log.error(message),
        );
      });

      final generatedDir = Directory(p.join(workDir.path, outputFolder));
      if (!generatedDir.existsSync()) {
        throw StateError('SSDT 引擎没有输出文件');
      }

      final amlFiles = generatedDir
          .listSync()
          .whereType<File>()
          .where((file) => file.path.toLowerCase().endsWith('.aml'))
          .toList();
      if (amlFiles.isEmpty) {
        throw StateError('SSDT 引擎没有输出 .aml 文件');
      }

      final targetDir = Directory(outputDirectory)..createSync(recursive: true);
      final copied = <File>[];
      for (final file in amlFiles) {
        final target = File(p.join(targetDir.path, p.basename(file.path)));
        file.copySync(target.path);
        copied.add(target);
      }
      return copied;
    } finally {
      try {
        workDir.deleteSync(recursive: true);
      } catch (_) {
        // 忽略临时目录清理失败。
      }
    }
  }
}
