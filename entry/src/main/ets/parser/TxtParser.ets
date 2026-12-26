import { BaseParser, ParserContext } from './FormatParser';
import { ParsedDocumentBuilder, makeEmptyMetadata } from './DocumentBuilder';
import {
  BlockKind,
  BookFormat,
  DiagnosticLevel,
  InlineKind,
  PlainDocument
} from '../model/Models';
import { defaultTxtChapterRegex } from '../model/Options';
import { CorruptFileError } from '../common/Errors';
import { MAX_TEXT_FILE_BYTES } from '../common/Constants';
import { normalizeNewlinesToLf } from '../common/Util';
import { readTextAuto } from '../services/FileService';

interface TxtParagraph {
  text: string;
}

export class TxtParser extends BaseParser {
  readonly format: BookFormat = BookFormat.TXT;
  readonly extensions: string[] = ['txt'];

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    const read = await readTextAuto(context.filePath, context.sourceEncoding, MAX_TEXT_FILE_BYTES,
      context.cancel);
    if (read.text.indexOf('\u0000') >= 0) {
      throw new CorruptFileError('TXT 包含 NUL 字节，可能不是纯文本文件');
    }
    return buildTxtDocument(read.text, context.bookTitle, context.txtChapterRegex);
  }
}

export function buildTxtDocument(rawText: string, bookTitle: string, regexText: string): PlainDocument {
  const text = normalizeNewlinesToLf(rawText);
  if (text.trim().length === 0) {
    throw new CorruptFileError('TXT 文件内容为空');
  }
  const builder = new ParsedDocumentBuilder();
  let chapterRegex: RegExp;
  try {
    chapterRegex = new RegExp(regexText.length > 0 ? regexText : defaultTxtChapterRegex(), 'i');
  } catch (error) {
    chapterRegex = new RegExp(defaultTxtChapterRegex(), 'i');
    builder.addDiagnostic(DiagnosticLevel.WARNING, 'TXT_REGEX_FALLBACK',
      '自定义章节正则是无效表达式，已回退到默认章节正则。');
  }
  const lines = text.split('\n');
  let currentChapter = -1;
  let paragraphBuffer: string[] = [];

  const flushParagraph = (): void => {
    if (paragraphBuffer.length === 0) {
      return;
    }
    const paragraph = paragraphBuffer.join('\n').replace(/[ \t]+$/g, '').replace(/^\s+$/g, '');
    paragraphBuffer = [];
    if (paragraph.trim().length === 0) {
      return;
    }
    if (currentChapter < 0) {
      currentChapter = builder.addChapter('开篇', 1);
      builder.addHeading(currentChapter, '开篇', 1);
    }
    builder.addParagraph(currentChapter, paragraph, BlockKind.PARAGRAPH, 0);
  };

  for (let i = 0; i < lines.length; i++) {
    const rawLine = lines[i].replace(/\uFEFF/g, '');
    const trimmed = rawLine.trim();
    const isHeading = trimmed.length > 0 && trimmed.length <= 90 && chapterRegex.test(trimmed);
    if (isHeading) {
      flushParagraph();
      currentChapter = builder.addChapter(trimmed, 1);
      builder.addHeading(currentChapter, trimmed, 1);
      continue;
    }
    if (trimmed.length === 0) {
      flushParagraph();
      continue;
    }
    if (paragraphBuffer.length === 0 && trimmed.length > 0) {
      paragraphBuffer.push(rawLine);
    } else {
      paragraphBuffer.push(rawLine);
    }
  }
  flushParagraph();
  if (builder.chapters.length === 0) {
    currentChapter = builder.addChapter(bookTitle.length > 0 ? bookTitle : '正文', 1);
    builder.addHeading(currentChapter, bookTitle.length > 0 ? bookTitle : '正文', 1);
    builder.addParagraph(currentChapter, text.trim(), BlockKind.PARAGRAPH, 0);
  }
  builder.setTocFromChapters();
  const metadata = makeEmptyMetadata(BookFormat.TXT, bookTitle);
  metadata.language = '';
  return builder.build(metadata);
}
