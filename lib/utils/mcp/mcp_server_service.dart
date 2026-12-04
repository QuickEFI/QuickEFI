import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/log/log.dart';
import 'package:quickefi/utils/mcp/mcp_config.dart';
import 'package:quickefi/utils/mcp/mcp_models.dart';
import 'package:quickefi/utils/mcp/mcp_tool_registry.dart';
import 'package:sp_util/sp_util.dart';
import 'package:uuid/uuid.dart';

/// 本地 MCP 服务状态。
enum McpServerStatus { stopped, starting, running, error }

/// 内嵌在 QuickEFI 里的 MCP 服务。
///
/// 采用 MCP Streamable HTTP（JSON-RPC 2.0），只监听 127.0.0.1，
/// 对外提供的工具全部只读；开启状态与端口保存在偏好设置里。
class McpServerService extends ChangeNotifier {
  McpServerService._();

  static final McpServerService instance = McpServerService._();

  /// 服务端支持的最新协议版本；客户端版本不在列表内时回落到它。
  static const String protocolVersion = '2025-06-18';

  static const List<String> supportedProtocolVersions = <String>[
    '2025-06-18',
    '2025-03-26',
  ];

  static const String _sessionHeader = 'Mcp-Session-Id';
  static const int _maxBodyBytes = 4 * 1024 * 1024;
  static const int _maxSessions = 8;

  HttpServer? _server;
  McpServerStatus _status = McpServerStatus.stopped;
  String? _lastError;
  DateTime? _startedAt;
  int _requestCount = 0;
  int _generation = 0;
  bool _disposed = false;
  final List<String> _sessions = <String>[];

  McpServerStatus get status => _status;

  String? get lastError => _lastError;

  DateTime? get startedAt => _startedAt;

  int get requestCount => _requestCount;

  bool get isRunning => _status == McpServerStatus.running;

