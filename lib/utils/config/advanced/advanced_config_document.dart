import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:quickefi/utils/config/advanced/advanced_config_labels.dart';
import 'package:quickefi/utils/config/advanced/advanced_overrides.dart';
import 'package:quickefi/utils/config/config_model.dart';

typedef AdvancedModelApplier = void Function(
  ConfigModel model, {
  bool notify,
});

/// 单条路径写回：只把用户真正改过的字段应用到当前配置，
/// 避免整份快照覆盖简化流程里刚刚做过的修改。
typedef AdvancedPathApplier = void Function(
  List<Object> path,
  Object? value,
  List<AdvancedListItemAnchor?> anchors, {
  bool structural,
});

/// 高级编辑器的可变配置树。
///
/// 编辑的对象是 [ConfigModel.toJson] 得到的结构，提交时用
/// [ConfigModel.fromJson] 还原为强类型模型，因此任何 OpenCore 字段
/// 都能被编辑，而不需要为每个字段单独写 setter。
///
/// 传入 [onPathEdited] 时按路径写回（推荐）；否则退回整份模型写回。
class AdvancedConfigDocument extends ChangeNotifier {
  AdvancedConfigDocument({
    required ConfigModel source,
    this.onApply,
    this.onPathEdited,
  }) : _json = _clone(source.toJson());

  final AdvancedModelApplier? onApply;
  final AdvancedPathApplier? onPathEdited;

  final Map<String, dynamic> _json;
  final List<_PendingPathEdit> _pendingPathEdits = [];
  Timer? _applyTimer;
  String? _error;
  bool _dirty = false;

  Map<String, dynamic> get root => _json;
  String? get error => _error;
  bool get dirty => _dirty;

  Object? valueAt(List<Object> path) => _nodeAt(path);

  void setValue(List<Object> path, Object? value) {
    if (path.isEmpty) return;
    final anchors = _captureAnchors(path);
    final parent = _nodeAt(path.sublist(0, path.length - 1));
    final last = path.last;
    if (parent is Map<String, dynamic>) {
      parent[last.toString()] = value;
    } else if (parent is List && last is int) {
      if (last < 0 || last >= parent.length) return;
      parent[last] = value;
    } else {
      return;
    }
    _dirty = true;
    _markPathEdited(path, value, anchors);
    _scheduleApply();
  }

  void setValueNow(List<Object> path, Object? value) {
    if (path.isEmpty) return;
    final anchors = _captureAnchors(path);
    final parent = _nodeAt(path.sublist(0, path.length - 1));
    final last = path.last;
    if (parent is Map<String, dynamic>) {
      parent[last.toString()] = value;
    } else if (parent is List && last is int) {
      if (last < 0 || last >= parent.length) return;
      parent[last] = value;
    } else {
      return;
    }
    _dirty = true;
    _markPathEdited(path, value, anchors);
    applyNow();
  }

  void addItem(
    List<Object> listPath, {
    String listKey = '',
    String parentKey = '',
  }) {
    final list = _nodeAt(listPath);
    if (list is! List) return;

    final template = _templateFor(listPath, listKey, parentKey, list);
    list.add(template);
    _dirty = true;
    _markPathEdited(listPath, list, const [], structural: true);
    applyNow();
  }

  /// 以预设内容追加列表项（快速添加 ACPI / 设备属性等）。
  void addItemValue(List<Object> listPath, Map<String, dynamic> value) {
    final list = _nodeAt(listPath);
    if (list is! List) return;
    list.add(_clone(value));
    _dirty = true;
    _markPathEdited(listPath, list, const [], structural: true);
    applyNow();
  }

  /// 在 map 中新增一个键（例如 NVRAM 的 GUID 分组）。
  void addMapKey(
    List<Object> mapPath,
    String key,
    Map<String, dynamic> value,
  ) {
    final map = _nodeAt(mapPath);
    final name = key.trim();
    if (map is! Map<String, dynamic> || name.isEmpty || map.containsKey(name)) {
      return;
    }
    map[name] = _clone(value);
    _dirty = true;
    _markPathEdited(mapPath, map, const [], structural: true);
    applyNow();
  }

  void addPrimitive(List<Object> listPath, Object? value) {
    final list = _nodeAt(listPath);
    if (list is! List) return;
    list.add(value);
    _dirty = true;
    _markPathEdited(listPath, list, const [], structural: true);
    applyNow();
  }

  void removeItem(List<Object> listPath, int index) {
    final list = _nodeAt(listPath);
    if (list is! List || index < 0 || index >= list.length) return;
    list.removeAt(index);
    _dirty = true;
    _markPathEdited(listPath, list, const [], structural: true);
    applyNow();
  }

