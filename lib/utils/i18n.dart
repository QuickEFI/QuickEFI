import 'package:flutter/widgets.dart';
import 'package:quickefi/l10n/parts/about_strings.dart';
import 'package:quickefi/l10n/parts/help_strings.dart';
import 'package:quickefi/l10n/parts/settings_strings.dart';
import 'package:quickefi/l10n/shell_strings.dart';
import 'package:quickefi/utils/constant.dart';
import 'package:sp_util/sp_util.dart';

/// 界面语言。`code` 用于持久化，`locale` 交给 Flutter。
enum AppLanguage {
  zh('zh', '简体中文', Locale('zh', 'CN'), TextDirection.ltr),
  zhHant('zh_Hant', '繁體中文', Locale('zh', 'TW'), TextDirection.ltr),
  en('en', 'English', Locale('en', 'US'), TextDirection.ltr),
  ja('ja', '日本語', Locale('ja', 'JP'), TextDirection.ltr),
  ko('ko', '한국어', Locale('ko', 'KR'), TextDirection.ltr),
  de('de', 'Deutsch', Locale('de', 'DE'), TextDirection.ltr),
  fr('fr', 'Français', Locale('fr', 'FR'), TextDirection.ltr),
  it('it', 'Italiano', Locale('it', 'IT'), TextDirection.ltr),
  es('es', 'Español', Locale('es', 'ES'), TextDirection.ltr),
  pt('pt', 'Português', Locale('pt', 'PT'), TextDirection.ltr),
  ru('ru', 'Русский', Locale('ru', 'RU'), TextDirection.ltr),
  ar('ar', 'العربية', Locale('ar', 'SA'), TextDirection.rtl);

  const AppLanguage(this.code, this.nativeName, this.locale, this.textDirection);

  final String code;
  final String nativeName;
  final Locale locale;
  final TextDirection textDirection;

  static AppLanguage fromCode(String? code) {
    for (final language in AppLanguage.values) {
      if (language.code == code) return language;
    }
    return AppLanguage.zh;
  }

  /// 首次启动跟随系统语言；没有匹配项时使用英文。
  static AppLanguage fromSystem() {
    try {
      final dispatcher = WidgetsBinding.instance.platformDispatcher;
      final locales = <Locale>[dispatcher.locale, ...dispatcher.locales];
      for (final locale in locales) {
        final matched = _fromLocale(locale);
        if (matched != null) return matched;
      }
    } catch (_) {
      // Flutter binding 尚未初始化时无法读取系统语言。
    }
    return AppLanguage.en;
  }

  static AppLanguage? _fromLocale(Locale locale) {
    final language = locale.languageCode.toLowerCase();
    if (language == 'zh') {
      final country = (locale.countryCode ?? '').toUpperCase();
      final script = (locale.scriptCode ?? '').toLowerCase();
      if (script == 'hant' || const {'TW', 'HK', 'MO'}.contains(country)) {
        return AppLanguage.zhHant;
      }
      return AppLanguage.zh;
    }
    for (final item in AppLanguage.values) {
      if (item.locale.languageCode == language) return item;
    }
    return null;
  }
}

/// 轻量本地化：`L10n.t('hardware.title')`，按 [AppLanguage] 查表，缺省回落中文。
class L10n {
  const L10n._();

  static AppLanguage _current = _load();
  static AppLanguage get current => _current;

  static AppLanguage _load() {
    try {
      final saved = SpUtil.getString(Constant.appLocale);
      if (saved != null && saved.isNotEmpty) {
        return AppLanguage.fromCode(saved);
      }
    } catch (_) {
      // 单元测试环境或首次启动没有偏好存储，继续按系统语言判断。
    }
    return AppLanguage.fromSystem();
  }

  static void setLanguage(AppLanguage language, {bool persist = true}) {
    _current = language;
    if (!persist) return;
    try {
      SpUtil.putString(Constant.appLocale, language.code);
    } catch (_) {
      // 单元测试环境没有 SpUtil，忽略。
    }
  }

