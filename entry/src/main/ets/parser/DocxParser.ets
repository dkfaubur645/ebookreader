import { BaseParser, ParserContext } from './FormatParser';
import {
  ParsedDocumentBuilder,
  linkSpan,
  makeEmptyMetadata,
  noteSpan,
  plainBlockText,
  textSpan
} from './DocumentBuilder';
import { tidyInlineSpans } from './HtmlExtractor';
import { XmlNode, parseXml, firstElement } from './XmlDom';
import { archiveDirName, normalizeArchivePath, resolveArchiveHref } from './EpubParser';
import { mimeFromExtension } from './ResourceHelper';
import {
  BlockKind,
  BookFormat,
  BookMetadata,
  DiagnosticLevel,
  ImageAsset,
  InlineKind,
  InlineSpan,
  NoteItem,
  PlainBlock,
  PlainDocument
} from '../model/Models';
import { CorruptFileError } from '../common/Errors';
import { MAX_ARCHIVE_INPUT_BYTES, MAX_TEXT_FILE_BYTES } from '../common/Constants';
import {
  fileBaseName,
  fileExtension,
  normalizeInlineSpace,
  normalizeNewlinesToLf,
  stripExtension
} from '../common/Util';
import { EncodingCodec } from '../encoding/EncodingCodec';
import { EncodingName } from '../encoding/EncodingTypes';
import { ArchiveService } from '../services/ArchiveService';
import {
  fileSize,
  listFilesRecursive,
  pathExists,
  readBytes,
  removePathRecursive
} from '../services/FileService';

interface DocxRelationship {
  id: string;
  target: string;
  external: boolean;
}

interface DocxInlineResult {
  spans: InlineSpan[];
  images: ImageAsset[];
  anchors: string[];
}

interface DocxFootnoteState {
  notesById: Map<string, string>;
}

function readArchiveXml(extractRoot: string, relativePath: string): XmlNode | undefined {
  const path = `${extractRoot}/${normalizeArchivePath(relativePath)}`;
  if (!pathExists(path)) {
    return undefined;
  }
  try {
    const text = EncodingCodec.get().decodeWithInfo(readBytes(path, MAX_TEXT_FILE_BYTES),
      EncodingName.AUTO).text;
    return parseXml(text);
  } catch (error) {
    return undefined;
  }
}

function parseRelationships(root: XmlNode, baseDir: string): Map<string, DocxRelationship> {
  const result = new Map<string, DocxRelationship>();
  const nodes = root.descendants('Relationship');
  for (let i = 0; i < nodes.length; i++) {
    const id = nodes[i].attr('Id');
    if (id.length === 0) {
      continue;
    }
    const target = nodes[i].attr('Target');
    const external = nodes[i].attr('TargetMode').toLowerCase() === 'external' ||
      /^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(target);
    let resolved = target;
    if (!external) {
      resolved = normalizeArchivePath(resolveArchiveHref(baseDir, target));
    }
    result.set(id, { id: id, target: resolved, external: external });
  }
  return result;
}

function parseDocxStyles(styles: XmlNode | undefined): Map<string, number> {
  const result = new Map<string, number>();
  if (styles === undefined) {
    return result;
  }
  const entries = styles.descendants('style');
  for (let i = 0; i < entries.length; i++) {
    const styleId = entries[i].attr('styleId');
    if (styleId.length === 0) {
      continue;
    }
    let level = 0;
    const nameNode = entries[i].first('name');
    const name = nameNode !== undefined ? nameNode.attr('val').toLowerCase() : '';
    const idLower = styleId.toLowerCase();
    const nameMatch = name.match(/(?:heading|标题)\s*([1-9])/);
    const idMatch = idLower.match(/^(?:heading|标题)?\s*([1-9])$/);
    if (nameMatch !== null) {
      level = parseInt(nameMatch[1], 10);
    } else if (idMatch !== null && (idLower.indexOf('heading') >= 0 || idLower.indexOf('标题') >= 0 ||
      /^[1-6]$/.test(idLower))) {
      level = parseInt(idMatch[1], 10);
    }
    const outlineNodes = entries[i].descendants('outlineLvl');
    if (outlineNodes.length > 0) {
      const outlineValue = parseInt(outlineNodes[0].attr('val'), 10);
      if (!isNaN(outlineValue) && outlineValue >= 0 && outlineValue <= 5) {
        level = outlineValue + 1;
      }
    }
    if (level > 0) {
      result.set(styleId, Math.min(6, level));
    }
  }
  return result;
}

