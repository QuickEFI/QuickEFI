#!/usr/bin/env node
/**
 * 规范化主板预设数据 assets/data/mbconfs.json。
 *
 * 命名规则：芯片组-型号后缀，例如 B360M-PLUS。
 *   - 去掉品牌/系列前缀（MSI、ASUS、华硕、MAG、ROG 等）
 *   - 去掉 CPU/GPU/系统版本/父子说明等噪声后缀
 *   - 丢弃无芯片组、无型号后缀（如 Z490 / Unknown / Unk）的未知数据
 *   - 同一平台、同一品牌下同名条目合并，保留配置最完整的一份
 *
 * 用法：node tool/normalize_mbconfs.mjs [--dry-run]
 */
import { readFile, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const MB_PATH = join(ROOT, 'assets', 'data', 'mbconfs.json');
const DRY_RUN = process.argv.includes('--dry-run');

const CHIPSETS = [
  // AMD
  'TRX40', 'TRX50', 'WRX90', 'WRX80', 'X399', 'X370', 'X470', 'X570', 'X670', 'X870',
  'B320', 'B350', 'B450', 'B550', 'B650', 'B840', 'B850', 'A320', 'A420', 'A520', 'A620', 'A820',
  // Intel HEDT / 工作站
  'X299', 'X99', 'X79', 'X58', 'W790', 'W680', 'W580', 'W480', 'C246', 'C612', 'C621', 'C422',
  // Intel 桌面
  'Z790', 'Z690', 'Z590', 'Z490', 'Z390', 'Z370', 'Z270', 'Z170', 'Z97', 'Z87', 'Z77', 'Z75', 'Z68', 'Z67',
  'H770', 'H670', 'H610', 'H570', 'H510', 'H470', 'H410', 'H370', 'H310', 'H270', 'H170', 'H110',
  'H97', 'H87', 'H81', 'H77', 'H67', 'H61', 'H57', 'H55', 'H51',
  'B760', 'B660', 'B560', 'B460', 'B365', 'B360', 'B350', 'B250', 'B150', 'B85', 'B75', 'B520',
  'Q670', 'Q570', 'Q470', 'Q370', 'Q270', 'Q170', 'Q87', 'Q77', 'Q67',
  'P67', 'P55', 'P45', 'P43', 'P35', 'G41', 'G31', 'X38', 'X48',
];

const escapeCI = (ch) =>
  /[A-Za-z]/.test(ch) ? `[${ch.toLowerCase()}${ch.toUpperCase()}]` : ch;
const CHIPSET_ALT = [...CHIPSETS]
  .sort((a, b) => b.length - a.length)
  .map((name) => [...name].map(escapeCI).join(''))
  .join('|');
const CHIPSET_RE = new RegExp(`(?<![A-Za-z])(${CHIPSET_ALT})(?![0-9])`);

const VENDOR_TOKENS = new Set([
  'MSI', 'ASUS', 'ASROCK', 'GIGABYTE', 'BIOSTAR', 'COLORFUL', 'COLORFIRE', 'ONDA', 'MAXSUN',
  'LENOVO', 'DELL', 'HP', 'HUAWEI', 'HONOR', 'ACER', 'MACHENIKE', 'MECHREVO', 'RAZER',
  'MICROSOFT', 'FUJITSU', 'HASEE', 'SHENQI', 'JINGYE', 'GALAXY', 'ERYING', 'HUANAN',
  'SOYO', 'JINGYUE', 'DESKTOP', 'LAPTOP',
]);

const STOP_TOKENS = new Set([
  'UNK', 'UNKNOWN', 'NONE', 'NA', 'TBD', 'NULL', 'N/A',
  'MAIN', 'MOTHERBOARD', 'BOARD', 'OPEN', 'OPENCORE', 'OC', 'EFI', 'HACKINTOSH', 'INSTALL',
  'GUIDE', 'ORIGIN', 'MACDESK', 'BOOTLOADER', 'MACOS', 'MAC', 'OS', 'WINDOWS', 'LINUX',
  'IGPU', 'IGP', 'DGPU', 'GPU', 'CPU', 'AMD', 'INTEL', 'RYZEN', 'PENTIUM', 'CELERON', 'XEON',
  'ATHLON', 'APU',
  'SONOMA', 'VENTURA', 'MONTEREY', 'BIGSUR', 'TAHOE', 'SIERRA', 'CATALINA', 'MOJAVE', 'HIGH', 'HS',
  'COMETLAKE', 'COMET', 'ROCKETLAKE', 'ROCKET', 'ALDERLAKE', 'ALDER', 'RAPTORLAKE', 'RAPTOR',
  'COFFEELAKE', 'COFFEE', 'SKYLAKE', 'SKY', 'KABYLAKE', 'KABY', 'HASWELL', 'IVYBRIDGE', 'IVY',
  'SANDYBRIDGE', 'SANDY', 'BROADWELL', 'BROAD', 'ZEN', 'ZEN1', 'ZEN2', 'ZEN3', 'ZEN4', 'ZEN5',
  'LAKE', 'NITTRO', 'NITRO', 'SAPPHIRE', 'SAPHIRE', 'GEFORCE', 'RADEON', 'NVIDIA', 'VEGA',
  'RX', 'GTX', 'RTX', 'GTS', 'GT', 'ES', 'ATX', 'MATX', 'REV', 'VERSION', 'V',
]);

const TYPO_MAP = {
  AROUS: 'AORUS',
  LEGENDS: 'LEGEND',
  MOTAR: 'MORTAR',
};

/** 返回 null 表示未知/无型号数据，应从预设中删除。 */
export function normalizeModelName(raw) {
  let s = String(raw ?? '').trim();
  if (!s) return null;

  // 去掉括号里的 CPU/显卡/上传者备注
  s = s.replace(/\([^)]*\)?/g, ' ').replace(/（[^）]*）?/g, ' ');
  // 去掉中文等非 ASCII 字符，避免上传标题混入
  s = s.replace(/[^\x00-\x7F]+/g, ' ');
  s = s.replace(/\.(rar|zip|7z|plist|dmg|iso|efi)\b/gi, ' ');
  // 版本号、修订号
  s = s.replace(/\brev\.?\s*\d+(?:\.\d+)*\b/gi, ' ');
  s = s.replace(/\d+\.\d+\.\d+(?:\.\d+)*/g, ' ');
  s = s.replace(/(?<![A-Za-z0-9])\d+\.\d+(?![A-Za-z0-9])/g, ' ');
  // 代号（Alder Lake、Coffee Lake 等）
  s = s.replace(
    /(alder|comet|coffee|rocket|raptor|cannon|ice|tiger|kaby|sky|sandy|ivy|broad|has)[\s._-]?lake/gi,
    ' ',
  );
  s = s.replace(/\bigpu\b/gi, ' ');
  s = s.replace(/\bm-?atx\b/gi, ' ');
  // 保留 M.2 之类的型号片段，其余点号视作分隔符
  s = s.replace(/\.(?=\d)/g, '');
  s = s.replace(/\./g, ' ');
  s = s.replace(/\+/g, '-');
  // 驼峰拆分：b450Mortar / AProWifi
  s = s.replace(/([a-z])([A-Z])/g, '$1-$2').replace(/([A-Z]+)([A-Z][a-z])/g, '$1-$2');
  // ASRock Fatal1ty AB350 → B350
  s = s.replace(/(?<![A-Za-z0-9])AB(?=(350|320|450)(?![0-9]))/gi, 'B');

  const match = s.match(CHIPSET_RE);
  if (!match) return null;

  let end = match.index + match[0].length;
  let suffixLetter = '';
  const nextChar = s[end];
  if (nextChar && /[miex]/i.test(nextChar)) {
    const after = s[end + 1];
    // 若后缀字母后紧跟小写字母，说明它是型号单词首字母（如 b450Mortar）
    if (!(after && /[a-z]/.test(after))) {
      suffixLetter = nextChar.toUpperCase();
      end += 1;
    }
  }
  const chipset = (match[1] + suffixLetter).toUpperCase();

  const rawTokens = s
    .slice(end)
    .replace(/[^A-Za-z0-9]+/g, '-')
    .split('-')
    .filter(Boolean);

  const out = [];
  for (let token of rawTokens) {
    const prev = out[out.length - 1];
    let noise = isNoise(token, prev);
    if (noise === 'skip') continue;
    if (noise) break;

    // 去掉粘连在型号后的 CPU 标记（Gamingi7）与版本数字（PLUS099）
    token = token.replace(/^(.*?[A-Za-z])(?:i[3579]\d*|r[3579]\d*|e[35]\d*)$/, '$1');
    token = token.replace(/([A-Za-z])\d{3,}.*$/, '$1');
    if (!token) break;

    noise = isNoise(token, prev);
    if (noise === 'skip') continue;
    if (noise) break;
    // AORUS 出现在型号后缀中间时，后面通常是显卡/其他描述
    if (/^AORUS$/i.test(token) && out.length > 0) break;

    let upper = token.toUpperCase();
    if (TYPO_MAP[upper]) upper = TYPO_MAP[upper];
    out.push(upper);
  }

  if (out.length === 0) return null;
  return `${chipset}-${out.join('-')}`;
}

