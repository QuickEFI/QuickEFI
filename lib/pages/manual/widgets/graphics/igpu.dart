import 'package:flutter/material.dart';
import 'package:quickefi/pages/manual/widgets/graphics/edid_page.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu_advance.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu_base.dart';
import 'package:quickefi/pages/manual/widgets/graphics/igpu_connector_customization.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/device_properties/device_property_item.dart';
import 'package:quickefi/utils/config/models/device_properties/igpu_model.dart';
import 'package:quickefi/utils/config/services/config_service.dart';
import 'package:quickefi/utils/config/support/platform_properties.dart';

/// 核显：单页方案选择 + 高级属性/接口/EDID 弹窗，不再使用四层 Tab。
class IgpuWidget extends StatelessWidget {
  const IgpuWidget({
    super.key,
    required this.igpuModels,
    this.onChanged,
    required this.platformCode,
    required this.igPlatformId,
    required this.preferExternalConnectors,
    this.selectedigpuModel,
    this.onDevicePropertiesChanged,
    this.connectorAllData = const {},
    this.onConnectorAllDataChanged,
    this.selectedDevicePropertyItems,
    this.onEdidChanged,
    this.edid,
    this.embedded = false,
  });

  final String? edid;
  final String platformCode;
  final String igPlatformId;
  final bool preferExternalConnectors;
  final List<List<IgpuPropertyModel>> igpuModels;
  final List<IgpuPropertyModel>? selectedigpuModel;
  final ValueChanged? onChanged;
  final ValueChanged<String>? onEdidChanged;
  final bool embedded;
  final Set<DevicePropertyItem>? selectedDevicePropertyItems;
  final Function(Set<DevicePropertyItem>)? onDevicePropertiesChanged;
  final Map<int, String> connectorAllData;
  final void Function(int connectorIndex, String value)?
      onConnectorAllDataChanged;

  @override
  Widget build(BuildContext context) {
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
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => _openPanel(
                context,
                '高级属性',
                IgpuAdvance(
                  availableOptions:
                      selectableIGPUDevicePropertyOptionsForPlatform(
                    ConfigService().configModel.platformCode,
                  ),
                  selectedDevicePropertyItems: selectedDevicePropertyItems,
                  onDevicePropertiesChanged: onDevicePropertiesChanged,
                ),
              ),
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('高级属性'),
            ),
            OutlinedButton.icon(
              onPressed: () => _openPanel(
                context,
                '接口定制',
                IgpuConnectorCustomization(
                  platformCode: platformCode,
                  igPlatformId: igPlatformId,
                  preferExternalConnectors: preferExternalConnectors,
                  connectorAllData: connectorAllData,
                  onChanged: onConnectorAllDataChanged,
                ),
              ),
              icon: const Icon(Icons.cable_rounded, size: 16),
              label: const Text('接口定制'),
            ),
            OutlinedButton.icon(
              onPressed: () => _openPanel(
                context,
                '显示器 EDID',
                EDIDPage(edid: edid, onChanged: onEdidChanged),
              ),
              icon: const Icon(Icons.monitor_heart_outlined, size: 16),
              label: const Text('显示器 EDID'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _openPanel(
    BuildContext context,
    String title,
    Widget child,
  ) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.all(AppSpacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960, maxHeight: 720),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.sm,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(dialogContext)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