  /// 是否在启动时自动开启（持久化）。
  bool get enabled {
    try {
      return SpUtil.getBool(Constant.mcpServerEnabled, defValue: false) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// 配置端口（持久化）。
  int get port {
    try {
      final value = SpUtil.getInt(
            Constant.mcpServerPort,
            defValue: McpConfig.defaultPort,
          ) ??
          McpConfig.defaultPort;
      return value.clamp(McpConfig.minPort, McpConfig.maxPort).toInt();
    } catch (_) {
      return McpConfig.defaultPort;
    }
  }

  String get endpoint => McpConfig.endpointFor(port);

  /// 可直接粘贴到支持 HTTP MCP 的客户端配置里。
  String get clientConfigJson {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(<String, dynamic>{
      'mcpServers': <String, dynamic>{
        'quickefi': <String, dynamic>{
          'type': 'http',
          'url': endpoint,
        },
      },
    });
  }

  /// 启动时按上次保存的开关恢复；未开启或失败都不影响 App 启动。
  Future<void> restore() async {
    if (!enabled) return;
    await start();
  }

  Future<void> setEnabled(bool value) async {
    try {
      SpUtil.putBool(Constant.mcpServerEnabled, value);
    } catch (_) {
      // 偏好存储不可用时仍然允许本次会话启动服务。
    }
    _notify();
    if (value) {
      await start();
    } else {
      await stop();
    }
  }

  Future<void> setPort(int value) async {
    final next = value.clamp(McpConfig.minPort, McpConfig.maxPort).toInt();
    try {
      SpUtil.putInt(Constant.mcpServerPort, next);
    } catch (_) {
      // 忽略持久化失败。
    }
    if (isRunning || _status == McpServerStatus.starting) {
      await restart();
    } else if (enabled) {
      await start();
    } else {
      _notify();
    }
  }

  Future<void> restart() async {
    await stop();
    await start();
  }

  Future<void> start() async {
    if (_status == McpServerStatus.running ||
        _status == McpServerStatus.starting) {
      return;
    }
    // 启停可能交错（例如连续点击开关）：用代号丢弃过期的启动结果。
    final generation = ++_generation;
    _status = McpServerStatus.starting;
    _lastError = null;
    _notify();

    try {
      final server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        port,
        shared: false,
      );
      if (generation != _generation) {
        await server.close(force: true);
        return;
      }
      server.autoCompress = true;
      _server = server;
      _startedAt = DateTime.now();
      _requestCount = 0;
      server.listen(
        (request) => unawaited(_handleRequest(request)),
        onError: (Object error) {
          _lastError = '$error';
          _status = McpServerStatus.error;
          _notify();
        },
        cancelOnError: false,
      );
      _status = McpServerStatus.running;
      _notify();
      Log('MCP 服务已启动：$endpoint', channel: 'mcp');
    } catch (error) {
      if (generation != _generation) return;
      _server = null;
      _startedAt = null;
      _status = McpServerStatus.error;
      _lastError = '$error';
      _notify();
      Log('MCP 服务启动失败：$error', channel: 'mcp', level: LogLevel.error);
    }
  }

  Future<void> stop() async {
    _generation++;
    final server = _server;
    _server = null;
    _startedAt = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {
        // 关闭阶段的错误无需上报。
      }
    }
    _status = McpServerStatus.stopped;
    _lastError = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    final server = _server;
    _server = null;
    if (server != null) {
      unawaited(server.close(force: true));
    }
    super.dispose();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  String get _version {
    try {
      final value = SpUtil.getString(Constant.appVersionKey, defValue: '');
      if (value != null && value.isNotEmpty) return value;
    } catch (_) {
      // 忽略。
    }
    return '0.0.0';
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HTTP 层
  // ─────────────────────────────────────────────────────────────────────────

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    try {
      // 拒绝浏览器来源，避免网页通过 DNS rebinding / 跨域读取本机数据。
      final origin = request.headers.value('origin');
      if (origin != null && origin.isNotEmpty) {
        await _writeJson(
          response,
          HttpStatus.forbidden,
          _rpcError(null, -32000, 'Browser origins are not allowed.'),
        );
        return;
      }

      if (request.method == 'GET' && request.uri.path == '/') {
        await _writeJson(response, HttpStatus.ok, _describeServer());
        return;
      }

      if (request.uri.path != McpConfig.rpcPath) {
        await _writeJson(response, HttpStatus.notFound, <String, dynamic>{
          'error': 'Not found',
        });
        return;
      }

      switch (request.method) {
        case 'POST':
          await _handlePost(request);
          return;
        case 'GET':
          response.headers.set(HttpHeaders.allowHeader, 'POST, DELETE');
          await _writeJson(
            response,
            HttpStatus.methodNotAllowed,
            _rpcError(
              null,
              -32000,
              'This server does not offer a standalone SSE stream.',
            ),
          );
          return;
        case 'DELETE':
          response.statusCode = HttpStatus.ok;
          response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
          await response.close();
          return;
        case 'OPTIONS':
          response.headers.set(
            HttpHeaders.allowHeader,
            'POST, GET, DELETE, OPTIONS',
          );
          response.statusCode = HttpStatus.noContent;
          await response.close();
          return;
        default:
          response.headers.set(HttpHeaders.allowHeader, 'POST, DELETE');
          await _writeJson(
            response,
            HttpStatus.methodNotAllowed,
            _rpcError(null, -32000, 'Method not allowed.'),
          );
          return;
      }
    } catch (error) {
      try {
        await _writeJson(
          response,
          HttpStatus.internalServerError,
          _rpcError(null, -32603, 'Internal error: $error'),
        );
      } catch (_) {
        // 响应已关闭时忽略。
      }
    }
  }

  Future<void> _handlePost(HttpRequest request) async {
    final response = request.response;
    final declaredLength = request.contentLength;
    if (declaredLength > _maxBodyBytes) {
      await _writeJson(
        response,
        HttpStatus.requestEntityTooLarge,
        _rpcError(null, -32600, 'Request body too large.'),
      );
      return;
    }

    String body;
    try {
      body = await utf8.decoder.bind(request).join();
    } catch (error) {
      await _writeJson(
        response,
        HttpStatus.badRequest,
        _rpcError(null, -32700, 'Cannot read request body: $error'),
      );
      return;
    }

    if (body.length > _maxBodyBytes) {
      await _writeJson(
        response,
        HttpStatus.requestEntityTooLarge,
        _rpcError(null, -32600, 'Request body too large.'),
      );
      return;
    }

    if (body.trim().isEmpty) {
      await _writeJson(
        response,
        HttpStatus.badRequest,
        _rpcError(null, -32700, 'Parse error: empty body.'),
      );
      return;
    }

    Object? payload;
    try {
      payload = jsonDecode(body);
    } catch (error) {
      await _writeJson(
        response,
        HttpStatus.badRequest,
        _rpcError(null, -32700, 'Parse error: $error'),
      );
      return;
    }

    _requestCount++;
    final incomingSession = request.headers.value(_sessionHeader);
    final outcome = await _dispatch(payload, sessionId: incomingSession);
    if (outcome.sessionId != null) {
      response.headers.set(_sessionHeader, outcome.sessionId!);
    }
    if (outcome.body == null) {
      response.statusCode = HttpStatus.accepted;
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      await response.close();
      return;
    }
    await _writeJson(response, HttpStatus.ok, outcome.body);
  }

  Future<void> _writeJson(
    HttpResponse response,
    int statusCode,
    Object? body,
  ) async {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
    if (body != null) {
      response.write(jsonEncode(body));
    }
    await response.close();
  }

  Map<String, dynamic> _describeServer() => <String, dynamic>{
        'name': 'QuickEFI',
        'version': _version,
        'protocolVersion': protocolVersion,
        'endpoint': endpoint,
        'tools': <String>[for (final tool in McpToolRegistry.tools) tool.name],
      };

  // ─────────────────────────────────────────────────────────────────────────
  // JSON-RPC 层
  // ─────────────────────────────────────────────────────────────────────────

  Future<_RpcOutcome> _dispatch(Object? payload, {String? sessionId}) async {
    if (payload is List) {
      if (payload.isEmpty) {
        return _RpcOutcome(_rpcError(null, -32600, 'Invalid Request'));
      }
      final responses = <Map<String, dynamic>>[];
      String? nextSession = sessionId;
      for (final item in payload) {
        if (item is Map<String, dynamic>) {
          final outcome = await _dispatchMessage(item, sessionId: sessionId);
          final body = outcome.body;
          if (body is Map<String, dynamic>) responses.add(body);
          if (outcome.sessionId != null) nextSession = outcome.sessionId;
        } else {
          responses.add(_rpcError(null, -32600, 'Invalid Request'));
        }
      }
      return _RpcOutcome(
        responses.isEmpty ? null : responses,
        sessionId: nextSession,
      );
    }
    if (payload is Map<String, dynamic>) {
      return _dispatchMessage(payload, sessionId: sessionId);
    }
    return _RpcOutcome(_rpcError(null, -32600, 'Invalid Request'));
  }

  Future<_RpcOutcome> _dispatchMessage(
    Map<String, dynamic> message, {
    String? sessionId,
  }) async {
    final hasId = message.containsKey('id');
    final id = message['id'];
    final method = message['method'];
    final jsonrpc = message['jsonrpc'];

    if (jsonrpc != '2.0' || method is! String || method.isEmpty) {
      if (!hasId) return const _RpcOutcome(null);
      return _RpcOutcome(_rpcError(id, -32600, 'Invalid Request'));
    }

    // 客户端通知（notifications/initialized、notifications/cancelled 等）无需响应。
    if (!hasId) return _RpcOutcome(null, sessionId: sessionId);

    final params = _asMap(message['params']);

    switch (method) {
      case 'initialize':
        final requested = params?['protocolVersion'];
        final negotiated =
            requested is String && supportedProtocolVersions.contains(requested)
                ? requested
                : protocolVersion;
        final nextSession = _newSession();
        return _RpcOutcome(
          <String, dynamic>{
            'jsonrpc': '2.0',
            'id': id,
            'result': <String, dynamic>{
              'protocolVersion': negotiated,
              'capabilities': <String, dynamic>{
                'tools': <String, dynamic>{'listChanged': false},
              },
              'serverInfo': <String, dynamic>{
                'name': 'quickefi',
                'title': Constant.appName,
                'version': _version,
              },
              'instructions': 'QuickEFI 本地 MCP 服务：可读取本机硬件报告、macOS 兼容性结论、'
                  '平台目录、EFI 驱动目录与内置使用文档。所有工具均为只读，'
                  '生成 EFI 与系统级操作仍需在 QuickEFI 界面完成。',
            },
          },
          sessionId: nextSession,
        );

      case 'ping':
        return _RpcOutcome(<String, dynamic>{
          'jsonrpc': '2.0',
          'id': id,
          'result': <String, dynamic>{},
        });

      case 'tools/list':
        return _RpcOutcome(<String, dynamic>{
          'jsonrpc': '2.0',
          'id': id,
          'result': <String, dynamic>{
            'tools': <Map<String, dynamic>>[
              for (final tool in McpToolRegistry.tools) tool.toJson(),
            ],
          },
        });

      case 'tools/call':
        final name = params?['name'];
        if (name is! String || name.isEmpty) {
          return _RpcOutcome(
            _rpcError(id, -32602, 'Missing tool name.'),
            sessionId: sessionId,
          );
        }
        final tool = McpToolRegistry.find(name);
        if (tool == null) {
          return _RpcOutcome(
            _rpcError(id, -32602, 'Unknown tool: $name'),
            sessionId: sessionId,
          );
        }
        final arguments = _asMap(params?['arguments']) ?? <String, dynamic>{};
        try {
          final result = await tool.handler(arguments);
          return _RpcOutcome(<String, dynamic>{
            'jsonrpc': '2.0',
            'id': id,
            'result': result.toJson(),
          }, sessionId: sessionId);
        } catch (error) {
          return _RpcOutcome(<String, dynamic>{
            'jsonrpc': '2.0',
            'id': id,
            'result': McpToolResult.failed('工具执行失败：$error').toJson(),
          }, sessionId: sessionId);
        }

      default:
        return _RpcOutcome(
          _rpcError(id, -32601, 'Method not found: $method'),
          sessionId: sessionId,
        );
    }
  }

  Map<String, dynamic> _rpcError(Object? id, int code, String message) =>
      <String, dynamic>{
        'jsonrpc': '2.0',
        'id': id,
        'error': <String, dynamic>{'code': code, 'message': message},
      };

  Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) {
      return value.map<String, dynamic>(
        (key, item) => MapEntry<String, dynamic>(key.toString(), item),
      );
    }
    return null;
  }

  String _newSession() {
    final session = 'qf-${const Uuid().v4()}';
    _sessions.add(session);
    while (_sessions.length > _maxSessions) {
      _sessions.removeAt(0);
    }
    return session;
  }

  /// 供测试直接驱动 JSON-RPC 分发，无需真的监听端口。
  @visibleForTesting
  Future<Map<String, dynamic>?> handleJsonRpcForTest(
    Map<String, dynamic> message,
  ) async {
    final outcome = await _dispatchMessage(message);
    final body = outcome.body;
    return body is Map<String, dynamic> ? body : null;
  }
}

class _RpcOutcome {
  const _RpcOutcome(this.body, {this.sessionId});

  final Object? body;
  final String? sessionId;
}
