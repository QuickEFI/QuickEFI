import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/settings/setting_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:quickefi/utils/i18n.dart';
import 'package:quickefi/utils/mcp/mcp_server_service.dart';
import 'package:quickefi/utils/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = McpServerService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await SpUtil.getInstance();
    L10n.setLanguage(AppLanguage.zh, persist: false);
  });

  Future<Map<String, dynamic>> rpc(Map<String, dynamic> message) async {
    final response = await service.handleJsonRpcForTest(message);
    expect(response, isNotNull, reason: '应当返回 JSON-RPC 响应');
    return response!;
  }

  test('initialize 返回协议版本、工具能力与服务信息', () async {
    final response = await rpc(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'initialize',
      'params': <String, dynamic>{
        'protocolVersion': '2025-06-18',
        'capabilities': <String, dynamic>{},
        'clientInfo': <String, dynamic>{'name': 'test', 'version': '1.0'},
      },
    });

    expect(response['jsonrpc'], '2.0');
    expect(response['id'], 1);
    final result = response['result'] as Map<String, dynamic>;
    expect(result['protocolVersion'], '2025-06-18');
    expect(
      (result['capabilities'] as Map<String, dynamic>)['tools'],
      isNotNull,
    );
    final serverInfo = result['serverInfo'] as Map<String, dynamic>;
    expect(serverInfo['name'], 'quickefi');
    expect(serverInfo['title'], 'QuickEFI');
  });

  test('客户端通知不返回响应体', () async {
    final response = await service.handleJsonRpcForTest(<String, dynamic>{
      'jsonrpc': '2.0',
      'method': 'notifications/initialized',
    });
    expect(response, isNull);
  });

  test('tools/list 暴露全部只读工具与输入 schema', () async {
    final response = await rpc(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'tools/list',
    });

    final result = response['result'] as Map<String, dynamic>;
    final tools = (result['tools'] as List).cast<Map<String, dynamic>>();
    final names = tools.map((tool) => tool['name'] as String).toList();
    expect(
      names,
      containsAll(<String>[
        'get_app_info',
        'get_hardware_info',
        'get_hardware_compatibility',
        'get_platform_catalog',
        'list_efi_drivers',
        'search_docs',
        'read_doc',
      ]),
    );
    for (final tool in tools) {
      expect(tool['description'], isA<String>());
      expect(tool['inputSchema'], isA<Map<String, dynamic>>());
    }
  });

  test('tools/call 执行 get_app_info 并返回工具清单', () async {
    final response = await rpc(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 3,
      'method': 'tools/call',
      'params': <String, dynamic>{
        'name': 'get_app_info',
        'arguments': <String, dynamic>{},
      },
    });

    final result = response['result'] as Map<String, dynamic>;
    expect(result['isError'], isFalse);
    final content = (result['content'] as List).first as Map<String, dynamic>;
    final info = jsonDecode(content['text'] as String) as Map<String, dynamic>;
    expect(info['name'], 'QuickEFI');
    expect(info['tools'], contains('search_docs'));
  });

  test('search_docs 无关键词时返回内置文档清单', () async {
    final response = await rpc(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 4,
      'method': 'tools/call',
      'params': <String, dynamic>{
        'name': 'search_docs',
        'arguments': <String, dynamic>{'query': ''},
      },
    });

    final result = response['result'] as Map<String, dynamic>;
    expect(result['isError'], isFalse);
    final content = (result['content'] as List).first as Map<String, dynamic>;
    final payload =
        jsonDecode(content['text'] as String) as Map<String, dynamic>;
    final docs = (payload['docs'] as List).cast<Map<String, dynamic>>();
    expect(docs.length, greaterThan(10));
    expect(
      docs.map((doc) => doc['doc']),
      containsAll(<String>['guide/wizard', 'guide/faq']),
    );
  });

  test('未知方法与未知工具返回 JSON-RPC 错误', () async {
    final unknownMethod = await rpc(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 5,
      'method': 'tools/unknown',
    });
    expect(
      (unknownMethod['error'] as Map<String, dynamic>)['code'],
      -32601,
    );

    final unknownTool = await rpc(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 6,
      'method': 'tools/call',
      'params': <String, dynamic>{'name': 'not_a_tool'},
    });
    expect((unknownTool['error'] as Map<String, dynamic>)['code'], -32602);
  });

  testWidgets('设置页系统分组显示 MCP 状态并可打开管理弹窗', (tester) async {
    tester.view.physicalSize = const Size(1400, 1900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppMaterialTheme(
          accent: Colors.blue,
          brightness: Brightness.light,
          glass: true,
        ),
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<AppTheme>(create: (_) => AppTheme()),
          ],
          child: const SettingPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.text('MCP 服务'), findsOneWidget);
    expect(find.text('已停止'), findsOneWidget);

    await tester.tap(find.byTooltip('管理'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('启用本地 MCP 服务'), findsOneWidget);
    expect(find.text('复制客户端配置'), findsOneWidget);
    expect(find.text('仅监听 127.0.0.1，局域网无法访问；所有工具均为只读。'), findsOneWidget);
  });

  test('真实 HTTP 端点可完成 initialize 与 tools/list', () async {
    // flutter_test 默认拦截 HttpClient 并返回 400；这里恢复真实网络用于回环测试。
    HttpOverrides.global = null;

    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();
    SpUtil.putInt(Constant.mcpServerPort, port);

    await service.start();
    addTearDown(() async {
      await service.stop();
    });
    expect(service.status, McpServerStatus.running);
    expect(service.endpoint, 'http://127.0.0.1:$port/mcp');

    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    Future<Map<String, dynamic>> post(
      Map<String, dynamic> body, {
      String? sessionId,
    }) async {
      final request = await client.postUrl(Uri.parse(service.endpoint));
      request.headers.contentType = ContentType.json;
      if (sessionId != null) {
        request.headers.set('Mcp-Session-Id', sessionId);
      }
      request.write(jsonEncode(body));
      final response = await request.close();
      expect(response.statusCode, HttpStatus.ok);
      final text = await utf8.decoder.bind(response).join();
      return jsonDecode(text) as Map<String, dynamic>;
    }

    final initialize = await post(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 1,
      'method': 'initialize',
      'params': <String, dynamic>{
        'protocolVersion': '2025-03-26',
        'capabilities': <String, dynamic>{},
        'clientInfo': <String, dynamic>{'name': 'test', 'version': '1.0'},
      },
    });
    expect(
      (initialize['result'] as Map<String, dynamic>)['protocolVersion'],
      '2025-03-26',
    );

    final list = await post(<String, dynamic>{
      'jsonrpc': '2.0',
      'id': 2,
      'method': 'tools/list',
    });
    expect(
      ((list['result'] as Map<String, dynamic>)['tools'] as List),
      isNotEmpty,
    );

    final infoRequest =
        await client.getUrl(Uri.parse('http://127.0.0.1:$port/'));
    final infoResponse = await infoRequest.close();
    expect(infoResponse.statusCode, HttpStatus.ok);
    final info =
        jsonDecode(await utf8.decoder.bind(infoResponse).join()) as Map;
    expect(info['name'], 'QuickEFI');
  });
}
