#!/usr/bin/env node
/**
 * 从 QuickEFI-EFI 的 EFI 数据恢复/补充 APP 的主板预设，重建 assets/data/mbconfs.json。
 *
 * 数据来源：
 *   - QuickEFI-EFI/hardware/mbconfs.json        主板配置库（自带平台/品牌/配置）
 *   - QuickEFI-EFI/configs/index.json + dedupe.json  OpenCoreEFIs 独立 config.plist（含 efidata 上游仓库名）
 *   - QuickEFI-EFI/efi-library/index.json       EFI 库精选（桌面机）
 *   - QuickEFI-EFI/hardware/efidata.json        上游仓库地址 / 别名（用于从仓库名里提取主板型号）
 *   - 现有 assets/data/mbconfs.json             已有条目（原样保留，仅做规范名修正与合并）
 *
 * 型号命名：芯片组-型号后缀，例如 B360M-PLUS、B450M-MORTAR-MAX。
 *   - 从仓库名/文件名（`__` 前的原始名、`addr` 指向的 GitHub 仓库）中提取真实主板型号
 *   - 用严格词典分词校验，拒绝缺少型号的纯芯片组名（如 Z490）与截断噪声
 *   - 无芯片组/无型号后缀的未知条目丢弃；同平台同品牌同名合并，保留配置最完整的一份
 *   - 配置由真实 config.plist 转换，缺失 SMBIOS 或含隐私字段的配置丢弃
 *
 * 用法：
 *   node tool/build_mbconfs_from_efi.mjs [--efi-root <QuickEFI-EFI 目录>] [--dry-run] [--report]
 */