  static String t(String key, [Map<String, String>? vars]) {
    final table = _translations[_current] ?? _translations[AppLanguage.zh]!;
    final text = table[key] ?? _translations[AppLanguage.zh]![key] ?? key;
    return _interpolate(text, vars);
  }

  /// 以中文原文为 key 取词，用于逐步接入的历史界面文案。
  ///
  /// 找不到对应语言时返回原文，因此不会出现空白或 key。
  static String s(String text) {
    if (text.isEmpty) return text;
    final table = _renderText[_current.code];
    return table?[text] ?? _renderText['zh']?[text] ?? text;
  }

  /// 带占位符的原文取词，例如 `L10n.s('已选择 {count} 项', {'count': '3'})`。
  static String sp(String text, Map<String, String> vars) =>
      _interpolate(s(text), vars);

  static String _interpolate(String text, Map<String, String>? vars) {
    if (vars == null || vars.isEmpty) return text;
    var result = text;
    for (final entry in vars.entries) {
      result = result.replaceAll('{${entry.key}}', entry.value);
    }
    return result;
  }
}

/// 按语言合并各模块的原文词表；新增模块时在 `_parts` 里追加即可。
final Map<String, Map<String, String>> _renderText = _mergeParts([
  shellStrings,
  settingsStrings,
  aboutStrings,
  helpStrings,
]);

Map<String, Map<String, String>> _mergeParts(
  List<Map<String, Map<String, String>>> parts,
) {
  final merged = <String, Map<String, String>>{};
  for (final part in parts) {
    part.forEach((language, table) {
      final target = merged.putIfAbsent(language, () => {});
      // 先注册的模块优先：外壳词表里的短标签不会被业务页的同名文案覆盖。
      table.forEach((key, value) => target.putIfAbsent(key, () => value));
    });
  }
  return merged;
}

const Map<AppLanguage, Map<String, String>> _translations = {
  AppLanguage.zh: _zh,
  AppLanguage.zhHant: _zhHant,
  AppLanguage.en: _en,
  AppLanguage.ja: _ja,
  AppLanguage.ko: _ko,
  AppLanguage.de: _de,
  AppLanguage.fr: _fr,
  AppLanguage.it: _it,
  AppLanguage.es: _es,
  AppLanguage.pt: _pt,
  AppLanguage.ru: _ru,
  AppLanguage.ar: _ar,
};

const Map<String, String> _zh = {
  'common.copy': '复制',
  'common.export': '导出',
  'common.exportPng': '导出为图片（PNG）',
  'common.exportTxt': '导出为文本（TXT）',
  'common.refresh': '重新扫描硬件信息',
  'common.more': '更多操作',
  'hardware.title': '硬件信息',
  'hardware.ready': '硬件已就绪',
  'hardware.scanning': '正在扫描',
  'hardware.waiting': '等待扫描',
  'hardware.import': '导入硬件资料',
  'hardware.externalReport': '外部报告',
  'hardware.nextWizard': '下一步：设置向导',
  'hardware.copyDone': '已复制硬件信息，可直接粘贴',
  'hardware.screenshot': '硬件信息（实时）',
  'card.cpu': '处理器',
  'card.memory': '内存',
  'card.gpu': '显卡',
  'card.storage': '存储',
  'card.network': '网络',
  'card.audio': '音频',
  'card.bluetooth': '蓝牙',
  'card.monitor': '显示器',
  'hero.system': '系统',
  'hero.bios': 'BIOS',
  'hero.cpu': '处理器',
  'hero.memory': '内存',
  'hero.gpu': '显卡',
  'hero.storage': '存储',
  'hero.monitor': '显示器',
  'hero.host': '主机',
  'hero.biosSettings': 'BIOS 设置',
  'hero.otherDevices': '其他设备',
  'metric.usage': '使用率',
  'metric.threads': '线程',
  'metric.devices': '个设备',
  'metric.adapters': '个适配器',
  'metric.disks': '块硬盘',
  'metric.monitors': '台显示器',
  'metric.coresThreads': '核心 / 线程',
  'metric.maxClock': '最大频率',
  'metric.socket': '插槽',
  'metric.simd': '指令集',
  'metric.missing': '缺少',
  'level.supported': '兼容',
  'level.limited': '有限兼容',
  'level.unsupported': '不兼容',
  'bios.secureBoot': '安全启动',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'BIOS 设置',
  'settings.language': '界面语言',
};

