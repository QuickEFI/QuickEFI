import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:sp_util/sp_util.dart';
import 'package:url_launcher/url_launcher.dart';

/// RapidSSDT 的本地集成：定位、启动与获取最新版本。
class RapidSsdtService {
  const RapidSsdtService._();

  static const String _pathKey = 'rapidSsdtExecutablePath';
  static const String repoUrl = 'https://github.com/JeoJay127/RapidSSDT';
  static const String releasesUrl = '$repoUrl/releases/latest';

  static String get savedPath => (SpUtil.getString(_pathKey) ?? '').trim();

  /// 依次检查已保存路径、应用目录与常见安装位置。
  static Future<String?> detect() async {
    final saved = savedPath;
    if (saved.isNotEmpty && File(saved).existsSync()) {
      return saved;
    }

    final env = Platform.environment;
    final home = env['USERPROFILE'] ?? env['HOME'] ?? '';
    final localAppData = env['LOCALAPPDATA'] ?? '';

    final candidates = <String>[
      p.join(File(Platform.resolvedExecutable).parent.path, 'rapidssdt.exe'),
      p.join(File(Platform.resolvedExecutable).parent.path, 'RapidSSDT',
          'rapidssdt.exe'),
      if (localAppData.isNotEmpty) ...[
        p.join(localAppData, 'Programs', 'RapidSSDT', 'rapidssdt.exe'),
        p.join(localAppData, 'RapidSSDT', 'rapidssdt.exe'),
      ],
      if (home.isNotEmpty) ...[
        p.join(home, 'Desktop', 'RapidSSDT', 'rapidssdt.exe'),
        p.join(home, 'Downloads', 'RapidSSDT', 'rapidssdt.exe'),
      ],
    ];

    for (final candidate in candidates) {
      if (File(candidate).existsSync()) {
        await remember(candidate);
        return candidate;
      }
    }
    return null;
  }

  static Future<void> remember(String path) async {
    await SpUtil.putString(_pathKey, path);
  }

  /// 让用户手动选择可执行文件。
  static Future<String?> pickExecutable() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: '选择 rapidssdt 可执行文件',
      allowMultiple: false,
      type: FileType.any,
    );
    final path = result?.files.isEmpty == false
        ? (result!.files.first.path ?? '')
        : '';
    if (path.isEmpty) return null;
    await remember(path);
    return path;
  }

  static Future<bool> launch(String path) async {
    if (!File(path).existsSync()) return false;
    await Process.start(
      path,
      const [],
      workingDirectory: File(path).parent.path,
      mode: ProcessStartMode.detached,
    );
    return true;
  }

  static Future<void> openReleases() async {
    await launchUrl(
      Uri.parse(releasesUrl),
      mode: LaunchMode.externalApplication,
    );
  }

  /// RapidSSDT 在 Windows 下默认把 ACPI 表提取到桌面 ACPIs 文件夹。
  static String get defaultAcpiDirectory {
    final env = Platform.environment;
    final home = env['USERPROFILE'] ?? env['HOME'] ?? '';
    if (home.isEmpty) return '';
    return p.join(home, 'Desktop', 'ACPIs');
  }
}