import { readFile, writeFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const MB_PATH = join(ROOT, 'assets', 'data', 'mbconfs.json');
const argv = process.argv.slice(2);
const argValue = (flag, def) => {
  const i = argv.indexOf(flag);
  return i >= 0 && argv[i + 1] && !argv[i + 1].startsWith('--') ? argv[i + 1] : def;
};
const EFI_ROOT = resolve(argValue('--efi-root', join(ROOT, '..', 'QuickEFI-EFI')));
const DRY_RUN = argv.includes('--dry-run');
const REPORT = argv.includes('--report');

// ─────────────────────────────────────────────────────────────────────────────
// 一、型号提取：严格词典分词
// ─────────────────────────────────────────────────────────────────────────────

const CHIPSETS = [
  'TRX40', 'TRX50', 'WRX90', 'WRX80', 'X399', 'X370', 'X470', 'X570', 'X670', 'X870',
  'B320', 'B350', 'B450', 'B550', 'B650', 'B840', 'B850', 'A320', 'A420', 'A520', 'A620', 'A820',
  'X299', 'X99', 'X79', 'X58', 'W790', 'W680', 'W580', 'W480', 'C246', 'C612', 'C621', 'C422',
  'Z890', 'Z790', 'Z690', 'Z590', 'Z490', 'Z390', 'Z370', 'Z270', 'Z170', 'Z97', 'Z87', 'Z77', 'Z75', 'Z68', 'Z67',
  'H810', 'H770', 'H670', 'H610', 'H570', 'H510', 'H470', 'H410', 'H370', 'H310', 'H270', 'H170', 'H110', 'H97', 'H87', 'H81', 'H77', 'H67', 'H61', 'H57', 'H55', 'H51',
  'B860', 'B760', 'B660', 'B560', 'B460', 'B365', 'B360', 'B250', 'B150', 'B85', 'B75', 'B520',
  'Q670', 'Q570', 'Q470', 'Q370', 'Q270', 'Q170', 'Q87', 'Q77', 'Q67',
  'P67', 'P55', 'P45', 'P43', 'P35', 'G41', 'G31', 'X38', 'X48',
];
const escCI = (ch) => (/[A-Za-z]/.test(ch) ? `[${ch.toLowerCase()}${ch.toUpperCase()}]` : ch);
const CHIP_ALT = [...new Set(CHIPSETS)].sort((a, b) => b.length - a.length).map((s) => [...s].map(escCI).join('')).join('|');
const CHIP_RE = new RegExp(`(${CHIP_ALT})(?![0-9])`, 'gi');

// 品牌词表：从文本中识别品牌（英文品牌在仓库名/标题中识别，中文用于中文标题/目录名）
const EN_VENDOR_TOKENS = [
  ['ASROCK', 'ASRock'], ['GIGABYTE', 'Gigabyte'], ['COLORFUL', 'Colorful'], ['MACHENIKE', 'Machenike'],
  ['MECHREVO', 'MechRev'], ['MACHINIST', 'MACHINIST'], ['MICROSOFT', 'Microsoft'], ['MECHREV', 'MechRev'],
  ['THUNDEROBOT', 'ThundeRobot'], ['BIOSTAR', 'Biostar'], ['MAXSUN', 'MAXSUN'], ['HUAWEI', 'Huawei'],
  ['LENOVO', 'Lenovo'], ['SHENQI', 'ShenQi'], ['JINGYUE', 'Jingye'], ['JINGYE', 'Jingye'], ['JGINYUE', 'Jingye'],
  ['HUANAN', 'HuaNan'], ['GALAXY', 'Galaxy'], ['ERYING', 'ErYing'], ['NAOKE', 'NaoKe'], ['HONOR', 'Honor'],
  ['XIAOMI', 'Xiaomi'], ['HASEE', 'Hasee'], ['RAZER', 'Razer'], ['FUJITSU', 'Fujitsu'], ['COLORFIRE', 'Colorful'],
  ['ICRAFT', 'MAXSUN'], ['ASUS', 'ASUS'], ['DELL', 'Dell'], ['ACER', 'Acer'], ['ONDA', 'ONDA'], ['AIGO', 'Aigo'],
  ['GIGA', 'Gigabyte'], ['MSI', 'MSI'], ['HP', 'HP'], ['X79', null], ['X99', null],
];
const CN_VENDOR_WORDS = [
  ['华硕', 'ASUS'], ['技嘉', 'Gigabyte'], ['微星', 'MSI'], ['华擎', 'ASRock'],
  ['七彩虹', 'Colorful'], ['联想', 'Lenovo'], ['惠普', 'HP'], ['戴尔', 'Dell'],
  ['华南', 'HuaNan'], ['英特尔', 'Intel'], ['铭瑄', 'MAXSUN'], ['昂达', 'ONDA'],
  ['映泰', 'Biostar'], ['精粤', 'Jingye'], ['影驰', 'Galaxy'], ['爱国者', 'Aigo'],
  ['圣旗', 'ShenQi'], ['尔英', 'ErYing'], ['脑科', 'NaoKe'], ['华为', 'Huawei'],
  ['小米', 'Xiaomi'], ['宏碁', 'Acer'], ['神舟', 'Hasee'], ['雷神', 'ThundeRobot'],
  ['雷蛇', 'Razer'], ['机械师', 'Machenike'], ['机械革命', 'MechRev'], ['荣耀', 'Honor'],
  ['红米', 'Redmi'], ['炫龙', 'XuanLong'], ['博本', 'BoBen'], ['富士通', 'Fujitsu'],
  ['微软', 'Microsoft'], ['京东京造', 'Jingzao'], ['杂牌', null],
];
const KNOWN_VENDORS = new Set([
  'ASUS', 'ASRock', 'MSI', 'Gigabyte', 'Biostar', 'Colorful', 'MAXSUN', 'ONDA', 'HuaNan', 'ShenQi',
  'Jingye', 'Galaxy', 'Aigo', 'ErYing', 'NaoKe', 'Lenovo', 'HP', 'Dell', 'Acer', 'Huawei', 'Honor',
  'Xiaomi', 'Hasee', 'Razer', 'Microsoft', 'Fujitsu', 'Machenike', 'MechRev', 'Intel', 'MACHINIST',
  'ThundeRobot', 'Redmi', 'XuanLong', 'BoBen', 'Jingzao',
]);

// 型号词表：真实主板型号系列名 + 规范缩写（分词与校验依据）
const MODEL_WORDS = [
  // 通用系列词
  'GAMING', 'GAMING3', 'GAMING5', 'GAMING7', 'PRO', 'PRO4', 'PLUS', 'MAX', 'ULTRA', 'EXTREME', 'EXTREME4', 'EXTREME6',
  'MASTER', 'ELITE', 'STEEL', 'LEGEND', 'ITX', 'WIFI', 'WIFI6', 'WIFI6E', 'WIFI7', 'DDR3', 'DDR4', 'DDR5',
  'D4', 'D5', 'D6', 'AX', 'AC', 'BT', 'M2', 'TB3', 'TB4', 'ARGB', 'SLI', 'USB', 'CSM', 'CS',
  // ASUS
  'PRIME', 'TUF', 'ROG', 'STRIX', 'MAXIMUS', 'CROSSHAIR', 'SABERTOOTH', 'DELUXE', 'FORMULA', 'APEX', 'IMPACT',
  'GENE', 'PROART', 'CREATOR', 'KYLIN', 'HERO', 'MARK', 'MARK1', 'P8Z77V', 'LX', 'FATAL1TY', 'KILLER', 'GAMER', 'AYW',
  // MSI
  'MORTAR', 'TOMAHAWK', 'BAZOOKA', 'CARBON', 'EDGE', 'UNIFY', 'GODLIKE', 'ACE', 'BOMBER', 'VDH', 'VD', 'VDS',
  'VH', 'KRAIT', 'MEG', 'MPG', 'MAG', 'VC',
  // Gigabyte
  'AORUS', 'DS3H', 'S2H', 'HD3', 'HD3P', 'D3H', 'D3HP', 'D3P', 'D2V', 'D3V', 'D2H', 'UD', 'UD3', 'UD3H',
  'UD4', 'UD4H', 'UD5', 'UD5H', 'UD6', 'UD7', 'AERO', 'VISION', 'DESIGNARE', 'SNOW', 'DREAM',
  // ASRock
  'PHANTOM', 'PG', 'RIPTIDE', 'LIGHTNING', 'VELOCITY', 'HDV', 'HVS', 'HDVM', 'TAICHI', 'K4', 'K3', 'K6', 'M7', 'S1', 'S2',
  // Biostar / Colorful / MAXSUN / 其他
  'GTN', 'MH', 'SILVER', 'RACING', 'VALKYRIE', 'BATTLE', 'FROZEN', 'VULCAN', 'CVN', 'CHALLENGER', 'TERMINATOR',
  'BD4', 'VI', 'SD4', 'KII',
  // 罗马数字
  'II', 'III', 'IV', 'VI', 'VII', 'VIII', 'IX', 'XII',
];
const SINGLE_LETTERS = new Set('ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split(''));
const MODEL_LIST = [...new Set(MODEL_WORDS.filter((w) => w.length >= 2))].sort((a, b) => b.length - a.length);
const MODEL_SET = new Set(MODEL_WORDS);

const NOISE_STEMS = [
  'HACK', 'HAC', 'OPENC', 'OPEN', 'OPE', 'OC', 'EFI', 'AMD', 'INTEL', 'RYZEN', 'RYZE', 'RYZ',
  'SONOMA', 'VENTURA', 'MONTEREY', 'BIGSUR', 'TAHOE', 'CATALINA', 'MOJAVE', 'SIERRA', 'SEQUOIA', 'HIGHSIERRA',
  'PKG', 'HDMI', 'DISPLAY', 'DPORT', 'ETHERNET', 'MAC', 'OSX', 'IOS', 'MACOS', 'WINDOWS', 'LINUX',
  'RADEON', 'GEFORCE', 'NVIDIA', 'SAPPHIRE', 'CORSAIR', 'SAMSUNG', 'INSTALL', 'GUIDE',
  'SUPPORT', 'CONFIG', 'BOOT', 'CLOVER', 'OCAT', 'OPCORE', 'KEXTS', 'UEFI', 'LILU', 'WHATEVERGREEN', 'VIRTUAL',
  'RAPTOR', 'ALDER', 'COMET', 'COFFEE', 'ROCKET', 'SKYLAKE', 'KABY', 'HASWELL', 'BROADWELL', 'IVYBRIDGE', 'SANDY',
  'ZEN', 'PENTIUM', 'CELERON', 'XEON', 'ATHLON', 'NITRO', 'NITTRO', 'FENVI', 'DW1', 'DW18', 'BCM', 'RTL', 'ALC',
  'CORESETTINGS', 'CORES', 'MEMORY', 'DEVICE', 'PROPERTIES', 'TRACKPAD', 'BACKLIGHT', 'AUDIO', 'POWER', 'SOUND',
  'VOLUME', 'WARNING', 'HIBERNATE', 'SLEEP', 'SHUTDOWN', 'REBOOT', 'DESKTOP', 'LAPTOP', 'NOTEBOOK', 'FEATURE', 'SETTING',
  'BIOS', 'USBPORT', 'NETWORK', 'WIRELESS', 'BLUETOOTH', 'AQUANTIA', 'REALTEK', 'INTELWIFI', 'ITLWM', 'AIRPORT',
  'RXTX', 'UNKNOWN', 'UNKN', 'UNK', 'NONE', 'TBD', 'NULL', 'NATIVE', 'PATCHED', 'EDITED', 'MODIFIED',
];
const NOISE_PREFIX_RE = /^(?:UHD|HD|AX|AC|BCM|RTL)\d{2,}|^(?:I21\d|I22\d|I23\d|I350|I210|I211|I225|I226)\d*/;
const SUPPRESS_EXCLUDE = new Set();
const TRUNC_ALIAS = { DD: 'DDR4', DR4: 'DDR4', DR5: 'DDR5' };

function preClean(raw) {
  let s = String(raw ?? '').trim();
  if (!s) return '';
  if (/%[0-9A-F]{2}/i.test(s)) {
    try { s = decodeURIComponent(s); } catch (_) { /* ignore */ }
  }
  s = s.replace(/^https?:\/\/[^/]+\//i, '');
  s = s.replace(/[?#].*$/, '');
  s = s.replace(/\.(plist|zip|rar|7z|dmg|iso|efi|tar\.gz|tgz|tar)$/i, '');
  s = s.replace(/[^\x00-\x7F]+/g, '-');
  s = s.replace(/\([^)]*\)?/g, '-');
  s = s.replace(/\b[di]gpu\b/gi, '-');
  s = s.replace(/\bmac\s*os\b/gi, '-');
  s = s.replace(/\bm-?atx\b/gi, '-');
  s = s.replace(/(alder|comet|coffee|rocket|raptor|cannon|ice|tiger|kaby|sky|sandy|ivy|broad|has)[\s._-]?lake/gi, '-');
  s = s.replace(/\bM\.2\b/gi, 'M2');
  s = s.replace(/\brev\.?\s*\d+(?:\.\d+)*\b/gi, '-');
  s = s.replace(/\bOC[._-]?\d+(?:[._-]\d+)*/gi, '-');
  s = s.replace(/\b[RV]\d+(?:\.\d+){1,}(?:\.\d+)*/gi, '-');
  s = s.replace(/\d+(?:\.\d+){1,}(?:\.\d+)*/g, '-');
  s = s.replace(/\.(?=\d)/g, '');
  s = s.replace(/AROUS/gi, 'AORUS');
  s = s.replace(/\+/g, '-');
  s = s.replace(/([a-z])([A-Z])/g, '$1-$2').replace(/([A-Z]+)([A-Z][a-z])/g, '$1-$2');
  s = s.replace(/AB(?=(350|320|450)(?![0-9]))/gi, 'B');
  return s;
}

function startsWithNoiseStem(str) {
  const up = str.toUpperCase();
  for (const stem of NOISE_STEMS) if (up.startsWith(stem)) return true;
  return false;
}

function completeTrunc(rest) {
  if (rest.length < 5) return null;
  const cands = MODEL_LIST.filter((w) => w.length > rest.length && w.startsWith(rest) && w.length - rest.length <= 3);
  return cands.length === 1 ? cands[0] : null;
}

/** 对标点切分后的 chunk 做分词。status: ok | partial | stop | failStart */
function segmentChunk(chunk, prevTokens, { allowSingleLetter = true } = {}) {
  const up = chunk.toUpperCase();
  if (!up) return { tokens: [], status: 'ok' };
  if (up.length === 1 && SINGLE_LETTERS.has(up)) return { tokens: [up], status: 'ok' };
  if (/^[0-9]/.test(up)) return { tokens: [], status: prevTokens.length ? 'stop' : 'failStart' };
  if (up === 'MASTER') {
    if (prevTokens[prevTokens.length - 1] === 'AORUS') return { tokens: ['MASTER'], status: 'ok' };
    return { tokens: [], status: prevTokens.length ? 'stop' : 'failStart' };
  }
  if (MODEL_SET.has(up)) return { tokens: [up], status: 'ok' };

  const out = [];
  let i = 0;
  const n = up.length;
  while (i < n) {
    const rest = up.slice(i);
    if (i === 0 && startsWithNoiseStem(rest)) return { tokens: out, status: 'stop' };
    if (NOISE_PREFIX_RE.test(rest)) return { tokens: out, status: out.length || prevTokens.length ? 'stop' : 'failStart' };
    if (i > 0 && TRUNC_ALIAS[rest]) { out.push(TRUNC_ALIAS[rest]); i = n; break; }
    if (i > 0) {
      const comp = completeTrunc(rest);
      if (comp) { out.push(comp); i = n; break; }
    }
    let matched = null;
    for (const w of MODEL_LIST) {
      if (rest.startsWith(w)) { matched = w; break; }
    }
    if (matched) {
      if (matched === 'MASTER') {
        const prev = out.length ? out[out.length - 1] : prevTokens[prevTokens.length - 1];
        if (prev !== 'AORUS') return { tokens: out, status: out.length || prevTokens.length ? 'stop' : 'failStart' };
      }
      out.push(matched);
      i += matched.length;
      continue;
    }
    if (allowSingleLetter && i === 0 && n >= 3 && SINGLE_LETTERS.has(up[0])) {
      const after = up.slice(1);
      if (MODEL_LIST.some((w) => w.length >= 2 && after.startsWith(w))) {
        out.push(up[0]);
        i = 1;
        continue;
      }
    }
    return { tokens: out, status: out.length ? 'partial' : (prevTokens.length ? 'stop' : 'failStart') };
  }
  return { tokens: out, status: 'ok' };
}

function collapseRepeats(tokens) {
  let cur = tokens.slice();
  let changed = true;
  while (changed) {
    changed = false;
    const n = cur.length;
    outer: for (let len = Math.floor(n / 2); len >= 1; len--) {
      for (let st = 0; st + 2 * len <= n; st++) {
        let eq = true;
        for (let k = 0; k < len; k++) if (cur[st + k] !== cur[st + len + k]) { eq = false; break; }
        if (eq) { cur = [...cur.slice(0, st + len), ...cur.slice(st + 2 * len)]; changed = true; break outer; }
      }
    }
    if (changed) continue;
    const n2 = cur.length;
    for (let p = 1; p < n2; p++) {
      const tailLen = Math.min(p, n2 - 1);
      let eq = true;
      for (let k = 0; k < tailLen; k++) if (cur[n2 - tailLen + k] !== cur[k]) { eq = false; break; }
      if (eq) { cur = cur.slice(0, n2 - tailLen); changed = true; break; }
    }
    if (changed) continue;
    const out = [];
    for (const t of cur) {
      if (out.length && out[out.length - 1] === t) { changed = true; continue; }
      out.push(t);
    }
    cur = out;
  }
  return cur;
}

/** 驼峰拆分会把 ASRock / HuaNan 等品牌拆成两段，这里按品牌词表合并回去 */
function mergeVendorChunks(chunks) {
  const out = [];
  for (let i = 0; i < chunks.length; i++) {
    let merged = chunks[i];
    let j = i;
    while (j + 1 < chunks.length && merged.length < 16) {
      const next = merged + chunks[j + 1];
      if (EN_VENDOR_TOKENS.some(([t, v]) => v && t === next.toUpperCase())) {
        merged = next;
        j++;
      } else break;
    }
    out.push(merged);
    i = j;
  }
  return out;
}

const splitChunks = (str) => mergeVendorChunks(str.replace(/[^A-Za-z0-9]+/g, '-').split('-').filter(Boolean));
const isVendorToken = (ch) => {
  const up = ch.toUpperCase();
  return EN_VENDOR_TOKENS.some(([t, v]) => v && t === up);
};
// 只有系列/通用修饰词的前缀不足以构成独立型号（如单独的 ROG / STRIX / TUF / GAMING）
const WEAK_PREFIX = new Set([
  'ROG', 'STRIX', 'TUF', 'PRIME', 'GAMING', 'GAMER', 'PRO', 'PLUS', 'MAX', 'ELITE', 'ULTRA', 'MASTER',
  'HERO', 'EXTREME', 'DELUXE', 'AERO', 'VISION', 'AX', 'AC', 'WIFI', 'D4', 'D5', 'DDR4', 'DDR5', 'ARGB',
  'SLI', 'USB', 'CSM', 'M2', 'MARK', 'SE', 'BT',
]);

/**
 * 从任意原始文本（仓库名/文件名/标题）提取规范型号名：`芯片组-型号后缀`。
 * @param {string} raw
 * @param {{truncated?: boolean}} [opts] truncated 表示来源为 20 字符截断的文件名字段，可信度低，会更严格
 * @returns {string|null}
 */
export function normalizeModelName(raw, opts = {}) {
  const s = preClean(raw);
  if (!s) return null;
  let match = null;
  let m;
  CHIP_RE.lastIndex = 0;
  while ((m = CHIP_RE.exec(s))) {
    const idx = m.index;
    const prev = idx > 0 ? s[idx - 1] : '';
    const chip = m[1].toUpperCase();
    if (prev && /[0-9]/.test(prev)) continue;
    if (prev && /[A-Za-z]/.test(prev) && chip.startsWith('X') && /[Rr]/.test(prev)) continue;
    match = { index: idx, text: m[0], base: m[1] };
    break;
  }
  if (!match) return null;
  let end = match.index + match.text.length;
  const nextChar = s[end];
  let suffixLetter = '';
  if (nextChar && /[miex]/i.test(nextChar)) {
    const upNext = s.slice(end).toUpperCase();
    const after = s[end + 1];
    const isItx = upNext.startsWith('ITX');
    const startsModelWord = MODEL_LIST.some((w) => w.length >= 3 && !SUPPRESS_EXCLUDE.has(w) && upNext.startsWith(w));
    if (!isItx && !startsModelWord && !(after && /[a-z]/.test(after))) {
      suffixLetter = nextChar.toUpperCase();
      end += 1;
    }
  }
  const chipset = (match.base + suffixLetter).toUpperCase();
  // 芯片组之前的型号词：如 ROG-STRIX-B460I、MSI-MAG-X570-TOMAHAWK、Aorus-Elite-Z390
  const prefixTokens = [];
  for (const ch of splitChunks(s.slice(0, match.index))) {
    if (ch.length < 2 || isVendorToken(ch)) continue;
    if (startsWithNoiseStem(ch)) continue;
    const r = segmentChunk(ch, prefixTokens, { allowSingleLetter: false });
    if (r.status === 'ok') prefixTokens.push(...r.tokens);
  }
  if (prefixTokens.length && !prefixTokens.some((t) => !WEAK_PREFIX.has(t))) prefixTokens.length = 0;
  const suffixTokens = [];
  let lastStatus = 'ok';
  for (const ch of splitChunks(s.slice(end))) {
    if (isVendorToken(ch)) continue;
    const r = segmentChunk(ch, suffixTokens);
    suffixTokens.push(...r.tokens);
    lastStatus = r.status;
    if (r.status !== 'ok') break;
  }
  let tokens = collapseRepeats([...prefixTokens, ...suffixTokens]);
  if (tokens.length > 1 && tokens[tokens.length - 1] === 'AORUS') tokens.pop();
  if (!tokens.length) return null;
  if (opts.truncated) {
    if (lastStatus !== 'ok') return null;
    if (tokens[tokens.length - 1].length <= 1) return null;
  }
  return `${chipset}-${tokens.join('-')}`;
}

// ─────────────────────────────────────────────────────────────────────────────
// 二、平台 / 品牌识别
// ─────────────────────────────────────────────────────────────────────────────

const PLATFORM_ORDER = [
  'AMD Zen1 (Ryzen 1000, AM4)',
  'AMD Zen+ (Ryzen 2000, AM4)',
  'AMD Zen2 (Ryzen 3000, AM4)',
  'AMD Zen3 (Ryzen 5000, AM4)',
  'AMD Zen4 (Ryzen 7000, AM5)',
  'AMD Zen5 (Ryzen 9000, AM5)',
  'Intel (ASRock Desktop)',
  'Intel (ASUS Desktop)',
  'Intel (Gigabyte Desktop)',
  'Intel (MSI Desktop)',
  'Intel 2nd Gen (Sandy Bridge, LGA1155)',
  'Intel 3rd Gen (Ivy Bridge, LGA1155)',
  'Intel 4th Gen (Haswell, LGA1150)',
  'Intel 5th Gen (Broadwell, LGA1150)',
  'Intel 6th Gen (Skylake, LGA1151)',
  'Intel 7th Gen (Kaby Lake, LGA1151)',
  'Intel 8th Gen (Coffee Lake, LGA1151)',
  'Intel 9th Gen (Coffee Lake, LGA1151)',
  'Intel 8-9th Gen (Coffee Lake, LGA1151)',
  'Intel 10th Gen (Comet Lake, LGA1200)',
  'Intel 11th Gen (Rocket Lake, LGA1200)',
  'Intel 12th Gen (Alder Lake, LGA1700)',
  'Intel 13th Gen (Raptor Lake, LGA1700)',
  'Intel HEDT (X79/X99)',
];

// EFI 分类 -> APP 平台（null 表示按芯片组推断；'SKIP' 表示不进入主板预设）
const CATEGORY_PLATFORM = {
  'AMD-Zen+-Ryzen2000': 'AMD Zen+ (Ryzen 2000, AM4)',
  'AMD-Zen1-Ryzen1000': 'AMD Zen1 (Ryzen 1000, AM4)',
  'AMD-Zen2-Ryzen3000': 'AMD Zen2 (Ryzen 3000, AM4)',
  'AMD-Zen3-Ryzen5000': 'AMD Zen3 (Ryzen 5000, AM4)',
  'AMD-Zen4-Ryzen7000': 'AMD Zen4 (Ryzen 7000, AM5)',
  'AMD-Zen5-Ryzen9000': 'AMD Zen5 (Ryzen 9000, AM5)',
  'ASRock-Desktop': 'Intel (ASRock Desktop)',
  'ASUS-Desktop': 'Intel (ASUS Desktop)',
  'Gigabyte-Desktop': 'Intel (Gigabyte Desktop)',
  'MSI-Desktop': null,
  'Intel-10th-CometLake': 'Intel 10th Gen (Comet Lake, LGA1200)',
  'Intel-11th-RocketLake': 'Intel 11th Gen (Rocket Lake, LGA1200)',
  'Intel-12th-AlderLake': 'Intel 12th Gen (Alder Lake, LGA1700)',
  'Intel-13th-RaptorLake': 'Intel 13th Gen (Raptor Lake, LGA1700)',
  'Intel-2nd-SandyBridge': 'Intel 2nd Gen (Sandy Bridge, LGA1155)',
  'Intel-3rd-IvyBridge': 'Intel 3rd Gen (Ivy Bridge, LGA1155)',
  'Intel-4th-Haswell': 'Intel 4th Gen (Haswell, LGA1150)',
  'Intel-5th-Broadwell': 'Intel 5th Gen (Broadwell, LGA1150)',
  'Intel-6th-Skylake': 'Intel 6th Gen (Skylake, LGA1151)',
  'Intel-7th-KabyLake': 'Intel 7th Gen (Kaby Lake, LGA1151)',
  'Intel-8th-CoffeeLake': 'Intel 8th Gen (Coffee Lake, LGA1151)',
  'Intel-9th-CoffeeLake': 'Intel 9th Gen (Coffee Lake, LGA1151)',
  // 宽泛分类/GPU 分类：按芯片组推断更准确
  'Intel-Alder-Lake': null,
  'Intel-Coffee-Lake': null,
  'Intel-Comet-Lake': null,
  'Intel-Haswell': null,
  'Intel-Ivy-Bridge': null,
  'Intel-Kaby-Lake': null,
  'Intel-Raptor-Lake': null,
  'Intel-Rocket-Lake': null,
  'Intel-HEDT': null,
  'GPU-AMD-Polaris': null,
  'GPU-AMD-RDNA1': null,
  'GPU-AMD-RDNA2': null,
  'GPU-AMD-Vega': null,
  'GPU-NVIDIA-Kepler': null,
  'Laptop-ASUS': 'SKIP',
  'Laptop-Dell': 'SKIP',
  'Laptop-HP': 'SKIP',
  'Laptop-Huawei-Xiaomi': 'SKIP',
  'Laptop-Lenovo': 'SKIP',
  'Laptop-ThinkPad': 'SKIP',
};

const INFER_PLATFORM = {
  // AMD
  A320: 'AMD Zen1 (Ryzen 1000, AM4)', B350: 'AMD Zen1 (Ryzen 1000, AM4)', X370: 'AMD Zen1 (Ryzen 1000, AM4)',
  B450: 'AMD Zen+ (Ryzen 2000, AM4)', X470: 'AMD Zen+ (Ryzen 2000, AM4)',
  X570: 'AMD Zen2 (Ryzen 3000, AM4)', B550: 'AMD Zen3 (Ryzen 5000, AM4)', A520: 'AMD Zen3 (Ryzen 5000, AM4)',
  A620: 'AMD Zen4 (Ryzen 7000, AM5)', B650: 'AMD Zen4 (Ryzen 7000, AM5)', X670: 'AMD Zen4 (Ryzen 7000, AM5)',
  B840: 'AMD Zen4 (Ryzen 7000, AM5)', B850: 'AMD Zen5 (Ryzen 9000, AM5)', X870: 'AMD Zen5 (Ryzen 9000, AM5)',
  // Intel 早期
  H51: 'Intel 2nd Gen (Sandy Bridge, LGA1155)', H55: 'Intel 2nd Gen (Sandy Bridge, LGA1155)',
  H57: 'Intel 2nd Gen (Sandy Bridge, LGA1155)', H61: 'Intel 2nd Gen (Sandy Bridge, LGA1155)',
  H67: 'Intel 2nd Gen (Sandy Bridge, LGA1155)', P67: 'Intel 2nd Gen (Sandy Bridge, LGA1155)',
  Z68: 'Intel 2nd Gen (Sandy Bridge, LGA1155)', Q67: 'Intel 2nd Gen (Sandy Bridge, LGA1155)',
  B75: 'Intel 3rd Gen (Ivy Bridge, LGA1155)', H77: 'Intel 3rd Gen (Ivy Bridge, LGA1155)',
  Q77: 'Intel 3rd Gen (Ivy Bridge, LGA1155)', Z75: 'Intel 3rd Gen (Ivy Bridge, LGA1155)',
  Z77: 'Intel 3rd Gen (Ivy Bridge, LGA1155)',
  H81: 'Intel 4th Gen (Haswell, LGA1150)', B85: 'Intel 4th Gen (Haswell, LGA1150)',
  H87: 'Intel 4th Gen (Haswell, LGA1150)', Q87: 'Intel 4th Gen (Haswell, LGA1150)',
  Z87: 'Intel 4th Gen (Haswell, LGA1150)', H97: 'Intel 4th Gen (Haswell, LGA1150)',
  Z97: 'Intel 4th Gen (Haswell, LGA1150)',
  H110: 'Intel 6th Gen (Skylake, LGA1151)', B150: 'Intel 6th Gen (Skylake, LGA1151)',
  Q170: 'Intel 6th Gen (Skylake, LGA1151)', Z170: 'Intel 6th Gen (Skylake, LGA1151)',
  H270: 'Intel 7th Gen (Kaby Lake, LGA1151)', B250: 'Intel 7th Gen (Kaby Lake, LGA1151)',
  Q270: 'Intel 7th Gen (Kaby Lake, LGA1151)', Z270: 'Intel 7th Gen (Kaby Lake, LGA1151)',
  H310: 'Intel 8th Gen (Coffee Lake, LGA1151)', B360: 'Intel 8th Gen (Coffee Lake, LGA1151)',
  H370: 'Intel 8th Gen (Coffee Lake, LGA1151)', Q370: 'Intel 8th Gen (Coffee Lake, LGA1151)',
  Z370: 'Intel 8th Gen (Coffee Lake, LGA1151)',
  B365: 'Intel 9th Gen (Coffee Lake, LGA1151)', Z390: 'Intel 9th Gen (Coffee Lake, LGA1151)',
  H410: 'Intel 10th Gen (Comet Lake, LGA1200)', B460: 'Intel 10th Gen (Comet Lake, LGA1200)',
  H470: 'Intel 10th Gen (Comet Lake, LGA1200)', Q470: 'Intel 10th Gen (Comet Lake, LGA1200)',
  Z490: 'Intel 10th Gen (Comet Lake, LGA1200)', W480: 'Intel 10th Gen (Comet Lake, LGA1200)',
  H510: 'Intel 11th Gen (Rocket Lake, LGA1200)', B560: 'Intel 11th Gen (Rocket Lake, LGA1200)',
  H570: 'Intel 11th Gen (Rocket Lake, LGA1200)', Z590: 'Intel 11th Gen (Rocket Lake, LGA1200)',
  W580: 'Intel 11th Gen (Rocket Lake, LGA1200)',
  H610: 'Intel 12th Gen (Alder Lake, LGA1700)', B660: 'Intel 12th Gen (Alder Lake, LGA1700)',
  H670: 'Intel 12th Gen (Alder Lake, LGA1700)', Z690: 'Intel 12th Gen (Alder Lake, LGA1700)',
  W680: 'Intel 12th Gen (Alder Lake, LGA1700)',
  B760: 'Intel 13th Gen (Raptor Lake, LGA1700)', H770: 'Intel 13th Gen (Raptor Lake, LGA1700)',
  Z790: 'Intel 13th Gen (Raptor Lake, LGA1700)',
  X79: 'Intel HEDT (X79/X99)', X99: 'Intel HEDT (X79/X99)', X299: 'Intel HEDT (X79/X99)',
};

function inferPlatform(name) {
  const lead = name.split('-')[0];
  const bases = [lead];
  if (/[MIEX]$/.test(lead)) bases.push(lead.slice(0, -1));
  for (const b of bases) if (INFER_PLATFORM[b]) return INFER_PLATFORM[b];
  return null;
}

// 型号特征词 -> 品牌（仅用于没有更可靠品牌线索时）
const TOKEN_VENDOR = {
  PRO4: 'ASRock', STEEL: 'ASRock', LEGEND: 'ASRock', TAICHI: 'ASRock', PHANTOM: 'ASRock', PG: 'ASRock',
  RIPTIDE: 'ASRock', LIGHTNING: 'ASRock', EXTREME4: 'ASRock', EXTREME6: 'ASRock', FATAL1TY: 'ASRock',
  HDV: 'ASRock', HVS: 'ASRock', HDVM: 'ASRock', VELOCITY: 'ASRock',
  AORUS: 'Gigabyte', DS3H: 'Gigabyte', S2H: 'Gigabyte', HD3: 'Gigabyte', HD3P: 'Gigabyte', D3H: 'Gigabyte',
  D3HP: 'Gigabyte', D3P: 'Gigabyte', D2V: 'Gigabyte', D3V: 'Gigabyte', D2H: 'Gigabyte', UD: 'Gigabyte',
  UD3: 'Gigabyte', UD3H: 'Gigabyte', UD4: 'Gigabyte', UD4H: 'Gigabyte', UD5: 'Gigabyte', UD5H: 'Gigabyte',
  UD6: 'Gigabyte', UD7: 'Gigabyte', AERO: 'Gigabyte', VISION: 'Gigabyte', DESIGNARE: 'Gigabyte',
  MORTAR: 'MSI', TOMAHAWK: 'MSI', BAZOOKA: 'MSI', CARBON: 'MSI', EDGE: 'MSI', UNIFY: 'MSI', GODLIKE: 'MSI',
  BOMBER: 'MSI', VDH: 'MSI', VDS: 'MSI', KRAIT: 'MSI', MAG: 'MSI', MPG: 'MSI', MEG: 'MSI', VC: 'MSI',
  PRIME: 'ASUS', TUF: 'ASUS', ROG: 'ASUS', STRIX: 'ASUS', MAXIMUS: 'ASUS', CROSSHAIR: 'ASUS',
  SABERTOOTH: 'ASUS', PROART: 'ASUS', CREATOR: 'ASUS', KYLIN: 'ASUS', MARK1: 'ASUS', P8Z77V: 'ASUS',
  AYW: 'ASUS', GAMER: 'ASUS', HERO: 'ASUS', DELUXE: 'ASUS',
  GTN: 'Biostar', SILVER: 'Biostar', MH: 'Biostar', RACING: 'Biostar', VALKYRIE: 'Biostar',
  BATTLE: 'Colorful', FROZEN: 'Colorful', VULCAN: 'Colorful', CVN: 'Colorful',
  TERMINATOR: 'MAXSUN', CHALLENGER: 'MAXSUN',
  SD4: 'ONDA',
};

function findEnVendor(str) {
  const up = str.toUpperCase();
  let best = null;
  for (const [tok, vendor] of EN_VENDOR_TOKENS) {
    if (!vendor) continue;
    let from = 0;
    for (;;) {
      const i = up.indexOf(tok, from);
      if (i < 0) break;
      const before = i > 0 ? up[i - 1] : '';
      const afterIdx = i + tok.length;
      const after = afterIdx < up.length ? up[afterIdx] : '';
      const leftOk = !before || !/[A-Z0-9]/.test(before) || before === '_';
      const rightOk = tok.length >= 4 ? true : (!after || !/[A-Z]/.test(after));
      if (leftOk && rightOk) {
        if (!best || i < best.index || (i === best.index && tok.length > best.len)) best = { index: i, len: tok.length, vendor };
        break;
      }
      from = i + 1;
    }
  }
  // 技嘉 GA- 前缀（GA-Z270M-D3H / GA-B150M-DS3H）
  const ga = up.match(/(?<![A-Z0-9])GA-/);
  if (ga && (!best || ga.index < best.index)) best = { index: ga.index, len: 3, vendor: 'Gigabyte' };
  return best ? best.vendor : null;
}

function findCnVendor(str) {
  let best = null;
  for (const [word, vendor] of CN_VENDOR_WORDS) {
    const i = str.indexOf(word);
    if (i >= 0 && (!best || i < best.index)) best = { index: i, vendor };
  }
  return best ? best.vendor : null;
}

/** 从多个文本线索中识别品牌；hint 为文件名/目录给出的品牌提示 */
function detectVendor(strings, hint, name) {
  // 型号特征词最可靠（如 MAG/MORTAR -> MSI，AORUS -> Gigabyte，ROG/STRIX -> ASUS）
  if (name) {
    const toks = name.split('-').slice(1);
    const found = new Set();
    for (const t of toks) if (TOKEN_VENDOR[t]) found.add(TOKEN_VENDOR[t]);
    if (found.size === 1) return [...found][0];
  }
  for (const s of strings) {
    if (!s) continue;
    const v = findEnVendor(String(s));
    if (v && KNOWN_VENDORS.has(v)) return v;
  }
  for (const s of strings) {
    if (!s) continue;
    const v = findCnVendor(String(s));
    if (v && KNOWN_VENDORS.has(v)) return v;
  }
  if (hint && KNOWN_VENDORS.has(hint)) return hint;
  return null;
}

// ─────────────────────────────────────────────────────────────────────────────
// 三、config.plist 转换
// ─────────────────────────────────────────────────────────────────────────────

const hexify = (v) => (typeof v === 'string' && v.startsWith('hex:') ? v.slice(4) : v);
const toLayout = (v) => {
  if (typeof v === 'number') return v;
  if (typeof v === 'string' && v.startsWith('hex:')) {
    const h = v.slice(4);
    if (h.length >= 8) return parseInt(h.slice(6, 8) + h.slice(4, 6) + h.slice(2, 4) + h.slice(0, 2), 16);
  }
  return 0;
};

function convertPlist(parsePlist, text) {
  const p = parsePlist(text);
  const acpi = ((p.ACPI || {}).Add || []).filter((x) => x.Enabled !== false && x.Path).map((x) => x.Path);
  const dpAdd = {};
  for (const [dev, props] of Object.entries(((p.DeviceProperties || {}).Add) || {})) {
    const o = {};
    for (const [k, v] of Object.entries(props || {})) o[k] = hexify(v);
    if (Object.keys(o).length) dpAdd[dev] = o;
  }
  const kexts = ((p.Kernel || {}).Add || []).filter((x) => x.Enabled !== false && x.BundlePath).map((x) => x.BundlePath);
  const patches = ((p.Kernel || {}).Patch || []).filter((x) => x.Enabled !== false);
  const misc = p.Misc || {};
  const nvramAdd = (p.NVRAM || {}).Add || {};
  const keep = ['4D1EDE05-38C7-4A6A-9CC6-4BCCA8B38C14', '4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102', '7C436110-AB2A-4BBB-A880-FE41995C9F82'];
  const nvram = {};
  for (const k of keep) if (nvramAdd[k]) nvram[k] = nvramAdd[k];
  const pi = p.PlatformInfo || {};
  const g = pi.Generic || {};
  const out = {
    ACPI: { Add: acpi },
    Booter: { Quirks: (p.Booter || {}).Quirks || {} },
    DP: { Add: dpAdd },
    Kernel: { Add: kexts, Patch: patches },
    Misc: {
      Boot: { HibernateMode: (misc.Boot || {}).HibernateMode || 'None' },
      Security: {
        AllowSetDefault: (misc.Security || {}).AllowSetDefault,
        DmgLoading: (misc.Security || {}).DmgLoading,
        ExposeSensitiveData: (misc.Security || {}).ExposeSensitiveData,
        HaltLevel: (misc.Security || {}).HaltLevel,
        SecureBootModel: (misc.Security || {}).SecureBootModel,
      },
    },
    NVRAM: nvram,
    PI: {
      Automatic: pi.Automatic !== false,
      UpdateSMBIOSMode: pi.UpdateSMBIOSMode || 'Custom',
      Generic: {
        AdviseFeatures: g.AdviseFeatures,
        MaxBIOSVersion: g.MaxBIOSVersion,
        ProcessorType: g.ProcessorType,
        SpoofVendor: g.SpoofVendor,
        SystemMemoryStatus: g.SystemMemoryStatus,
        SystemProductName: g.SystemProductName,
      },
      UpdateDataHub: pi.UpdateDataHub !== false,
      UpdateNVRAM: pi.UpdateNVRAM !== false,
      UpdateSMBIOS: pi.UpdateSMBIOS !== false,
      UseRawUuidEncoding: !!pi.UseRawUuidEncoding,
      CustomMemory: !!pi.CustomMemory,
    },
    UEFI: { Quirks: (p.UEFI || {}).Quirks || {} },
  };
  const stripHex = (o) => {
    if (typeof o === 'string') return o.startsWith('hex:') ? o.slice(4) : o;
    if (Array.isArray(o)) return o.map(stripHex);
    if (o && typeof o === 'object') {
      const res = {};
      for (const k of Object.keys(o)) res[k] = stripHex(o[k]);
      return res;
    }
    return o;
  };
  const cleaned = stripHex(out);
  for (const k of Object.keys(out)) delete out[k];
  Object.assign(out, cleaned);
  const raw = JSON.stringify(out);
  for (const bad of ['MLB', 'SystemSerialNumber', 'SystemUUID', 'ROM']) {
    if (raw.includes('"' + bad + '"')) throw new Error('privacy field leaked: ' + bad);
  }
  if (!out.PI.Generic.SystemProductName) throw new Error('missing SMBIOS SystemProductName');
  return out;
}

/** 配置完整度评分，同名条目去重时保留最完整的一份 */
function configScore(node) {
  if (Array.isArray(node)) return node.length + node.reduce((sum, item) => sum + configScore(item), 0);
  if (node && typeof node === 'object') {
    const keys = Object.keys(node);
    return keys.length + keys.reduce((sum, key) => sum + configScore(node[key]), 0);
  }
  return node === '' || node === null || node === undefined ? 0 : 1;
}

// ─────────────────────────────────────────────────────────────────────────────
// 四、主流程
// ─────────────────────────────────────────────────────────────────────────────

const readJson = async (p) => JSON.parse(await readFile(p, 'utf8'));

function categoryToPlatformKey(platform, sub) {
  if (platform === 'Intel' && ['ASRock-Desktop', 'ASUS-Desktop', 'Gigabyte-Desktop', 'MSI-Desktop'].includes(sub)) return sub;
  if (platform === 'Intel' && sub === 'HEDT-X79-X99') return 'Intel-HEDT';
  if (platform === 'Laptop') return `Laptop-${sub}`;
  return `${platform}-${sub}`;
}

function parseSharedUrl(raw) {
  try {
    const u = new URL(raw);
    const segs = u.pathname.split('/').map(decodeURIComponent).filter(Boolean);
    return { segs, shared: /shared\./i.test(u.host) };
  } catch {
    return null;
  }
}

/** 从 efidata 元数据 + 文件名中按可信度提取型号名（每个配置只取第一个成功候选） */
function mineFromEntry(meta, fileName) {
  const cands = []; // [raw, truncated]
  const pushAddr = (a) => {
    if (!a) return;
    if (/^https?:\/\//i.test(a)) {
      const u = parseSharedUrl(a);
      if (!u) { cands.push([a, false]); return; }
      cands.push([u.segs[u.segs.length - 1] || '', false]);
      const k = u.segs.findIndex((x) => /台式机EFI|笔记本EFI/.test(x));
      if (k >= 0) {
        if (u.segs[k + 2]) cands.push([u.segs[k + 2], false]);
        if (u.segs[k + 3]) cands.push([u.segs[k + 3], false]);
      }
    } else {
      cands.push([a.split('/').pop(), false]);
    }
  };
  if (meta) {
    // 不用 addr_aliases：上游数据里会混入其它主板的同名 config 仓库
    pushAddr(meta.addr);
  }
  const base = fileName.replace(/\.plist$/i, '');
  const i = base.indexOf('__');
  if (i >= 0) cands.push([base.slice(i + 2), true]);
  cands.push([base, true]);
  for (const [raw, truncated] of cands) {
    const name = normalizeModelName(raw, { truncated });
    if (name) return { name, raw, truncated };
  }
  return null;
}

/** 市场品牌线索文本（用于品牌识别，按可信度排序） */
function vendorStringsOfEntry(meta, fileName) {
  const strs = [];
  const pushAddr = (a) => {
    if (!a) return;
    if (/^https?:\/\//i.test(a)) {
      const u = parseSharedUrl(a);
      if (u) {
        const k = u.segs.findIndex((x) => /台式机EFI|笔记本EFI/.test(x));
        if (k >= 0) {
          if (u.segs[k + 1]) strs.push(u.segs[k + 1]);
          if (u.segs[k + 3]) strs.push(u.segs[k + 3]);
        }
        strs.push(u.segs[u.segs.length - 1] || '');
      }
    } else {
      strs.push(a);
    }
  };
  if (meta) {
    pushAddr(meta.addr);
  }
  const base = fileName.replace(/\.plist$/i, '');
  const i = base.indexOf('__');
  if (i >= 0) strs.push(base.slice(i + 2));
  // 文件名中的 CPU 字段含 INTELI5 等噪声，不拿整段文件名猜品牌，仅使用前缀字段提示
  return strs;
}

function vendorHintFromFileName(fileName) {
  const parts = fileName.split('-');
  if (parts.length >= 2) {
    const v = parts[1];
    const map = { ASUS: 'ASUS', ASRock: 'ASRock', MSI: 'MSI', Gigabyte: 'Gigabyte', Gigabyte2: 'Gigabyte', Biostar: 'Biostar', Colorful: 'Colorful', Colorfire: 'Colorful', Aigo: 'Aigo', HuaNan: 'HuaNan', Jingye: 'Jingye', NaoKe: 'NaoKe', ONDA: 'ONDA', ShenQi: 'ShenQi', MAXSUN: 'MAXSUN', Acer: 'Acer', Dell: 'Dell', HP: 'HP', Lenovo: 'Lenovo', Huawei: 'Huawei', Xiaomi: 'Xiaomi', Hasee: 'Hasee', Razer: 'Razer', Microsoft: 'Microsoft', Intel: 'Intel' };
    if (map[v]) return map[v];
  }
  return null;
}

function folderVendorHint(segs) {
  for (const seg of segs) {
    for (const [word, vendor] of CN_VENDOR_WORDS) {
      if (vendor && seg.includes(word)) return vendor;
    }
  }
  return null;
}

async function main() {
  const efiRoot = EFI_ROOT;
  const efiHardware = join(efiRoot, 'hardware', 'mbconfs.json');
  const efiEfidata = join(efiRoot, 'hardware', 'efidata.json');
  const efiConfigs = join(efiRoot, 'configs', 'index.json');
  const efiDedupe = join(efiRoot, 'configs', 'dedupe.json');
  const efiCurated = join(efiRoot, 'efi-library', 'index.json');
  const efiPlist = join(efiRoot, 'scripts', 'opencoreefis', '_plist.js');
  if (!existsSync(efiHardware) || !existsSync(efiPlist)) {
    throw new Error(`找不到 QuickEFI-EFI 数据目录: ${efiRoot}（可用 --efi-root 指定）`);
  }
  const { parsePlist } = createRequire(import.meta.url)(efiPlist);

  const stats = {
    entries: {}, skipped: {}, sources: {},
  };
  const bump = (obj, k, n = 1) => { obj[k] = (obj[k] || 0) + n; };

  const rows = new Map(); // key `${platform}|${vendor}|${name}` -> {platform, vendor, name, config, score, sources}
  const names = new Set();
  const skippedSamples = { unresolvedVendor: [], unresolvedPlatform: [], unconvertible: [] };

  function addRow({ platform, vendor, name, config, source }) {
    if (!platform || !vendor || !name || !config) return false;
    const key = `${platform}|${vendor}|${name}`;
    const score = configScore(config);
    names.add(name);
    bump(stats.sources, source);
    const existing = rows.get(key);
    if (!existing) {
      rows.set(key, { platform, vendor, name, config, score, sources: new Set([source]) });
      return true;
    }
    existing.sources.add(source);
    if (score > existing.score) {
      existing.config = config;
      existing.score = score;
    }
    return false;
  }

  // ── 1) 保留现有 APP 条目（规范名可修正的按新规则修正，无法解析的保持原名）──
  const currentData = await readJson(MB_PATH);
  const currentNames = new Set();
  for (const [platform, vendors] of Object.entries(currentData)) {
    for (const [vendor, codes] of Object.entries(vendors)) {
      for (const models of Object.values(codes)) {
        for (const [rawName, config] of Object.entries(models)) {
          currentNames.add(rawName);
          const remined = normalizeModelName(rawName);
          const name = remined || rawName;
          addRow({ platform, vendor, name, config, source: 'app-existing' });
        }
      }
    }
  }

  // ── 2) QuickEFI-EFI hardware/mbconfs.json ──
  const hwData = await readJson(efiHardware);
  bump(stats.entries, 'hardware', 0);
  for (const [platform, vendors] of Object.entries(hwData)) {
    for (const [vendor, codes] of Object.entries(vendors)) {
      for (const models of Object.values(codes)) {
        for (const [raw, config] of Object.entries(models)) {
          bump(stats.entries, 'hardware');
          const name = normalizeModelName(raw);
          if (!name) { bump(stats.skipped, 'hardware:noModel'); continue; }
          // 上游库个别行品牌分组有误，优先按原始名里的品牌前缀/型号特征词纠正
          const resolvedVendor = detectVendor([raw], null, name) || vendor;
          addRow({ platform, vendor: resolvedVendor, name, config, source: 'efi-hardware' });
        }
      }
    }
  }

  // ── 3) efidata（文件名 -> 上游信息）──
  const efidata = await readJson(efiEfidata);
  const efByFile = new Map();
  for (const [platform, subs] of Object.entries(efidata)) {
    for (const [sub, items] of Object.entries(subs)) {
      for (const [file, meta] of Object.entries(items)) {
        if (!efByFile.has(file)) efByFile.set(file, meta);
      }
    }
  }

  // ── 4) efi-library 精选 EFI：先把全部 config 转换好（去重项按 sha256 复用），桌面项再进入预设 ──
  const curated = await readJson(efiCurated);
  const curatedShaConfig = new Map();
  const curatedConverted = new Map();
  for (const item of curated.items || []) {
    const plistPath = join(efiRoot, 'efi-library', 'curated', item.category, item.name, 'config.plist');
    let config = null;
    try {
      config = convertPlist(parsePlist, await readFile(plistPath, 'utf8'));
    } catch (e) {
      if (item.category === 'desktop') {
        bump(stats.skipped, 'curated:unconvertible');
        if (skippedSamples.unconvertible.length < 8) skippedSamples.unconvertible.push(`${item.name}: ${e.message}`);
      }
      continue;
    }
    curatedShaConfig.set(item.sha256, config);
    curatedConverted.set(item, config);
  }
  const curatedPrefix = '台式机EFI-';
  for (const item of curated.items || []) {
    if (item.category !== 'desktop') { bump(stats.skipped, 'curated:laptop'); continue; }
    bump(stats.entries, 'curated');
    const config = curatedConverted.get(item);
    if (!config) continue;

    const nameRaw = String(item.name || '').replace(new RegExp(`^(${curatedPrefix}|笔记本EFI-)`), '');
    const segs = String(item.source || '').split(/[\\/]/).filter(Boolean);
    const srcBase = (segs[segs.length - 1] || '').replace(/\.(zip|rar|7z)$/i, '');
    const cands = [nameRaw, srcBase].filter(Boolean);
    let mined = null;
    for (const raw of cands) {
      const n = normalizeModelName(raw);
      if (n) { mined = { name: n, raw }; break; }
    }
    if (!mined) { bump(stats.skipped, 'curated:noModel'); continue; }
    const platform = inferPlatform(mined.name);
    if (!platform) {
      bump(stats.skipped, 'curated:noPlatform');
      if (skippedSamples.unresolvedPlatform.length < 8) skippedSamples.unresolvedPlatform.push(`${mined.name} <= ${item.name}`);
      continue;
    }
    const hint = folderVendorHint(segs);
    const vendor = detectVendor([nameRaw, srcBase, ...segs], hint, mined.name);
    if (!vendor) {
      bump(stats.skipped, 'curated:noVendor');
      if (skippedSamples.unresolvedVendor.length < 8) skippedSamples.unresolvedVendor.push(`${mined.name} <= ${item.name}`);
      continue;
    }
    addRow({ platform, vendor, name: mined.name, config, source: 'efi-curated' });
  }

  // ── 5) configs/index.json（保留的独立 config）──
  const configIndex = await readJson(efiConfigs);
  const idxItems = configIndex.items || [];
  const idxShaConfig = new Map();
  const conversions = { ok: 0, failed: 0 };

  function processConfigEntry({ fileName, category, config, sourceTag }) {
    const catKey = category;
    let platform = CATEGORY_PLATFORM[catKey];
    if (platform === 'SKIP') { bump(stats.skipped, `${sourceTag}:laptop`); return; }
    const meta = efByFile.get(fileName) || null;
    const mined = mineFromEntry(meta, fileName);
    if (!mined) { bump(stats.skipped, `${sourceTag}:noModel`); return; }
    if (platform === null || platform === undefined) platform = inferPlatform(mined.name);
    if (!platform) {
      bump(stats.skipped, `${sourceTag}:noPlatform`);
      if (skippedSamples.unresolvedPlatform.length < 8) skippedSamples.unresolvedPlatform.push(`${mined.name} <= ${fileName}`);
      return;
    }
    const vendor = detectVendor(vendorStringsOfEntry(meta, fileName), vendorHintFromFileName(fileName), mined.name);
    if (!vendor) {
      bump(stats.skipped, `${sourceTag}:noVendor`);
      if (skippedSamples.unresolvedVendor.length < 8) skippedSamples.unresolvedVendor.push(`${mined.name} <= ${fileName}`);
      return;
    }
    addRow({ platform, vendor, name: mined.name, config, source: sourceTag });
  }

  for (const item of idxItems) {
    bump(stats.entries, 'configs');
    const fileName = item.path.split('/').pop();
    const plistPath = join(efiRoot, 'configs', item.path);
    let config = null;
    try {
      config = convertPlist(parsePlist, await readFile(plistPath, 'utf8'));
      conversions.ok++;
    } catch (e) {
      conversions.failed++;
      bump(stats.skipped, 'configs:unconvertible');
      if (skippedSamples.unconvertible.length < 8) skippedSamples.unconvertible.push(`${fileName}: ${e.message}`);
      continue;
    }
    idxShaConfig.set(item.sha256, config);
    processConfigEntry({ fileName, category: item.category, config, sourceTag: 'efi-config' });
  }

  // ── 6) configs/dedupe.json（重复配置：按 sha256 复用已转换的 config）──
  const dedupe = await readJson(efiDedupe);
  for (const dup of dedupe.duplicates || []) {
    bump(stats.entries, 'dedupe');
    const fileName = dup.source.split('/').pop();
    const category = dup.source.split('/')[0];
    const config = idxShaConfig.get(dup.sha256) || curatedShaConfig.get(dup.sha256);
    if (!config) { bump(stats.skipped, 'dedupe:noConfig'); continue; }
    processConfigEntry({ fileName, category, config, sourceTag: 'efi-dedupe' });
  }

  // ── 7) 输出：按平台 -> 品牌 -> 芯片组 -> 型号 排序 ──
  const platformOrder = new Map(PLATFORM_ORDER.map((p, i) => [p, i]));
  const orderOf = (p) => (platformOrder.has(p) ? platformOrder.get(p) : PLATFORM_ORDER.length);
  const result = {};
  const usedPlatforms = [...new Set([...rows.values()].map((r) => r.platform))]
    .sort((a, b) => orderOf(a) - orderOf(b) || a.localeCompare(b, 'en'));
  for (const platform of usedPlatforms) {
    const pRows = [...rows.values()].filter((r) => r.platform === platform);
    const vendors = [...new Set(pRows.map((r) => r.vendor))].sort((a, b) => a.localeCompare(b, 'en'));
    const outPlatform = {};
    for (const vendor of vendors) {
      const vRows = pRows.filter((r) => r.vendor === vendor);
      const codes = [...new Set(vRows.map((r) => r.name.split('-')[0]))].sort((a, b) => a.localeCompare(b, 'en'));
      const outCodes = {};
      for (const code of codes) {
        const cRows = vRows.filter((r) => r.name.split('-')[0] === code)
          .sort((a, b) => a.name.localeCompare(b.name, 'en'));
        outCodes[code] = {};
        for (const r of cRows) outCodes[code][r.name] = r.config;
      }
      outPlatform[vendor] = outCodes;
    }
    result[platform] = outPlatform;
  }

  const json = JSON.stringify(result, null, 2) + '\n';
  if (!DRY_RUN) await writeFile(MB_PATH, json, 'utf8');

  // ── 8) 统计与校验 ──
  const totalRows = rows.size;
  const models = new Set([...rows.values()].map((r) => r.name));
  const added = [...models].filter((n) => !currentNames.has(n));
  const formatRe = /^[A-Z0-9]+(?:-[A-Z0-9]+)+$/;
  const badNames = [...models].filter((n) => !formatRe.test(n));
  const byPlatform = usedPlatforms.map((p) => `${p}: ${[...rows.values()].filter((r) => r.platform === p).length}`);
  const byVendor = {};
  for (const r of rows.values()) byVendor[r.vendor] = (byVendor[r.vendor] || 0) + 1;

  console.log(`QuickEFI-EFI 目录: ${efiRoot}`);
  console.log(`现有条目: ${currentRowsCount(currentNames, currentData)} 行 / ${currentNames.size} 个型号`);
  console.log(`扫描条目: ${JSON.stringify(stats.entries)}`);
  console.log(`转换 config.plist: 成功 ${conversions.ok}，失败 ${conversions.failed}`);
  console.log(`写入条目: ${totalRows} 行 / ${models.size} 个型号（新增型号 ${added.length}）`);
  console.log(`来源命中: ${Object.entries(stats.sources).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k}=${v}`).join(', ')}`);
  console.log(`跳过原因: ${Object.entries(stats.skipped).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k}=${v}`).join(', ')}`);
  console.log(`平台分布:\n  ${byPlatform.join('\n  ')}`);
  console.log(`品牌分布: ${Object.entries(byVendor).sort((a, b) => b[1] - a[1]).map(([k, v]) => `${k}:${v}`).join(', ')}`);
  console.log(`格式校验: 非法型号 ${badNames.length}${badNames.length ? ' -> ' + badNames.slice(0, 10).join(', ') : ''}`);
  if (REPORT) {
    console.log(`\n新增型号（${added.length}）:\n  ${added.sort().join(' ')}`);
    if (skippedSamples.unresolvedVendor.length) console.log(`\n未识别品牌样例:\n  ${skippedSamples.unresolvedVendor.join('\n  ')}`);
    if (skippedSamples.unresolvedPlatform.length) console.log(`\n未识别平台样例:\n  ${skippedSamples.unresolvedPlatform.join('\n  ')}`);
    if (skippedSamples.unconvertible.length) console.log(`\n无法转换样例:\n  ${skippedSamples.unconvertible.join('\n  ')}`);
  }
  console.log(DRY_RUN ? `dry-run：未写入 ${MB_PATH}` : `已写入 ${MB_PATH}（${(json.length / 1024 / 1024).toFixed(2)} MB）`);
}

function currentRowsCount(names, data) {
  let n = 0;
  for (const vendors of Object.values(data)) for (const codes of Object.values(vendors)) for (const models of Object.values(codes)) n += Object.keys(models).length;
  return n;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