const Map<String, String> _zhHant = {
  'common.copy': '複製',
  'common.export': '匯出',
  'common.exportPng': '匯出為圖片（PNG）',
  'common.exportTxt': '匯出為文字（TXT）',
  'common.refresh': '重新掃描硬體資訊',
  'common.more': '更多操作',
  'hardware.title': '硬體資訊',
  'hardware.ready': '硬體已就緒',
  'hardware.scanning': '正在掃描',
  'hardware.waiting': '等待掃描',
  'hardware.import': '匯入硬體資料',
  'hardware.externalReport': '外部報告',
  'hardware.nextWizard': '下一步：設定精靈',
  'hardware.copyDone': '已複製硬體資訊，可直接貼上',
  'hardware.screenshot': '硬體資訊（即時）',
  'card.cpu': '處理器',
  'card.memory': '記憶體',
  'card.gpu': '顯示卡',
  'card.storage': '儲存',
  'card.network': '網路',
  'card.audio': '音訊',
  'card.bluetooth': '藍牙',
  'card.monitor': '螢幕',
  'hero.system': '系統',
  'hero.bios': 'BIOS',
  'hero.cpu': '處理器',
  'hero.memory': '記憶體',
  'hero.gpu': '顯示卡',
  'hero.storage': '儲存',
  'hero.monitor': '螢幕',
  'hero.host': '主機',
  'hero.biosSettings': 'BIOS 設定',
  'hero.otherDevices': '其他裝置',
  'metric.usage': '使用率',
  'metric.threads': '執行緒',
  'metric.devices': '個裝置',
  'metric.adapters': '個網路卡',
  'metric.disks': '顆硬碟',
  'metric.monitors': '台螢幕',
  'metric.coresThreads': '核心 / 執行緒',
  'metric.maxClock': '最高頻率',
  'metric.socket': '插槽',
  'metric.simd': '指令集',
  'metric.missing': '缺少',
  'level.supported': '相容',
  'level.limited': '有限相容',
  'level.unsupported': '不相容',
  'bios.secureBoot': '安全開機',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'BIOS 設定',
  'settings.language': '介面語言',
};

const Map<String, String> _en = {
  'common.copy': 'Copy',
  'common.export': 'Export',
  'common.exportPng': 'Export as image (PNG)',
  'common.exportTxt': 'Export as text (TXT)',
  'common.refresh': 'Rescan hardware',
  'common.more': 'More',
  'hardware.title': 'Hardware',
  'hardware.ready': 'Hardware ready',
  'hardware.scanning': 'Scanning',
  'hardware.waiting': 'Waiting',
  'hardware.import': 'Import hardware data',
  'hardware.externalReport': 'External report',
  'hardware.nextWizard': 'Next: Setup wizard',
  'hardware.copyDone': 'Hardware copied to clipboard',
  'hardware.screenshot': 'Hardware (live)',
  'card.cpu': 'Processor',
  'card.memory': 'Memory',
  'card.gpu': 'Graphics',
  'card.storage': 'Storage',
  'card.network': 'Network',
  'card.audio': 'Audio',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'Display',
  'hero.system': 'System',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': 'Memory',
  'hero.gpu': 'GPU',
  'hero.storage': 'Storage',
  'hero.monitor': 'Display',
  'hero.host': 'Host',
  'hero.biosSettings': 'BIOS settings',
  'hero.otherDevices': 'Other devices',
  'metric.usage': 'Usage',
  'metric.threads': 'threads',
  'metric.devices': 'devices',
  'metric.adapters': 'adapters',
  'metric.disks': 'drives',
  'metric.monitors': 'displays',
  'metric.coresThreads': 'Cores / threads',
  'metric.maxClock': 'Max clock',
  'metric.socket': 'Socket',
  'metric.simd': 'SIMD',
  'metric.missing': 'Missing',
  'level.supported': 'Supported',
  'level.limited': 'Limited',
  'level.unsupported': 'Unsupported',
  'bios.secureBoot': 'Secure Boot',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'BIOS settings',
  'settings.language': 'Language',
};

