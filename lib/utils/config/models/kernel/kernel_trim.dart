class KernelTrim {
  final int value;

  /// 短标题（界面显示用），不再把整段 comment 当标签。
  final String title;

  final String comment;

  /// 完整说明，只用于 InfoDot。
  final List<String> note;

  const KernelTrim({
    this.value = -1,
    this.title = '',
    this.comment = '',
    this.note = const [],
  });
}
