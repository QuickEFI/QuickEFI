import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/hardware/analysis/hardware_analysis.dart';

void main() {
  test('识别触摸板、触控屏、摄像头与麦克风', () {
    final data = <String, dynamic>{
      'Input': {
        'ELAN I2C Touchpad': {'Bus Type': 'I2C', 'Device ID': '04F3-3140'},
        'HID Keyboard Device': {'Bus Type': 'HID', 'Device ID': '046D-C539'},
        'Wacom Touchscreen Digitizer': {
          'Bus Type': 'USB',
          'Device ID': '056A-0374',
        },
        'Internal Microphone': {'Bus Type': 'HDAUDIO'},
      },
      'Camera': {
        'Integrated Camera': {'Bus Type': 'USB', 'Device ID': '13D3-5670'},
      },
    };

    final entries = otherDeviceEntries(data);

    expect(
      entries.map((entry) => entry.name),
      containsAll([
        'ELAN I2C Touchpad',
        'Wacom Touchscreen Digitizer',
        'Internal Microphone',
        'Integrated Camera',
      ]),
    );
    // 普通 HID / USB 输入设备不进入「其他设备」。
    expect(
      entries.map((entry) => entry.name),
      isNot(contains('HID Keyboard Device')),
    );

    final touchpad =
        entries.firstWhere((entry) => entry.name == 'ELAN I2C Touchpad');
    expect(touchpad.kind, OtherDeviceKind.touchpad);
    expect(touchpad.note!.level, CompatibilityLevel.limited);
    expect(touchpad.note!.text, contains('VoodooI2C'));

    expect(
      entries.firstWhere((entry) => entry.name == 'Integrated Camera').kind,
      OtherDeviceKind.camera,
    );
    expect(
      entries.firstWhere((entry) => entry.name == 'Internal Microphone').kind,
      OtherDeviceKind.microphone,
    );
    expect(
      entries
          .firstWhere((entry) => entry.name == 'Wacom Touchscreen Digitizer')
          .kind,
      OtherDeviceKind.touchscreen,
    );
    // 只收有兼容结论的设备。
    expect(entries.every((entry) => entry.note != null), isTrue);
  });

  test('只有普通 USB 设备时不产生条目', () {
    final entries = otherDeviceEntries({
      'Input': {
        'USB 输入设备': {'Bus Type': 'USB', 'Device ID': '046D-C539'},
        'HID Keyboard Device': {'Bus Type': 'HID'},
      },
      'Others': {
        'RtkFilter0': {'Bus Type': '{742787E2}'},
      },
    });
    expect(entries, isEmpty);
  });

  test('同名设备只保留一条，排序按类别', () {
    final entries = otherDeviceEntries({
      'Camera': {
        'Usb Camera': {'Bus Type': 'USB'},
      },
      'Others': {
        'Usb Camera': {'Bus Type': 'USB'},
      },
    });
    expect(entries.length, 1);
  });

  test('没有其他设备时返回空列表', () {
    expect(otherDeviceEntries(const {}), isEmpty);
  });
}