const Map<String, String> _ja = {
  'common.copy': 'コピー',
  'common.export': 'エクスポート',
  'common.exportPng': '画像として出力（PNG）',
  'common.exportTxt': 'テキストとして出力（TXT）',
  'common.refresh': 'ハードウェアを再スキャン',
  'common.more': 'その他',
  'hardware.title': 'ハードウェア',
  'hardware.ready': '準備完了',
  'hardware.scanning': 'スキャン中',
  'hardware.waiting': '待機中',
  'hardware.import': 'ハードウェア情報を読み込む',
  'hardware.externalReport': '外部レポート',
  'hardware.nextWizard': '次へ：セットアップ',
  'hardware.copyDone': 'ハードウェア情報をコピーしました',
  'hardware.screenshot': 'ハードウェア（リアルタイム）',
  'card.cpu': 'プロセッサ',
  'card.memory': 'メモリ',
  'card.gpu': 'グラフィックス',
  'card.storage': 'ストレージ',
  'card.network': 'ネットワーク',
  'card.audio': 'オーディオ',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'ディスプレイ',
  'hero.system': 'システム',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': 'メモリ',
  'hero.gpu': 'GPU',
  'hero.storage': 'ストレージ',
  'hero.monitor': 'ディスプレイ',
  'hero.host': 'ホスト',
  'hero.biosSettings': 'BIOS 設定',
  'hero.otherDevices': 'その他のデバイス',
  'metric.usage': '使用率',
  'metric.threads': 'スレッド',
  'metric.devices': '台のデバイス',
  'metric.adapters': '個のアダプタ',
  'metric.disks': '台のドライブ',
  'metric.monitors': '台のディスプレイ',
  'metric.coresThreads': 'コア / スレッド',
  'metric.maxClock': '最大クロック',
  'metric.socket': 'ソケット',
  'metric.simd': '命令セット',
  'metric.missing': '不足',
  'level.supported': '対応',
  'level.limited': '一部対応',
  'level.unsupported': '非対応',
  'bios.secureBoot': 'セキュアブート',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'BIOS 設定',
  'settings.language': '表示言語',
};

const Map<String, String> _ko = {
  'common.copy': '복사',
  'common.export': '내보내기',
  'common.exportPng': '이미지로 내보내기(PNG)',
  'common.exportTxt': '텍스트로 내보내기(TXT)',
  'common.refresh': '하드웨어 다시 검사',
  'common.more': '더 보기',
  'hardware.title': '하드웨어 정보',
  'hardware.ready': '준비됨',
  'hardware.scanning': '검사 중',
  'hardware.waiting': '대기 중',
  'hardware.import': '하드웨어 자료 가져오기',
  'hardware.externalReport': '외부 보고서',
  'hardware.nextWizard': '다음: 설정 마법사',
  'hardware.copyDone': '하드웨어 정보를 복사했습니다',
  'hardware.screenshot': '하드웨어(실시간)',
  'card.cpu': '프로세서',
  'card.memory': '메모리',
  'card.gpu': '그래픽',
  'card.storage': '저장 장치',
  'card.network': '네트워크',
  'card.audio': '오디오',
  'card.bluetooth': '블루투스',
  'card.monitor': '디스플레이',
  'hero.system': '시스템',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': '메모리',
  'hero.gpu': 'GPU',
  'hero.storage': '저장 장치',
  'hero.monitor': '디스플레이',
  'hero.host': '호스트',
  'hero.biosSettings': 'BIOS 설정',
  'hero.otherDevices': '기타 장치',
  'metric.usage': '사용률',
  'metric.threads': '스레드',
  'metric.devices': '개 장치',
  'metric.adapters': '개 어댑터',
  'metric.disks': '개 드라이브',
  'metric.monitors': '대 디스플레이',
  'metric.coresThreads': '코어 / 스레드',
  'metric.maxClock': '최대 클럭',
  'metric.socket': '소켓',
  'metric.simd': '명령 집합',
  'metric.missing': '부족',
  'level.supported': '지원',
  'level.limited': '부분 지원',
  'level.unsupported': '미지원',
  'bios.secureBoot': '보안 부팅',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'BIOS 설정',
  'settings.language': '표시 언어',
};

