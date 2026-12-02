import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/hardware/ssdt/ssdt_selection.dart';
import 'package:quickefi/utils/ssdttool/table.dart';

/// SSDT 在合并列表中的功能分类。
enum SsdtCategory {
  core,
  display,
  power,
  pci,
  audio,
  usb,
  laptop,
  other,
}

extension SsdtCategoryX on SsdtCategory {
  String get label => switch (this) {
        SsdtCategory.core => '平台基础',
        SsdtCategory.display => '显卡与显示',
        SsdtCategory.power => '电源与睡眠',
        SsdtCategory.pci => 'PCI、存储与总线',
        SsdtCategory.audio => '声卡与 IRQ',
        SsdtCategory.usb => 'USB 与网络',
        SsdtCategory.laptop => '笔记本专用',
        SsdtCategory.other => '其它',
      };
}

/// 条目在合并列表中的来源。
enum SsdtEntrySource { auto, generated, prebuilt }

class SsdtCatalogEntry {
  const SsdtCatalogEntry({
    required this.name,
    required this.category,
    required this.remark,
    required this.source,
    this.note,
    this.catalogItem,
    this.autoItem,
    this.assetName,
  });

  /// 不含 `.aml` 后缀的展示名，例如 `SSDT-PLUG`。
  final String name;
  final SsdtCategory category;
  final String remark;
  final String? note;
  final SsdtEntrySource source;

  /// 平台目录项；存在时可由 SSDT 引擎按当前硬件动态生成。
  final SsdtItem? catalogItem;

  /// 平台规则自动追加的项；用户只能取消，不能手动生成。
  final AcpiAddItem? autoItem;

  /// 内置预置文件名（含 `.aml`）；存在时可直接复制或作为编辑回退。
  final String? assetName;

  bool get isAuto => autoItem != null;
  bool get canGenerate => catalogItem != null;
  bool get canCopyAsset => assetName != null;

  String get selectionKey =>
      catalogItem?.key ?? assetName ?? autoItem?.path ?? name;
}

class SsdtCatalogMetadata {
  const SsdtCatalogMetadata._();

  static String normalizeName(String rawName) {
    var name = rawName.trim().toUpperCase();
    final slash = name.lastIndexOf(RegExp(r'[/\\]'));
    if (slash >= 0) name = name.substring(slash + 1);
    if (name.endsWith('.AML') || name.endsWith('.DAT')) {
      name = name.substring(0, name.length - 4);
    }
    return name;
  }

  static Map<String, dynamic>? tableOf(String rawName) {
    final name = normalizeName(rawName);
    for (final table in ACPITable.all) {
      if (normalizeName(table.name) == name) return table;
    }
    return null;
  }

  static String remarkOf(String rawName, {String fallback = ''}) {
    final table = tableOf(rawName);
    final remark = (table?['remark'] ?? '').toString().trim();
    return remark.isNotEmpty ? remark : fallback;
  }

  static String? noteOf(String rawName) {
    final note = (tableOf(rawName)?['note'] ?? '').toString().trim();
    return note.isEmpty ? null : note;
  }

  /// 合并平台目录、自动追加项与内置预置，按功能分类并去重。
  static List<SsdtCatalogEntry> build({
    required List<SsdtItem> catalogItems,
    required List<AcpiAddItem> autoItems,
    required List<String> assetNames,
  }) {
    final assetsByName = <String, String>{};
    for (final asset in assetNames) {
      assetsByName[normalizeName(asset)] = asset;
    }
    final catalogByName = <String, SsdtItem>{};
    for (final item in catalogItems) {
      catalogByName[normalizeName(item.name)] = item;
    }

    final entries = <SsdtCatalogEntry>[];
    final used = <String>{};

    for (final auto in autoItems) {
      final name = normalizeName(auto.path);
      if (name.isEmpty || !used.add(name)) continue;
      final catalogItem = catalogByName[name];
      final assetName = assetsByName[name];
      entries.add(
        SsdtCatalogEntry(
          name: name,
          category: categoryOf(name),
          remark: catalogItem?.remark.isNotEmpty == true
              ? catalogItem!.remark
              : remarkOf(name, fallback: '由平台 / 驱动条件自动追加'),
          note: catalogItem?.note ?? noteOf(name),
          source: SsdtEntrySource.auto,
          catalogItem: catalogItem,
          autoItem: auto,
          assetName: assetName,
        ),
      );
    }

    for (final item in catalogItems) {
      final name = normalizeName(item.name);
      if (name.isEmpty || !used.add(name)) continue;
      entries.add(
        SsdtCatalogEntry(
          name: name,
          category: categoryOf(name),
          remark: item.remark.isNotEmpty
              ? item.remark
              : remarkOf(name, fallback: '平台可选 SSDT'),
          note: item.note ?? noteOf(name),
          source: SsdtEntrySource.generated,
          catalogItem: item,
          assetName: assetsByName[name],
        ),
      );
    }

    for (final asset in assetNames) {
      final name = normalizeName(asset);
      if (name.isEmpty || !used.add(name)) continue;
      entries.add(
        SsdtCatalogEntry(
          name: name,
          category: categoryOf(name),
          remark: remarkOf(name, fallback: '内置预置 SSDT'),
          note: noteOf(name),
          source: SsdtEntrySource.prebuilt,
          assetName: asset,
        ),
      );
    }

    entries.sort((a, b) {
      final byCategory = a.category.index.compareTo(b.category.index);
      if (byCategory != 0) return byCategory;
      final rank = _sourceRank(a).compareTo(_sourceRank(b));
      if (rank != 0) return rank;
      return a.name.compareTo(b.name);
    });
    return entries;
  }

