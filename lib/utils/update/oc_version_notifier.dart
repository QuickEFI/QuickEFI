import 'package:flutter/foundation.dart';

/// 全局 OpenCore 版本，供标题栏与侧边栏即时刷新。
final ValueNotifier<String> openCoreVersionNotifier =
    ValueNotifier<String>('');
