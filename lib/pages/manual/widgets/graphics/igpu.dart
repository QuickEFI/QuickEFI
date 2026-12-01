import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu_advance.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu_base.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/device_properties/device_property_item.dart';
import 'package:quickefi/utils/config/models/device_properties/igpu_model.dart';
import 'package:quickefi/utils/config/support/platform_properties.dart';

/// 核显：方案选择 + 高级属性直接展开（不再弹窗）。
/// 接口定制与显示器 EDID 已移到生成引导下的独立页面。
class IgpuWidget extends StatelessWidget {
  const IgpuWidget({
    super.key,
    required this.igpuModels,
    this.onChanged,
    required this.platformCode,
    this.selectedigpuModel,
    this.onDevicePropertiesChanged,
    this.selectedDevicePropertyItems,
    this.embedded = false,
  });

  final String platformCode;
  final List<List<IgpuPropertyModel>> igpuModels;
  final List<IgpuPropertyModel>? selectedigpuModel;
  final ValueChanged? onChanged;
  final bool embedded;
  final Set<DevicePropertyItem>? selectedDevicePropertyItems;
  final Function(Set<DevicePropertyItem>)? onDevicePropertiesChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IgpuBase(
          igpuModels: igpuModels,
          selectedigpuModel: selectedigpuModel,
          onChanged: onChanged ?? (_) {},
          onDevicePropertiesChanged: onDevicePropertiesChanged,
          selectedDevicePropertyItems: selectedDevicePropertyItems,
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: palette.hairline),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm + 2,
                  AppSpacing.md,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '高级属性',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '按平台列出的核显 device properties，勾选后写入当前 config。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: 380,
                child: IgpuAdvance(
                  availableOptions: selectableIGPUDevicePropertyOptionsForPlatform(
                    platformCode,
                  ),
                  selectedDevicePropertyItems: selectedDevicePropertyItems,
                  onDevicePropertiesChanged: onDevicePropertiesChanged,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
