import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:quickefi/pages/shared/widgets/categorized_tab_view.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/nvram/boot_arg_model.dart';
import 'package:quickefi/utils/config/presets/sections/config_nvram.dart';
import 'package:quickefi/utils/config/services/config_option_provider.dart';
import 'package:quickefi/pages/shared/widgets/boot_arg_choice_list.dart';

class BootArgs extends StatefulWidget {
  const BootArgs({super.key, this.revision = 0});

  final int revision;

  @override
  State<BootArgs> createState() => _BootArgsState();
}

class _BootArgsState extends State<BootArgs> with TickerProviderStateMixin {
  late final TabController _tabController;
  late final List<_BootArgCategory> _categories;

  @override
  void initState() {
    super.initState();
    _categories = [
      _BootArgCategory(
        name: '调试类型',
        options: [
          ConfigNvram.verbose,
          ConfigNvram.keepsyms1,
          ConfigNvram.debug100,
          ConfigNvram.lilubetaall,
          ConfigNvram.watchdog,
          ConfigNvram.slide,
          ConfigNvram.no_compat_check,
          ConfigNvram.cpus,
        ],
      ),
      _BootArgCategory(
        name: 'AMFI/SIP相关',
        options: [
          ConfigNvram.amfi,
          ConfigNvram.amfi_get_out_of_my_way,
          ConfigNvram.ipc_control_port_options,
          ConfigNvram.amfipassbeta,
          ConfigNvram.revpatch_sbvmm,
        ],
      ),
      _BootArgCategory(
        name: '核显相关',
        options: [
          ConfigNvram.disablegfxfirmware,
          ConfigNvram.wegnoigpu,
          ConfigNvram.igfxvesa,
          ConfigNvram.igfxrpsc,
          ConfigNvram.igfxmpc,
          ConfigNvram.igfxfw,
          ConfigNvram.igfxcdc,
          ConfigNvram.igfxdvmt,
          ConfigNvram.igfxdbeo,
          ConfigNvram.igfxnotelemetryload,
          ConfigNvram.igfxbls,
          ConfigNvram.forceRenderStandby,
        ],
      ),
      _BootArgCategory(
        name: '独显相关',
        options: [
          ConfigNvram.wegnoegpu,
          ConfigNvram.nv_disable,
          ConfigNvram.unfairgva,
          ConfigNvram.radpg15,
          ConfigNvram.radvesa,
          ConfigNvram.raddvi,
          ConfigNvram.radcodec,
          ConfigNvram.ngfxcompat_ngfxgl_nvda_drv_vrl,
          ConfigNvram.applbkl,
        ],
      ),
      _BootArgCategory(
        name: '黑屏修复',
        options: [
          ConfigNvram.agdpmod_pikera,
          ConfigNvram.agdpmod_vit9696,
          ConfigNvram.agdpmod_ignore,
          ConfigNvram.igfxhdmidivs,
          ConfigNvram.igfxonln,
          ConfigNvram.igfxmlr,
          ConfigNvram.cdfon,
          ConfigNvram.igfxblr,
          ConfigNvram.igfxblt,
          ConfigNvram.gfxrst,
          ConfigNvram.amd_no_dgpu_accel,
          ConfigNvram.darkwake,
        ],
      ),
      _BootArgCategory(
        name: 'Above 4G Decoding',
        options: [
          ConfigNvram.npci2000,
          ConfigNvram.npci3000,
        ],
      ),
      _BootArgCategory(
        name: '触摸板修复',
        options: [
          ConfigNvram.i2c_force_polling,
        ],
      ),
      _BootArgCategory(
        name: '其他',
        options: [
          ConfigNvram.ctrsmt,
          ConfigNvram.brcmfx_country_hk,
          ConfigNvram.vsmcgen,
          ConfigNvram.swd_panic,
          ConfigNvram.dart,
        ],
      ),
    ];
    _tabController = TabController(vsync: this, length: _categories.length);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<ConfigOptionProvider>(builder: (context, provider, child) {
      return CategorizedTabView(
        controller: _tabController,
        tabs: [
          for (final category in _categories) Tab(text: category.name),
        ],
        children: [
          for (final category in _categories)
            _BootArgSwitchList(category: category, provider: provider),
        ],
      );
    });
  }
}

/// 单个分类下的启动参数列表：标题 + 说明 + 右侧开关。
class _BootArgSwitchList extends StatelessWidget {
  const _BootArgSwitchList({required this.category, required this.provider});

  final _BootArgCategory category;
  final ConfigOptionProvider provider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = BootArgChoiceMapper.selectedChoices(
      options: category.options,
      selectedBootArgs: provider.selectedBootArgs,
    ).toSet();

    void toggle(BootArgModel option, bool enabled) {
      final next = [...selected];
      if (enabled) {
        next.add(option.comment);
      } else {
        next.remove(option.comment);
      }
      provider.updateBootArgsForOptions(
        category.options,
        BootArgChoiceMapper.selectedModels(
          options: category.options,
          selectedChoices: next,
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.pageGutter,
        AppSpacing.xs,
        AppSpacing.pageGutter,
        AppSpacing.xl,
      ),
      itemCount: category.options.length,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        color: AppPalette.of(context).hairline,
      ),
      itemBuilder: (context, index) {
        final option = category.options[index];
        final enabled = selected.contains(option.comment);
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.arg,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _summary(option.comment),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Switch(
                value: enabled,
                onChanged: (value) => toggle(option, value),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 说明取第一句，长文留在 InfoDot 里，避免列表被大段文字撑开。
  String _summary(String comment) {
    final text = comment.trim();
    if (text.isEmpty) return '';
    final cut = text.split(RegExp(r'[。；\n]')).first.trim();
    return cut.isEmpty ? text : cut;
  }
}

class _BootArgCategory {
  const _BootArgCategory({
    required this.name,
    required this.options,
  });

  final String name;
  final List<BootArgModel> options;
}
