import { BaseParser, ParserContext } from './FormatParser';
import { plainBlockText, textSpan, tocFromChapters } from './DocumentBuilder';
import { buildHtmlDocument } from './HtmlParser';
import { decodeXmlEntities } from './XmlDom';
import {
  BlockKind,
  BookFormat,
  BookMetadata,
  DiagnosticLevel,
  ImageAsset,
  InlineKind,
  PlainBlock,
  PlainChapter,
  PlainDocument
} from '../model/Models';
import {
  CorruptFileError,
  DrmProtectedError,
  UnsupportedFormatError
} from '../common/Errors';
import { MAX_IMPORT_BYTES } from '../common/Constants';
import { escapeAttribute, escapeHtml, normalizeInlineSpace } from '../common/Util';
import { EncodingCodec } from '../encoding/EncodingCodec';
import { EncodingName } from '../encoding/EncodingTypes';
import { ensureDir, readBytes, writeBytes } from '../services/FileService';

interface MobiExthInfo {
  author: string;
  publisher: string;
  description: string;
  identifier: string;
  updatedTitle: string;
  language: string;
  coverOffset: number;
  hasFakeCover: boolean;
}

function u16be(data: Uint8Array, offset: number): number {
  if (offset < 0 || offset + 2 > data.length) {
    throw new CorruptFileError('MOBI 头字段越界');
  }
  return (data[offset] << 8) | data[offset + 1];
}

function u32be(data: Uint8Array, offset: number): number {
  if (offset < 0 || offset + 4 > data.length) {
    throw new CorruptFileError('MOBI 头字段越界');
  }
  return ((data[offset] << 24) | (data[offset + 1] << 16) | (data[offset + 2] << 8) |
    data[offset + 3]) >>> 0;
}

function asciiAt(data: Uint8Array, offset: number, expected: string): boolean {
  if (offset < 0 || offset + expected.length > data.length) {
    return false;
  }
  for (let i = 0; i < expected.length; i++) {
    if (data[offset + i] !== expected.charCodeAt(i)) {
      return false;
    }
  }
  return true;
}

function palmDocDecompress(input: Uint8Array): Uint8Array {
  const out: number[] = [];
  let i = 0;
  while (i < input.length) {
    const c = input[i];
    i++;
    if (c >= 1 && c <= 8) {
      const end = Math.min(input.length, i + c);
      while (i < end) {
        out.push(input[i]);
        i++;
      }
    } else if (c < 0x80) {
      out.push(c);
    } else if (c >= 0xC0) {
      out.push(0x20);
      out.push(c ^ 0x80);
    } else {
      if (i >= input.length) {
        throw new CorruptFileError('MOBI PalmDOC 反向引用不完整');
      }
      const next = input[i];
      i++;
      const code = (c << 8) | next;
      const distance = (code >> 3) & 0x7FF;
      const length = (next & 0x07) + 3;
      if (distance <= 0 || distance > out.length) {
        throw new CorruptFileError('MOBI PalmDOC 反向引用距离无效');
      }
      for (let j = 0; j < length; j++) {
        out.push(out[out.length - distance]);
      }
    }
  }
  return new Uint8Array(out);
}

const CP1252_MAP: string[] = [
  '\u20AC', '\u0081', '\u201A', '\u0192', '\u201E', '\u2026', '\u2020', '\u2021',
  '\u02C6', '\u2030', '\u0160', '\u2039', '\u0152', '\u008D', '\u017D', '\u008F',
  '\u0090', '\u2018', '\u2019', '\u201C', '\u201D', '\u2022', '\u2013', '\u2014',
  '\u02DC', '\u2122', '\u0161', '\u203A', '\u0153', '\u009D', '\u017E', '\u0178'
];

function decodeCp1252(data: Uint8Array): string {
  let text = '';
  for (let i = 0; i < data.length; i++) {
    const b = data[i];
    if (b >= 0x80 && b <= 0x9F) {
      text += CP1252_MAP[b - 0x80];
    } else {
      text += String.fromCharCode(b);
    }
  }
  return text;
}