function docxPushText(spans: InlineSpan[], text: string, href: string): void {
  if (text.length === 0) {
    return;
  }
  if (href.length > 0) {
    if (spans.length > 0 && spans[spans.length - 1].kind === InlineKind.LINK &&
      spans[spans.length - 1].href === href) {
      spans[spans.length - 1].text += text;
      return;
    }
    spans.push(linkSpan(text, href, false));
    return;
  }
  if (spans.length > 0 && spans[spans.length - 1].kind === InlineKind.TEXT) {
    spans[spans.length - 1].text += text;
  } else {
    spans.push(textSpan(text));
  }
}

interface DocxInlineContext {
  builder: ParsedDocumentBuilder;
  extractRoot: string;
  relationships: Map<string, DocxRelationship>;
  footnotes: DocxFootnoteState;
}

function docxImageFromRel(context: DocxInlineContext, relId: string, alt: string): ImageAsset | undefined {
  if (relId.length === 0) {
    return undefined;
  }
  const rel = context.relationships.get(relId);
  if (rel === undefined || rel.external) {
    return undefined;
  }
  const originalHref = `docx:${relId}`;
  for (let i = 0; i < context.builder.images.length; i++) {
    if (context.builder.images[i].originalHref === originalHref) {
      return context.builder.images[i];
    }
  }
  const diskPath = `${context.extractRoot}/${rel.target}`;
  if (!pathExists(diskPath)) {
    return undefined;
  }
  const ext = fileExtension(diskPath);
  const asset: ImageAsset = {
    id: `img_${context.builder.images.length}`,
    fileName: fileBaseName(diskPath),
    originalHref: originalHref,
    path: diskPath,
    mimeType: mimeFromExtension(ext),
    alt: alt,
    width: 0,
    height: 0
  };
  context.builder.ensureImage(asset);
  return asset;
}

function collectDocxImages(node: XmlNode, context: DocxInlineContext, images: ImageAsset[],
  seenRelIds: Set<string>): void {
  const blips = node.descendants('blip');
  const imageDatas = node.descendants('imagedata');
  const altNodes = node.descendants('docPr');
  const alt = altNodes.length > 0 ? altNodes[0].attr('descr') : '';
  for (let i = 0; i < blips.length; i++) {
    const relId = blips[i].attr('embed').length > 0 ? blips[i].attr('embed') : blips[i].attr('link');
    if (relId.length > 0 && !seenRelIds.has(relId)) {
      const asset = docxImageFromRel(context, relId, alt);
      if (asset !== undefined) {
        images.push(asset);
        seenRelIds.add(relId);
      }
    }
  }
  for (let i = 0; i < imageDatas.length; i++) {
    const relId = imageDatas[i].attr('id');
    if (relId.length > 0 && !seenRelIds.has(relId)) {
      const asset = docxImageFromRel(context, relId, alt);
      if (asset !== undefined) {
        images.push(asset);
        seenRelIds.add(relId);
      }
    }
  }
}

const DOCX_SKIP_INLINE: string[] = [
  'instrtext', 'deltext', 'del', 'movefrom', 'pPr', 'rPr', 'proofErr', 'commentRangeStart',
  'commentRangeEnd', 'commentReference', 'fallback', 'txbxContent'
];

function collectDocxInline(node: XmlNode, spans: InlineSpan[], images: ImageAsset[], anchors: string[],
  href: string, context: DocxInlineContext, seenRelIds: Set<string>): void {
  if (node.isText()) {
    docxPushText(spans, node.textValue, href);
    return;
  }
  const tag = node.local();
  if (DOCX_SKIP_INLINE.indexOf(tag) >= 0) {
    return;
  }
  if (tag === 't') {
    docxPushText(spans, node.textContent(), href);
    return;
  }
  if (tag === 'tab') {
    docxPushText(spans, '\t', href);
    return;
  }
  if (tag === 'br' || tag === 'cr') {
    docxPushText(spans, '\n', href);
    return;
  }
  if (tag === 'bookmarkstart') {
    const name = node.attr('name');
    if (name.length > 0 && !name.startsWith('_')) {
      anchors.push(name);
    }
    return;
  }
  if (tag === 'footnotereference' || tag === 'endnotereference') {
    const id = node.attr('id');
    let noteId = context.footnotes.notesById.get(id);
    if (noteId === undefined) {
      noteId = `docx_${tag}_${id}`;
    }
    spans.push(noteSpan(id.length > 0 ? id : '注', noteId));
    return;
  }
  if (tag === 'drawing' || tag === 'pict' || tag === 'object') {
    collectDocxImages(node, context, images, seenRelIds);
    return;
  }
  if (tag === 'hyperlink') {
    const anchor = node.attr('anchor');
    const relId = node.attr('id');
    let linkHref = '';
    if (anchor.length > 0) {
      linkHref = `#${anchor}`;
    } else if (relId.length > 0) {
      const rel = context.relationships.get(relId);
      if (rel !== undefined) {
        linkHref = rel.external ? rel.target : rel.target;
      }
    }
    for (let i = 0; i < node.children.length; i++) {
      collectDocxInline(node.children[i], spans, images, anchors, linkHref, context, seenRelIds);
    }
    return;
  }
  for (let i = 0; i < node.children.length; i++) {
    collectDocxInline(node.children[i], spans, images, anchors, href, context, seenRelIds);
  }
}

