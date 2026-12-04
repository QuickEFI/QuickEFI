import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:quickefi/utils/app_paths.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/usb/usb_mapping_models.dart';
import 'package:sp_util/sp_util.dart';

/// USB 端口定制与 UTBMap.kext 的持久化。
///
/// 生成结果统一保存到应用数据区 `UTBMap/`，端口勾选写入同目录的
/// `usb_mapping.json`，重启后可恢复上次的定制内容。
class UsbMappingStore {
  const UsbMappingStore._();

  static const int _schemaVersion = 1;
  static const String _recordFileName = 'usb_mapping.json';
  static const String _kextDirName = 'UTBMap.kext';

  /// 测试用：把持久化目录重定向到临时目录。
  @visibleForTesting
  static String? debugDirectoryOverride;

  static String get directory =>
      debugDirectoryOverride ?? p.join(AppPaths.rootSync(), 'UTBMap');

  static String get recordPath => p.join(directory, _recordFileName);

  /// 应用数据区里的 UTBMap.kext。
  static String get kextPath => p.join(directory, _kextDirName);

  /// 单元测试里不读写真实应用数据目录（显式设置 override 的存储测试除外）。
  static bool get _persistenceDisabled =>
      debugDirectoryOverride == null &&
      Platform.environment['FLUTTER_TEST'] == 'true';