function decodeMobiBytes(data: Uint8Array, encodingCode: number, strict: boolean = true): string {
  const codec = EncodingCodec.get();
  if (encodingCode === 65001) {
    return codec.decode(data, EncodingName.UTF8, strict);
  }
  if (encodingCode === 1252) {
    return decodeCp1252(data);
  }
  if (encodingCode === 936 || encodingCode === 54936) {
    try {
      return codec.decode(data, encodingCode === 936 ? EncodingName.GBK : EncodingName.GB18030, strict);
    } catch (error) {
      if (encodingCode === 936) {
        return codec.decode(data, EncodingName.GB18030, strict);
      }
      throw new CorruptFileError(`MOBI 文本解码失败（编码 ${encodingCode}）`);
    }
  }
  if (encodingCode === 1200) {
    return codec.decode(data, EncodingName.UTF16LE, strict);
  }
  if (encodingCode === 1201) {
    return codec.decode(data, EncodingName.UTF16BE, strict);
  }
  throw new UnsupportedFormatError(`MOBI 文本编码 ${encodingCode}`, '当前内置编码表未覆盖');
}

function decodeMobiSlice(textBytes: Uint8Array, offset: number, length: number, encodingCode: number): string {
  if (offset < 0 || offset >= textBytes.length) {
    return '';
  }
  const end = Math.min(textBytes.length, offset + length);
  try {
    return decodeMobiBytes(textBytes.subarray(offset, end), encodingCode, false);
  } catch (error) {
    return '';
  }
}

function readExth(recordZero: Uint8Array, headerLength: number, exthFlags: number): MobiExthInfo {
  const info: MobiExthInfo = {
    author: '',
    publisher: '',
    description: '',
    identifier: '',
    updatedTitle: '',
    language: '',
    coverOffset: -1,
    hasFakeCover: false
  };
  if ((exthFlags & 0x40) === 0) {
    return info;
  }
  let start = 16 + headerLength;
  if (!asciiAt(recordZero, start, 'EXTH')) {
    let found = -1;
    for (let i = start; i < Math.min(recordZero.length - 4, start + 256); i += 4) {
      if (asciiAt(recordZero, i, 'EXTH')) {
        found = i;
        break;
      }
    }
    if (found < 0) {
      return info;
    }
    start = found;
  }
  if (start + 12 > recordZero.length) {
    return info;
  }
  const length = u32be(recordZero, start + 4);
  const count = u32be(recordZero, start + 8);
  const limit = Math.min(recordZero.length, start + length);
  let cursor = start + 12;
  const maxCount = Math.min(count, 10000);
  for (let index = 0; index < maxCount; index++) {
    if (cursor + 8 > limit) {
      break;
    }
    const type = u32be(recordZero, cursor);
    const recordLength = u32be(recordZero, cursor + 4);
    if (recordLength < 8 || cursor + recordLength > limit) {
      break;
    }
    const payload = recordZero.subarray(cursor + 8, cursor + recordLength);
    let text = '';
    if (type !== 201 && type !== 202 && type !== 203 && type !== 204 && type !== 205 && type !== 206 &&
      type !== 207 && type !== 125 && type !== 129 && type !== 131) {
      try {
        text = EncodingCodec.get().decode(payload, EncodingName.UTF8, false);
      } catch (error) {
        text = '';
      }
    }
    if (type === 100 && info.author.length === 0) {
      info.author = normalizeInlineSpace(text);
    } else if (type === 101 && info.publisher.length === 0) {
      info.publisher = normalizeInlineSpace(text);
    } else if (type === 103 && info.description.length === 0) {
      info.description = normalizeInlineSpace(text.replace(/<[^>]*>/g, ' '));
    } else if (type === 104 && info.identifier.length === 0) {
      info.identifier = normalizeInlineSpace(text);
    } else if (type === 503 && text.trim().length > 0) {
      info.updatedTitle = normalizeInlineSpace(text);
    } else if (type === 524 && text.trim().length > 0) {
      info.language = normalizeInlineSpace(text);
    } else if (type === 201) {
      if (payload.length >= 4) {
        info.coverOffset = u32be(payload, 0);
      } else if (payload.length === 1) {
        info.coverOffset = payload[0];
      }
    } else if (type === 203) {
      info.hasFakeCover = payload.length > 0 && payload[0] !== 0;
    }
    cursor += recordLength;
  }
  return info;
}

