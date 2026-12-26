import { BaseParser, ParserContext } from './FormatParser';
import { ParsedDocumentBuilder, makeEmptyMetadata, plainBlockText } from './DocumentBuilder';
import {
  BlockKind,
  BookFormat,
  BookMetadata,
  DiagnosticLevel,
  ImageAsset,
  PlainDocument
} from '../model/Models';
import { CorruptFileError } from '../common/Errors';
import { MAX_TEXT_FILE_BYTES } from '../common/Constants';
import { normalizeInlineSpace, normalizeNewlinesToLf } from '../common/Util';
import { EncodingCodec } from '../encoding/EncodingCodec';
import { EncodingName } from '../encoding/EncodingTypes';
import { ensureDir, readBytes, writeBytes } from '../services/FileService';

interface RtfState {
  skip: boolean;
  uc: number;
  outline: number;
}

interface RtfRawBlock {
  text: string;
  outline: number;
}

const RTF_SKIP_DESTINATIONS: string[] = [
  'fonttbl', 'colortbl', 'stylesheet', 'info', 'pict', 'object', 'shppict', 'nonshppict',
  'header', 'headerl', 'headerr', 'headerf', 'footer', 'footerl', 'footerr', 'footerf',
  'listtable', 'listoverridetable', 'revtbl', 'rsidtbl', 'generator', 'xmlnstbl', 'themedata',
  'colorschememapping', 'latentstyles', 'datastore', 'fldinst', 'filetbl', 'pgdsctbl',
  'footnote', 'annotation', 'atnid', 'atnauthor', 'listtext', 'pntext', 'pnseclvl',
  'bakground', 'headerdata', 'footerdata'
];

const RTF_CP1252: string[] = [
  '\u20AC', '\u0081', '\u201A', '\u0192', '\u201E', '\u2026', '\u2020', '\u2021',
  '\u02C6', '\u2030', '\u0160', '\u2039', '\u0152', '\u008D', '\u017D', '\u008F',
  '\u0090', '\u2018', '\u2019', '\u201C', '\u201D', '\u2022', '\u2013', '\u2014',
  '\u02DC', '\u2122', '\u0161', '\u203A', '\u0153', '\u009D', '\u017E', '\u0178'
];

function rtfBytesToLatin1(bytes: Uint8Array): string {
  let text = '';
  const chunk = 8192;
  for (let start = 0; start < bytes.length; start += chunk) {
    const end = Math.min(bytes.length, start + chunk);
    let part = '';
    for (let i = start; i < end; i++) {
      part += String.fromCharCode(bytes[i]);
    }
    text += part;
  }
  return text;
}

function detectRtfCodepage(raw: string): number {
  const match = raw.match(/\\ansicpg(\d+)/);
  if (match !== null) {
    return parseInt(match[1], 10);
  }
  if (/\\fcharset134\b/.test(raw)) {
    return 936;
  }
  return 1252;
}

function decodeRtfBytes(bytes: number[], codepage: number): string {
  if (bytes.length === 0) {
    return '';
  }
  const data = new Uint8Array(bytes);
  const codec = EncodingCodec.get();
  if (codepage === 936) {
    try {
      return codec.decode(data, EncodingName.GBK, false);
    } catch (error) {
      return codec.decode(data, EncodingName.GB18030, false);
    }
  }
  if (codepage === 54936) {
    return codec.decode(data, EncodingName.GB18030, false);
  }
  if (codepage === 65001) {
    return codec.decode(data, EncodingName.UTF8, false);
  }
  if (codepage === 1252) {
    let text = '';
    for (let i = 0; i < data.length; i++) {
      const b = data[i];
      text += b >= 0x80 && b <= 0x9F ? RTF_CP1252[b - 0x80] : String.fromCharCode(b);
    }
    return text;
  }
  // Other single-byte code pages are approximated as Latin-1; the doc gets a
  // warning so callers do not mistake this for complete charset coverage.
  let latin = '';
  for (let i = 0; i < data.length; i++) {
    latin += String.fromCharCode(data[i]);
  }
  return latin;
}

