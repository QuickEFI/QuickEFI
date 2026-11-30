import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/update/runtime_asset_store.dart';

/// 读取 Kext 的 CFBundleShortVersionString，用于展示内置/已安装版本。
class KextVersionReader {
  KextVersionReader._();

  static final Map<String, String> _cache = <String, String>{};

  static Future<String> bundledVersion(String bundle) async {
    final key = 'bundled:$bundle';
    final cached = _cache[key];
    if (cached != null) return cached;

    try {
      final data = await rootBundle.load('assets/kexts/$bundle.kext.zip');
      final version = _versionFromArchive(
        ZipDecoder().decodeBytes(data.buffer.asUint8List()),
        bundle,
      );
      _cache[key] = version;
      return version;
    } catch (_) {
      _cache[key] = '';
      return '';
    }
  }

  static Future<String> installedVersion(String bundle) async {
    final installed = RuntimeAssetStore.instance.installedKexts[bundle];
    if (installed == null) return '';
    final file = File(
      p.join(RuntimeAssetStore.instance.rootPath, installed.relativePath),
    );
    if (!await file.exists()) return '';
    try {
      final version = _versionFromArchive(
        ZipDecoder().decodeBytes(await file.readAsBytes()),
        bundle,
      );
      return version.isEmpty ? installed.version : version;
    } catch (_) {
      return installed.version;
    }
  }

  static String _versionFromArchive(Archive archive, String bundle) {
    final expected = '$bundle.kext/Contents/Info.plist';
    ArchiveFile? info;
    for (final file in archive) {
      if (!file.isFile) continue;
      final name = file.name.replaceAll('\\', '/');
      if (name == expected || name.endsWith('/$expected')) {
        info = file;
        break;
      }
    }
    if (info == null) {
      // 兼容个别压缩包把 Contents/Info.plist 直接放在根目录的情况。
      for (final file in archive) {
        if (!file.isFile) continue;
        if (file.name.replaceAll('\\', '/').endsWith('Contents/Info.plist')) {
          info = file;
          break;
        }
      }
    }
    if (info == null) return '';

    final text = utf8.decode(info.content, allowMalformed: true);
    final short = RegExp(
      r'<key>CFBundleShortVersionString</key>\s*<string>([^<]+)</string>',
    ).firstMatch(text);
    if (short != null) return short.group(1)!.trim();
    final bundleVersion = RegExp(
      r'<key>CFBundleVersion</key>\s*<string>([^<]+)</string>',
    ).firstMatch(text);
    return bundleVersion?.group(1)?.trim() ?? '';
  }
}
