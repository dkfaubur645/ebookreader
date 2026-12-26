import { util } from '@kit.ArkTS';
import { BaseParser, ParserContext } from './FormatParser';
import {
  ParsedDocumentBuilder,
  linkSpan,
  makeEmptyMetadata,
  noteSpan,
  textSpan,
  plainBlockText
} from './DocumentBuilder';
import { tidyInlineSpans } from './HtmlExtractor';
import { extensionFromMime, mimeFromExtension } from './ResourceHelper';
import { XmlNode, parseXml, firstElement } from './XmlDom';
import {
  BlockKind,
  BookFormat,
  BookMetadata,
  DiagnosticLevel,
  ImageAsset,
  InlineKind,
  InlineSpan,
  NoteItem,
  PlainDocument
} from '../model/Models';
import { CorruptFileError } from '../common/Errors';
import {
  MAX_ARCHIVE_INPUT_BYTES,
  MAX_TEXT_FILE_BYTES
} from '../common/Constants';
import {
  fileExtension,
  normalizeInlineSpace,
  normalizeNewlinesToLf,
} from '../common/Util';
import { EncodingCodec } from '../encoding/EncodingCodec';
import { EncodingName } from '../encoding/EncodingTypes';
import { ArchiveService } from '../services/ArchiveService';
import {
  ensureDir,
  fileSize,
  listFilesRecursive,
  readBytes,
  removePathRecursive,
  writeBytes
} from '../services/FileService';

function fb2Text(node: XmlNode | undefined): string {
  if (node === undefined) {
    return '';
  }
  return normalizeInlineSpace(node.textContent());
}

function fb2TitleText(titleNode: XmlNode | undefined): string {
  if (titleNode === undefined) {
    return '';
  }
  const parts: string[] = [];
  for (let i = 0; i < titleNode.children.length; i++) {
    const child = titleNode.children[i];
    if (child.isText()) {
      const text = normalizeInlineSpace(child.textValue);
      if (text.length > 0) {
        parts.push(text);
      }
    } else {
      const text = normalizeInlineSpace(child.textContent());
      if (text.length > 0) {
        parts.push(text);
      }
    }
  }
  return parts.join(' ');
}

function fb2AuthorText(author: XmlNode): string {
  const parts: string[] = [];
  const names = ['first-name', 'middle-name', 'last-name', 'nickname'];
  for (let i = 0; i < names.length; i++) {
    const node = author.first(names[i]);
    if (node !== undefined) {
      const value = fb2Text(node);
      if (value.length > 0) {
        parts.push(value);
      }
    }
  }
  return parts.join(' ');
}

function fb2NoteParagraphs(section: XmlNode): string[] {
  const paragraphs: string[] = [];
  const children = section.children;
  for (let i = 0; i < children.length; i++) {
    const child = children[i];
    if (child.isText()) {
      continue;
    }
    const tag = child.local();
    if (tag === 'title' || tag === 'section') {
      continue;
    }
    if (tag === 'p' || tag === 'v' || tag === 'subtitle' || tag === 'text-author') {
      const text = normalizeInlineSpace(child.textContent());
      if (text.length > 0) {
        paragraphs.push(text);
      }
    } else if (tag === 'poem' || tag === 'cite' || tag === 'epigraph') {
      const nested = child.descendants('p');
      const nestedV = child.descendants('v');
      const source = nested.length > 0 ? nested : nestedV;
      for (let j = 0; j < source.length; j++) {
        const text = normalizeInlineSpace(source[j].textContent());
        if (text.length > 0) {
          paragraphs.push(text);
        }
      }
    }
  }
  return paragraphs;
}

interface Fb2BinaryState {
  builder: ParsedDocumentBuilder;
  context: ParserContext;
  byAnchor: Map<string, ImageAsset>;
}