function findImageStart(data: Uint8Array): number {
  const limit = Math.min(data.length - 2, 64);
  for (let i = 0; i <= limit; i++) {
    if (data[i] === 0xFF && data[i + 1] === 0xD8 && data[i + 2] === 0xFF) {
      return i;
    }
    if (i + 8 <= data.length && data[i] === 0x89 && data[i + 1] === 0x50 && data[i + 2] === 0x4E &&
      data[i + 3] === 0x47 && data[i + 4] === 0x0D && data[i + 5] === 0x0A && data[i + 6] === 0x1A &&
      data[i + 7] === 0x0A) {
      return i;
    }
    if (i + 6 <= data.length && data[i] === 0x47 && data[i + 1] === 0x49 && data[i + 2] === 0x46) {
      return i;
    }
    if (i + 2 <= data.length && data[i] === 0x42 && data[i + 1] === 0x4D) {
      return i;
    }
    if (i + 12 <= data.length && data[i] === 0x52 && data[i + 1] === 0x49 && data[i + 2] === 0x46 &&
      data[i + 3] === 0x46 && data[i + 8] === 0x57 && data[i + 9] === 0x45 && data[i + 10] === 0x42 &&
      data[i + 11] === 0x50) {
      return i;
    }
  }
  return -1;
}

function extractMobiImage(data: Uint8Array): ImageAsset | undefined {
  const start = findImageStart(data);
  if (start < 0) {
    return undefined;
  }
  let ext = 'bin';
  let mime = 'application/octet-stream';
  if (data[start] === 0xFF) {
    ext = 'jpg';
    mime = 'image/jpeg';
  } else if (data[start] === 0x89) {
    ext = 'png';
    mime = 'image/png';
  } else if (data[start] === 0x47) {
    ext = 'gif';
    mime = 'image/gif';
  } else if (data[start] === 0x42) {
    ext = 'bmp';
    mime = 'image/bmp';
  } else if (data[start] === 0x52) {
    ext = 'webp';
    mime = 'image/webp';
  }
  return {
    id: '',
    fileName: '',
    originalHref: '',
    path: '',
    mimeType: mime,
    alt: '',
    width: 0,
    height: 0
  };
}

function looksLikeMobiNoteLabel(label: string): boolean {
  const flat = label.trim();
  return /^[\[\(（【]?\s*(\d+|[ivxlcdmIVXLCDM]+|[*†‡§]+)\s*[\]\)）】]?$/.test(flat) ||
    flat.indexOf('注') >= 0;
}

