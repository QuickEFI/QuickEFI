import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:quickefi/utils/asset_util.dart';
import 'package:quickefi/utils/config/catalogs/efi_drivers/efi_drivers.dart';
import 'package:quickefi/utils/config/presets/platform_profiles/platform_code_registry.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/docs/docs_catalog.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis_models.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_support_resolver.dart';
import 'package:quickefi/utils/hardware/hardware_info.dart';
import 'package:quickefi/utils/mcp/mcp_models.dart';
import 'package:sp_util/sp_util.dart';

/// 本地 MCP 服务暴露的工具集：全部只读，不写文件、不改系统设置。
class McpToolRegistry {
  McpToolRegistry._();

  static const Map<String, dynamic> _noArgsSchema = <String, dynamic>{
    'type': 'object',
    'properties': <String, dynamic>{},
    'additionalProperties': false,
  };

  static const Map<String, dynamic> _hardwareSchema = <String, dynamic>{
    'type': 'object',
    'properties': <String, dynamic>{
      'section': <String, dynamic>{
        'type': 'string',
        'description': '硬件分区；默认 all。',
        'enum': <String>[
          'all',
          'system',
          'bios',
          'cpu',
          'motherboard',
          'memory',
          'gpu',
          'audio',
          'network',
          'storage',
          'usb',
          'monitor',
        ],
        'default': 'all',
      },
      'refresh': <String, dynamic>{
        'type': 'boolean',
        'description': '是否重新采集本机硬件（仅 Windows 可用，其他平台读取缓存）。',
        'default': false,
      },
    },
    'additionalProperties': false,
  };