function decodeFb2Binaries(root: XmlNode, builder: ParsedDocumentBuilder, context: ParserContext): Map<string, ImageAsset> {
  const byAnchor = new Map<string, ImageAsset>();
  const binaries = root.descendants('binary');
  if (binaries.length === 0) {
    return byAnchor;
  }
  const imageDir = `${context.cacheDir}/images`;
  ensureDir(imageDir);
  const helper = new util.Base64Helper();
  for (let i = 0; i < binaries.length; i++) {
    const node = binaries[i];
    const anchorId = node.attr('id').trim();
    const mime = node.attr('content-type').trim().toLowerCase();
    if (anchorId.length === 0 || !mime.startsWith('image/')) {
      continue;
    }
    const ext = extensionFromMime(mime);
    if (ext === 'bin') {
      continue;
    }
    const cleaned = node.textContent().replace(/\s+/g, '');
    if (cleaned.length === 0) {
      builder.addDiagnostic(DiagnosticLevel.WARNING, 'FB2_IMAGE_EMPTY', `FB2 图片 ${anchorId} 内容为空。`);
      continue;
    }
    try {
      const bytes = helper.decodeSync(cleaned);
      const fileName = `fb2_${i}.${ext}`;
      const path = `${imageDir}/${fileName}`;
      writeBytes(path, bytes);
      const asset: ImageAsset = {
        id: `img_${builder.images.length}`,
        fileName: fileName,
        originalHref: `#${anchorId}`,
        path: path,
        mimeType: mime,
        alt: '',
        width: 0,
        height: 0
      };
      builder.ensureImage(asset);
      byAnchor.set(anchorId, asset);
    } catch (error) {
      builder.addDiagnostic(DiagnosticLevel.WARNING, 'FB2_IMAGE_BASE64_INVALID',
        `FB2 图片 ${anchorId} 的 Base64 无法解码。`);
    }
  }
  return byAnchor;
}

interface Fb2InlineResult {
  spans: InlineSpan[];
  images: ImageAsset[];
  anchors: string[];
}

function fb2ImageAnchor(href: string): string {
  let value = href.trim();
  if (value.startsWith('#')) {
    value = value.substring(1);
  }
  return value;
}

function collectFb2Inline(node: XmlNode, spans: InlineSpan[], images: ImageAsset[],
  anchors: string[], imageMap: Map<string, ImageAsset>, href: string, noteCandidate: boolean): void {
  if (node.isText()) {
    const text = node.textValue.replace(/\s+/g, ' ');
    if (href.length > 0) {
      if (spans.length > 0 && spans[spans.length - 1].kind === InlineKind.LINK &&
        spans[spans.length - 1].href === href) {
        spans[spans.length - 1].text += text;
      } else {
        spans.push(linkSpan(text, href, noteCandidate));
      }
    } else if (spans.length > 0 && spans[spans.length - 1].kind === InlineKind.TEXT) {
      spans[spans.length - 1].text += text;
    } else {
      spans.push(textSpan(text));
    }
    return;
  }
  const tag = node.local();
  if (tag === 'image') {
    let ref = node.attr('href').trim();
    if (ref.length === 0) {
      ref = node.attr('l:href').trim();
    }
    const asset = imageMap.get(fb2ImageAnchor(ref));
    if (asset !== undefined) {
      images.push(asset);
    }
    return;
  }
  if (node.attr('id').length > 0) {
    anchors.push(node.attr('id'));
  }
  if (tag === 'a') {
    let linkHref = node.attr('href').trim();
    if (linkHref.length === 0) {
      linkHref = node.attr('l:href').trim();
    }
    const label = normalizeInlineSpace(node.textContent());
    const candidate = node.attr('type').toLowerCase().indexOf('note') >= 0 ||
      /^[\[\(（【]?\s*(\d+|[ivxlcdmIVXLCDM]+|[*†‡§]+)\s*[\]\)）】]?$/.test(label.trim());
    for (let i = 0; i < node.children.length; i++) {
      collectFb2Inline(node.children[i], spans, images, anchors, imageMap, linkHref, candidate);
    }
    return;
  }
  for (let i = 0; i < node.children.length; i++) {
    collectFb2Inline(node.children[i], spans, images, anchors, imageMap, href, noteCandidate);
  }
}

function readFb2Inline(node: XmlNode, imageMap: Map<string, ImageAsset>): Fb2InlineResult {
  const spans: InlineSpan[] = [];
  const images: ImageAsset[] = [];
  const anchors: string[] = [];
  for (let i = 0; i < node.children.length; i++) {
    collectFb2Inline(node.children[i], spans, images, anchors, imageMap, '', false);
  }
  return { spans: tidyInlineSpans(spans), images: images, anchors: anchors };
}

