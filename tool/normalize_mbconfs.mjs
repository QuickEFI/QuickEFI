#!/usr/bin/env node
/**
 * 兼容入口：已由 build_mbconfs_from_efi.mjs 取代。
 * 旧版只会原地规整/删减 mbconfs.json，会误删可从 QuickEFI-EFI 恢复的主板型号，
 * 因此改为转发到新的重建脚本（从 QuickEFI-EFI 恢复并规范化主板预设）。
 *
 * 用法：node tool/normalize_mbconfs.mjs [--dry-run] [--report] [--efi-root <dir>]
 * 建议直接使用：node tool/build_mbconfs_from_efi.mjs
 */
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const script = fileURLToPath(new URL('./build_mbconfs_from_efi.mjs', import.meta.url));
const result = spawnSync(process.execPath, [script, ...process.argv.slice(2)], {
  stdio: 'inherit',
});
process.exit(result.status ?? 1);