  /// 恢复上次勾选的端口与控制器。
  static List<UsbControllerMapping> loadControllers() {
    if (_persistenceDisabled) return const <UsbControllerMapping>[];
    final record = _readRecord();
    final raw = record?['controllers'];
    if (raw is! List) return const <UsbControllerMapping>[];
    final controllers = <UsbControllerMapping>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final ports = <UsbPortMapping>[];
      final rawPorts = item['ports'];
      if (rawPorts is List) {
        for (final port in rawPorts) {
          if (port is! Map) continue;
          final number = _asInt(port['number']);
          if (number <= 0) continue;
          final name = _asString(port['name']);
          ports.add(
            UsbPortMapping(
              number: number,
              name: name,
              type: UsbConnectorType.fromValue(_asInt(port['type'])),
              enabled: port['enabled'] == true,
              connected: name.isNotEmpty,
            ),
          );
        }
      }
      controllers.add(
        UsbControllerMapping(
          name: _asString(item['name']),
          pciId: _asString(item['pciId']),
          instanceId: _asString(item['instanceId']),
          ports: ports,
        ),
      );
    }
    return controllers;
  }

  /// 读取已应用的 UTBMap.kext；文件不存在时返回 null。
  static String? loadUtbMapPath() {
    String path = '';
    try {
      path = SpUtil.getString(Constant.utbMapPath, defValue: '')?.trim() ?? '';
    } catch (_) {
      path = '';
    }
    if (path.isEmpty) {
      path = _asString(_readRecord()?['utbMapPath']).trim();
    }
    if (path.isEmpty) return null;
    return Directory(path).existsSync() ? path : null;
  }

  /// 上次是否处于「已勾选应用」状态。
  static bool loadSelected() {
    try {
      final stored = SpUtil.getBool(
        Constant.utbMapSelected,
        defValue: null,
      );
      if (stored != null) return stored;
    } catch (_) {
      // 回落到记录文件。
    }
    return _readRecord()?['selected'] == true;
  }

  /// 只保存端口勾选，保留已应用路径与选中状态。
  static void saveControllers(List<UsbControllerMapping> controllers) {
    _writeRecord(
      controllers: controllers,
      utbMapPath: loadUtbMapPath() ?? '',
      selected: loadSelected(),
    );
  }

  /// 保存生成/应用结果（默认视为已选中）。
  static void saveApplied(
    String path, {
    List<UsbControllerMapping>? controllers,
    bool selected = true,
  }) {
    final normalized = path.trim();
    try {
      SpUtil.putString(Constant.utbMapPath, normalized);
      SpUtil.putBool(Constant.utbMapSelected, selected);
    } catch (_) {
      // 偏好存储不可用时仍写入记录文件。
    }
    _writeRecord(
      controllers: controllers ?? loadControllers(),
      utbMapPath: normalized,
      selected: selected,
    );
  }

  /// 仅更新勾选状态（保留文件与端口记录）。
  static void saveSelected(bool selected, {String? path}) {
    final currentPath =
        (path ?? loadUtbMapPath() ?? _savedPathFallback()).trim();
    try {
      SpUtil.putBool(Constant.utbMapSelected, selected);
      if (currentPath.isEmpty) {
        SpUtil.putString(Constant.utbMapPath, '');
      } else {
        SpUtil.putString(Constant.utbMapPath, currentPath);
      }
    } catch (_) {
      // 忽略持久化失败。
    }
    _writeRecord(
      controllers: loadControllers(),
      utbMapPath: currentPath,
      selected: selected,
    );
  }

  /// 清空定制记录；已生成的 kext 文件保留在应用数据区。
  static void clear() {
    try {
      SpUtil.putString(Constant.utbMapPath, '');
      SpUtil.putBool(Constant.utbMapSelected, false);
    } catch (_) {
      // 忽略。
    }
    try {
      final file = File(recordPath);
      if (!_persistenceDisabled && file.existsSync()) file.deleteSync();
    } catch (_) {
      // 忽略。
    }
  }

  /// 把生成的 UTBMap.kext 复制到应用数据区，返回应用数据区内的路径。
  static String persistKext(String sourcePath) {
    if (_persistenceDisabled) return sourcePath;
    final source = Directory(sourcePath);
    if (!source.existsSync()) return sourcePath;
    final destination = Directory(kextPath);
    if (p.equals(p.normalize(source.path), p.normalize(destination.path))) {
      return destination.path;
    }
    try {
      Directory(directory).createSync(recursive: true);
      if (destination.existsSync()) {
        destination.deleteSync(recursive: true);
      }
      _copyDirectory(source, destination);
      return destination.path;
    } catch (_) {
      return sourcePath;
    }
  }

  static void _copyDirectory(Directory source, Directory destination) {
    destination.createSync(recursive: true);
    for (final entity in source.listSync()) {
      final name = p.basename(entity.path);
      if (entity is Directory) {
        _copyDirectory(entity, Directory(p.join(destination.path, name)));
      } else if (entity is File) {
        entity.copySync(p.join(destination.path, name));
      }
    }
  }

  static Map<String, dynamic>? _readRecord() {
    if (_persistenceDisabled) return null;
    try {
      final file = File(recordPath);
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static void _writeRecord({
    required List<UsbControllerMapping> controllers,
    required String utbMapPath,
    required bool selected,
  }) {
    if (_persistenceDisabled) return;
    try {
      Directory(directory).createSync(recursive: true);
      final data = <String, dynamic>{
        'version': _schemaVersion,
        'savedAt': DateTime.now().toIso8601String(),
        'utbMapPath': utbMapPath,
        'selected': selected,
        'controllers': <Map<String, dynamic>>[
          for (final controller in controllers)
            <String, dynamic>{
              'name': controller.name,
              'pciId': controller.pciId,
              'instanceId': controller.instanceId,
              'ports': <Map<String, dynamic>>[
                for (final port in controller.ports)
                  <String, dynamic>{
                    'number': port.number,
                    'name': port.name,
                    'type': port.type.value,
                    'enabled': port.enabled,
                  },
              ],
            },
        ],
      };
      File(recordPath).writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(data),
        flush: true,
      );
    } catch (_) {
      // 持久化失败不能影响定制流程。
    }
  }

  static String _savedPathFallback() {
    return _asString(_readRecord()?['utbMapPath']).trim();
  }

  static String _asString(Object? value) => value?.toString() ?? '';

  static int _asInt(Object? value) {
    if (value is int) return value;
    return int.tryParse('${value ?? ''}') ?? 0;
  }
}
