import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:rapidefi/utils/config/advanced/advanced_config_labels.dart';
import 'package:rapidefi/utils/config/config_model.dart';

typedef AdvancedModelApplier = void Function(
  ConfigModel model, {
  bool notify,
});

/// 高级编辑器的可变配置树。
///
/// 编辑的对象是 [ConfigModel.toJson] 得到的结构，提交时用
/// [ConfigModel.fromJson] 还原为强类型模型，因此任何 OpenCore 字段
/// 都能被编辑，而不需要为每个字段单独写 setter。
class AdvancedConfigDocument extends ChangeNotifier {
  AdvancedConfigDocument({
    required ConfigModel source,
    required this.onApply,
  }) : _json = _clone(source.toJson());

  final AdvancedModelApplier onApply;

  final Map<String, dynamic> _json;
  Timer? _applyTimer;
  String? _error;
  bool _dirty = false;

  Map<String, dynamic> get root => _json;
  String? get error => _error;
  bool get dirty => _dirty;

  Object? valueAt(List<Object> path) => _nodeAt(path);

  void setValue(List<Object> path, Object? value) {
    if (path.isEmpty) return;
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
    _scheduleApply();
  }

  void setValueNow(List<Object> path, Object? value) {
    if (path.isEmpty) return;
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
    applyNow();
  }

  void addPrimitive(List<Object> listPath, Object? value) {
    final list = _nodeAt(listPath);
    if (list is! List) return;
    list.add(value);
    _dirty = true;
    applyNow();
  }

  void removeItem(List<Object> listPath, int index) {
    final list = _nodeAt(listPath);
    if (list is! List || index < 0 || index >= list.length) return;
    list.removeAt(index);
    _dirty = true;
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

  void _apply({bool notify = false}) {
    if (!_dirty) return;
    final hadError = _error != null;
    try {
      final model = ConfigModel.fromJson(_clone(_json));
      onApply(model, notify: notify);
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
