import 'package:flutter/material.dart';
import 'package:quickefi/pages/shared/widgets/choice_list.dart';
import 'package:quickefi/pages/shared/widgets/title_card.dart';

class SettingsChoiceCard<T> extends StatelessWidget {
  const SettingsChoiceCard({
    super.key,
    required this.title,
    required this.choices,
    required this.selectedChoices,
    this.onChanged,
    this.isMultipleSelection = false,
    this.allowToggle = false,
    this.snippet,
    this.stacked = false,
  });

  final String title;
  final List<T> choices;
  final List<T> selectedChoices;
  final ValueChanged<List<T>>? onChanged;
  final bool isMultipleSelection;
  final bool allowToggle;
  final String? snippet;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    return TitleCard(
      title: title,
      snippet: snippet,
      stacked: stacked,
      content: ChoiceList<T>(
        choices: choices,
        selectedChoices: selectedChoices,
        isMultipleSelection: isMultipleSelection,
        allowToggle: allowToggle,
        onChanged: onChanged,
      ),
    );
  }
}
