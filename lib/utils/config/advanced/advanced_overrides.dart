import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:quickefi/utils/config/config_model.dart';

/// 列表条目的身份锚点。
///
/// 简化流程重建配置后列表长度与顺序都可能变化，按锚点找回同一条目，
/// 避免把高级修改写到别的条目上。
@immutable
class AdvancedListItemAnchor {
  const AdvancedListItemAnchor.field(this.field, this.value)
      : isPrimitive = false;

  const AdvancedListItemAnchor.primitive(this.value)
      : field = null,
        isPrimitive = true;

  final String? field;
  final Object? value;
  final bool isPrimitive;
}

/// 一次高级编辑：把用户在某条路径上的值固定下来。
class AdvancedOverrideEntry {
  AdvancedOverrideEntry({
    required List<Object> path,
    required this.value,
    List<AdvancedListItemAnchor?> anchors = const [],
    this.structural = false,
  })  : path = List<Object>.unmodifiable(path),
        anchors = List<AdvancedListItemAnchor?>.unmodifiable(
          _normalizeAnchors(path, anchors),
        );

  final List<Object> path;
  final Object? value;

  /// 与 [path] 等长，仅当对应位置是列表下标时才可能有值。
  final List<AdvancedListItemAnchor?> anchors;

  /// 是否是对整个列表的结构性修改（增删、排序）。
  final bool structural;

  String get pathKey => jsonEncode(path);

  static List<AdvancedListItemAnchor?> _normalizeAnchors(
    List<Object> path,
    List<AdvancedListItemAnchor?> anchors,
  ) {
    if (anchors.length >= path.length) {
      return anchors.sublist(0, path.length);
    }
    return [
      ...anchors,
      for (var i = anchors.length; i < path.length; i++) null,
    ];
  }
}

/// 高级编辑覆盖表。
///
/// 简化流程每次重建 [ConfigModel] 后调用 [apply]，
/// 把高级编辑器里改过的字段重新写回，保证高级修改优先。
class AdvancedOverrideStore {
  static const List<String> _identityFields = [
    'BundlePath',
    'Path',
    'pciPath',
    'key',
    'Name',
    'Identifier',
    'Address',
    'Comment',
    'value',
  ];

  final List<AdvancedOverrideEntry> _entries = [];

  List<AdvancedOverrideEntry> get entries => List.unmodifiable(_entries);

  int get length => _entries.length;

  bool get isEmpty => _entries.isEmpty;

  bool get isNotEmpty => _entries.isNotEmpty;

  void clear() => _entries.clear();

  /// 记录一次编辑。与同一路径或其后代路径冲突的旧记录会被替换。
  AdvancedOverrideEntry record({
    required List<Object> path,
    required Object? value,
    List<AdvancedListItemAnchor?> anchors = const [],
    bool structural = false,
  }) {
    final entry = AdvancedOverrideEntry(
      path: path,
      value: _clone(value),
      anchors: anchors,
      structural: structural,
    );
    _entries.removeWhere(
      (existing) =>
          existing.pathKey == entry.pathKey ||
          _isStrictPrefix(path, existing.path),
    );
    _entries.add(entry);
    return entry;
  }

  /// 简化流程修改了某些字段时，丢弃这些路径上的高级覆盖，
  /// 让“最后一次修改”生效（向导后改则向导优先，高级后改则高级优先）。
  void removeOverlappingPaths(Set<String> changedPathKeys) {
    if (changedPathKeys.isEmpty || _entries.isEmpty) return;
    final changed = <List<Object>>[];
    for (final key in changedPathKeys) {
      try {
        final decoded = jsonDecode(key);
        if (decoded is List) changed.add(List<Object>.from(decoded));
      } catch (_) {
        // 忽略无法解析的路径。
      }
    }
    if (changed.isEmpty) return;
    _entries.removeWhere(
      (entry) => changed.any((path) => _pathsOverlap(entry.path, path)),
    );
  }

  static bool _pathsOverlap(List<Object> a, List<Object> b) {
    final length = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      if (a[i].toString() != b[i].toString()) return false;
    }
    return true;
  }

  /// 把覆盖表写回新配置；模型没有变化时直接返回原对象。
  ConfigModel apply(ConfigModel model) {
    if (_entries.isEmpty) return model;
    final json = model.toJson();
    applyToJson(json);
    return ConfigModel.fromJson(json);
  }

  void applyToJson(
    Map<String, dynamic> json, {
    bool includeStructural = true,
  }) {
    for (final entry in _entries) {
      if (!includeStructural && entry.structural) continue;
      applyEntryToJson(json, entry);
    }
  }

  /// 记录编辑前先抓取列表锚点，供 [record] 使用。
  static List<AdvancedListItemAnchor?> captureAnchors(
    Map<String, dynamic> root,
    List<Object> path,
  ) {
    final anchors = List<AdvancedListItemAnchor?>.filled(path.length, null);
    Object? node = root;
    for (var i = 0; i < path.length; i++) {
      final segment = path[i];
      if (node is Map) {
        node = node[segment.toString()];
      } else if (node is List && segment is int) {
        if (segment < 0 || segment >= node.length) return anchors;
        anchors[i] = _anchorOf(node[segment]);
        node = node[segment];
      } else {
        return anchors;
      }
    }
    return anchors;
  }

  /// 按路径写回单个值；路径或锚点失效时不做任何修改。
  static bool applyEntryToJson(
    Map<String, dynamic> json,
    AdvancedOverrideEntry entry,
  ) {
    if (entry.path.isEmpty) return false;

    Object? node = json;
    for (var i = 0; i < entry.path.length - 1; i++) {
      final segment = entry.path[i];
      if (node is Map) {
        node = node[segment.toString()];
      } else if (node is List && segment is int) {
        final index = _resolveIndex(node, entry.anchors[i], segment);
        if (index == null) return false;
        node = node[index];
      } else {
        return false;
      }
      if (node == null) return false;
    }

    final last = entry.path.last;
    final value = _clone(entry.value);
    if (node is Map) {
      node[last.toString()] = value;
      return true;
    }
    if (node is List && last is int) {
      final index = _resolveIndex(
        node,
        entry.anchors[entry.path.length - 1],
        last,
      );
      if (index == null) return false;
      node[index] = value;
      return true;
    }
    return false;
  }

  static int? _resolveIndex(
    List list,
    AdvancedListItemAnchor? anchor,
    int fallback,
  ) {
    if (anchor == null) {
      return fallback >= 0 && fallback < list.length ? fallback : null;
    }
    for (var i = 0; i < list.length; i++) {
      final item = list[i];
      if (anchor.isPrimitive) {
        if (item == anchor.value) return i;
      } else if (item is Map && item[anchor.field] == anchor.value) {
        return i;
      }
    }
    return null;
  }

  static AdvancedListItemAnchor? _anchorOf(Object? item) {
    if (item is Map) {
      for (final field in _identityFields) {
        final value = item[field];
        if (value is String && value.trim().isNotEmpty) {
          return AdvancedListItemAnchor.field(field, value);
        }
      }
      return null;
    }
    if (item is String || item is num || item is bool) {
      return AdvancedListItemAnchor.primitive(item);
    }
    return null;
  }

  static bool _isStrictPrefix(List<Object> prefix, List<Object> path) {
    if (prefix.length >= path.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (prefix[i] != path[i]) return false;
    }
    return true;
  }

  static Object? _clone(Object? value) {
    if (value == null) return null;
    if (value is Map || value is List) {
      return jsonDecode(jsonEncode(value));
    }
    return value;
  }
}
