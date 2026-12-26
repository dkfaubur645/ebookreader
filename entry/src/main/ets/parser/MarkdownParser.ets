import { BaseParser, ParserContext } from './FormatParser';
import {
  ParsedDocumentBuilder,
  anchorHref,
  linkSpan,
  makeEmptyMetadata,
  noteSpan,
  textSpan,
  tocFromChapters
} from './DocumentBuilder';
import { addImageByHref } from './ResourceHelper';
import { decodeXmlEntities } from './XmlDom';
import {
  BlockKind,
  BookFormat,
  BookMetadata,
  DiagnosticLevel,
  ImageAsset,
  InlineKind,
  InlineSpan,
  PlainDocument
} from '../model/Models';
import { CorruptFileError } from '../common/Errors';
import { MAX_TEXT_FILE_BYTES } from '../common/Constants';
import { normalizeNewlinesToLf, snippet } from '../common/Util';
import { readTextAuto } from '../services/FileService';

interface MdInlineResult {
  spans: InlineSpan[];
  images: ImageAsset[];
  hasText: boolean;
}

interface MdFrontMatter {
  title: string;
  author: string;
  language: string;
  description: string;
  endLine: number;
}

export function stripInlineMarkdown(raw: string): string {
  let text = raw;
  text = text.replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1');
  text = text.replace(/\[([^\]]+)\]\([^)]*\)/g, '$1');
  text = text.replace(/\[\^[^\]]+\]/g, '');
  text = text.replace(/\^\[([^\]]*)\]/g, '');
  text = text.replace(/<br\s*\/?>/gi, '\n');
  text = text.replace(/<\/?[a-zA-Z][^>]*>/g, '');
  text = text.replace(/\*\*|__|~~|`/g, '');
  text = text.replace(/(^|[^\w])\*([^*\n]+)\*/g, '$1$2');
  text = text.replace(/(^|[^\w])_([^_\n]+)_/g, '$1$2');
  text = text.replace(/\\([\\`*{}\[\]()#+\-.!_>])/g, '$1');
  return decodeXmlEntities(text);
}

function cleanInlineLiteral(raw: string): string {
  let text = raw.replace(/<br\s*\/?>/gi, '\n');
  text = text.replace(/<\/?[a-zA-Z][^>]*>/g, '');
  text = text.replace(/\*\*|__|~~/g, '');
  text = text.replace(/(^|[^\w])\*([^*\n]+)\*/g, '$1$2');
  text = text.replace(/(^|[^\w])_([^_\n]+)_/g, '$1$2');
  text = decodeXmlEntities(text);
  text = text.replace(/[ \t]+\n/g, '\n').replace(/ {2,}/g, ' ');
  return text;
}

function looksLikeNoteCitation(label: string, href: string): boolean {
  const flat = label.trim();
  const marker = /^[\[\(（【]?\s*(\d+|[ivxlcdmIVXLCDM]+|[*†‡§]+)\s*[\]\)）】]?$/.test(flat) ||
    flat.indexOf('注') >= 0;
  const target = href.toLowerCase();
  return marker && (target.indexOf('fn') >= 0 || target.indexOf('note') >= 0 ||
    target.indexOf('foot') >= 0 || target.indexOf('endnote') >= 0);
}

function findMatchingBracket(text: string, start: number, openChar: string, closeChar: string): number {
  let depth = 0;
  for (let i = start; i < text.length; i++) {
    const ch = text.charAt(i);
    if (ch === '\\') {
      i++;
      continue;
    }
    if (ch === '`') {
      let run = 1;
      while (i + run < text.length && text.charAt(i + run) === '`') {
        run++;
      }
      const close = text.indexOf('`'.repeat(run), i + run);
      if (close >= 0) {
        i = close + run - 1;
        continue;
      }
    }
    if (ch === openChar) {
      depth++;
    } else if (ch === closeChar) {
      depth--;
      if (depth === 0) {
        return i;
      }
    }
  }
  return -1;
}

function findClosingParen(text: string, start: number): number {
  let depth = 0;
  let inAngle = false;
  let quote = '';
  for (let i = start; i < text.length; i++) {
    const ch = text.charAt(i);
    if (ch === '\\') {
      i++;
      continue;
    }
    if (quote.length > 0) {
      if (ch === quote) {
        quote = '';
      }
      continue;
    }
    if (inAngle) {
      if (ch === '>') {
        inAngle = false;
      }
      continue;
    }
    if (ch === '"' || ch === '\'') {
      quote = ch;
      continue;
    }
    if (ch === '<') {
      inAngle = true;
      continue;
    }
    if (ch === '(') {
      depth++;
    } else if (ch === ')') {
      depth--;
      if (depth === 0) {
        return i;
      }
    }
  }
  return -1;
}