  static int _sourceRank(SsdtCatalogEntry entry) {
    if (entry.isAuto) return 0;
    if (entry.catalogItem != null) {
      return switch (entry.catalogItem!.group) {
        SsdtItemGroup.basic => 1,
        SsdtItemGroup.recommend => 2,
        SsdtItemGroup.optional => 3,
      };
    }
    return 4;
  }

  static SsdtCategory categoryOf(String rawName) {
    final name = normalizeName(rawName);
    bool has(String token) => name.contains(token);

    if (has('GPRW') ||
        has('UPRW') ||
        has('LID') ||
        has('WAKESCREEN') ||
        has('S3-DISABLE') ||
        has('SHUTDOWN') ||
        has('PWRB') ||
        has('SLPB')) {
      return SsdtCategory.power;
    }
    if (has('PNLF') || has('ALS0') || has('MEM2') || has('GPU-SPOOF')) {
      return SsdtCategory.display;
    }
    if (has('HPET')) return SsdtCategory.audio;
    if (has('RHUB') || has('RMNE') || has('XOSI')) {
      return SsdtCategory.usb;
    }
    if (has('BAT') || has('LED') || has('GPI0') || has('SURFACE')) {
      return SsdtCategory.laptop;
    }
    if (has('DMAR') ||
        has('APIC') ||
        has('UNC') ||
        has('BRIDGE') ||
        has('DTGP') ||
        has('PCI-DISABLE') ||
        has('SBUS') ||
        has('MCHC') ||
        has('IMEI')) {
      return SsdtCategory.pci;
    }
    if (has('EC') ||
        has('USBX') ||
        has('PLUG') ||
        has('CPUR') ||
        has('AWAC') ||
        has('RTC0') ||
        has('PMC')) {
      return SsdtCategory.core;
    }
    return SsdtCategory.other;
  }

  /// 名称对应的冲突特征；用于与提取表检测结果求交集。
  static Set<String> featureKeysOf(String rawName) {
    final name = normalizeName(rawName);
    final keys = <String>{};
    void add(String key) => keys.add(key);

    if (name.contains('EC')) add('ec');
    if (name.contains('USBX')) add('usbx');
    if (name.contains('PLUG') || name.contains('CPUR')) add('plug');
    if (name.contains('AWAC')) add('awac');
    if (name.contains('RTC')) add('rtc');
    if (name.contains('GPRW')) add('gprw');
    if (name.contains('UPRW')) add('uprw');
    if (name.contains('HPET')) add('hpet');
    if (name.contains('RHUB')) add('rhub');
    if (name.contains('PNLF')) add('pnlf');
    if (name.contains('XOSI')) add('xosi');
    if (name.contains('DMAR')) add('dmar');
    if (name.contains('IMEI')) add('imei');
    if (name.contains('BAT')) add('bat');
    if (name.contains('LID')) add('lid');
    if (name.contains('SLPB')) add('slpb');
    if (name.contains('PWRB')) add('pwrb');
    if (name.contains('SBUS') || name.contains('MCHC')) add('sbus');
    if (name.contains('MEM2')) add('mem2');
    if (name.contains('ALS0')) add('als0');
    if (name.contains('GPI0')) add('gpi0');
    if (name.contains('UNC')) add('unc');
    if (name.contains('APIC')) add('apic');
    if (name.contains('BRIDGE')) add('bridge');
    if (name.contains('DTGP')) add('dtgp');
    if (name.contains('PCI-DISABLE')) add('pci');
    if (name.contains('SURFACE')) add('surface');
    if (name.contains('SHUTDOWN')) add('shutdown');
    if (name.contains('S3-DISABLE')) add('s3');
    if (name.contains('WAKESCREEN')) add('wake');
    if (name.contains('LED')) add('led');
    if (name.contains('FACP')) add('facp');
    if (name.contains('RMNE')) add('rmne');
    if (name.contains('GPU-SPOOF')) add('gpu');
    return keys;
  }
}