function preprocessMobiHtml(text: string, textBytes: Uint8Array, encodingCode: number,
  imagePaths: Map<number, string>, notesCounter: number[]): string {
  let html = text;
  const footnotes: string[] = [];
  const anchorPattern = /<a\s+[^>]*filepos\s*=\s*["']?(\d+)["']?[^>]*>([\s\S]*?)<\/a>/gi;
  html = html.replace(anchorPattern, (whole: string, posText: string, labelHtml: string): string => {
    const position = parseInt(posText, 10);
    const label = normalizeInlineSpace(decodeXmlEntities(labelHtml.replace(/<[^>]*>/g, ' ')));
    if (!isNaN(position) && looksLikeMobiNoteLabel(label)) {
      let raw = decodeMobiSlice(textBytes, position, 1800, encodingCode);
      const stop = raw.search(/<mbp:pagebreak|<hr\b|<\/body>/i);
      if (stop > 0) {
        raw = raw.substring(0, stop);
      }
      let body = normalizeInlineSpace(decodeXmlEntities(raw.replace(/<[^>]*>/g, ' ')));
      if (body.length > 1600) {
        body = body.substring(0, 1600);
      }
      if (body.length > 0) {
        const id = `mobifn_${notesCounter[0]++}`;
        footnotes.push(`<div id="${id}" class="footnote"><p>${escapeHtml(body)}</p></div>`);
        return `<a href="#${id}">${labelHtml}</a>`;
      }
    }
    return `<span>${labelHtml}</span>`;
  });
  const imagePattern = /<img\b[^>]*\brecindex\s*=\s*["']?(\d+)["']?[^>]*>/gi;
  html = html.replace(imagePattern, (whole: string, indexText: string): string => {
    const recIndex = parseInt(indexText, 10);
    const path = imagePaths.get(recIndex);
    if (path === undefined) {
      return '';
    }
    return `<img src="file://${escapeAttribute(path)}" alt="MOBI 图片 ${recIndex}"/>`;
  });
  html = html.replace(/<mbp:pagebreak[^>]*\/?>/gi, '<hr/>');
  return `<html><body>${html}${footnotes.join('')}</body></html>`;
}

function applyMobiChapterRegex(document: PlainDocument): void {
  if (document.chapters.length > 1) {
    return;
  }
  const regex = new RegExp(
    '^(第[零〇一二三四五六七八九十百千万两0-9]+[章节回卷部篇集幕].{0,40}|Chapter\\s+[0-9IVXLC]+.{0,40}|CHAPTER\\s+[0-9IVXLC]+.{0,40})$'
  );
  const oldBlocks: PlainBlock[] = [];
  for (let c = 0; c < document.chapters.length; c++) {
    for (let b = 0; b < document.chapters[c].blocks.length; b++) {
      oldBlocks.push(document.chapters[c].blocks[b]);
    }
  }
  const chapters: PlainChapter[] = [];
  let current: PlainChapter | undefined = undefined;
  for (let i = 0; i < oldBlocks.length; i++) {
    const block = oldBlocks[i];
    const text = plainBlockText(block).trim();
    const isCandidate = block.kind === BlockKind.PARAGRAPH && text.length > 0 && text.length <= 90 &&
      regex.test(text);
    if (isCandidate) {
      const chapter: PlainChapter = {
        index: chapters.length,
        title: text,
        level: 1,
        blocks: []
      };
      chapter.blocks.push({
        kind: BlockKind.HEADING,
        level: 1,
        spans: [textSpan(text)],
        imageId: '',
        alt: '',
        anchorIds: block.anchorIds
      });
      chapters.push(chapter);
      current = chapter;
      continue;
    }
    if (current === undefined) {
      current = {
        index: 0,
        title: '开篇',
        level: 1,
        blocks: []
      };
      chapters.push(current);
    }
    current.blocks.push(block);
  }
  if (chapters.length === 0) {
    return;
  }
  for (let i = 0; i < chapters.length; i++) {
    chapters[i].index = i;
  }
  document.chapters = chapters;
  document.toc = tocFromChapters(chapters);
  document.metadata.chapterCount = chapters.length;
}

export class MobiParser extends BaseParser {
  readonly format: BookFormat;
  readonly extensions: string[];

  constructor(format: BookFormat) {
    super();
    this.format = format;
    this.extensions = format === BookFormat.AZW3 ? ['azw3'] : ['mobi', 'prc', 'azw'];
  }

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    const data = readBytes(context.filePath, MAX_IMPORT_BYTES);
    if (data.length < 86) {
      throw new CorruptFileError('MOBI 文件过短');
    }
    if (!(data[60] === 0x42 && data[61] === 0x4F && data[62] === 0x4F && data[63] === 0x4B &&
      data[64] === 0x4D && data[65] === 0x4F && data[66] === 0x42 && data[67] === 0x49)) {
      throw new CorruptFileError('不是 BOOKMOBI PalmDB 文件');
    }
    const recordCount = u16be(data, 76);
    if (recordCount < 2 || 78 + recordCount * 8 > data.length) {
      throw new CorruptFileError('MOBI 记录表无效');
    }
    const offsets: number[] = [];
    for (let i = 0; i < recordCount; i++) {
      offsets.push(u32be(data, 78 + i * 8));
    }
    offsets.push(data.length);
    for (let i = 0; i < recordCount; i++) {
      if (offsets[i] < 78 || offsets[i + 1] < offsets[i] || offsets[i + 1] > data.length) {
        throw new CorruptFileError('MOBI 记录偏移无效');
      }
    }
    const recordZero = data.subarray(offsets[0], offsets[1]);
    if (recordZero.length < 32) {
      throw new CorruptFileError('MOBI 记录 0 过短');
    }
    const compression = u16be(recordZero, 0);
    const textLength = u32be(recordZero, 4);
    const textRecordCount = u16be(recordZero, 8);
    const encryptionType = u16be(recordZero, 12);
    if (encryptionType !== 0) {
      throw new DrmProtectedError(`MOBI encryptionType=${encryptionType}`);
    }
    if (compression !== 1 && compression !== 2) {
      throw new UnsupportedFormatError('MOBI 压缩方式',
        compression === 17480 ? 'HUFF/CDIC 暂不支持' : `不支持的压缩编号 ${compression}`);
    }
    if (textRecordCount < 1 || textRecordCount >= recordCount) {
      throw new CorruptFileError('MOBI 文本记录数量无效');
    }
    if (!asciiAt(recordZero, 16, 'MOBI')) {
      throw new UnsupportedFormatError('纯 PalmDOC（无 MOBI 头）');
    }
    const headerLength = u32be(recordZero, 20);
    if (headerLength < 28 || 16 + headerLength > recordZero.length) {
      throw new CorruptFileError('MOBI 头长度无效');
    }
    const textEncoding = u32be(recordZero, 28);
    const mobiVersion = u32be(recordZero, 36);
    const chunks: Uint8Array[] = [];
    let decompressedTotal = 0;
    for (let i = 1; i <= textRecordCount; i++) {
      if (context.cancel !== undefined) {
        context.cancel.throwIfCancelled();
      }
      const record = data.subarray(offsets[i], offsets[i + 1]);
      const decompressed = compression === 1 ? record : palmDocDecompress(record);
      chunks.push(decompressed);
      decompressedTotal += decompressed.length;
    }
    const textBytes = new Uint8Array(Math.min(textLength > 0 ? textLength : decompressedTotal, decompressedTotal));
    let writeOffset = 0;
    for (let i = 0; i < chunks.length && writeOffset < textBytes.length; i++) {
      const take = Math.min(chunks[i].length, textBytes.length - writeOffset);
      textBytes.set(chunks[i].subarray(0, take), writeOffset);
      writeOffset += take;
    }
    let mainText = '';
    try {
      mainText = decodeMobiBytes(textBytes, textEncoding, true);
    } catch (error) {
      if (error instanceof UnsupportedFormatError) {
        throw new UnsupportedFormatError('MOBI 文本编码', '当前内置编码表未覆盖');
      }
      throw new CorruptFileError(`MOBI 文本解码失败（编码 ${textEncoding}）`);
    }
    const fullNameOffset = headerLength > 72 ? u32be(recordZero, 16 + 68) : 0;
    const fullNameLength = headerLength > 76 ? u32be(recordZero, 16 + 72) : 0;
    let fullName = '';
    if (fullNameOffset > 0 && fullNameLength > 0 && fullNameOffset + fullNameLength <= recordZero.length) {
      try {
        fullName = normalizeInlineSpace(decodeMobiBytes(
          recordZero.subarray(fullNameOffset, fullNameOffset + fullNameLength), textEncoding, false));
      } catch (error) {
        fullName = '';
      }
    }
    let exthFlags = 0;
    if (headerLength >= 116 && 16 + 116 <= recordZero.length) {
      exthFlags = u32be(recordZero, 16 + 112);
    }
    const exth = readExth(recordZero, headerLength, exthFlags);
    const firstImageIndex = headerLength >= 96 ? u32be(recordZero, 16 + 92) : 0xFFFFFFFF;
    const imageDir = `${context.cacheDir}/images`;
    ensureDir(imageDir);
    const imagePaths = new Map<number, string>();
    const imageByOffset = new Map<number, ImageAsset>();
    let coverPath = '';
    if (firstImageIndex !== 0xFFFFFFFF && firstImageIndex < recordCount) {
      for (let recordIndex = firstImageIndex; recordIndex < recordCount; recordIndex++) {
        const raw = data.subarray(offsets[recordIndex], offsets[recordIndex + 1]);
        const marker = extractMobiImage(raw);
        if (marker === undefined) {
          continue;
        }
        const start = findImageStart(raw);
        const payload = raw.subarray(start);
        const fileName = `mobi_${recordIndex}.${marker.fileName.length > 0 ? marker.fileName :
          (marker.mimeType === 'image/jpeg' ? 'jpg' : marker.mimeType === 'image/png' ? 'png' :
            marker.mimeType === 'image/gif' ? 'gif' : marker.mimeType === 'image/bmp' ? 'bmp' : 'webp')}`;
        const path = `${imageDir}/${fileName}`;
        try {
          writeBytes(path, payload);
        } catch (error) {
          continue;
        }
        const offsetIndex = recordIndex - firstImageIndex;
        const asset: ImageAsset = {
          id: `mobi_img_${offsetIndex}`,
          fileName: fileName,
          originalHref: `recindex:${offsetIndex}`,
          path: path,
          mimeType: marker.mimeType,
          alt: '',
          width: 0,
          height: 0
        };
        imagePaths.set(offsetIndex + 1, path);
        imageByOffset.set(offsetIndex, asset);
        if (coverPath.length === 0) {
          coverPath = path;
        }
      }
    }
    if (exth.coverOffset >= 0 && !exth.hasFakeCover && imageByOffset.has(exth.coverOffset)) {
      const cover = imageByOffset.get(exth.coverOffset);
      if (cover !== undefined) {
        coverPath = cover.path;
      }
    }
    const html = preprocessMobiHtml(mainText, textBytes, textEncoding, imagePaths, [0]);
    const document = buildHtmlDocument(html, context);
    document.metadata.title = exth.updatedTitle.length > 0 ? exth.updatedTitle :
      (fullName.length > 0 ? fullName : context.bookTitle);
    document.metadata.author = exth.author;
    document.metadata.publisher = exth.publisher;
    document.metadata.description = exth.description;
    document.metadata.identifier = exth.identifier;
    document.metadata.language = exth.language;
    document.metadata.format = this.format;
    document.metadata.coverPath = coverPath;
    document.metadata.imageCount = document.images.length;
    applyMobiChapterRegex(document);
    document.diagnostics.push({
      level: DiagnosticLevel.INFO,
      code: 'MOBI_BASIC_SUPPORT',
      message: this.format === BookFormat.AZW3 ?
        'AZW3/KF8 采用非 DRM、PalmDOC 基础文本提取；复杂 KF8 排版与 DRM 不支持。' :
        'MOBI 采用 PalmDOC 基础文本提取；HUFF/CDIC 压缩、DRM 与复杂排版不支持。'
    });
    if (mobiVersion >= 8 && this.format === BookFormat.MOBI) {
      document.diagnostics.push({
        level: DiagnosticLevel.INFO,
        code: 'MOBI_KF8_BASE_ONLY',
        message: '检测到 KF8 版本号，仍只读取基础文本记录。'
      });
    }
    return document;
  }
}