function parseDestination(parenContent: string): string {
  let value = parenContent.trim();
  if (value.startsWith('<')) {
    const end = value.indexOf('>');
    if (end > 0) {
      return decodeXmlEntities(value.substring(1, end).trim());
    }
  }
  const matched = value.match(/^(\S+)/);
  if (matched === null) {
    return '';
  }
  return decodeXmlEntities(matched[1]);
}

class MarkdownInlineReader {
  private builder: ParsedDocumentBuilder;
  private context: ParserContext;
  private definitions: Map<string, string>;
  private noteIds: Map<string, string>;
  private baseDir: string;
  private spans: InlineSpan[] = [];
  private images: ImageAsset[] = [];
  private literal: string = '';
  private usedMissing: Set<string> = new Set<string>();

  constructor(builder: ParsedDocumentBuilder, context: ParserContext, definitions: Map<string, string>,
    baseDir: string = '') {
    this.builder = builder;
    this.context = context;
    this.definitions = definitions;
    this.baseDir = baseDir;
    this.noteIds = new Map<string, string>();
  }

  private pushText(text: string): void {
    if (text.length === 0) {
      return;
    }
    if (this.spans.length > 0 && this.spans[this.spans.length - 1].kind === InlineKind.TEXT) {
      this.spans[this.spans.length - 1].text += text;
    } else {
      this.spans.push(textSpan(text));
    }
  }

  private flushLiteral(): void {
    if (this.literal.length === 0) {
      return;
    }
    this.pushText(cleanInlineLiteral(this.literal));
    this.literal = '';
  }

  private footnoteReference(key: string): InlineSpan {
    let noteId = this.noteIds.get(key);
    if (noteId === undefined) {
      const definition = this.definitions.get(key);
      if (definition === undefined) {
        noteId = `md_missing_${key}`;
        this.noteIds.set(key, noteId);
        if (!this.usedMissing.has(key)) {
          this.usedMissing.add(key);
          this.builder.addDiagnostic(DiagnosticLevel.WARNING, 'MD_FOOTNOTE_MISSING',
            `脚注 [^${key}] 未找到定义，将在转换时降级报告。`);
        }
      } else {
        noteId = `md_note_${this.builder.notes.length}`;
        this.noteIds.set(key, noteId);
        this.builder.addNote({
          id: noteId,
          title: `注释 ${key}`,
          source: 'Markdown 脚注',
          body: stripInlineMarkdown(definition).trim(),
          citation: key,
          chapterIndex: -1,
          blockIndex: -1
        });
      }
    }
    return noteSpan(key, noteId);
  }

  private inlineFootnote(bodyRaw: string): InlineSpan {
    const number = this.builder.notes.length + 1;
    const noteId = `md_inline_${this.builder.notes.length}`;
    const citation = `${number}`;
    this.builder.addNote({
      id: noteId,
      title: `注释 ${citation}`,
      source: 'Markdown 行内脚注',
      body: stripInlineMarkdown(bodyRaw).trim(),
      citation: citation,
      chapterIndex: -1,
      blockIndex: -1
    });
    return noteSpan(citation, noteId);
  }

  private addLink(labelRaw: string, hrefRaw: string): void {
    const label = stripInlineMarkdown(labelRaw).trim();
    let href = hrefRaw.trim();
    if (href.startsWith('#')) {
      href = `#${href.substring(1).toLowerCase()}`;
    }
    if (label.length === 0 && href.length === 0) {
      return;
    }
    const candidate = looksLikeNoteCitation(label, href);
    this.spans.push(linkSpan(label.length > 0 ? label : href, href, candidate));
  }

