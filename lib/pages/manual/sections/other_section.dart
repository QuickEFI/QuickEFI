import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/manual/manual_config_controller.dart';
import 'package:quickefi/pages/shared/widgets/categorized_tab_view.dart';
import 'package:quickefi/pages/manual/widgets/options/acpi_ssdt_widget.dart';
import 'package:quickefi/pages/manual/widgets/options/boot_args.dart';
import 'package:quickefi/pages/manual/widgets/options/booter_widget.dart';
import 'package:quickefi/pages/manual/widgets/options/csr_setting.dart';
import 'package:quickefi/pages/manual/widgets/options/kernel_widget.dart';
import 'package:quickefi/pages/manual/widgets/options/optional_kext.dart';
import 'package:quickefi/pages/manual/widgets/options/rename_cpu_name.dart';
import 'package:quickefi/pages/manual/widgets/options/uefi_widget.dart';
import 'package:quickefi/pages/manual/widgets/options/uiscale.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/config_model.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_add_item.dart';
import 'package:quickefi/utils/config/models/acpi/acpi_patch_item.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_emulate.dart';
import 'package:quickefi/utils/config/models/kernel/kernel_quirks.dart';
import 'package:quickefi/utils/config/models/uefi/uefi_output.dart';
import 'package:quickefi/utils/config/models/uefi/uefi_quirks.dart';
import 'package:quickefi/utils/config/presets/sections/config_booter.dart';

/// 引导：启动参数 / 卡EB修复 两个子页。
class BootSectionView extends StatefulWidget {
  const BootSectionView({super.key});

  @override
  State<BootSectionView> createState() => _BootSectionViewState();
}

class _BootSectionViewState extends State<BootSectionView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) =>
          controller.normalRevision + controller.platformBaseRevision,
      builder: (context, revision, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;

        return CategorizedTabView(
          controller: _tabs,
          tabs: const [
            Tab(text: '启动参数'),
            Tab(text: '卡EB修复'),
          ],
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.pageGutter,
            AppSpacing.xs,
            AppSpacing.pageGutter,
            AppSpacing.sm,
          ),
          children: [
            BootArgs(revision: revision),
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: BooterWidget(
                booterQuirkTypes: ConfigBooter.booterQuirkTypes,
                booter: model.booter,
                onChanged: (value) {
                  controller.update(
                    (editor) => editor.updateBooterQuirks(value),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// KEXT：额外驱动。
class KextSectionView extends StatelessWidget {
  const KextSectionView({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) =>
          controller.normalRevision + controller.platformBaseRevision,
      builder: (context, revision, __) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _KextGuidance(),
            Expanded(
              child: OptionalKextWidget(revision: revision),
            ),
          ],
        );
      },
    );
  }
}

/// KEXT 页顶部的分组说明：用列表说明必选/按平台/按硬件三类。
class _KextGuidance extends StatelessWidget {
  const _KextGuidance();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    const items = [
      ('必选', 'Lilu、VirtualSMC：几乎所有配置都要，关掉会导致无法启动。'),
      ('按平台', 'CPU 电源管理、SMC 传感器：按 CPU 代际选，通常由平台页自动勾选。'),
      ('按硬件', '网卡、声卡、USB、读卡器等：只勾选实际存在的设备，多余的 kext 会拖慢启动。'),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.xs,
        AppSpacing.pageGutter,
        AppSpacing.sm,
      ),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 52,
                  child: Text(
                    items[i].$1,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    items[i].$2,
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 内核：Kernel Patch 与 Quirks 单独成页。
class KernelSectionView extends StatelessWidget {
  const KernelSectionView({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) =>
          controller.normalRevision + controller.platformBaseRevision,
      builder: (context, revision, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;
        return KernelWidget(
          kernel: model.kernel,
          section: KernelSection.kernelOnly,
          onChanged: (value) => applyKernelChange(controller, value),
        );
      },
    );
  }
}

/// 内核相关变更统一入口，Avoid 重复的 if-else。
void applyKernelChange(ManualConfigController controller, Object? value) {
  if (value is KernelQuirks) {
    controller.update((editor) => editor.updateKernelQuirks(value));
  } else if (value is KernelEmulate) {
    controller.update((editor) => editor.updateKernelEmulate(value));
  } else if (value is int) {
    controller.update((editor) => editor.updateSetApfsTrimTimeoutValue(value));
  }
}

/// 其它：品牌、特殊主板、SIP、CPU 改名、UI 缩放、ACPI 与 UEFI。
class MiscSectionView extends StatelessWidget {
  const MiscSectionView({super.key});

  @override
  Widget build(BuildContext context) {
    return Selector<ManualConfigController, int>(
      selector: (_, controller) =>
          controller.normalRevision + controller.platformBaseRevision,
      builder: (context, revision, __) {
        final controller = context.read<ManualConfigController>();
        final model = controller.model;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            CSRWidget(
              csrsetting: NvramSettingsAccessor.getCsrSetting(model),
              onChanged: (csrsetting) {
                controller.update((editor) {
                  editor.updateCSRSetting(csrsetting);
                });
              },
            ),
            RenameCPUNameWidget(
              processorType: model.processorType,
              cpuName: NvramSettingsAccessor.getCustomCpuName(model),
              onChanged: (processorType, cpuName) {
                controller.update((editor) {
                  editor.updateProcessorType(processorType, cpuName ?? "");
                });
              },
            ),
            UIScaleWidget(
              uiScale: NvramSettingsAccessor.getUiScale(model),
              onChanged: (uiScale) {
                controller.update((editor) {
                  editor.updateUIScale(uiScale);
                });
              },
            ),
            // 电源管理与 SSD Trim 策略：从 KEXT 页移到这里。
            KernelWidget(
              kernel: model.kernel,
              section: KernelSection.powerTrimOnly,
              onChanged: (value) => applyKernelChange(controller, value),
            ),
            AcpiSsdtWidget(
              acpi: model.acpi,
              onChanged: (value) {
                if (value is List<AcpiAddItem>) {
                  controller.update(
                    (editor) => editor.updateExtraSSDTs(value),
                  );
                } else if (value is List<AcpiPatchItem>) {
                  controller.update(
                    (editor) => editor.updateAcpiPatchItems(value),
                  );
                }
              },
            ),
            UEFIWidget(
              uefi: model.uefi,
              efiDriverOptions: controller.configService.efiDriverCatalog,
              onChanged: (value) {
                if (value is String) {
                  controller.update(
                    (editor) => editor.updateHfsDriverByPath(value),
                  );
                } else if (value is UefiOutput) {
                  controller.update(
                    (editor) => editor.updateUEFIOutput(value),
                  );
                } else if (value is UefiQuirks) {
                  controller.update(
                    (editor) => editor.updateUEFIQuirks(value),
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }
}