const Map<String, String> _de = {
  'common.copy': 'Kopieren',
  'common.export': 'Exportieren',
  'common.exportPng': 'Als Bild exportieren (PNG)',
  'common.exportTxt': 'Als Text exportieren (TXT)',
  'common.refresh': 'Hardware neu scannen',
  'common.more': 'Mehr',
  'hardware.title': 'Hardware',
  'hardware.ready': 'Hardware bereit',
  'hardware.scanning': 'Scannen',
  'hardware.waiting': 'Warten',
  'hardware.import': 'Hardwaredaten importieren',
  'hardware.externalReport': 'Externer Bericht',
  'hardware.nextWizard': 'Weiter: Assistent',
  'hardware.copyDone': 'Hardware in die Zwischenablage kopiert',
  'hardware.screenshot': 'Hardware (live)',
  'card.cpu': 'Prozessor',
  'card.memory': 'Arbeitsspeicher',
  'card.gpu': 'Grafik',
  'card.storage': 'Speicher',
  'card.network': 'Netzwerk',
  'card.audio': 'Audio',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'Bildschirm',
  'hero.system': 'System',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': 'Speicher',
  'hero.gpu': 'GPU',
  'hero.storage': 'Datenträger',
  'hero.monitor': 'Bildschirm',
  'hero.host': 'Host',
  'hero.biosSettings': 'BIOS-Einstellungen',
  'hero.otherDevices': 'Weitere Geräte',
  'metric.usage': 'Auslastung',
  'metric.threads': 'Threads',
  'metric.devices': 'Geräte',
  'metric.adapters': 'Adapter',
  'metric.disks': 'Laufwerke',
  'metric.monitors': 'Bildschirme',
  'metric.coresThreads': 'Kerne / Threads',
  'metric.maxClock': 'Max. Takt',
  'metric.socket': 'Sockel',
  'metric.simd': 'Befehlssatz',
  'metric.missing': 'Fehlt',
  'level.supported': 'Unterstützt',
  'level.limited': 'Eingeschränkt',
  'level.unsupported': 'Nicht unterstützt',
  'bios.secureBoot': 'Secure Boot',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'BIOS-Einstellungen',
  'settings.language': 'Sprache',
};

const Map<String, String> _fr = {
  'common.copy': 'Copier',
  'common.export': 'Exporter',
  'common.exportPng': 'Exporter en image (PNG)',
  'common.exportTxt': 'Exporter en texte (TXT)',
  'common.refresh': 'Relancer le scan',
  'common.more': 'Plus',
  'hardware.title': 'Matériel',
  'hardware.ready': 'Matériel prêt',
  'hardware.scanning': 'Analyse',
  'hardware.waiting': 'En attente',
  'hardware.import': 'Importer des données',
  'hardware.externalReport': 'Rapport externe',
  'hardware.nextWizard': 'Suivant : assistant',
  'hardware.copyDone': 'Matériel copié dans le presse-papiers',
  'hardware.screenshot': 'Matériel (direct)',
  'card.cpu': 'Processeur',
  'card.memory': 'Mémoire',
  'card.gpu': 'Graphique',
  'card.storage': 'Stockage',
  'card.network': 'Réseau',
  'card.audio': 'Audio',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'Écran',
  'hero.system': 'Système',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': 'Mémoire',
  'hero.gpu': 'GPU',
  'hero.storage': 'Stockage',
  'hero.monitor': 'Écran',
  'hero.host': 'Hôte',
  'hero.biosSettings': 'Réglages BIOS',
  'hero.otherDevices': 'Autres périphériques',
  'metric.usage': 'Utilisation',
  'metric.threads': 'threads',
  'metric.devices': 'périphériques',
  'metric.adapters': 'adaptateurs',
  'metric.disks': 'disques',
  'metric.monitors': 'écrans',
  'metric.coresThreads': 'Cœurs / threads',
  'metric.maxClock': 'Fréq. max',
  'metric.socket': 'Socket',
  'metric.simd': 'Jeu d’instructions',
  'metric.missing': 'Manquant',
  'level.supported': 'Compatible',
  'level.limited': 'Partiel',
  'level.unsupported': 'Incompatible',
  'bios.secureBoot': 'Secure Boot',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'Réglages BIOS',
  'settings.language': 'Langue',
};