function loadDocxFootnotes(extractRoot: string, relationships: Map<string, DocxRelationship>,
  builder: ParsedDocumentBuilder): DocxFootnoteState {
  const state: DocxFootnoteState = { notesById: new Map<string, string>() };
  const fileNames = ['word/footnotes.xml', 'word/endnotes.xml'];
  for (let f = 0; f < fileNames.length; f++) {
    const document = readArchiveXml(extractRoot, fileNames[f]);
    if (document === undefined) {
      continue;
    }
    const root = firstElement(document);
    if (root === undefined) {
      continue;
    }
    const tagName = f === 0 ? 'footnote' : 'endnote';
    const notes = root.descendants(tagName);
    for (let i = 0; i < notes.length; i++) {
      const id = notes[i].attr('id');
      if (id.length === 0 || id === '-1' || id === '0') {
        continue;
      }
      const paragraphs = notes[i].descendants('p');
      const lines: string[] = [];
      for (let p = 0; p < paragraphs.length; p++) {
        let text = '';
        const texts = paragraphs[p].descendants('t');
        for (let t = 0; t < texts.length; t++) {
          text += texts[t].textContent();
        }
        const trimmed = normalizeInlineSpace(text);
        if (trimmed.length > 0) {
          lines.push(trimmed);
        }
      }
      const body = lines.join('\n').trim();
      if (body.length === 0) {
        continue;
      }
      const noteId = `docx_${tagName}_${id}`;
      builder.addNote({
        id: noteId,
        title: `注释 ${id}`,
        source: f === 0 ? 'DOCX 脚注' : 'DOCX 尾注',
        body: body,
        citation: id,
        chapterIndex: -1,
        blockIndex: -1
      });
      state.notesById.set(id, noteId);
    }
  }
  return state;
}

function docxParagraphLevel(paragraph: XmlNode, styles: Map<string, number>): number {
  const styleNodes = paragraph.descendants('pStyle');
  if (styleNodes.length > 0) {
    const styleId = styleNodes[0].attr('val');
    const level = styles.get(styleId);
    if (level !== undefined) {
      return level;
    }
  }
  const outlineNodes = paragraph.descendants('outlineLvl');
  if (outlineNodes.length > 0) {
    const value = parseInt(outlineNodes[0].attr('val'), 10);
    if (!isNaN(value) && value >= 0 && value <= 5) {
      return value + 1;
    }
  }
  return 0;
}

interface DocxBuildState {
  builder: ParsedDocumentBuilder;
  inline: DocxInlineContext;
  styles: Map<string, number>;
  currentChapter: number;
}

function docxEnsureChapter(state: DocxBuildState): number {
  if (state.currentChapter < 0 || state.currentChapter >= state.builder.chapters.length) {
    state.currentChapter = state.builder.addChapter('开篇', 1);
    state.builder.addHeading(state.currentChapter, '开篇', 1);
  }
  return state.currentChapter;
}

function addDocxParagraph(state: DocxBuildState, paragraph: XmlNode): void {
  const spans: InlineSpan[] = [];
  const images: ImageAsset[] = [];
  const anchors: string[] = [];
  const seenRelIds = new Set<string>();
  for (let i = 0; i < paragraph.children.length; i++) {
    collectDocxInline(paragraph.children[i], spans, images, anchors, '', state.inline, seenRelIds);
  }
  const tidy = tidyInlineSpans(spans);
  const level = docxParagraphLevel(paragraph, state.styles);
  if (level > 0) {
    const title = tidy.map((span: InlineSpan): string => span.text).join('').replace(/\s+/g, ' ').trim();
    const chapter = state.builder.addChapter(title.length > 0 ? title : '未命名章节', level);
    state.currentChapter = chapter;
    state.builder.addBlock(chapter, BlockKind.HEADING, tidy.length > 0 ? tidy : [textSpan(title)],
      level, '', '', anchors);
    for (let i = 0; i < images.length; i++) {
      state.builder.addImage(chapter, images[i], images[i].alt);
    }
    return;
  }
  if (tidy.length > 0) {
    const chapter = docxEnsureChapter(state);
    state.builder.addBlock(chapter, BlockKind.PARAGRAPH, tidy, 0, '', '', anchors);
    for (let i = 0; i < images.length; i++) {
      state.builder.addImage(chapter, images[i], images[i].alt);
    }
  } else if (images.length > 0) {
    const chapter = docxEnsureChapter(state);
    for (let i = 0; i < images.length; i++) {
      state.builder.addImage(chapter, images[i], images[i].alt);
    }
  }
}

