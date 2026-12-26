import { BaseParser, ParserContext } from './FormatParser';
import { ParsedDocumentBuilder, makeEmptyMetadata, textSpan } from './DocumentBuilder';
import { HtmlExtractor } from './HtmlExtractor';
import { XmlNode, parseXml, firstElement, decodeXmlEntities } from './XmlDom';
import { BlockKind, BookFormat, BookMetadata, PlainDocument } from '../model/Models';
import { CorruptFileError } from '../common/Errors';
import { MAX_TEXT_FILE_BYTES } from '../common/Constants';
import { normalizeNewlinesToLf, normalizeInlineSpace } from '../common/Util';
import { readTextAuto } from '../services/FileService';

interface HtmlMetadataInfo {
  title: string;
  author: string;
  language: string;
  description: string;
}

function readHtmlMetadata(document: XmlNode, rootElement: XmlNode | undefined): HtmlMetadataInfo {
  const info: HtmlMetadataInfo = { title: '', author: '', language: '', description: '' };
  const titleNodes = document.descendants('title');
  if (titleNodes.length > 0) {
    info.title = normalizeInlineSpace(titleNodes[0].textContent());
  }
  if (rootElement !== undefined) {
    info.language = rootElement.attr('lang').trim();
  }
  const metas = document.descendants('meta');
  for (let i = 0; i < metas.length; i++) {
    const name = (metas[i].attr('name') + ' ' + metas[i].attr('property')).toLowerCase();
    const content = normalizeInlineSpace(metas[i].attr('content'));
    if (content.length === 0) {
      continue;
    }
    if (name.indexOf('author') >= 0 || name.indexOf('dc.creator') >= 0) {
      if (info.author.length === 0) {
        info.author = content;
      }
    } else if (name.indexOf('description') >= 0 || name.indexOf('dc.description') >= 0) {
      if (info.description.length === 0) {
        info.description = content;
      }
    }
  }
  return info;
}

export class HtmlParser extends BaseParser {
  readonly format: BookFormat = BookFormat.HTML;
  readonly extensions: string[] = ['html', 'htm', 'xhtml'];

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    const read = await readTextAuto(context.filePath, context.sourceEncoding, MAX_TEXT_FILE_BYTES,
      context.cancel);
    return buildHtmlDocument(read.text, context);
  }
}

export function buildHtmlDocument(rawText: string, context: ParserContext): PlainDocument {
  const text = normalizeNewlinesToLf(rawText);
  if (text.trim().length === 0) {
    throw new CorruptFileError('HTML 文件内容为空');
  }
  let document: XmlNode;
  try {
    document = parseXml(text);
  } catch (error) {
    throw new CorruptFileError(`HTML 解析失败：${String(error)}`);
  }
  const rootElement = firstElement(document);
  const info = readHtmlMetadata(document, rootElement);
  const body = document.firstDescendant('body');
  const builder = new ParsedDocumentBuilder();
  const extractor = new HtmlExtractor(builder, context, {
    baseDir: '',
    createChaptersFromHeadings: true,
    noteIdPrefix: 'html:'
  });
  extractor.extract(body !== undefined ? body : document, -1);
  if (builder.chapters.length === 0) {
    throw new CorruptFileError('HTML 没有可显示的正文');
  }
  builder.setTocFromChapters();
  const metadata: BookMetadata = makeEmptyMetadata(BookFormat.HTML,
    info.title.length > 0 ? info.title : context.bookTitle);
  metadata.author = info.author;
  metadata.language = info.language;
  metadata.description = info.description;
  return builder.build(metadata);
}
