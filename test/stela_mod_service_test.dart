import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/image/usb_disk_service.dart';
import 'package:quickefi/utils/stela/stela_mod_service.dart';
import 'package:quickefi/utils/update/github_releases.dart';

UsbDisk disk({
  int number = 2,
  String name = 'Flash Drive',
  int sizeBytes = 64000000000,
  String devicePath = '',
}) {
  return UsbDisk(
    number: number,
    name: name,
    sizeBytes: sizeBytes,
    serial: 'SERIAL',
    busType: 'USB',
    devicePath: devicePath,
  );
}

void main() {
  test('容量按 stela 的十进制 GB 显示', () {
    expect(StelaModService.sizeText(64000000000), '64.0 GB');
    expect(StelaModService.sizeText(8000000000), '8.0 GB');
    expect(StelaModService.sizeText(0), '大小未知');
  });

  test('整盘标识与 stela 的 STICK 名称一致', () {
    if (Platform.isWindows) {
      expect(StelaModService.wholeDiskId(disk()), 'PhysicalDrive2');
    } else {
      expect(
          StelaModService.wholeDiskId(disk(devicePath: '/dev/disk5')), 'disk5');
    }
  });

  test('确认文本接受型号、容量与整数 GB', () {
    final usb = disk();
    expect(StelaModService.confirmsDisk(usb, 'Flash Drive'), isTrue);
    expect(StelaModService.confirmsDisk(usb, 'flashdrive'), isTrue);
    expect(StelaModService.confirmsDisk(usb, '64.0 GB'), isTrue);
    expect(StelaModService.confirmsDisk(usb, '64GB'), isTrue);
    expect(StelaModService.confirmsDisk(usb, ''), isFalse);
    expect(StelaModService.confirmsDisk(usb, '63.9 GB'), isFalse);
    expect(StelaModService.confirmsDisk(usb, 'PhysicalDrive2'), isFalse);
  });

  test('创建参数包含整盘、确认文本与安装介质', () {
    final args = StelaModService.createArgs(
      disk: disk(),
      installer: 'offline',
      macos: 'latest',
      downloadDir: r'C:\cache',
    );
    expect(args.first, 'create');
    expect(args, contains('PhysicalDrive2'));
    expect(args.sublist(args.indexOf('--confirm-disk'), args.length),
        containsAllInOrder(['--confirm-disk', '64.0 GB']));
    expect(args.sublist(args.indexOf('--installer'), args.length),
        containsAllInOrder(['--installer', 'offline']));
    expect(args, containsAllInOrder(['--macos', 'latest']));
    expect(args, contains('-y'));
    expect(args, isNot(contains('--wifi')));

    final wifi = StelaModService.createArgs(
      disk: disk(),
      installer: 'online',
      macos: '27.2',
      downloadDir: r'C:\cache',
      wifiSsid: 'Home',
      wifiPassphraseFile: r'C:\tmp\pass.txt',
    );
    expect(wifi, containsAllInOrder(['--wifi', 'Home']));
    expect(
      wifi.sublist(wifi.indexOf('--wifi-passphrase-file'), wifi.length),
      containsAllInOrder(['--wifi-passphrase-file', r'C:\tmp\pass.txt']),
    );
  });

  test('维护命令参数', () {
    expect(StelaModService.statusArgs(r'E:\'), ['status', r'E:\']);
    expect(
      StelaModService.updateArgs(r'E:\', r'C:\cache'),
      containsAllInOrder(
          ['update', r'E:\', '--download-dir', r'C:\cache', '-y']),
    );
    expect(
      StelaModService.logArgs('', r'C:\log.txt'),
      ['log', '--output', r'C:\log.txt'],
    );
    expect(
      StelaModService.logArgs(r'E:\', r'C:\log.txt'),
      containsAllInOrder([r'E:\', '--output', r'C:\log.txt']),
    );
    expect(StelaModService.uninstallArgs(r'E:\'), ['uninstall', r'E:\']);
  });

  test('发布包按平台挑选', () {
    final release = GithubReleaseInfo(
      tag: 'v0.5.103',
      name: 'test',
      publishedAt: '2026-11-22',
      assets: const [
        GithubReleaseAsset(
          name: 'SHA256SUMS',
          downloadUrl: 'https://example.test/SHA256SUMS',
          size: 10,
        ),
        GithubReleaseAsset(
          name: 'stela-v0.5.103-windows-x86_64.zip',
          downloadUrl: 'https://example.test/win.zip',
          size: 20,
        ),
        GithubReleaseAsset(
          name: 'stela-v0.5.103-macos-universal.tar.gz',
          downloadUrl: 'https://example.test/mac.tar.gz',
          size: 30,
        ),
      ],
    );
    final asset = StelaModService.pickAsset(release);
    expect(asset, isNotNull);
    if (Platform.isWindows) {
      expect(asset!.name, contains('windows'));
    } else if (Platform.isMacOS) {
      expect(asset!.name, contains('macos'));
    }
  });

  test('日志行去掉终端控制字符', () {
    expect(
      StelaModService.cleanLine('\u001b[32mpreparing\u001b[0m  '),
      'preparing',
    );
  });
}