  static final List<McpTool> _tools = <McpTool>[
    McpTool(
      name: 'get_app_info',
      title: '应用信息',
      description: '读取 QuickEFI 版本、OpenCore 版本、当前操作系统与可用工具列表。',
      inputSchema: _noArgsSchema,
      handler: _appInfo,
    ),
    McpTool(
      name: 'get_hardware_info',
      title: '本机硬件信息',
      description: '读取 QuickEFI 已采集的本机硬件报告（CPU、主板、内存、显卡、声卡、网卡、磁盘、USB、显示器、BIOS）。'
          '可指定 section 只取其中一个分区。',
      inputSchema: _hardwareSchema,
      handler: _hardwareInfo,
    ),
    McpTool(
      name: 'get_hardware_compatibility',
      title: 'macOS 硬件兼容性',
      description: '基于当前硬件报告给出 CPU、显卡、音频、网络与存储的 macOS 兼容性结论。',
      inputSchema: _noArgsSchema,
      handler: _hardwareCompatibility,
    ),
    McpTool(
      name: 'get_platform_catalog',
      title: '平台目录',
      description: '列出 QuickEFI 支持的 CPU 类型、平台类型与平台代号（用于设置向导选型）。',
      inputSchema: _noArgsSchema,
      handler: _platformCatalog,
    ),
    McpTool(
      name: 'list_efi_drivers',
      title: 'EFI 驱动目录',
      description: '列出内置 OpenCore EFI 驱动目录，可按 category 过滤。',
      inputSchema: const <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'category': <String, dynamic>{
            'type': 'string',
            'description': '可选的分类过滤，例如 audio、network、filesystem。',
          },
        },
        'additionalProperties': false,
      },
      handler: _listEfiDrivers,
    ),
    McpTool(
      name: 'search_docs',
      title: '搜索内置文档',
      description: '在 QuickEFI 内置使用文档（向导、SSDT、USB、EDID、生成引导、OCLP 等）中做关键词搜索，'
          '返回文档 id、命中行号与片段。不传 query 时返回全部文档清单。',
      inputSchema: const <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'query': <String, dynamic>{
            'type': 'string',
            'description': '关键词；为空时返回文档清单。',
          },
          'limit': <String, dynamic>{
            'type': 'integer',
            'description': '最多返回的文档条数，1–10，默认 5。',
            'minimum': 1,
            'maximum': 10,
            'default': 5,
          },
        },
        'additionalProperties': false,
      },
      handler: _searchDocs,
    ),
    McpTool(
      name: 'read_doc',
      title: '读取内置文档',
      description: '按文档 id 读取完整 Markdown 内容；文档 id 可通过 search_docs 获取。',
      inputSchema: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'doc': <String, dynamic>{
            'type': 'string',
            'description': '文档 id，例如 guide/wizard。',
            'enum': <String>[
              for (final entry in [...guideDocs, ...referenceDocs]) entry.key,
            ],
          },
        },
        'required': <String>['doc'],
        'additionalProperties': false,
      },
      handler: _readDoc,
    ),
  ];

  static List<McpTool> get tools => List<McpTool>.unmodifiable(_tools);

  static McpTool? find(String name) {
    for (final tool in _tools) {
      if (tool.name == name) return tool;
    }
    return null;
  }

  static String _encode(Object? value) =>
      const JsonEncoder.withIndent('  ').convert(value);

  static String _setting(String key, {String fallback = ''}) {
    try {
      return SpUtil.getString(key, defValue: fallback) ?? fallback;
    } catch (_) {
      return fallback;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // 工具实现
  // ─────────────────────────────────────────────────────────────────────────

  static Future<McpToolResult> _appInfo(Map<String, dynamic> arguments) async {
    final version = _setting(Constant.appVersionKey);
    final openCoreVersion = _setting(Constant.openCoreVersionKey);
    return McpToolResult(
      _encode(<String, dynamic>{
        'name': Constant.appName,
        'version': version,
        'openCoreVersion': openCoreVersion,
        'operatingSystem': Platform.operatingSystem,
        'operatingSystemVersion': Platform.operatingSystemVersion,
        'tools': <String>[for (final tool in _tools) tool.name],
      }),
    );
  }

  static Future<McpToolResult> _hardwareInfo(
    Map<String, dynamic> arguments,
  ) async {
    final section =
        (arguments['section'] as String?)?.trim().toLowerCase() ?? 'all';
    final refresh = arguments['refresh'] == true;
    try {
      final raw = await _loadHardware(refresh: refresh);
      if (raw == null || raw.isEmpty) {
        return McpToolResult.failed(
          '尚未采集硬件信息。请先在「硬件信息」页扫描本机硬件，'
          '或在 Windows 上使用 refresh=true 重新采集。',
        );
      }
      final key = _hardwareSections[section];
      if (section != 'all' && !_hardwareSections.containsKey(section)) {
        return McpToolResult.failed(
          '未知分区：$section。可用分区：${_hardwareSections.keys.join('、')}',
        );
      }
      if (key == null) return McpToolResult(_encode(raw));
      final value = raw[key];
      if (value == null) {
        return McpToolResult.failed('硬件报告中没有「$section」分区。');
      }
      return McpToolResult(_encode(<String, dynamic>{key: value}));
    } catch (error) {
      return McpToolResult.failed('读取硬件信息失败：$error');
    }
  }

  static Future<McpToolResult> _hardwareCompatibility(
    Map<String, dynamic> arguments,
  ) async {
    try {
      final raw = await _loadHardware();
      if (raw == null || raw.isEmpty) {
        return McpToolResult.failed(
          '尚未采集硬件信息，无法给出兼容性结论。请先在「硬件信息」页扫描本机硬件。',
        );
      }
      final snapshot = HardwareSupportResolver.resolveHardwareSupport(raw);
      return McpToolResult(
        _encode(<String, dynamic>{
          'cpu': _note(snapshot.cpu),
          'gpu': _note(snapshot.gpu),
          'audio': _note(snapshot.audio),
          'network': _note(snapshot.network),
          'storage': _note(snapshot.storage),
          'disk': _note(snapshot.disk),
          'sd': _note(snapshot.sd),
        }),
      );
    } catch (error) {
      return McpToolResult.failed('生成兼容性结论失败：$error');
    }
  }

  static Future<McpToolResult> _platformCatalog(
    Map<String, dynamic> arguments,
  ) async {
    final platforms = <String, dynamic>{};
    PlatformCodeRegistry.codesByPlatform.forEach((cpuType, byPlatform) {
      platforms[cpuType.name] = <String, dynamic>{
        for (final entry in byPlatform.entries) entry.key.name: entry.value,
      };
    });
    return McpToolResult(_encode(<String, dynamic>{'platforms': platforms}));
  }

  static Future<McpToolResult> _listEfiDrivers(
    Map<String, dynamic> arguments,
  ) async {
    final category =
        (arguments['category'] as String?)?.trim().toLowerCase() ?? '';
    try {
      final drivers = await EfiDriverCatalogLoader.load();
      final filtered = category.isEmpty
          ? drivers
          : drivers
              .where(
                  (driver) => driver.category.toLowerCase().contains(category))
              .toList();
      if (filtered.isEmpty) {
        return McpToolResult.failed(
          category.isEmpty ? '内置 EFI 驱动目录为空。' : '没有匹配「$category」的 EFI 驱动。',
        );
      }
      return McpToolResult(
        _encode(<String, dynamic>{
          'count': filtered.length,
          'drivers': <Map<String, dynamic>>[
            for (final driver in filtered)
              <String, dynamic>{
                'id': driver.id,
                'title': driver.title,
                'path': driver.path,
                'category': driver.category,
                'description': driver.description,
                'tip': driver.tip,
              },
          ],
        }),
      );
    } catch (error) {
      return McpToolResult.failed('读取 EFI 驱动目录失败：$error');
    }
  }

  static Future<McpToolResult> _searchDocs(
    Map<String, dynamic> arguments,
  ) async {
    final query = (arguments['query'] as String?)?.trim() ?? '';
    final rawLimit = arguments['limit'];
    final limit = rawLimit is num ? rawLimit.toInt().clamp(1, 10).toInt() : 5;
    final entries = <AppDocEntry>[...guideDocs, ...referenceDocs];

    if (query.isEmpty) {
      return McpToolResult(
        _encode(<String, dynamic>{
          'docs': <Map<String, dynamic>>[
            for (final entry in entries)
              <String, dynamic>{'doc': entry.key, 'title': entry.title},
          ],
        }),
      );
    }

    final needle = query.toLowerCase();
    final results = <Map<String, dynamic>>[];
    for (final entry in entries) {
      final raw = await AssetUtils.loadAssetAsString(entry.asset);
      final lines = prepareDocMarkdown(raw).split('\n');
      var matches = 0;
      final hitLines = <int>[];
      for (var index = 0; index < lines.length; index++) {
        if (!lines[index].toLowerCase().contains(needle)) continue;
        matches++;
        if (hitLines.length < 3) hitLines.add(index + 1);
      }
      if (matches == 0) continue;
      final first = hitLines.first - 1;
      final start = math.max(0, first - 1);
      final end = math.min(lines.length, first + 3);
      results.add(<String, dynamic>{
        'doc': entry.key,
        'title': entry.title,
        'matches': matches,
        'lines': hitLines,
        'snippet': lines.sublist(start, end).join('\n'),
      });
    }

    results.sort((left, right) {
      final compare =
          (right['matches'] as int).compareTo(left['matches'] as int);
      if (compare != 0) return compare;
      return (left['doc'] as String).compareTo(right['doc'] as String);
    });

    final limited = results.take(limit).toList();
    return McpToolResult(
      _encode(<String, dynamic>{
        'query': query,
        'total': results.length,
        'results': limited,
        if (limited.isEmpty) 'message': '未找到匹配内容；可先不传 query 查看文档清单。',
      }),
    );
  }

  static Future<McpToolResult> _readDoc(Map<String, dynamic> arguments) async {
    final doc = (arguments['doc'] as String?)?.trim() ?? '';
    final entry = appDocIndex[doc];
    if (entry == null) {
      return McpToolResult.failed(
        '未知文档 id：$doc。可用 id：${appDocIndex.keys.join('、')}',
      );
    }
    try {
      final raw = await AssetUtils.loadAssetAsString(entry.asset);
      var text = prepareDocMarkdown(raw);
      const maxChars = 24000;
      if (text.length > maxChars) {
        text = '${text.substring(0, maxChars)}\n\n'
            '（内容过长已截断，原始长度 ${text.length} 字符）';
      }
      return McpToolResult(text);
    } catch (error) {
      return McpToolResult.failed('读取文档失败：$error');
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // 辅助
  // ─────────────────────────────────────────────────────────────────────────

  static const Map<String, String?> _hardwareSections = <String, String?>{
    'all': null,
    'system': 'System',
    'bios': 'BIOS',
    'cpu': 'CPU',
    'motherboard': 'Motherboard',
    'memory': 'Memory',
    'gpu': 'GPU',
    'audio': 'Audio',
    'network': 'Network',
    'storage': 'Disk',
    'usb': 'USB Controllers',
    'monitor': 'Monitor',
  };

  static Future<Map<String, dynamic>?> _loadHardware({
    bool refresh = false,
  }) async {
    if (!refresh) {
      final current = HardwareInfo.rawInfo;
      if (current != null) return current;
      if (await HardwareInfo.loadCachedInfo('mcp')) {
        return HardwareInfo.rawInfo;
      }
    }
    if (!Platform.isWindows) return HardwareInfo.rawInfo;
    await HardwareInfo.initWindowsInfo(
      taskId: 'mcp',
      requiredValues: <WindowsSystemInfoType>[WindowsSystemInfoType.ALL],
      simple: false,
    );
    return HardwareInfo.rawInfo;
  }

  static Map<String, dynamic> _note(CompatibilityNote? note) {
    if (note == null) {
      return <String, dynamic>{'level': 'unknown', 'text': ''};
    }
    return <String, dynamic>{
      'level': note.level.name,
      'text': note.text,
      'detail': note.detailText,
    };
  }
}
