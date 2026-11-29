import 'package:flutter_test/flutter_test.dart';
import 'package:rapidefi/utils/config/advanced/advanced_config_document.dart';
import 'package:rapidefi/utils/config/config_model.dart';
import 'package:rapidefi/utils/config/services/config_session.dart';

void main() {
  test('高级编辑器写回布尔、列表与字符串字段', () {
    final applied = <ConfigModel>[];
    final document = AdvancedConfigDocument(
      source: ConfigModel(),
      onApply: (model, {notify = false}) => applied.add(model),
    );

    document.setValueNow(
      ['kernel', 'kernelQuirks', 'PanicNoKextDump'],
      true,
    );
    expect(applied.last.kernel.kernelQuirks.panicNoKextDump, isTrue);

    document.addItem(
      ['acpi', 'acpiAddItems'],
      listKey: 'acpiAddItems',
    );
    expect(applied.last.acpi.acpiAddItems, hasLength(1));

    document.setValueNow(
      ['acpi', 'acpiAddItems', 0, 'Path'],
      'SSDT-ADVANCED.aml',
    );
    expect(
      applied.last.acpi.acpiAddItems.single.path,
      'SSDT-ADVANCED.aml',
    );

    document.setValueNow(
      ['platformInfo', 'Generic'],
      <String, dynamic>{'SystemProductName': 'iMac20,1'},
    );
    expect(
      applied.last.platformInfo.generic?.systemProductName,
      'iMac20,1',
    );

    document.removeItem(['acpi', 'acpiAddItems'], 0);
    expect(applied.last.acpi.acpiAddItems, isEmpty);

    document.addItem(
      ['acpi', 'acpiPatchItems'],
      listKey: 'acpiPatchItems',
    );
    expect(document.error, isNull);
    expect(applied.last.acpi.acpiPatchItems, hasLength(1));

    document.dispose();
  });

  test('会话可直接应用高级编辑器模型', () {
    final session = ConfigSession.from(ConfigModel());
    final changed = ConfigModel();
    changed.kernel.kernelQuirks.panicNoKextDump = true;
    session.apply(changed);
    expect(session.current.kernel.kernelQuirks.panicNoKextDump, isTrue);
  });
}