  parse(raw: string): MdInlineResult {
    this.spans = [];
    this.images = [];
    this.literal = '';
    let i = 0;
    while (i < raw.length) {
      const ch = raw.charAt(i);
      if (ch === '\\' && i + 1 < raw.length) {
        this.literal += raw.charAt(i + 1);
        i += 2;
        continue;
      }
      if (ch === '`') {
        let run = 1;
        while (i + run < raw.length && raw.charAt(i + run) === '`') {
          run++;
        }
        const marker = '`'.repeat(run);
        const close = raw.indexOf(marker, i + run);
        if (close >= 0) {
          this.flushLiteral();
          this.pushText(raw.substring(i + run, close).replace(/\n/g, ' '));
          i = close + run;
          continue;
        }
        this.literal += marker;
        i += run;
        continue;
      }
      if (ch === '!' && i + 1 < raw.length && raw.charAt(i + 1) === '[') {
        const labelEnd = findMatchingBracket(raw, i + 1, '[', ']');
        if (labelEnd > 0 && labelEnd + 1 < raw.length && raw.charAt(labelEnd + 1) === '(') {
          const parenEnd = findClosingParen(raw, labelEnd + 1);
          if (parenEnd > 0) {
            this.flushLiteral();
            const alt = stripInlineMarkdown(raw.substring(i + 2, labelEnd)).trim();
            const href = parseDestination(raw.substring(labelEnd + 2, parenEnd));
            const asset = addImageByHref(this.builder, this.context, href, alt, this.baseDir);
            if (asset !== undefined) {
              this.images.push(asset);
            }
            i = parenEnd + 1;
            continue;
          }
        }
      }
      if (ch === '^' && i + 1 < raw.length && raw.charAt(i + 1) === '[') {
        const close = findMatchingBracket(raw, i + 1, '[', ']');
        if (close > 0) {
          this.flushLiteral();
          this.spans.push(this.inlineFootnote(raw.substring(i + 2, close)));
          i = close + 1;
          continue;
        }
      }
      if (ch === '[') {
        const close = findMatchingBracket(raw, i, '[', ']');
        if (close > 0) {
          if (close + 1 < raw.length && raw.charAt(close + 1) === '(') {
            const parenEnd = findClosingParen(raw, close + 1);
            if (parenEnd > 0) {
              this.flushLiteral();
              this.addLink(raw.substring(i + 1, close), raw.substring(close + 2, parenEnd));
              i = parenEnd + 1;
              continue;
            }
          }
          if (close > i + 1 && raw.charAt(i + 1) === '^') {
            this.flushLiteral();
            const key = raw.substring(i + 2, close).trim();
            if (key.length > 0) {
              this.spans.push(this.footnoteReference(key));
              i = close + 1;
              continue;
            }
          }
        }
      }
      if (ch === '<') {
        const close = raw.indexOf('>', i + 1);
        if (close > i) {
          const candidate = raw.substring(i + 1, close).trim();
          if (/^(https?:\/\/|mailto:)[^\s<>]+$/i.test(candidate)) {
            this.flushLiteral();
            this.spans.push(linkSpan(candidate, candidate, false));
            i = close + 1;
            continue;
          }
        }
      }
      this.literal += ch;
      i++;
    }
    this.flushLiteral();
    let hasText = false;
    for (let s = 0; s < this.spans.length; s++) {
      if (this.spans[s].text.length > 0) {
        hasText = true;
        break;
      }
    }
    return { spans: this.spans, images: this.images, hasText: hasText };
  }
}

function readFrontMatter(lines: string[]): MdFrontMatter {
  const result: MdFrontMatter = { title: '', author: '', language: '', description: '', endLine: 0 };
  if (lines.length === 0 || lines[0].trim() !== '---') {
    return result;
  }
  let end = -1;
  const limit = Math.min(lines.length, 120);
  for (let i = 1; i < limit; i++) {
    if (lines[i].trim() === '---') {
      end = i;
      break;
    }
  }
  if (end < 0) {
    return result;
  }
  for (let i = 1; i < end; i++) {
    const colon = lines[i].indexOf(':');
    if (colon <= 0) {
      continue;
    }
    const key = lines[i].substring(0, colon).trim().toLowerCase();
    let value = lines[i].substring(colon + 1).trim();
    if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith('\'') && value.endsWith('\''))) {
      value = value.substring(1, value.length - 1);
    }
    if (key === 'title') {
      result.title = value;
    } else if (key === 'author') {
      result.author = value;
    } else if (key === 'language' || key === 'lang') {
      result.language = value;
    } else if (key === 'description') {
      result.description = value;
    }
  }
  result.endLine = end + 1;
  return result;
}

function makeHeadingSlug(title: string, used: Map<string, number>): string {
  let slug = stripInlineMarkdown(title).trim().toLowerCase().replace(/\s+/g, '-');
  slug = slug.replace(/[^\w\u4e00-\u9fff-]/g, '').replace(/-+/g, '-').replace(/^-|-$/g, '');
  if (slug.length === 0) {
    slug = 'section';
  }
  const count = used.get(slug) ?? 0;
  used.set(slug, count + 1);
  return count === 0 ? slug : `${slug}-${count + 1}`;
}