export class Fb2Parser extends BaseParser {
  readonly format: BookFormat;
  readonly extensions: string[];

  constructor(format: BookFormat) {
    super();
    this.format = format;
    this.extensions = format === BookFormat.FBZ ? ['fbz'] : ['fb2'];
  }

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    let sourcePath = context.filePath;
    if (this.format === BookFormat.FBZ) {
      if (fileSize(context.filePath) > MAX_ARCHIVE_INPUT_BYTES) {
        throw new CorruptFileError('FBZ 文件超过安全大小上限');
      }
      const extractRoot = `${context.cacheDir}/extracted`;
      if (listFilesRecursive(extractRoot).length === 0) {
        removePathRecursive(extractRoot);
        await ArchiveService.get().extractTo(context.filePath, extractRoot, context.cancel);
      }
      const files = listFilesRecursive(extractRoot);
      let bestSize = -1;
      sourcePath = '';
      for (let i = 0; i < files.length; i++) {
        if (fileExtension(files[i]) === 'fb2' && fileSize(files[i]) > bestSize) {
          bestSize = fileSize(files[i]);
          sourcePath = files[i];
        }
      }
      if (sourcePath.length === 0) {
        throw new CorruptFileError('FBZ 压缩包内未找到 .fb2 文件');
      }
    }
    const bytes = readBytes(sourcePath, MAX_TEXT_FILE_BYTES);
    let xmlText = '';
    try {
      xmlText = EncodingCodec.get().decodeWithInfo(bytes, EncodingName.AUTO).text;
    } catch (error) {
      throw new CorruptFileError('FB2 文本编码无法识别或解码失败');
    }
    return buildFb2Document(xmlText, context, this.format);
  }
}

interface Fb2ContextState {
  builder: ParsedDocumentBuilder;
  context: ParserContext;
  imageMap: Map<string, ImageAsset>;
  noteIds: Set<string>;
}

function fb2AddParagraph(state: Fb2ContextState, chapter: number, node: XmlNode, kind: BlockKind,
  level: number = 0): void {
  const inline = readFb2Inline(node, state.imageMap);
  const anchors: string[] = [];
  if (node.attr('id').length > 0) {
    anchors.push(node.attr('id'));
  }
  for (let i = 0; i < inline.anchors.length; i++) {
    if (anchors.indexOf(inline.anchors[i]) < 0) {
      anchors.push(inline.anchors[i]);
    }
  }
  if (inline.spans.length > 0) {
    state.builder.addBlock(chapter, kind, inline.spans, level, '', '', anchors);
  }
  if (inline.images.length > 0 && node.local() === 'p') {
    for (let i = 0; i < inline.images.length; i++) {
      state.builder.addImage(chapter, inline.images[i], inline.images[i].alt);
    }
  }
}

function fb2AddBlockElement(state: Fb2ContextState, chapter: number, element: XmlNode, depth: number): void {
  const tag = element.local();
  if (tag === 'p' || tag === 'text-author') {
    fb2AddParagraph(state, chapter, element, BlockKind.PARAGRAPH, 0);
    return;
  }
  if (tag === 'subtitle') {
    fb2AddParagraph(state, chapter, element, BlockKind.HEADING, Math.min(6, depth + 1));
    return;
  }
  if (tag === 'empty-line') {
    return;
  }
  if (tag === 'image') {
    const ref = element.attr('href').length > 0 ? element.attr('href') : element.attr('l:href');
    const asset = state.imageMap.get(fb2ImageAnchor(ref));
    if (asset !== undefined) {
      state.builder.addImage(chapter, asset, element.attr('alt'), element.attr('id').length > 0 ?
        [element.attr('id')] : []);
    }
    return;
  }
  if (tag === 'poem' || tag === 'cite' || tag === 'epigraph') {
    const paragraphs = element.descendants('p');
    if (paragraphs.length === 0) {
      const verses = element.descendants('v');
      for (let i = 0; i < verses.length; i++) {
        fb2AddParagraph(state, chapter, verses[i], BlockKind.QUOTE, 0);
      }
    } else {
      for (let i = 0; i < paragraphs.length; i++) {
        fb2AddParagraph(state, chapter, paragraphs[i], BlockKind.QUOTE, 0);
      }
    }
    return;
  }
  if (tag === 'table') {
    const rows = element.descendants('tr');
    for (let i = 0; i < rows.length; i++) {
      const cells = rows[i].children;
      const cellTexts: string[] = [];
      for (let c = 0; c < cells.length; c++) {
        if (!cells[c].isText() && (cells[c].local() === 'td' || cells[c].local() === 'th')) {
          cellTexts.push(normalizeInlineSpace(cells[c].textContent()));
        }
      }
      if (cellTexts.length > 0) {
        state.builder.addParagraph(chapter, cellTexts.join('  |  '), BlockKind.PARAGRAPH, 0);
      }
    }
    return;
  }
  const inline = readFb2Inline(element, state.imageMap);
  if (inline.spans.length > 0) {
    state.builder.addBlock(chapter, BlockKind.PARAGRAPH, inline.spans, 0);
  }
}