function isNoise(token, prev) {
  const t = token.toUpperCase();
  if (!t) return true;
  if (VENDOR_TOKENS.has(t)) return 'skip';
  if (t === 'MASTER') return prev === 'AORUS' ? false : true;
  if (STOP_TOKENS.has(t)) return true;
  if (/^I[3579](\d|$)/.test(t)) return true;
  if (/^R[3579](\d|$)/.test(t)) return true;
  if (/^E[35](\d|$)/.test(t)) return true;
  if (/^RYZEN\d*$/.test(t)) return true;
  if (/^(RX|GTX|GTS|GT|RTX|HD|UHD|VEGA|ARC|QUADRO)\d{2,}/.test(t)) return true;
  if (/^(BCM|AX|INTEL)\d+/.test(t)) return true;
  if (/^(OC|EFI|OPENCORE)\d*/.test(t)) return true;
  if (/^\d+GB$/.test(t)) return true;
  if (/^\d+$/.test(t)) return true;
  if (/^\d{2,}/.test(t)) return true;
  if (/^(V|REV)\d+/.test(t)) return true;
  return false;
}

/** 配置完整度评分，用于同名条目去重时挑选最完整的一份。 */
function configScore(node) {
  if (Array.isArray(node)) return node.length + node.reduce((sum, item) => sum + configScore(item), 0);
  if (node && typeof node === 'object') {
    const keys = Object.keys(node);
    return keys.length + keys.reduce((sum, key) => sum + configScore(node[key]), 0);
  }
  return node === '' || node === null || node === undefined ? 0 : 1;
}