const Map<String, String> _it = {
  'common.copy': 'Copia',
  'common.export': 'Esporta',
  'common.exportPng': 'Esporta come immagine (PNG)',
  'common.exportTxt': 'Esporta come testo (TXT)',
  'common.refresh': 'Ripeti la scansione',
  'common.more': 'Altro',
  'hardware.title': 'Hardware',
  'hardware.ready': 'Hardware pronto',
  'hardware.scanning': 'Scansione',
  'hardware.waiting': 'In attesa',
  'hardware.import': 'Importa dati hardware',
  'hardware.externalReport': 'Report esterno',
  'hardware.nextWizard': 'Avanti: procedura guidata',
  'hardware.copyDone': 'Hardware copiato negli appunti',
  'hardware.screenshot': 'Hardware (live)',
  'card.cpu': 'Processore',
  'card.memory': 'Memoria',
  'card.gpu': 'Scheda grafica',
  'card.storage': 'Archiviazione',
  'card.network': 'Rete',
  'card.audio': 'Audio',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'Schermo',
  'hero.system': 'Sistema',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': 'Memoria',
  'hero.gpu': 'GPU',
  'hero.storage': 'Archiviazione',
  'hero.monitor': 'Schermo',
  'hero.host': 'Host',
  'hero.biosSettings': 'Impostazioni BIOS',
  'hero.otherDevices': 'Altri dispositivi',
  'metric.usage': 'Utilizzo',
  'metric.threads': 'thread',
  'metric.devices': 'dispositivi',
  'metric.adapters': 'adattatori',
  'metric.disks': 'dischi',
  'metric.monitors': 'schermi',
  'metric.coresThreads': 'Core / thread',
  'metric.maxClock': 'Freq. max',
  'metric.socket': 'Socket',
  'metric.simd': 'Set di istruzioni',
  'metric.missing': 'Mancante',
  'level.supported': 'Compatibile',
  'level.limited': 'Parziale',
  'level.unsupported': 'Non compatibile',
  'bios.secureBoot': 'Secure Boot',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'Impostazioni BIOS',
  'settings.language': 'Lingua',
};

const Map<String, String> _es = {
  'common.copy': 'Copiar',
  'common.export': 'Exportar',
  'common.exportPng': 'Exportar como imagen (PNG)',
  'common.exportTxt': 'Exportar como texto (TXT)',
  'common.refresh': 'Volver a escanear',
  'common.more': 'Más',
  'hardware.title': 'Hardware',
  'hardware.ready': 'Hardware listo',
  'hardware.scanning': 'Escaneando',
  'hardware.waiting': 'En espera',
  'hardware.import': 'Importar datos de hardware',
  'hardware.externalReport': 'Informe externo',
  'hardware.nextWizard': 'Siguiente: asistente',
  'hardware.copyDone': 'Hardware copiado al portapapeles',
  'hardware.screenshot': 'Hardware (en vivo)',
  'card.cpu': 'Procesador',
  'card.memory': 'Memoria',
  'card.gpu': 'Gráficos',
  'card.storage': 'Almacenamiento',
  'card.network': 'Red',
  'card.audio': 'Audio',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'Pantalla',
  'hero.system': 'Sistema',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': 'Memoria',
  'hero.gpu': 'GPU',
  'hero.storage': 'Almacenamiento',
  'hero.monitor': 'Pantalla',
  'hero.host': 'Equipo',
  'hero.biosSettings': 'Ajustes de BIOS',
  'hero.otherDevices': 'Otros dispositivos',
  'metric.usage': 'Uso',
  'metric.threads': 'hilos',
  'metric.devices': 'dispositivos',
  'metric.adapters': 'adaptadores',
  'metric.disks': 'discos',
  'metric.monitors': 'pantallas',
  'metric.coresThreads': 'Núcleos / hilos',
  'metric.maxClock': 'Frec. máx.',
  'metric.socket': 'Zócalo',
  'metric.simd': 'Instrucciones',
  'metric.missing': 'Falta',
  'level.supported': 'Compatible',
  'level.limited': 'Parcial',
  'level.unsupported': 'No compatible',
  'bios.secureBoot': 'Secure Boot',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'Ajustes de BIOS',
  'settings.language': 'Idioma',
};

