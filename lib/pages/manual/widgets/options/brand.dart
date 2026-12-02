import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';
import 'package:quickefi/utils/app_design.dart';
import 'package:quickefi/utils/config/models/enums/brand_enum.dart';

/// 品牌：作为设备身份里的一行，使用下拉选择。
///
/// 品牌只有可选的补充补丁语义，不需要把 11 个品牌全部铺成胶囊按钮；
/// 长说明收进下拉项的第二行，收起时只显示名称。
class BrandWidget extends StatefulWidget {
  const BrandWidget({super.key, required this.onChanged, this.brand = Brand.none});

  final ValueChanged onChanged;
  final Brand brand;

  @override
  State<BrandWidget> createState() => _BrandWidgetState();
}

class _BrandWidgetState extends State<BrandWidget> {
  late Brand brand = widget.brand;

  @override
  void didUpdateWidget(covariant BrandWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brand != widget.brand) {
      brand = widget.brand;
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = Brand.values
        .where((element) => element != Brand.none)
        .toList();

    return TitleCard(
      title: '品牌',
      subTitle: '按品牌补充对应补丁',
      content: SizedBox(
        width: 236,
        child: _BrandDropdown(
          value: brand == Brand.none ? null : brand,
          options: options,
          onChanged: (value) {
            brand = value ?? Brand.none;
            setState(() {});
            widget.onChanged.call(brand);
          },
        ),
      ),
    );
  }
}

class _BrandDropdown extends StatelessWidget {
  const _BrandDropdown({
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final Brand? value;
  final List<Brand> options;
  final ValueChanged<Brand?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: palette.hairline),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<Brand>(
          value: value,
          isExpanded: true,
          itemHeight: 56,
          hint: Text(
            '不设置',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          icon: Icon(
            Icons.expand_more_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          style: theme.textTheme.bodyMedium,
          selectedItemBuilder: (context) => [
            for (final option in options)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  option.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
          ],
          items: [
            for (final option in options)
              DropdownMenuItem<Brand>(
                value: option,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(option.text.title),
                    Text(
                      option.text.description,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (brand) {
            if (brand == null) return;
            onChanged(brand == value ? null : brand);
          },
        ),
      ),
    );
  }
}
