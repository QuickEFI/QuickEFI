import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart' as plugin;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:quickefi/utils/log/log.dart';

export 'package:desktop_drop/desktop_drop.dart'
    show
        DropDoneDetails,
        DropEventDetails,
        DropItem,
        DropItemDirectory,
        DropItemFile,
        OnDragCallback,
        OnDragDoneCallback;

/// 文件拖放目标。
///
/// Windows 版以管理员权限启动时，资源管理器（中完整性）无法通过 OLE 把文件
/// 拖进提权窗口（UIPI 拦截，desktop_drop 的 IDropTarget 收不到事件）。
/// 这里改用运行器里的 WM_DROPFILES 桥接：原生侧放行消息后把路径与落点传给
/// Dart，再按落点分发给对应的 DropTarget。其它平台仍使用 desktop_drop。
class DropTarget extends StatefulWidget {
  const DropTarget({
    super.key,
    required this.child,
    this.onDragEntered,
    this.onDragExited,
    this.onDragDone,
    this.onDragUpdated,
    this.enable = true,
  });

  final Widget child;
  final plugin.OnDragCallback<plugin.DropEventDetails>? onDragEntered;
  final plugin.OnDragCallback<plugin.DropEventDetails>? onDragExited;
  final plugin.OnDragCallback<plugin.DropEventDetails>? onDragUpdated;
  final plugin.OnDragDoneCallback? onDragDone;

  /// 是否接收拖放；与 desktop_drop 的含义一致。
  final bool enable;

  @override
  State<DropTarget> createState() => _DropTargetState();
}

class _DropTargetState extends State<DropTarget> {
  static const MethodChannel _channel = MethodChannel('quickefi/drop');
  static final List<_DropTargetState> _targets = <_DropTargetState>[];
  static bool _listening = false;

  static bool get _useNativeDrop => Platform.isWindows;

  @override
  void initState() {
    super.initState();
    if (_useNativeDrop) {
      _targets.add(this);
      _ensureListening();
    }
  }

  @override
  void dispose() {
    _targets.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_useNativeDrop) {
      return plugin.DropTarget(
        onDragEntered: widget.onDragEntered,
        onDragExited: widget.onDragExited,
        onDragUpdated: widget.onDragUpdated,
        onDragDone: widget.onDragDone,
        enable: widget.enable,
        child: widget.child,
      );
    }
    return widget.child;
  }

  static void _ensureListening() {
    if (_listening) return;
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'drop') return null;
      final arguments = call.arguments;
      if (arguments is! Map) return null;
      final rawFiles = arguments['files'];
      final paths = rawFiles is List
          ? rawFiles.whereType<String>().toList(growable: false)
          : const <String>[];
      if (paths.isEmpty) {
        final error = arguments['error'];
        if (error != null) {
          Log.warning('拖入文件解析失败: $error');
        }
        return null;
      }
      final x = (arguments['x'] as num?)?.toDouble() ?? 0;
      final y = (arguments['y'] as num?)?.toDouble() ?? 0;
      _dispatch(paths, Offset(x, y));
      return null;
    });
  }

  /// 原生落点是 Flutter 视图内的逻辑坐标，按落点分发给命中的拖放区域。
  static void _dispatch(List<String> paths, Offset viewPosition) {
    final preview = paths.length > 3
        ? '${paths.take(3).join('、')} 等 ${paths.length} 个'
        : paths.join('、');
    Log('拖入文件: $preview');

    final items = paths
        .map<plugin.DropItem>(plugin.DropItemFile.new)
        .toList(growable: false);
    for (final target in List<_DropTargetState>.of(_targets)) {
      if (!target.mounted || !target.widget.enable) continue;
      // 非当前分支（Offstage）或已覆盖的页面不接收。
      if (!TickerMode.valuesOf(target.context).enabled) continue;
      final renderObject = target.context.findRenderObject();
      if (renderObject is! RenderBox || !renderObject.attached) continue;
      final localPosition = renderObject.globalToLocal(viewPosition);
      if (!renderObject.paintBounds.contains(localPosition)) continue;
      target.widget.onDragDone?.call(
        plugin.DropDoneDetails(
          files: items,
          localPosition: localPosition,
          globalPosition: viewPosition,
        ),
      );
    }
  }
}