function isAsciiLetter(code: number): boolean {
  return (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
}

function appendControlChar(text: string, word: string): string {
  switch (word) {
    case 'emdash':
      return '—';
    case 'endash':
      return '–';
    case 'lquote':
      return '‘';
    case 'rquote':
      return '’';
    case 'ldblquote':
      return '“';
    case 'rdblquote':
      return '”';
    case 'bullet':
      return '•';
    default:
      return '';
  }
}

function decodeHexBytes(hex: string): Uint8Array {
  const bytes = new Uint8Array(Math.floor(hex.length / 2));
  for (let i = 0; i < bytes.length; i++) {
    bytes[i] = parseInt(hex.substring(i * 2, i * 2 + 2), 16);
  }
  return bytes;
}

interface RtfImageScan {
  assets: ImageAsset[];
  skipped: number;
}

function findMatchingBrace(raw: string, openIndex: number): number {
  let depth = 0;
  for (let i = openIndex; i < raw.length; i++) {
    const ch = raw.charAt(i);
    if (ch === '\\') {
      i++;
      continue;
    }
    if (ch === '{') {
      depth++;
    } else if (ch === '}') {
      depth--;
      if (depth === 0) {
        return i;
      }
    }
  }
  return -1;
}

function findOpeningBrace(raw: string, index: number): number {
  let depth = 0;
  for (let i = index - 1; i >= 0; i--) {
    const ch = raw.charAt(i);
    if (ch === '}') {
      depth++;
    } else if (ch === '{') {
      if (depth === 0) {
        return i;
      }
      depth--;
    }
  }
  return -1;
}

function scanRtfImages(raw: string, context: ParserContext, builder: ParsedDocumentBuilder): RtfImageScan {
  const imageDir = `${context.cacheDir}/images`;
  const assets: ImageAsset[] = [];
  const seen = new Set<string>();
  let skipped = 0;
  const pattern = /\\pict\b/g;
  let match: RegExpExecArray | null = pattern.exec(raw);
  while (match !== null) {
    const position = match.index;
    if (seen.size + skipped < 1000) {
      const open = findOpeningBrace(raw, position);
      const close = open >= 0 ? findMatchingBrace(raw, open) : -1;
      if (close > position) {
        const group = raw.substring(position, close + 1);
        const isPng = /\\pngblip\b/.test(group);
        const isJpeg = /\\jpegblip\b/.test(group);
        if (isPng || isJpeg) {
          let filtered = group.replace(/\\[a-zA-Z]+-?\d* ?/g, ' ');
          filtered = filtered.replace(/[{}]/g, ' ').replace(/\s+/g, '');
          const runs = filtered.match(/[0-9a-fA-F]{64,}/g);
          if (runs !== null && runs.length > 0) {
            let longest = '';
            for (let i = 0; i < runs.length; i++) {
              if (runs[i].length > longest.length) {
                longest = runs[i];
              }
            }
            if (longest.length % 2 === 1) {
              longest = longest.substring(0, longest.length - 1);
            }
            const key = longest.substring(0, 96);
            if (!seen.has(key) && longest.length >= 64) {
              seen.add(key);
              const ext = isPng ? 'png' : 'jpg';
              const bytes = decodeHexBytes(longest);
              if (bytes.length > 0) {
                ensureDir(imageDir);
                const fileName = `rtf_${assets.length}.${ext}`;
                const path = `${imageDir}/${fileName}`;
                try {
                  writeBytes(path, bytes);
                  const asset: ImageAsset = {
                    id: `img_${builder.images.length}`,
                    fileName: fileName,
                    originalHref: `rtf_pict_${assets.length}`,
                    path: path,
                    mimeType: isPng ? 'image/png' : 'image/jpeg',
                    alt: '',
                    width: 0,
                    height: 0
                  };
                  builder.ensureImage(asset);
                  assets.push(asset);
                } catch (error) {
                  skipped++;
                }
              }
            }
          }
        } else {
          skipped++;
        }
      }
    }
    match = pattern.exec(raw);
  }
  return { assets: assets, skipped: skipped };
}

function isRtfHeadingText(text: string): boolean {
  if (text.length > 90) {
    return false;
  }
  const regex = new RegExp(
    '^(第[零〇一二三四五六七八九十百千万两0-9]+[章节回卷部篇集幕].{0,40}|Chapter\\s+[0-9IVXLC]+.{0,40}|CHAPTER\\s+[0-9IVXLC]+.{0,40})$'
  );
  return regex.test(text);
}

export class RtfParser extends BaseParser {
  readonly format: BookFormat = BookFormat.RTF;
  readonly extensions: string[] = ['rtf'];

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    const bytes = readBytes(context.filePath, MAX_TEXT_FILE_BYTES);
    if (bytes.length < 5 || rtfBytesToLatin1(bytes.subarray(0, 5)) !== '{\\rtf') {
      throw new CorruptFileError('不是有效的 RTF 文件（缺少 {\\rtf 头）');
    }
    const raw = rtfBytesToLatin1(bytes);
    const codepage = detectRtfCodepage(raw);
    const builder = new ParsedDocumentBuilder();
    const imageScan = scanRtfImages(raw, context, builder);
    if ([1252, 936, 54936, 65001].indexOf(codepage) < 0) {
      builder.addDiagnostic(DiagnosticLevel.WARNING, 'RTF_CODEPAGE_APPROX',
        `RTF 代码页 ${codepage} 未完整支持，非 ASCII 文本可能不准确。`);
    }
    const rawBlocks: RtfRawBlock[] = [];
    const stack: RtfState[] = [{ skip: false, uc: 1, outline: -1 }];
    let pendingBytes: number[] = [];
    let paragraph = '';
    let skipFallback = 0;
    let pendingStar = false;
    let i = 0;
    const top = (): RtfState => stack[stack.length - 1];
    const flushBytes = (): void => {
      if (pendingBytes.length > 0) {
        paragraph += decodeRtfBytes(pendingBytes, codepage);
        pendingBytes = [];
      }
    };
    const appendChar = (ch: string): void => {
      flushBytes();
      paragraph += ch;
    };
    const endParagraph = (): void => {
      flushBytes();
      const text = normalizeNewlinesToLf(paragraph).replace(/[ \t]+$/g, '').replace(/^\s+$/g, '');
      paragraph = '';
      if (text.trim().length > 0) {
        rawBlocks.push({ text: text, outline: top().outline });
      }
    };
    while (i < raw.length) {
      if ((i & 0x3FFF) === 0 && context.cancel !== undefined) {
        context.cancel.throwIfCancelled();
      }
      const ch = raw.charAt(i);
      const state = top();
      if (state.skip) {
        if (ch === '{') {
          stack.push({ skip: true, uc: state.uc, outline: state.outline });
        } else if (ch === '}') {
          if (stack.length > 1) {
            stack.pop();
          }
        } else if (ch === '\\') {
          const next = raw.charAt(i + 1);
          if (next === 'b' && raw.substring(i, i + 4) === '\\bin') {
            let j = i + 4;
            while (j < raw.length && raw.charAt(j) >= '0' && raw.charAt(j) <= '9') {
              j++;
            }
            const count = parseInt(raw.substring(i + 4, j), 10);
            if (!isNaN(count) && count > 0) {
              i = j + count;
              continue;
            }
          }
          if (next === '\'' || isAsciiLetter(raw.charCodeAt(i + 1))) {
            i++;
            while (i < raw.length && isAsciiLetter(raw.charCodeAt(i))) {
              i++;
            }
            if (i < raw.length && (raw.charAt(i) === '-' || (raw.charAt(i) >= '0' && raw.charAt(i) <= '9'))) {
              if (raw.charAt(i) === '-') {
                i++;
              }
              while (i < raw.length && raw.charAt(i) >= '0' && raw.charAt(i) <= '9') {
                i++;
              }
            }
            if (i < raw.length && raw.charAt(i) === ' ') {
              i++;
            }
            continue;
          }
        }
        i++;
        continue;
      }
      if (ch === '{') {
        flushBytes();
        stack.push({ skip: false, uc: state.uc, outline: state.outline });
        i++;
        continue;
      }
      if (ch === '}') {
        flushBytes();
        if (stack.length > 1) {
          stack.pop();
        }
        i++;
        continue;
      }
      if (ch === '\\') {
        const next = raw.charAt(i + 1);
        if (next === '\\' || next === '{' || next === '}') {
          flushBytes();
          if (skipFallback > 0) {
            skipFallback--;
          } else {
            paragraph += next;
          }
          i += 2;
          continue;
        }
        if (next === '\'') {
          const hex = raw.substring(i + 2, i + 4);
          const value = parseInt(hex, 16);
          if (!isNaN(value)) {
            if (skipFallback > 0) {
              skipFallback--;
            } else {
              pendingBytes.push(value);
            }
          }
          i += 4;
          continue;
        }
        if (next === '*') {
          pendingStar = true;
          i += 2;
          continue;
        }
        if (next === '~') {
          appendChar('\u00A0');
          i += 2;
          continue;
        }
        if (next === '_' || next === '-') {
          appendChar(next === '_' ? '\u2011' : '\u00AD');
          i += 2;
          continue;
        }
        if (next === '\n' || next === '\r') {
          endParagraph();
          i += 2;
          continue;
        }
        if (!isAsciiLetter(raw.charCodeAt(i + 1))) {
          // Unknown control symbol: consume it and its escaped character.
          i += 2;
          continue;
        }
        let j = i + 1;
        while (j < raw.length && isAsciiLetter(raw.charCodeAt(j))) {
          j++;
        }
        const word = raw.substring(i + 1, j);
        let negative = false;
        if (j < raw.length && raw.charAt(j) === '-') {
          negative = true;
          j++;
        }
        const numberStart = j;
        while (j < raw.length && raw.charAt(j) >= '0' && raw.charAt(j) <= '9') {
          j++;
        }
        const hasParam = j > numberStart;
        let param = hasParam ? parseInt(raw.substring(numberStart, j), 10) : 0;
        if (negative) {
          param = -param;
        }
        if (j < raw.length && raw.charAt(j) === ' ') {
          j++;
        }
        if (word === 'bin') {
          if (param > 0) {
            i = j + param;
          } else {
            i = j;
          }
          continue;
        }
        if (pendingStar) {
          pendingStar = false;
          state.skip = true;
          i = j;
          continue;
        }
        i = j;
        if (RTF_SKIP_DESTINATIONS.indexOf(word) >= 0) {
          state.skip = true;
          continue;
        }
        if (word === 'ansicpg') {
          continue;
        } else if (word === 'uc') {
          state.uc = param >= 0 ? param : 1;
        } else if (word === 'u') {
          flushBytes();
          let code = param;
          if (code < 0) {
            code += 65536;
          }
          if (code >= 0 && code <= 0xFFFF) {
            paragraph += String.fromCharCode(code);
          }
          skipFallback = state.uc;
        } else if (word === 'par' || word === 'sect' || word === 'page' || word === 'row') {
          endParagraph();
        } else if (word === 'line') {
          appendChar('\n');
        } else if (word === 'tab' || word === 'cell') {
          appendChar('\t');
        } else if (word === 'emdash') {
          appendChar('—');
        } else if (word === 'endash') {
          appendChar('–');
        } else if (word === 'lquote') {
          appendChar('‘');
        } else if (word === 'rquote') {
          appendChar('’');
        } else if (word === 'ldblquote') {
          appendChar('“');
        } else if (word === 'rdblquote') {
          appendChar('”');
        } else if (word === 'bullet') {
          appendChar('•');
        } else if (word === 'outlinelevel') {
          state.outline = param;
        } else if (word === 'pard') {
          state.outline = -1;
        }
        continue;
      }
      if (ch === '\r' || ch === '\n') {
        i++;
        continue;
      }
      if (skipFallback > 0) {
        skipFallback--;
        i++;
        continue;
      }
      const code = raw.charCodeAt(i);
      if (code <= 0xFF) {
        pendingBytes.push(code);
      } else {
        appendChar(ch);
      }
      i++;
    }
    flushBytes();
    if (paragraph.trim().length > 0) {
      rawBlocks.push({ text: paragraph, outline: top().outline });
    }
    let currentChapter = -1;
    for (let blockIndex = 0; blockIndex < rawBlocks.length; blockIndex++) {
      const rawBlock = rawBlocks[blockIndex];
      const text = rawBlock.text.trim();
      if (text.length === 0) {
        continue;
      }
      const heading = (rawBlock.outline >= 0 && rawBlock.outline <= 5) || isRtfHeadingText(text);
      if (heading) {
        const level = rawBlock.outline >= 0 && rawBlock.outline <= 5 ? rawBlock.outline + 1 : 1;
        currentChapter = builder.addChapter(text, level);
        builder.addHeading(currentChapter, text, level);
      } else {
        if (currentChapter < 0) {
          currentChapter = builder.addChapter('开篇', 1);
          builder.addHeading(currentChapter, '开篇', 1);
        }
        builder.addParagraph(currentChapter, text, BlockKind.PARAGRAPH, 0);
      }
    }
    if (imageScan.assets.length > 0) {
      if (currentChapter < 0) {
        currentChapter = builder.addChapter('图片', 1);
        builder.addHeading(currentChapter, '图片', 1);
      }
      for (let k = 0; k < imageScan.assets.length; k++) {
        builder.addImage(currentChapter, imageScan.assets[k], imageScan.assets[k].alt);
      }
    }
    if (imageScan.skipped > 0) {
      builder.addDiagnostic(DiagnosticLevel.WARNING, 'RTF_IMAGE_UNSUPPORTED',
        `RTF 中有 ${imageScan.skipped} 个图片组不是可提取的 PNG/JPEG（如 WMF/EMF/DIB），已跳过。`);
    }
    builder.addDiagnostic(DiagnosticLevel.INFO, 'RTF_BASIC_SUPPORT',
      'RTF 为基础提取：支持段落、部分标题、分页文本与基本 PNG/JPEG 图片；复杂表格、域和批注不保证。');
    if (builder.chapters.length === 0) {
      throw new CorruptFileError('RTF 未提取到可读文本');
    }
    builder.setTocFromChapters();
    const metadata: BookMetadata = makeEmptyMetadata(BookFormat.RTF, context.bookTitle);
    metadata.coverPath = builder.images.length > 0 ? builder.images[0].path : '';
    return builder.build(metadata);
  }
}
