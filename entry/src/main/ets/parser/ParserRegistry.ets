import {
  BookFormat,
  CancelToken,
  PlainDocument,
  ProbeResult
} from '../model/Models';
import {
  AppError,
  CorruptFileError,
  UnsupportedFormatError
} from '../common/Errors';
import { MAX_IMPORT_BYTES } from '../common/Constants';
import { defaultTxtChapterRegex } from '../model/Options';
import { EncodingName } from '../encoding/EncodingTypes';
import { BaseParser, FormatParser, ParserContext } from './FormatParser';
import { TxtParser } from './TxtParser';
import { HtmlParser } from './HtmlParser';
import { MarkdownParser } from './MarkdownParser';
import { EpubParser } from './EpubParser';
import { Fb2Parser } from './Fb2Parser';
import { CbzParser } from './CbzParser';
import { MobiParser } from './MobiParser';
import { RtfParser } from './RtfParser';
import { DocxParser } from './DocxParser';
import { OdtParser } from './OdtParser';

class UnsupportedFormatParser extends BaseParser {
  readonly format: BookFormat;
  readonly extensions: string[];
  private readonly userMessage: string;

  constructor(format: BookFormat, extensions: string[], userMessage: string) {
    super();
    this.format = format;
    this.extensions = extensions;
    this.userMessage = userMessage;
  }

  protected async load(context: ParserContext): Promise<PlainDocument> {
    throw new UnsupportedFormatError(this.format.toUpperCase(), this.userMessage);
  }
}

export function formatForExtension(extension: string): BookFormat {
  const ext = extension.toLowerCase().replace(/^\./, '');
  if (ext === 'epub') {
    return BookFormat.EPUB;
  }
  if (ext === 'txt' || ext === 'text') {
    return BookFormat.TXT;
  }
  if (ext === 'html' || ext === 'htm' || ext === 'xhtml') {
    return BookFormat.HTML;
  }
  if (ext === 'md' || ext === 'markdown') {
    return BookFormat.MARKDOWN;
  }
  if (ext === 'fb2') {
    return BookFormat.FB2;
  }
  if (ext === 'fbz') {
    return BookFormat.FBZ;
  }
  if (ext === 'cbz') {
    return BookFormat.CBZ;
  }
  if (ext === 'mobi' || ext === 'prc' || ext === 'azw') {
    return BookFormat.MOBI;
  }
  if (ext === 'azw3') {
    return BookFormat.AZW3;
  }
  if (ext === 'rtf') {
    return BookFormat.RTF;
  }
  if (ext === 'docx') {
    return BookFormat.DOCX;
  }
  if (ext === 'odt') {
    return BookFormat.ODT;
  }
  if (ext === 'pdf') {
    return BookFormat.PDF;
  }
  if (ext === 'cbr') {
    return BookFormat.CBR;
  }
  if (ext === 'djvu' || ext === 'djv') {
    return BookFormat.DJVU;
  }
  return BookFormat.UNKNOWN;
}

export function formatDisplayName(format: BookFormat): string {
  switch (format) {
    case BookFormat.EPUB:
      return 'EPUB';
    case BookFormat.TXT:
      return 'TXT';
    case BookFormat.HTML:
      return 'HTML';
    case BookFormat.MARKDOWN:
      return 'Markdown';
    case BookFormat.FB2:
      return 'FB2';
    case BookFormat.FBZ:
      return 'FBZ';
    case BookFormat.CBZ:
      return 'CBZ';
    case BookFormat.MOBI:
      return 'MOBI';
    case BookFormat.AZW3:
      return 'AZW3/KF8';
    case BookFormat.RTF:
      return 'RTF';
    case BookFormat.DOCX:
      return 'DOCX';
    case BookFormat.ODT:
      return 'ODT';
    case BookFormat.PDF:
      return 'PDF';
    case BookFormat.CBR:
      return 'CBR';
    case BookFormat.DJVU:
      return 'DJVU';
    default:
      return '未知格式';
  }
}

export class ParserRegistry {
  private static shared: ParserRegistry = new ParserRegistry();
  private parsers: Map<BookFormat, FormatParser> = new Map<BookFormat, FormatParser>();
  private byExtension: Map<string, FormatParser> = new Map<string, FormatParser>();
  private documentCache: Map<string, PlainDocument> = new Map<string, PlainDocument>();
  private initialized: boolean = false;

  static get(): ParserRegistry {
    const registry = ParserRegistry.shared;
    if (!registry.initialized) {
      registry.registerDefaults();
    }
    return registry;
  }

