import 'package:flutter/material.dart';
import 'package:quickefi/utils/config/models/enums/csr_setting_enum.dart';
import 'package:quickefi/pages/shared/widgets/setting_controls.dart';

class CSRWidget extends StatefulWidget {
  final ValueChanged onChanged;
  final CsrSetting csrsetting;
  const CSRWidget(
      {super.key, required this.onChanged, this.csrsetting = CsrSetting.none});

  @override
  State<CSRWidget> createState() => _CSRWidgetState();
}

class _CSRWidgetState extends State<CSRWidget> {
  late CsrSetting csrsetting = widget.csrsetting;

  @override
  void didUpdateWidget(covariant CSRWidget oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.csrsetting != widget.csrsetting) {
      csrsetting = widget.csrsetting;
    }
  }

  @override
  Widget build(BuildContext context) {
    final options =
        CsrSetting.values.where((element) => element != CsrSetting.none).toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: AppSettingDropdown<CsrSetting>(
        label: 'SIP',
        value: csrsetting == CsrSetting.none ? null : csrsetting,
        items: options,
        labelBuilder: (item) => '${item.value}（${item.nvramValue}）',
        description: '系统完整性保护；默认关闭 SIP，装好系统后可按需收紧。',
        onChanged: (value) {
          csrsetting = value ?? CsrSetting.none;
          setState(() {});
          widget.onChanged.call(csrsetting);
        },
      ),
    );
  }
}
