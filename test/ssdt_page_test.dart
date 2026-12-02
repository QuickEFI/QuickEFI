import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:quickefi/application/guide/guide_session.dart';
import 'package:quickefi/pages/guide/ssdt_page.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_platform_catalog.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_selection.dart';

Uint8List _aml(String oemTableId, String body) {
  final bodyBytes = Uint8List.fromList(body.codeUnits);
  final total = 36 + bodyBytes.length;
  final data = Uint8List(total);
  void writeAscii(int offset, String value, int length) {
    final bytes = latin1.encode(value);
    for (var i = 0; i < length; i++) {
      data[offset + i] = i < bytes.length && bytes[i] < 0x80 ? bytes[i] : 0x20;
    }
  }

  writeAscii(0, 'SSDT', 4);
  final view = ByteData.sublistView(data);
  view.setUint32(4, total, Endian.little);
  data[8] = 2;
  writeAscii(10, 'RAPID', 6);
  writeAscii(16, oemTableId, 8);
  view.setUint32(24, 1, Endian.little);
  writeAscii(28, 'INTL', 4);
  view.setUint32(32, 1, Endian.little);
  data.setRange(36, total, bodyBytes);
  return data;
}

Future<void> _pumpPage(WidgetTester tester, GuideSession session) async {
  tester.view.physicalSize = const Size(1300, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    ChangeNotifierProvider<GuideSession>.value(
      value: session,
      child: MaterialApp(
        theme: buildAppMaterialTheme(
          accent: const Color(0xFF2F6BFF),
          brightness: Brightness.light,
        ),
        home: const SsdtPage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('SSDT 库合并基础与预置并按类型分组', (tester) async {
    await _pumpPage(tester, GuideSession());

    expect(find.textContaining('SSDT 库'), findsOneWidget);
    expect(find.textContaining('平台基础'), findsWidgets);
    expect(find.byIcon(Icons.code_rounded), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.textContaining('提取 SSDT').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('没有可用的 ACPI 表'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('提取页展示类型与基础项冲突', (tester) async {
    final directory = Directory.systemTemp.createTempSync('quickefi_ssdt_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    File(p.join(directory.path, 'SSDT-EC.aml')).writeAsBytesSync(
      _aml('EcTable', 'Device (EC) { Name (_HID, "ACID0001") }'),
    );

    final session = GuideSession();
    session.acpiSourceDirectory = directory.path;
    final model = session.configService.configModel;
    final items = SsdtPlatformCatalog.items(
      model.cpuType,
      model.platformType,
      model.platformCode,
    );
    SsdtItem? ecItem;
    for (final item in items) {
      if (item.name.contains('SSDT-EC')) {
        ecItem = item;
        break;
      }
    }
    if (ecItem != null) {
      session.toggleCatalogKey(ecItem.key, true);
    }

    await _pumpPage(tester, session);
    await tester.tap(find.textContaining('提取 SSDT').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('EC 仿冒'), findsWidgets);
    if (ecItem != null) {
      expect(find.textContaining('可能冲突'), findsWidgets);
    }
    expect(tester.takeException(), isNull);
  });
}