  private registerParser(parser: FormatParser): void {
    this.parsers.set(parser.format, parser);
    for (let i = 0; i < parser.extensions.length; i++) {
      this.byExtension.set(parser.extensions[i].toLowerCase(), parser);
    }
  }

  private registerDefaults(): void {
    this.registerParser(new EpubParser());
    this.registerParser(new TxtParser());
    this.registerParser(new HtmlParser());
    this.registerParser(new MarkdownParser());
    this.registerParser(new Fb2Parser(BookFormat.FB2));
    this.registerParser(new Fb2Parser(BookFormat.FBZ));
    this.registerParser(new CbzParser());
    this.registerParser(new MobiParser(BookFormat.MOBI));
    this.registerParser(new MobiParser(BookFormat.AZW3));
    this.registerParser(new RtfParser());
    this.registerParser(new DocxParser());
    this.registerParser(new OdtParser());
    this.registerParser(new UnsupportedFormatParser(BookFormat.PDF, ['pdf'],
      '当前构建未集成 PDF Kit，无法读取或转换 PDF；扫描版 PDF 不提供 OCR。'));
    this.registerParser(new UnsupportedFormatParser(BookFormat.CBR, ['cbr'],
      '当前未接入 RAR 解压与漫画渲染能力。'));
    this.registerParser(new UnsupportedFormatParser(BookFormat.DJVU, ['djvu', 'djv'],
      '当前没有 DjVu 解码器。'));
    this.initialized = true;
  }

  parserForFormat(format: BookFormat): FormatParser | undefined {
    return this.parsers.get(format);
  }

  parserForFileName(fileName: string): FormatParser | undefined {
    const dot = fileName.lastIndexOf('.');
    if (dot < 0) {
      return undefined;
    }
    return this.byExtension.get(fileName.substring(dot + 1).toLowerCase());
  }

  formatForFileName(fileName: string): BookFormat {
    const dot = fileName.lastIndexOf('.');
    if (dot < 0) {
      return BookFormat.UNKNOWN;
    }
    return formatForExtension(fileName.substring(dot + 1));
  }

  buildContext(bookId: string, bookTitle: string, filePath: string, cacheDir: string,
    resourcesDir: string, sourceEncoding: EncodingName = EncodingName.AUTO,
    txtChapterRegex: string = defaultTxtChapterRegex(), cancel?: CancelToken): ParserContext {
    return {
      bookId: bookId,
      bookTitle: bookTitle,
      filePath: filePath,
      cacheDir: cacheDir,
      resourcesDir: resourcesDir,
      sourceEncoding: sourceEncoding,
      txtChapterRegex: txtChapterRegex.length > 0 ? txtChapterRegex : defaultTxtChapterRegex(),
      cancel: cancel
    };
  }

  private cacheKey(context: ParserContext): string {
    return `${context.filePath}|${context.sourceEncoding}|${context.txtChapterRegex}`;
  }

  private remember(key: string, document: PlainDocument): void {
    if (this.documentCache.size >= 4 && !this.documentCache.has(key)) {
      const oldest = this.documentCache.keys().next();
      if (!oldest.done) {
        this.documentCache.delete(oldest.value);
      }
    }
    this.documentCache.set(key, document);
  }

  clearDocumentCache(): void {
    this.documentCache.clear();
  }

  async probe(context: ParserContext, format: BookFormat): Promise<ProbeResult> {
    const parser = this.parsers.get(format);
    if (parser === undefined) {
      throw new UnsupportedFormatError(formatDisplayName(format), '格式不支持');
    }
    try {
      return await parser.probe(context);
    } catch (error) {
      if (error instanceof AppError) {
        throw error;
      }
      throw new CorruptFileError(String(error));
    }
  }

  async loadDocument(context: ParserContext, format: BookFormat,
    useCache: boolean = true): Promise<PlainDocument> {
    const parser = this.parsers.get(format);
    if (parser === undefined) {
      throw new UnsupportedFormatError(formatDisplayName(format), '格式不支持');
    }
    const key = `${format}|${this.cacheKey(context)}`;
    if (useCache) {
      const cached = this.documentCache.get(key);
      if (cached !== undefined) {
        return cached;
      }
    }
    try {
      const document = await parser.extractPlainText(context);
      if (document.chapters.length === 0) {
        throw new CorruptFileError('解析结果没有章节');
      }
      if (useCache) {
        this.remember(key, document);
      }
      return document;
    } catch (error) {
      if (error instanceof AppError) {
        throw error;
      }
      throw new CorruptFileError(String(error));
    }
  }
}
