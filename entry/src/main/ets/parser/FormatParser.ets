import {
  BookFormat,
  BookMetadata,
  CancelToken,
  PlainChapter,
  PlainDocument,
  ProbeResult,
  ResolvedLink,
  TocItem
} from '../model/Models';
import { EncodingName } from '../encoding/EncodingTypes';
import { resolveLinkInDocument } from './DocumentBuilder';

// ParserContext.filePath is the sandbox copy of the book. cacheDir is a
// per-book directory under the app cache; resourcesDir may hold non-book
// image files imported in the same picker batch for HTML/Markdown companions.
export interface ParserContext {
  bookId: string;
  bookTitle: string;
  filePath: string;
  cacheDir: string;
  resourcesDir: string;
  sourceEncoding: EncodingName;
  txtChapterRegex: string;
  cancel?: CancelToken;
}

// Plugin contract required by the prompt. Every parser implements these
// operations; unsupported or failed formats throw an AppError subtype.
export interface FormatParser {
  readonly format: BookFormat;
  readonly extensions: string[];

  probe(context: ParserContext): Promise<ProbeResult>;

  parseMetadata(context: ParserContext): Promise<BookMetadata>;

  parseToc(context: ParserContext): Promise<TocItem[]>;

  parseContent(context: ParserContext, chapterIndex: number): Promise<PlainChapter>;

  resolveLink(context: ParserContext, href: string, fromChapter?: number): Promise<ResolvedLink>;

  extractCover(context: ParserContext): Promise<string>;

  extractPlainText(context: ParserContext): Promise<PlainDocument>;
}

export abstract class BaseParser implements FormatParser {
  abstract readonly format: BookFormat;
  abstract readonly extensions: string[];

  protected abstract load(context: ParserContext): Promise<PlainDocument>;

  async probe(context: ParserContext): Promise<ProbeResult> {
    const document = await this.load(context);
    return {
      format: this.format,
      supported: true,
      drm: false,
      encrypted: false,
      damaged: false,
      fileSize: 0,
      reason: document.diagnostics.length > 0 ? document.diagnostics[0].message : ''
    };
  }

  async parseMetadata(context: ParserContext): Promise<BookMetadata> {
    return (await this.load(context)).metadata;
  }

  async parseToc(context: ParserContext): Promise<TocItem[]> {
    return (await this.load(context)).toc;
  }

  async parseContent(context: ParserContext, chapterIndex: number): Promise<PlainChapter> {
    const document = await this.load(context);
    if (chapterIndex < 0 || chapterIndex >= document.chapters.length) {
      throw new RangeError(`章节索引超出范围：${chapterIndex}`);
    }
    return document.chapters[chapterIndex];
  }

  async resolveLink(context: ParserContext, href: string, fromChapter: number = -1): Promise<ResolvedLink> {
    const document = await this.load(context);
    return resolveLinkFromLoaded(document, href, fromChapter);
  }

  async extractCover(context: ParserContext): Promise<string> {
    return (await this.load(context)).metadata.coverPath;
  }

  async extractPlainText(context: ParserContext): Promise<PlainDocument> {
    return this.load(context);
  }
}

function resolveLinkFromLoaded(document: PlainDocument, href: string, fromChapter: number): ResolvedLink {
  return resolveLinkInDocument(document, href, fromChapter);
}