function extractFb2Notes(state: Fb2ContextState, notesSections: XmlNode[]): void {
  for (let i = 0; i < notesSections.length; i++) {
    const section = notesSections[i];
    const id = section.attr('id').trim();
    if (id.length === 0) {
      continue;
    }
    const titleNode = section.first('title');
    const titleText = fb2TitleText(titleNode);
    const paragraphs = fb2NoteParagraphs(section);
    const body = paragraphs.join('\n').trim();
    if (body.length === 0) {
      continue;
    }
    const citation = titleText.length > 0 ? titleText : id;
    state.builder.addNote({
      id: id,
      title: `注释 ${citation}`,
      source: 'FB2 注释',
      body: body,
      citation: citation,
      chapterIndex: -1,
      blockIndex: -1
    });
    state.noteIds.add(id);
    // Nested notes sections in some FB2 files.
    const nested = section.all('section');
    if (nested.length > 0) {
      extractFb2Notes(state, nested);
    }
  }
}

function processFb2Section(state: Fb2ContextState, section: XmlNode, depth: number, sectionOrdinal: number[]): number {
  const titleNode = section.first('title');
  let title = fb2TitleText(titleNode);
  if (title.length === 0) {
    title = `第 ${sectionOrdinal[0] + 1} 节`;
  }
  sectionOrdinal[0]++;
  const chapterIndex = state.builder.addChapter(title, depth);
  const sectionId = section.attr('id').trim();
  if (titleNode !== undefined) {
    const spans: InlineSpan[] = [textSpan(title)];
    state.builder.addBlock(chapterIndex, BlockKind.HEADING, spans, depth, '', '',
      sectionId.length > 0 ? [sectionId] : []);
  } else if (sectionId.length > 0) {
    state.builder.addBlock(chapterIndex, BlockKind.HEADING, [textSpan(title)], depth, '', '', [sectionId]);
  }
  const nestedSections: XmlNode[] = [];
  for (let i = 0; i < section.children.length; i++) {
    const child = section.children[i];
    if (child.isText()) {
      continue;
    }
    const tag = child.local();
    if (tag === 'title') {
      continue;
    }
    if (tag === 'section') {
      nestedSections.push(child);
      continue;
    }
    fb2AddBlockElement(state, chapterIndex, child, depth);
  }
  for (let i = 0; i < nestedSections.length; i++) {
    processFb2Section(state, nestedSections[i], depth + 1, sectionOrdinal);
  }
  return chapterIndex;
}