async function main() {
  const rawData = JSON.parse(await readFile(MB_PATH, 'utf8'));
  const stats = {
    inputRows: 0,
    keptRows: 0,
    removedUnknown: 0,
    removedDuplicate: 0,
    renamed: 0,
  };

  const result = {};
  for (const [platform, vendors] of Object.entries(rawData)) {
    const nextPlatform = {};
    for (const [vendor, vendorCodes] of Object.entries(vendors)) {
      /** @type {Map<string, {vendorCode: string, config: any, score: number}>} */
      const bestByModel = new Map();
      for (const [vendorCode, models] of Object.entries(vendorCodes)) {
        for (const [rawModel, config] of Object.entries(models)) {
          stats.inputRows += 1;
          const normalized = normalizeModelName(rawModel);
          if (!normalized) {
            stats.removedUnknown += 1;
            continue;
          }
          if (normalized !== rawModel) stats.renamed += 1;
          const score = configScore(config);
          const existing = bestByModel.get(normalized);
          if (!existing || score > existing.score) {
            if (existing) stats.removedDuplicate += 1;
            bestByModel.set(normalized, { vendorCode, config, score });
          } else {
            stats.removedDuplicate += 1;
          }
        }
      }

      const nextCodes = {};
      for (const [model, entry] of [...bestByModel.entries()].sort(([a], [b]) =>
        a.localeCompare(b, 'en'),
      )) {
        if (!nextCodes[entry.vendorCode]) nextCodes[entry.vendorCode] = {};
        nextCodes[entry.vendorCode][model] = entry.config;
        stats.keptRows += 1;
      }
      if (Object.keys(nextCodes).length > 0) nextPlatform[vendor] = nextCodes;
    }
    if (Object.keys(nextPlatform).length > 0) result[platform] = nextPlatform;
  }

  if (!DRY_RUN) {
    await writeFile(MB_PATH, JSON.stringify(result, null, 2) + '\n', 'utf8');
  }

  console.log(`输入主板条目: ${stats.inputRows}`);
  console.log(`保留条目: ${stats.keptRows}（重命名 ${stats.renamed}）`);
  console.log(`删除未知/无型号: ${stats.removedUnknown}`);
  console.log(`合并重复型号: ${stats.removedDuplicate}`);
  console.log(DRY_RUN ? 'dry-run：未写入文件' : `已写入 ${MB_PATH}`);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
