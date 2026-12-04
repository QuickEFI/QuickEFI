import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/widgets/app_drop_target.dart';

void main() {
  testWidgets(
    'Windows 原生拖入按落点分发给拖放区域',
    (tester) async {
      final received = <String>[];
      final key = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              key: key,
              width: 200,
              height: 200,
              child: DropTarget(
                onDragDone: (details) {
                  received.addAll(details.files.map((file) => file.path));
                },
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final center = tester.getCenter(find.byKey(key));
      final codec = const StandardMethodCodec();
      final message = codec.encodeMethodCall(
        MethodCall('drop', {
          'files': ['C:\\test\\dropped.txt'],
          'x': center.dx,
          'y': center.dy,
        }),
      );

      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'quickefi/drop',
        message,
        (_) {},
      );
      await tester.pump();

      expect(received, ['C:\\test\\dropped.txt']);
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    '落点不在拖放区域内时忽略',
    (tester) async {
      final received = <String>[];
      final key = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              key: key,
              width: 100,
              height: 100,
              child: DropTarget(
                onDragDone: (details) {
                  received.addAll(details.files.map((file) => file.path));
                },
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final message = const StandardMethodCodec().encodeMethodCall(
        const MethodCall('drop', {
          'files': ['C:\\test\\dropped.txt'],
          'x': -500.0,
          'y': -500.0,
        }),
      );
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'quickefi/drop',
        message,
        (_) {},
      );
      await tester.pump();

      expect(received, isEmpty);
    },
    skip: !Platform.isWindows,
  );
}
