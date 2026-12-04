import 'package:flutter_test/flutter_test.dart';
import 'package:quickefi/utils/update/repo_config.dart';

void main() {
  test('检查更新指向当前仓库', () {
    const config = RepoConfig.defaultConfig;
    expect(config.owner, 'QuickEFI');
    expect(config.repo, 'QuickEFI');
    expect(
      config.releasesUrl,
      'https://github.com/QuickEFI/QuickEFI/releases',
    );
  });
}