export function buildFb2Document(rawText: string, context: ParserContext, format: BookFormat): PlainDocument {
  let xml: XmlNode;
  try {
    xml = parseXml(normalizeNewlinesToLf(rawText));
  } catch (error) {
    throw new CorruptFileError(`FB2 XML 解析失败：${String(error)}`);
  }
  const root = firstElement(xml);
  if (root === undefined || root.local() !== 'fictionbook') {
    throw new CorruptFileError('FB2 缺少 FictionBook 根元素');
  }
  const builder = new ParsedDocumentBuilder();
  const imageMap = decodeFb2Binaries(root, builder, context);
  const state: Fb2ContextState = {
    builder: builder,
    context: context,
    imageMap: imageMap,
    noteIds: new Set<string>()
  };
  const bodies = root.all('body');
  const noteBodies: XmlNode[] = [];
  const mainBodies: XmlNode[] = [];
  for (let i = 0; i < bodies.length; i++) {
    const name = bodies[i].attr('name').toLowerCase();
    if (name.indexOf('note') >= 0 || name.indexOf('comment') >= 0) {
      noteBodies.push(bodies[i]);
    } else {
      mainBodies.push(bodies[i]);
    }
  }
  for (let i = 0; i < noteBodies.length; i++) {
    extractFb2Notes(state, noteBodies[i].all('section'));
  }
  const ordinal: number[] = [0];
  for (let b = 0; b < mainBodies.length; b++) {
    const body = mainBodies[b];
    const sections = body.all('section');
    if (sections.length === 0) {
      const titleNode = body.first('title');
      const title = fb2TitleText(titleNode);
      const chapter = builder.addChapter(title.length > 0 ? title : `正文${b > 0 ? ' ' + (b + 1) : ''}`, 1);
      builder.addHeading(chapter, title.length > 0 ? title : '正文', 1);
      for (let c = 0; c < body.children.length; c++) {
        const child = body.children[c];
        if (!child.isText() && child.local() !== 'title') {
          fb2AddBlockElement(state, chapter, child, 1);
        }
      }
    } else {
      for (let s = 0; s < sections.length; s++) {
        processFb2Section(state, sections[s], 1, ordinal);
      }
    }
  }
  if (builder.chapters.length === 0) {
    throw new CorruptFileError('FB2 没有可读的正文 section');
  }
  builder.setTocFromChapters();
  const metadata: BookMetadata = makeEmptyMetadata(format, context.bookTitle);
  const description = root.first('description');
  const titleInfo = description !== undefined ? description.first('title-info') : undefined;
  if (titleInfo !== undefined) {
    const titleNode = titleInfo.first('book-title');
    if (titleNode !== undefined) {
      const title = fb2Text(titleNode);
      if (title.length > 0) {
        metadata.title = title;
      }
    }
    const authors = titleInfo.all('author');
    const authorParts: string[] = [];
    for (let i = 0; i < authors.length; i++) {
      const name = fb2AuthorText(authors[i]);
      if (name.length > 0 && authorParts.indexOf(name) < 0) {
        authorParts.push(name);
      }
    }
    metadata.author = authorParts.join(' / ');
    const langNode = titleInfo.first('lang');
    if (langNode !== undefined) {
      metadata.language = fb2Text(langNode);
    }
    const annotation = titleInfo.first('annotation');
    if (annotation !== undefined) {
      metadata.description = simplifyFb2Annotation(annotation);
    }
    const coverpage = titleInfo.first('coverpage');
    if (coverpage !== undefined) {
      const coverImage = coverpage.first('image');
      if (coverImage !== undefined) {
        let ref = coverImage.attr('href');
        if (ref.length === 0) {
          ref = coverImage.attr('l:href');
        }
        const asset = imageMap.get(fb2ImageAnchor(ref));
        if (asset !== undefined) {
          metadata.coverPath = asset.path;
        }
      }
    }
  }
  const publishInfo = description !== undefined ? description.first('publish-info') : undefined;
  if (publishInfo !== undefined) {
    const publisher = publishInfo.first('publisher');
    if (publisher !== undefined) {
      metadata.publisher = fb2Text(publisher);
    }
    const isbn = publishInfo.first('isbn');
    if (isbn !== undefined) {
      metadata.identifier = fb2Text(isbn);
    }
  }
  return builder.build(metadata);
}

function simplifyFb2Annotation(annotation: XmlNode): string {
  const parts: string[] = [];
  const nodes = annotation.descendants('p');
  if (nodes.length > 0) {
    for (let i = 0; i < nodes.length; i++) {
      const text = normalizeInlineSpace(nodes[i].textContent());
      if (text.length > 0) {
        parts.push(text);
      }
    }
    return parts.join('\n');
  }
  return normalizeInlineSpace(annotation.textContent());
}
