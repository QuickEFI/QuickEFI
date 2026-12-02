import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/reims/reims_go_service.dart';
import 'package:quickefi/utils/update/github_releases.dart';

void main() {
  test('解析 vm list JSON 并保留运行状态', () {
    const output = '''
[
  {
    "name": "macos-tahoe",
    "driver_id": "builtin.driver.reims-macos",
    "state": "running",
    "pid": 1234,
    "cpus": 8,
    "memory": "16G",
    "disk_summary": "128G",
    "directory": "D:/reims/vms/macos-tahoe",
    "ssh_port": 2222
  },
  {
    "name": "sonoma",
    "driver_id": "builtin.driver.reims-macos",
    "state": "stopped",
    "cpus": 4,
    "memory": "8G",
    "directory": "D:/reims/vms/sonoma"
  }
]
''';
    final vms = ReimsGoService.parseVmList(output);
    expect(vms, hasLength(2));
    expect(vms.first.name, 'macos-tahoe');
    expect(vms.first.isRunning, isTrue);
    expect(vms.first.stateLabel, '运行中');
    expect(vms.first.cpus, 8);
    expect(vms.first.sshPort, 2222);
    expect(vms.last.isRunning, isFalse);
    expect(vms.last.stateLabel, '已停止');
  });

  test('空或本地化提示不会被当作镜像列表', () {
    expect(ReimsGoService.parseVmList(''), isEmpty);
    expect(ReimsGoService.parseVmList('当前没有已创建的虚拟机。'), isEmpty);
    expect(ReimsGoService.parseVmList('No virtual machines found.'), isEmpty);
  });

  test('解析 runtime list 的 active 标记与 QEMU 版本', () {
    const output = '''
* macos       3731afd-p3   api=1     10.0.2 [display-nvme] (D:/reims/runtimes/3731afd-p3)
  macos       3731afd-p4   api=1     10.0.3 (D:/reims/runtimes/3731afd-p4)
''';
    final runtimes = ReimsGoService.parseRuntimeList(output);
    expect(runtimes, hasLength(2));
    expect(runtimes.first.commit, '3731afd-p3');
    expect(runtimes.first.kind, 'macos');
    expect(runtimes.first.qemuVersion, '10.0.2');
    expect(runtimes.first.active, isTrue);
    expect(runtimes.first.directory, 'D:/reims/runtimes/3731afd-p3');
    expect(runtimes.last.commit, '3731afd-p4');
    expect(runtimes.last.active, isFalse);
  });

  test('运行时未安装提示被忽略', () {
    expect(
      ReimsGoService.parseRuntimeList('尚未安装任何便携运行时。'),
      isEmpty,
    );
    expect(
      ReimsGoService.parseRuntimeList('No portable runtimes installed.'),
      isEmpty,
    );
  });

  test('解析 runtime available 表格', () {
    const output = '''
COMMIT       CHANNEL    PUBLISHED        SIZE  INSTALLED
3731afd-p3   stable     2026-11-30     1.2 GB  *
3731afd-p4   alpha      2026-12-01     1.3 GB
''';
    final releases = ReimsGoService.parseRuntimeAvailable(output);
    expect(releases, hasLength(2));
    expect(releases.first.commit, '3731afd-p3');
    expect(releases.first.channel, 'stable');
    expect(releases.first.size, '1.2 GB');
    expect(releases.first.installed, isTrue);
    expect(releases.last.channel, 'alpha');
    expect(releases.last.installed, isFalse);
  });

  test('客户端只选正式版本与 Windows EXE', () {
    GithubReleaseInfo release(String tag, List<String> assets) {
      return GithubReleaseInfo(
        tag: tag,
        name: tag,
        publishedAt: null,
        assets: [
          for (final name in assets)
            GithubReleaseAsset(
              name: name,
              downloadUrl: 'https://example.com/$name',
              size: 1,
            ),
        ],
      );
    }

    final releases = [
      release('dev', ['reims-go-v0.2.12-dev-34b1569-windows-amd64.exe']),
      release('runtime-3731afd-p3', ['reims-runtime-win-x64.tar.zst']),
      release('v0.2.11', [
        'SHA256SUMS.txt',
        'reims-go-v0.2.11-windows-amd64.zip',
        'reims-go-v0.2.11-windows-amd64.exe',
      ]),
    ];
    final picked = ReimsGoService.pickClientRelease(releases);
    expect(picked?.tag, 'v0.2.11');
    final asset = ReimsGoService.pickClientAsset(picked!);
    expect(
      asset?.name,
      'reims-go-v0.2.11-windows-amd64.exe',
    );
  });

  test('解析 doctor JSON', () {
    final report = ReimsDoctorReport.fromJson({
      'host': {
        'os': 'windows',
        'arch': 'amd64',
        'logical_cpus': 20,
        'physical_cores': 12,
        'total_ram_gb': 64.0,
        'avail_ram_gb': 48.0,
        'free_disk_gb': 260.5,
        'whpx': 'ready',
        'data_root': 'D:/reims',
        'gpus': [
          {
            'name': 'NVIDIA GeForce RTX 5060',
            'kind': 'discrete',
            'compat': 'supported',
            'driver_version': '32.0.16.1692',
            'vulkan_version': '1.4.351',
          },
        ],
      },
      'runtime': {'commit': '3731afd-p3'},
    });
    expect(report.whpxReady, isTrue);
    expect(report.whpxLabel, '已就绪');
    expect(report.gpus.single.name, 'NVIDIA GeForce RTX 5060');
    expect(report.gpus.single.compatibility, 'supported');
    expect(report.runtimeCommit, '3731afd-p3');
  });

  test('下载候选地址按镜像优先级回退且不重复', () {
    const url =
        'https://github.com/Nwflower/Reims-Go/releases/download/v0.2.11/reims-go-v0.2.11-windows-amd64.exe';
    final urls = ReimsGoService.downloadCandidates(
      url,
      ReimsDownloadMirror.options[2],
    );
    expect(urls.first, 'https://gh-proxy.com/$url');
    expect(urls.last, url);
    expect(urls, contains('https://ghproxy.net/$url'));
    expect(urls, contains('https://ghfast.top/$url'));
    expect(urls.toSet().length, urls.length);
  });

  test('直连镜像也保留加速地址兜底', () {
    const url =
        'https://github.com/Nwflower/Reims-Go/releases/download/v1/a.exe';
    final urls = ReimsGoService.downloadCandidates(
      url,
      ReimsDownloadMirror.options.first,
    );
    expect(urls.first, url);
    expect(urls.length, 4);
  });

  test('运行时发布识别 commit、Windows 包与通道', () {
    const release = GithubReleaseInfo(
      tag: 'runtime-9835066',
      name: 'Portable Runtime runtime-9835066 (alpha)',
      publishedAt: '2026-12-02T12:04:04Z',
      assets: [
        GithubReleaseAsset(
          name: 'reims-runtime-src-9835066.tar.zst',
          downloadUrl: 'https://example/src.tar.zst',
          size: 10,
        ),
        GithubReleaseAsset(
          name: 'reims-runtime-win-x64-9835066.tar.zst',
          downloadUrl: 'https://example/win.tar.zst',
          size: 50593792,
        ),
        GithubReleaseAsset(
          name: 'SHA256SUMS.txt',
          downloadUrl: 'https://example/SHA256SUMS.txt',
          size: 64,
        ),
      ],
    );
    expect(ReimsGoService.runtimeCommitOf(release), '9835066');
    expect(
      ReimsGoService.runtimeAssetOf(release, '9835066')?.name,
      'reims-runtime-win-x64-9835066.tar.zst',
    );
    expect(ReimsGoService.runtimeAssetOf(release, '8ae206e'), isNull);
    expect(ReimsGoService.isAlphaRuntime(release), isTrue);
    expect(
      ReimsGoService.runtimeCommitOf(
        const GithubReleaseInfo(
          tag: 'v0.2.11',
          name: 'Reims-Go v0.2.11',
          publishedAt: '',
          assets: [],
        ),
      ),
      '',
    );
    expect(ReimsGoService.formatBytes(50593792), '48 MB');
  });

  test('CLI 的 TLS 错误会被识别为网络失败', () {
    const message = 'list runtime releases: Get "https://api.github.com/repos/'
        'yxc0915/reims-vgpu/releases?per_page=100": tls: failed to verify '
        'certificate: x509: certificate signed by unknown authority';
    expect(ReimsGoService.isNetworkFailure(message), isTrue);
    expect(
      ReimsGoService.isNetworkFailure(
        'runtime 9835066 未安装，请先 run `reims-go runtime fetch`',
      ),
      isFalse,
    );
  });

  test('doctor 输出前后夹杂提示文本时仍能解析', () {
    const text = '''
正在检查宿主环境...
{
  "host": {"os": "windows", "whpx": "ready", "logical_cpus": 12},
  "runtime": {"commit": "abc1234"}
}
检查完成。
''';
    final report = ReimsGoService.parseDoctorReport(text);
    expect(report.whpxReady, isTrue);
    expect(report.logicalCpus, 12);
    expect(report.runtimeCommit, 'abc1234');
  });

  test('doctor 输出无 JSON 时抛 ReimsGoException', () {
    expect(
      () => ReimsGoService.parseDoctorReport('未找到可用的运行时'),
      throwsA(isA<ReimsGoException>()),
    );
  });
}