export class MarkdownParser extends BaseParser {
  readonly format: BookFormat = BookFormat.MARKDOWN;
  readonly extensions: string[] = ['md', 'markdown'];

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    const read = await readTextAuto(context.filePath, context.sourceEncoding, MAX_TEXT_FILE_BYTES,
      context.cancel);
    return buildMarkdownDocument(read.text, context);
  }
}

export function buildMarkdownDocument(rawText: string, context: ParserContext): PlainDocument {
  const text = normalizeNewlinesToLf(rawText);
  if (text.trim().length === 0) {
    throw new CorruptFileError('Markdown 文件内容为空');
  }
  const allLines = text.split('\n');
  const front = readFrontMatter(allLines);
  const lines = allLines.slice(front.endLine);
  const skip: boolean[] = [];
  for (let i = 0; i < lines.length; i++) {
    skip.push(false);
  }
  const definitions = new Map<string, string>();
  for (let i = 0; i < lines.length; i++) {
    const match = lines[i].match(/^\[\^([^\]]+)\]:[ \t]*(.*)$/);
    if (match === null) {
      continue;
    }
    skip[i] = true;
    const bodyLines: string[] = [match[2]];
    let j = i + 1;
    while (j < lines.length) {
      if (lines[j].startsWith('    ') || lines[j].startsWith('\t')) {
        skip[j] = true;
        bodyLines.push(lines[j].replace(/^( {4}|\t)/, ''));
        j++;
      } else {
        break;
      }
    }
    definitions.set(match[1], bodyLines.join('\n').trim());
    i = j - 1;
  }
  const builder = new ParsedDocumentBuilder();
  const inlineReader = new MarkdownInlineReader(builder, context, definitions, '');
  const usedSlugs = new Map<string, number>();
  let currentChapter = -1;
  let paragraphLines: string[] = [];

  const ensureChapter = (): number => {
    if (currentChapter < 0) {
      currentChapter = builder.addChapter('开篇', 1);
      builder.addHeading(currentChapter, '开篇', 1);
    }
    return currentChapter;
  };

  const addInlineBlocks = (chapter: number, raw: string, kind: BlockKind, level: number = 0): void => {
    if (raw.trim().length === 0) {
      return;
    }
    const result = inlineReader.parse(raw);
    if (result.hasText) {
      builder.addBlock(chapter, kind, result.spans, level);
    }
    for (let imageIndex = 0; imageIndex < result.images.length; imageIndex++) {
      const asset = result.images[imageIndex];
      builder.addImage(chapter, asset, asset.alt);
    }
  };

  const addHeading = (rawTitle: string, level: number): void => {
    const plainTitle = stripInlineMarkdown(rawTitle).trim();
    const title = plainTitle.length > 0 ? plainTitle : '未命名章节';
    const slug = makeHeadingSlug(title, usedSlugs);
    currentChapter = builder.addChapter(title, Math.min(6, Math.max(1, level)));
    const result = inlineReader.parse(rawTitle);
    const blockIndex = builder.addBlock(currentChapter, BlockKind.HEADING,
      result.hasText ? result.spans : [textSpan(title)], level, '', '', [slug]);
    if (blockIndex !== 0) {
      // addHeading always starts a fresh chapter, so blockIndex is 0.
    }
    for (let imageIndex = 0; imageIndex < result.images.length; imageIndex++) {
      builder.addImage(currentChapter, result.images[imageIndex], result.images[imageIndex].alt);
    }
  };

  const flushParagraph = (): void => {
    if (paragraphLines.length === 0) {
      return;
    }
    const raw = paragraphLines.join('\n');
    paragraphLines = [];
    if (raw.trim().length === 0) {
      return;
    }
    addInlineBlocks(ensureChapter(), raw, BlockKind.PARAGRAPH);
  };

  const isHorizontalRule = (line: string): boolean => {
    const trimmed = line.trim();
    return /^(?:\*\s*){3,}$/.test(trimmed) || /^(?:-\s*){3,}$/.test(trimmed) ||
      /^(?:_\s*){3,}$/.test(trimmed);
  };

  const listPattern = /^\s*(?:[-+*]|\d+[.)])\s+(.*)$/;

  const isBlockStart = (index: number): boolean => {
    if (index >= lines.length) {
      return true;
    }
    if (skip[index]) {
      return true;
    }
    const line = lines[index];
    const trimmed = line.trim();
    if (trimmed.length === 0) {
      return true;
    }
    if (/^\s*(```+|~~~+)/.test(line) || /^#{1,6}[ \t]+/.test(trimmed) || /^>/.test(trimmed) ||
      listPattern.test(line) || isHorizontalRule(trimmed) || /^\[\^[^\]]+\]:/.test(trimmed)) {
      return true;
    }
    if (index + 1 < lines.length) {
      const next = lines[index + 1].trim();
      if ((/^=+$/.test(next) || /^-+$/.test(next)) && next.length >= 2) {
        return true;
      }
    }
    return false;
  };

  let i = 0;
  while (i < lines.length) {
    if (skip[i]) {
      i++;
      continue;
    }
    const line = lines[i];
    const trimmed = line.trim();
    if (trimmed.length === 0) {
      flushParagraph();
      i++;
      continue;
    }
    const fence = line.match(/^\s*(```+|~~~+)\s*(.*)$/);
    if (fence !== null) {
      flushParagraph();
      const marker = fence[1].charAt(0);
      const codeLines: string[] = [];
      i++;
      while (i < lines.length) {
        const closing = lines[i].trim();
        if (closing.startsWith(marker.repeat(3))) {
          i++;
          break;
        }
        codeLines.push(lines[i]);
        i++;
      }
      const chapter = ensureChapter();
      builder.addParagraph(chapter, codeLines.join('\n'), BlockKind.CODE, 0);
      continue;
    }
    const atx = trimmed.match(/^(#{1,6})[ \t]+(.+?)[ \t]*#*[ \t]*$/);
    if (atx !== null) {
      flushParagraph();
      addHeading(atx[2], atx[1].length);
      i++;
      continue;
    }
    if (i + 1 < lines.length && !skip[i + 1]) {
      const underline = lines[i + 1].trim();
      if (/^=+$/.test(underline) || /^-+$/.test(underline)) {
        if (underline.length >= 2) {
          flushParagraph();
          addHeading(trimmed, underline.charAt(0) === '=' ? 1 : 2);
          i += 2;
          continue;
        }
      }
    }
    if (isHorizontalRule(trimmed)) {
      flushParagraph();
      i++;
      continue;
    }
    if (trimmed.startsWith('>')) {
      flushParagraph();
      const quoteLines: string[] = [];
      while (i < lines.length && lines[i].trim().startsWith('>')) {
        let quoted = lines[i].trim();
        quoted = quoted.substring(1);
        if (quoted.startsWith(' ')) {
          quoted = quoted.substring(1);
        }
        quoteLines.push(quoted);
        i++;
      }
      addInlineBlocks(ensureChapter(), quoteLines.join('\n'), BlockKind.QUOTE);
      continue;
    }
    const listMatch = line.match(listPattern);
    if (listMatch !== null) {
      flushParagraph();
      const chapter = ensureChapter();
      while (i < lines.length) {
        const item = lines[i].match(listPattern);
        if (item === null) {
          break;
        }
        addInlineBlocks(chapter, item[1], BlockKind.LIST);
        i++;
      }
      continue;
    }
    if ((line.startsWith('    ') || line.startsWith('\t')) && paragraphLines.length === 0) {
      const codeLines: string[] = [];
      while (i < lines.length && (lines[i].startsWith('    ') || lines[i].startsWith('\t') ||
        lines[i].trim().length === 0)) {
        codeLines.push(lines[i].replace(/^( {4}|\t)/, ''));
        i++;
      }
      builder.addParagraph(ensureChapter(), codeLines.join('\n').replace(/\s+$/g, ''), BlockKind.CODE, 0);
      continue;
    }
    paragraphLines.push(line);
    i++;
    if (i >= lines.length || isBlockStart(i)) {
      flushParagraph();
    }
  }
  flushParagraph();
  if (builder.chapters.length === 0) {
    throw new CorruptFileError('Markdown 文件没有可显示内容');
  }
  builder.setTocFromChapters();
  const metadata: BookMetadata = makeEmptyMetadata(BookFormat.MARKDOWN,
    front.title.length > 0 ? front.title : context.bookTitle);
  metadata.author = front.author;
  metadata.language = front.language;
  metadata.description = front.description;
  return builder.build(metadata);
}