const Map<String, String> _pt = {
  'common.copy': 'Copiar',
  'common.export': 'Exportar',
  'common.exportPng': 'Exportar como imagem (PNG)',
  'common.exportTxt': 'Exportar como texto (TXT)',
  'common.refresh': 'Verificar novamente',
  'common.more': 'Mais',
  'hardware.title': 'Hardware',
  'hardware.ready': 'Hardware pronto',
  'hardware.scanning': 'Analisando',
  'hardware.waiting': 'Aguardando',
  'hardware.import': 'Importar dados de hardware',
  'hardware.externalReport': 'Relatório externo',
  'hardware.nextWizard': 'Avançar: assistente',
  'hardware.copyDone': 'Hardware copiado para a área de transferência',
  'hardware.screenshot': 'Hardware (ao vivo)',
  'card.cpu': 'Processador',
  'card.memory': 'Memória',
  'card.gpu': 'Gráficos',
  'card.storage': 'Armazenamento',
  'card.network': 'Rede',
  'card.audio': 'Áudio',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'Monitor',
  'hero.system': 'Sistema',
  'hero.bios': 'BIOS',
  'hero.cpu': 'CPU',
  'hero.memory': 'Memória',
  'hero.gpu': 'GPU',
  'hero.storage': 'Armazenamento',
  'hero.monitor': 'Monitor',
  'hero.host': 'Host',
  'hero.biosSettings': 'Configurações da BIOS',
  'hero.otherDevices': 'Outros dispositivos',
  'metric.usage': 'Uso',
  'metric.threads': 'threads',
  'metric.devices': 'dispositivos',
  'metric.adapters': 'adaptadores',
  'metric.disks': 'discos',
  'metric.monitors': 'monitores',
  'metric.coresThreads': 'Núcleos / threads',
  'metric.maxClock': 'Freq. máx.',
  'metric.socket': 'Soquete',
  'metric.simd': 'Instruções',
  'metric.missing': 'Faltando',
  'level.supported': 'Compatível',
  'level.limited': 'Parcial',
  'level.unsupported': 'Incompatível',
  'bios.secureBoot': 'Secure Boot',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'Configurações da BIOS',
  'settings.language': 'Idioma',
};