function processDocxBlock(state: DocxBuildState, element: XmlNode, depth: number): void {
  const tag = element.local();
  if (tag === 'p') {
    addDocxParagraph(state, element);
    return;
  }
  if (tag === 'tbl') {
    const rows = element.all('tr');
    for (let r = 0; r < rows.length; r++) {
      const cells = rows[r].all('tc');
      for (let c = 0; c < cells.length; c++) {
        const children = cells[c].children;
        for (let k = 0; k < children.length; k++) {
          if (!children[k].isText()) {
            processDocxBlock(state, children[k], depth + 1);
          }
        }
      }
    }
    return;
  }
  if (depth > 20) {
    return;
  }
  for (let i = 0; i < element.children.length; i++) {
    if (!element.children[i].isText()) {
      processDocxBlock(state, element.children[i], depth + 1);
    }
  }
}

function readCoreMetadata(extractRoot: string): BookMetadata {
  const metadata = makeEmptyMetadata(BookFormat.DOCX, '');
  const core = readArchiveXml(extractRoot, 'docProps/core.xml');
  if (core === undefined) {
    return metadata;
  }
  const title = core.firstDescendant('title');
  if (title !== undefined) {
    metadata.title = normalizeInlineSpace(title.textContent());
  }
  const creator = core.firstDescendant('creator');
  if (creator !== undefined) {
    metadata.author = normalizeInlineSpace(creator.textContent());
  }
  const language = core.firstDescendant('language');
  if (language !== undefined) {
    metadata.language = normalizeInlineSpace(language.textContent());
  }
  const description = core.firstDescendant('description');
  if (description !== undefined) {
    metadata.description = normalizeInlineSpace(description.textContent());
  }
  return metadata;
}

export class DocxParser extends BaseParser {
  readonly format: BookFormat = BookFormat.DOCX;
  readonly extensions: string[] = ['docx'];

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    if (fileSize(context.filePath) > MAX_ARCHIVE_INPUT_BYTES) {
      throw new CorruptFileError('DOCX 文件超过安全大小上限');
    }
    const extractRoot = `${context.cacheDir}/extracted`;
    if (!pathExists(`${extractRoot}/word/document.xml`)) {
      removePathRecursive(extractRoot);
      await ArchiveService.get().extractTo(context.filePath, extractRoot, context.cancel);
    }
    if (!pathExists(`${extractRoot}/word/document.xml`)) {
      throw new CorruptFileError('DOCX 缺少 word/document.xml');
    }
    const relationshipsRoot = readArchiveXml(extractRoot, 'word/_rels/document.xml.rels');
    const relationships = relationshipsRoot !== undefined ?
      parseRelationships(relationshipsRoot, 'word') : new Map<string, DocxRelationship>();
    const stylesRoot = readArchiveXml(extractRoot, 'word/styles.xml');
    const styles = parseDocxStyles(stylesRoot);
    let documentXml: XmlNode;
    try {
      const text = EncodingCodec.get().decodeWithInfo(readBytes(`${extractRoot}/word/document.xml`,
        MAX_TEXT_FILE_BYTES), EncodingName.AUTO).text;
      documentXml = parseXml(text);
    } catch (error) {
      throw new CorruptFileError('DOCX document.xml 无法解析');
    }
    const root = firstElement(documentXml);
    const body = root !== undefined ? root.first('body') : undefined;
    if (root === undefined || body === undefined) {
      throw new CorruptFileError('DOCX 缺少 document body');
    }
    const builder = new ParsedDocumentBuilder();
    const footnotes = loadDocxFootnotes(extractRoot, relationships, builder);
    const inlineContext: DocxInlineContext = {
      builder: builder,
      extractRoot: extractRoot,
      relationships: relationships,
      footnotes: footnotes
    };
    const state: DocxBuildState = {
      builder: builder,
      inline: inlineContext,
      styles: styles,
      currentChapter: -1
    };
    for (let i = 0; i < body.children.length; i++) {
      if (!body.children[i].isText()) {
        processDocxBlock(state, body.children[i], 0);
      }
    }
    if (builder.chapters.length === 0) {
      throw new CorruptFileError('DOCX 未提取到可读正文');
    }
    builder.setTocFromChapters();
    const metadata = readCoreMetadata(extractRoot);
    metadata.format = BookFormat.DOCX;
    if (metadata.title.length === 0) {
      metadata.title = context.bookTitle;
    }
    metadata.coverPath = builder.images.length > 0 ? builder.images[0].path : '';
    builder.addDiagnostic(DiagnosticLevel.INFO, 'DOCX_BASIC_SUPPORT',
      'DOCX 采用 ZIP + XML 基础提取；复杂样式、文本框、批注与修订不保证。');
    return builder.build(metadata);
  }
}
