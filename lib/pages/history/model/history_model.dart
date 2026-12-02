class HistoryModel {
  String name;

  /// 文件名
  String fileName;

  int timestamp;

  ///文件路径
  String path;

  ///备注
  String note;

  /// 平台标签，例如 Intel · Desktop · Haswell。
  String platform;

  /// SMBIOS 机型，例如 iMac20,1。
  String smbios;

  /// 启用中的 KEXT 数量。
  int kextCount;

  HistoryModel({
    this.fileName = '',
    this.name = '',
    this.timestamp = 0,
    this.path = '',
    this.note = '',
    this.platform = '',
    this.smbios = '',
    this.kextCount = 0,
  });

  factory HistoryModel.fromJson(Map<String, dynamic> map) {
    return HistoryModel(
      fileName: _stringValue(map['fileName']),
      path: _stringValue(map['path']),
      name: _stringValue(map['name']),
      timestamp: _intValue(map['timestamp']),
      note: _stringValue(map['note']),
      platform: _stringValue(map['platform']),
      smbios: _stringValue(map['smbios']),
      kextCount: _intValue(map['kextCount']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'path': path,
      'fileName': fileName,
      'name': name,
      'timestamp': timestamp,
      'note': note,
      'platform': platform,
      'smbios': smbios,
      'kextCount': kextCount,
    };
  }

  static String _stringValue(Object? value) {
    return value?.toString() ?? '';
  }

  static int _intValue(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value) ?? 0;
    return 0;
  }
}