const Map<String, String> _ru = {
  'common.copy': 'Копировать',
  'common.export': 'Экспорт',
  'common.exportPng': 'Экспорт в изображение (PNG)',
  'common.exportTxt': 'Экспорт в текст (TXT)',
  'common.refresh': 'Сканировать заново',
  'common.more': 'Ещё',
  'hardware.title': 'Оборудование',
  'hardware.ready': 'Готово',
  'hardware.scanning': 'Сканирование',
  'hardware.waiting': 'Ожидание',
  'hardware.import': 'Импорт данных оборудования',
  'hardware.externalReport': 'Внешний отчёт',
  'hardware.nextWizard': 'Далее: мастер настройки',
  'hardware.copyDone': 'Информация скопирована в буфер обмена',
  'hardware.screenshot': 'Оборудование (в реальном времени)',
  'card.cpu': 'Процессор',
  'card.memory': 'Память',
  'card.gpu': 'Графика',
  'card.storage': 'Накопители',
  'card.network': 'Сеть',
  'card.audio': 'Звук',
  'card.bluetooth': 'Bluetooth',
  'card.monitor': 'Монитор',
  'hero.system': 'Система',
  'hero.bios': 'BIOS',
  'hero.cpu': 'ЦП',
  'hero.memory': 'Память',
  'hero.gpu': 'ГП',
  'hero.storage': 'Накопители',
  'hero.monitor': 'Монитор',
  'hero.host': 'Компьютер',
  'hero.biosSettings': 'Настройки BIOS',
  'hero.otherDevices': 'Другие устройства',
  'metric.usage': 'Загрузка',
  'metric.threads': 'потоков',
  'metric.devices': 'устройств',
  'metric.adapters': 'адаптеров',
  'metric.disks': 'дисков',
  'metric.monitors': 'мониторов',
  'metric.coresThreads': 'Ядра / потоки',
  'metric.maxClock': 'Макс. частота',
  'metric.socket': 'Сокет',
  'metric.simd': 'Набор инструкций',
  'metric.missing': 'Отсутствует',
  'level.supported': 'Совместимо',
  'level.limited': 'Частично',
  'level.unsupported': 'Несовместимо',
  'bios.secureBoot': 'Secure Boot',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'Настройки BIOS',
  'settings.language': 'Язык',
};

const Map<String, String> _ar = {
  'common.copy': 'نسخ',
  'common.export': 'تصدير',
  'common.exportPng': 'تصدير كصورة (PNG)',
  'common.exportTxt': 'تصدير كنص (TXT)',
  'common.refresh': 'إعادة فحص العتاد',
  'common.more': 'المزيد',
  'hardware.title': 'معلومات العتاد',
  'hardware.ready': 'العتاد جاهز',
  'hardware.scanning': 'جارٍ الفحص',
  'hardware.waiting': 'بانتظار الفحص',
  'hardware.import': 'استيراد بيانات العتاد',
  'hardware.externalReport': 'تقرير خارجي',
  'hardware.nextWizard': 'التالي: معالج الإعداد',
  'hardware.copyDone': 'تم نسخ معلومات العتاد',
  'hardware.screenshot': 'العتاد (مباشر)',
  'card.cpu': 'المعالج',
  'card.memory': 'الذاكرة',
  'card.gpu': 'بطاقة الرسوميات',
  'card.storage': 'التخزين',
  'card.network': 'الشبكة',
  'card.audio': 'الصوت',
  'card.bluetooth': 'البلوتوث',
  'card.monitor': 'الشاشة',
  'hero.system': 'النظام',
  'hero.bios': 'BIOS',
  'hero.cpu': 'المعالج',
  'hero.memory': 'الذاكرة',
  'hero.gpu': 'الرسوميات',
  'hero.storage': 'التخزين',
  'hero.monitor': 'الشاشة',
  'hero.host': 'الجهاز',
  'hero.biosSettings': 'إعدادات BIOS',
  'hero.otherDevices': 'أجهزة أخرى',
  'metric.usage': 'الاستخدام',
  'metric.threads': 'خيوط',
  'metric.devices': 'أجهزة',
  'metric.adapters': 'محولات',
  'metric.disks': 'أقراص',
  'metric.monitors': 'شاشات',
  'metric.coresThreads': 'الأنوية / الخيوط',
  'metric.maxClock': 'أقصى تردد',
  'metric.socket': 'المقبس',
  'metric.simd': 'مجموعة التعليمات',
  'metric.missing': 'مفقود',
  'level.supported': 'مدعوم',
  'level.limited': 'دعم جزئي',
  'level.unsupported': 'غير مدعوم',
  'bios.secureBoot': 'التمهيد الآمن',
  'bios.csm': 'CSM',
  'bios.ahci': 'AHCI',
  'bios.rebar': 'Resizable BAR',
  'bios.above4g': 'Above 4G',
  'bios.settings': 'إعدادات BIOS',
  'settings.language': 'اللغة',
};
