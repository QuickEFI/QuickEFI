import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/tabbed_title_card.dart';
import 'package:quickefi/widgets/state_keep_container.dart';

class ChoiceListCategory<T> {
  const ChoiceListCategory({
    required this.name,
    required this.choices,
    required this.selectedChoices,
    required this.onChanged,
    this.tips,
    this.tooltips,
    this.labelBuilder,
  });

  final String name;
  final List<T> choices;
  final List<T> selectedChoices;
  final ValueChanged<List<T>> onChanged;
  final List<String>? tips;
  final List<String>? tooltips;
  final String Function(T choice)? labelBuilder;
}

class CategorizedChoiceListCard<T> extends StatelessWidget {
  const CategorizedChoiceListCard({
    super.key,
    required this.title,
    required this.controller,
    required this.categories,
    this.subTitle,
    this.height = 400,
    this.isMultipleSelection = true,
    this.allowToggle = true,
    this.showHeader = true,
    this.layout = ChoiceListLayout.wrap,
  });

  final String title;
  final String? subTitle;
  final TabController controller;
  final List<ChoiceListCategory<T>> categories;
  final double height;
  final bool isMultipleSelection;
  final bool allowToggle;
  final bool showHeader;
  final ChoiceListLayout layout;

  @override
  Widget build(BuildContext context) {
    return TabbedTitleCard(
      showHeader: showHeader,
      title: title,
      subTitle: subTitle,
      controller: controller,
      height: height,
      tabs: categories.map((category) => Tab(text: category.name)).toList(),
      children: categories.map(_buildCategoryChoiceList).toList(),
    );
  }

  Widget _buildCategoryChoiceList(ChoiceListCategory<T> category) {
    return StateKeepContainer(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        child: ChoiceList<T>(
          tips: category.tips,
          tooltips: category.tooltips,
          choices: category.choices,
          selectedChoices: category.selectedChoices,
          isMultipleSelection: isMultipleSelection,
          allowToggle: allowToggle,
          layout: layout,
          labelBuilder: category.labelBuilder,
          onChanged: category.onChanged,
        ),
      ),
    );
  }
}