  void moveItem(List<Object> listPath, int index, int delta) {
    final list = _nodeAt(listPath);
    if (list is! List) return;
    final target = index + delta;
    if (index < 0 || index >= list.length) return;
    if (target < 0 || target >= list.length) return;
    final item = list.removeAt(index);
    list.insert(target, item);
    _dirty = true;
    _markPathEdited(listPath, list, const [], structural: true);
    applyNow();
  }

  /// 立即提交待处理的文本修改（用于切换模式、生成 EFI 前）。
  void flush() {
    _applyTimer?.cancel();
    if (_dirty) _apply();
  }

  void applyNow() {
    _applyTimer?.cancel();
    _apply(notify: true);
  }

  void _scheduleApply() {
    _applyTimer?.cancel();
    _applyTimer = Timer(const Duration(milliseconds: 450), _apply);
  }

  /// 记录编辑前的列表锚点；未启用路径写回时不需要。
  List<AdvancedListItemAnchor?> _captureAnchors(List<Object> path) {
    if (onPathEdited == null) return const [];
    return AdvancedOverrideStore.captureAnchors(_json, path);
  }

  void _markPathEdited(
    List<Object> path,
    Object? value,
    List<AdvancedListItemAnchor?> anchors, {
    bool structural = false,
  }) {
    if (onPathEdited == null) return;
    final key = jsonEncode(path);
    final index = _pendingPathEdits.indexWhere((edit) => edit.pathKey == key);
    if (index >= 0) {
      // 同一路径的连续输入合并为一次写回，保留最早的锚点。
      _pendingPathEdits[index] = _PendingPathEdit(
        _pendingPathEdits[index].path,
        value,
        _pendingPathEdits[index].anchors,
        structural: structural || _pendingPathEdits[index].structural,
      );
      return;
    }
    _pendingPathEdits.add(
      _PendingPathEdit(path, value, anchors, structural: structural),
    );
  }

  void _apply({bool notify = false}) {
    if (!_dirty) return;
    final hadError = _error != null;
    try {
      final model = ConfigModel.fromJson(_clone(_json));
      if (onPathEdited == null) {
        onApply?.call(model, notify: notify);
      } else {
        final edits = List<_PendingPathEdit>.from(_pendingPathEdits);
        _pendingPathEdits.clear();
        for (final edit in edits) {
          onPathEdited!(
            edit.path,
            edit.value,
            edit.anchors,
            structural: edit.structural,
          );
        }
      }
      _error = null;
      _dirty = false;
    } catch (error) {
      _error = '有字段格式无效，尚未写入配置：$error';
    }
    if (notify || hadError || _error != null) {
      notifyListeners();
    }
  }

  Object? _nodeAt(List<Object> path) {
    Object? node = _json;
    for (final segment in path) {
      if (node is Map) {
        node = node[segment.toString()];
      } else if (node is List && segment is int) {
        if (segment < 0 || segment >= node.length) return null;
        node = node[segment];
      } else {
        return null;
      }
    }
    return node;
  }

  Map<String, dynamic> _templateFor(
    List<Object> listPath,
    String listKey,
    String parentKey,
    List<dynamic> list,
  ) {
    if (listPath.isNotEmpty && listPath.first == 'nvram') {
      if (parentKey == 'addList') {
        return <String, dynamic>{
          'key': '',
          'dataType': 'string',
          'value': '',
          'comment': '',
        };
      }
      if (parentKey == 'deleteList') {
        return <String, dynamic>{'value': ''};
      }
    }

    final explicit = advancedItemTemplate(listKey);
    if (explicit.isNotEmpty) return explicit;

    for (final item in list) {
      if (item is Map) {
        return advancedItemTemplateFromExisting(
          Map<String, dynamic>.from(item),
          listKey,
        );
      }
    }
    return <String, dynamic>{};
  }

  static Map<String, dynamic> _clone(Map<String, dynamic> source) {
    return jsonDecode(jsonEncode(source)) as Map<String, dynamic>;
  }

  @override
  void dispose() {
    if (_applyTimer?.isActive ?? false) {
      _applyTimer!.cancel();
      _apply();
    }
    _applyTimer = null;
    super.dispose();
  }
}

class _PendingPathEdit {
  const _PendingPathEdit(
    this.path,
    this.value,
    this.anchors, {
    this.structural = false,
  });

  final List<Object> path;
  final Object? value;
  final List<AdvancedListItemAnchor?> anchors;
  final bool structural;

  String get pathKey => jsonEncode(path);
}
