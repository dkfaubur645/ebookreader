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
import { normalizeArchivePath, resolveArchiveHref } from './EpubParser';
import { mimeFromExtension } from './ResourceHelper';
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
import { MAX_ARCHIVE_INPUT_BYTES, MAX_TEXT_FILE_BYTES } from '../common/Constants';
import { fileBaseName, fileExtension, normalizeInlineSpace } from '../common/Util';
import { EncodingCodec } from '../encoding/EncodingCodec';
import { EncodingName } from '../encoding/EncodingTypes';
import { ArchiveService } from '../services/ArchiveService';
import {
  fileSize,
  pathExists,
  readBytes,
  removePathRecursive
} from '../services/FileService';

interface OdtNoteState {
  noteIdByAnchor: Map<string, string>;
  citations: Map<string, string>;
}

interface OdtBuildState {
  builder: ParsedDocumentBuilder;
  context: ParserContext;
  extractRoot: string;
  notes: OdtNoteState;
  currentChapter: number;
}

function readOdtXml(extractRoot: string, relativePath: string): XmlNode | undefined {
  const path = `${extractRoot}/${relativePath}`;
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

function odtFirstText(root: XmlNode, localName: string): string {
  const nodes = root.descendants(localName);
  if (nodes.length === 0) {
    return '';
  }
  return normalizeInlineSpace(nodes[0].textContent());
}

function isOdtHeading(tag: string): boolean {
  return tag === 'h';
}

interface OdtInlineResult {
  spans: InlineSpan[];
  images: ImageAsset[];
  anchors: string[];
}

function odtPushText(spans: InlineSpan[], text: string, href: string): void {
  if (text.length === 0) {
    return;
  }
  if (href.length > 0) {
    if (spans.length > 0 && spans[spans.length - 1].kind === InlineKind.LINK &&
      spans[spans.length - 1].href === href) {
      spans[spans.length - 1].text += text;
    } else {
      spans.push(linkSpan(text, href, false));
    }
    return;
  }
  if (spans.length > 0 && spans[spans.length - 1].kind === InlineKind.TEXT) {
    spans[spans.length - 1].text += text;
  } else {
    spans.push(textSpan(text));
  }
}

function odtImageFromHref(state: OdtBuildState, href: string, alt: string): ImageAsset | undefined {
  const trimmed = href.trim();
  const scheme = /^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(trimmed);
  if (trimmed.length === 0 || scheme) {
    return undefined;
  }
  const relative = normalizeArchivePath(trimmed);
  if (relative.length === 0) {
    return undefined;
  }
  for (let i = 0; i < state.builder.images.length; i++) {
    if (state.builder.images[i].originalHref === `odt:${trimmed}`) {
      return state.builder.images[i];
    }
  }
  const diskPath = `${state.extractRoot}/${relative}`;
  if (!pathExists(diskPath)) {
    return undefined;
  }
  const ext = fileExtension(diskPath);
  const asset: ImageAsset = {
    id: `img_${state.builder.images.length}`,
    fileName: fileBaseName(diskPath),
    originalHref: `odt:${trimmed}`,
    path: diskPath,
    mimeType: mimeFromExtension(ext),
    alt: alt,
    width: 0,
    height: 0
  };
  state.builder.ensureImage(asset);
  return asset;
}

function collectOdtImages(node: XmlNode, state: OdtBuildState, images: ImageAsset[], alt: string): void {
  const imageNodes = node.descendants('image');
  for (let i = 0; i < imageNodes.length; i++) {
    const href = imageNodes[i].attr('href');
    if (href.length > 0) {
      const asset = odtImageFromHref(state, href, alt);
      if (asset !== undefined && images.indexOf(asset) < 0) {
        images.push(asset);
      }
    }
  }
}

function collectOdtInline(node: XmlNode, spans: InlineSpan[], images: ImageAsset[], anchors: string[],
  href: string, state: OdtBuildState): void {
  if (node.isText()) {
    odtPushText(spans, node.textValue, href);
    return;
  }
  const tag = node.local();
  if (tag === 'annotation' || tag === 'annotation-end' || tag === 'tracked-changes') {
    return;
  }
  if (tag === 'line-break') {
    odtPushText(spans, '\n', href);
    return;
  }
  if (tag === 'tab') {
    odtPushText(spans, '\t', href);
    return;
  }
  if (tag === 's') {
    const count = parseInt(node.attr('c'), 10);
    const amount = isNaN(count) || count < 1 ? 1 : Math.min(20, count);
    odtPushText(spans, ' '.repeat(amount), href);
    return;
  }
  if (tag === 'bookmark' || tag === 'bookmark-start') {
    const name = node.attr('name');
    if (name.length > 0 && anchors.indexOf(name) < 0) {
      anchors.push(name);
    }
    return;
  }
  if (tag === 'note') {
    const rawId = node.attr('id');
    const noteId = state.notes.noteIdByAnchor.get(rawId);
    if (noteId !== undefined) {
      let citation = state.notes.citations.get(rawId) ?? rawId;
      if (citation.length === 0) {
        citation = rawId;
      }
      spans.push(noteSpan(citation, noteId));
    }
    return;
  }
  if (tag === 'note-ref') {
    const rawId = node.attr('ref-name');
    const noteId = state.notes.noteIdByAnchor.get(rawId);
    if (noteId !== undefined) {
      const citation = normalizeInlineSpace(node.textContent());
      spans.push(noteSpan(citation.length > 0 ? citation : rawId, noteId));
    } else {
      odtPushText(spans, node.textContent(), href);
    }
    return;
  }
  if (tag === 'frame') {
    collectOdtImages(node, state, images, node.attr('name'));
    return;
  }
  if (tag === 'image') {
    const asset = odtImageFromHref(state, node.attr('href'), '');
    if (asset !== undefined && images.indexOf(asset) < 0) {
      images.push(asset);
    }
    return;
  }
  if (tag === 'a') {
    const linkHref = node.attr('href').length > 0 ? node.attr('href') : node.attr('xlink:href');
    for (let i = 0; i < node.children.length; i++) {
      collectOdtInline(node.children[i], spans, images, anchors, linkHref, state);
    }
    return;
  }
  for (let i = 0; i < node.children.length; i++) {
    collectOdtInline(node.children[i], spans, images, anchors, href, state);
  }
}

function readOdtInline(node: XmlNode, state: OdtBuildState, includeSelf: boolean = false): OdtInlineResult {
  const spans: InlineSpan[] = [];
  const images: ImageAsset[] = [];
  const anchors: string[] = [];
  if (includeSelf) {
    collectOdtInline(node, spans, images, anchors, '', state);
  } else {
    for (let i = 0; i < node.children.length; i++) {
      collectOdtInline(node.children[i], spans, images, anchors, '', state);
    }
  }
  return { spans: tidyInlineSpans(spans), images: images, anchors: anchors };
}

function loadOdtNotes(content: XmlNode, builder: ParsedDocumentBuilder): OdtNoteState {
  const state: OdtNoteState = {
    noteIdByAnchor: new Map<string, string>(),
    citations: new Map<string, string>()
  };
  const notes = content.descendants('note');
  for (let i = 0; i < notes.length; i++) {
    const rawId = notes[i].attr('id');
    if (rawId.length === 0) {
      continue;
    }
    const citationNode = notes[i].descendants('note-citation');
    const citation = citationNode.length > 0 ? normalizeInlineSpace(citationNode[0].textContent()) :
      rawId;
    const bodyNode = notes[i].firstDescendant('note-body');
    let body = '';
    if (bodyNode !== undefined) {
      const paragraphs = bodyNode.descendants('p');
      const parts: string[] = [];
      for (let p = 0; p < paragraphs.length; p++) {
        const text = normalizeInlineSpace(paragraphs[p].textContent());
        if (text.length > 0) {
          parts.push(text);
        }
      }
      body = parts.join('\n').trim();
      if (body.length === 0) {
        body = normalizeInlineSpace(bodyNode.textContent());
      }
    }
    if (body.length === 0) {
      continue;
    }
    const noteId = `odt:${rawId}`;
    builder.addNote({
      id: noteId,
      title: `注释 ${citation}`,
      source: notes[i].attr('note-class').toLowerCase() === 'endnote' ? 'ODT 尾注' : 'ODT 脚注',
      body: body,
      citation: citation,
      chapterIndex: -1,
      blockIndex: -1
    });
    state.noteIdByAnchor.set(rawId, noteId);
    state.citations.set(rawId, citation);
  }
  return state;
}

function odtEnsureChapter(state: OdtBuildState): number {
  if (state.currentChapter < 0 || state.currentChapter >= state.builder.chapters.length) {
    state.currentChapter = state.builder.addChapter('开篇', 1);
    state.builder.addHeading(state.currentChapter, '开篇', 1);
  }
  return state.currentChapter;
}

function addOdtInlineBlock(state: OdtBuildState, element: XmlNode, blockKind: BlockKind,
  level: number = 0, forceHeadingChapter: boolean = false): void {
  const inline = readOdtInline(element, state, false);
  const text = inline.spans.map((span: InlineSpan): string => span.text).join('').replace(/\s+/g, ' ').trim();
  const anchors: string[] = [];
  if (element.attr('id').length > 0) {
    anchors.push(element.attr('id'));
  }
  for (let i = 0; i < inline.anchors.length; i++) {
    if (anchors.indexOf(inline.anchors[i]) < 0) {
      anchors.push(inline.anchors[i]);
    }
  }
  if (forceHeadingChapter) {
    const chapter = state.builder.addChapter(text.length > 0 ? text : '未命名章节', level);
    state.currentChapter = chapter;
    state.builder.addBlock(chapter, BlockKind.HEADING, inline.spans.length > 0 ? inline.spans :
      [textSpan(text)], level, '', '', anchors);
    for (let i = 0; i < inline.images.length; i++) {
      state.builder.addImage(chapter, inline.images[i], inline.images[i].alt);
    }
    return;
  }
  if (inline.spans.length > 0) {
    const chapter = odtEnsureChapter(state);
    state.builder.addBlock(chapter, blockKind, inline.spans, level, '', '', anchors);
    for (let i = 0; i < inline.images.length; i++) {
      state.builder.addImage(chapter, inline.images[i], inline.images[i].alt);
    }
  } else if (inline.images.length > 0) {
    const chapter = odtEnsureChapter(state);
    for (let i = 0; i < inline.images.length; i++) {
      state.builder.addImage(chapter, inline.images[i], inline.images[i].alt);
    }
  }
}

function processOdtContainer(state: OdtBuildState, container: XmlNode, depth: number): void {
  if (depth > 30) {
    return;
  }
  for (let i = 0; i < container.children.length; i++) {
    const child = container.children[i];
    if (child.isText()) {
      continue;
    }
    const tag = child.local();
    if (isOdtHeading(tag)) {
      const level = Math.max(1, Math.min(6, parseInt(child.attr('outline-level'), 10) || 1));
      addOdtInlineBlock(state, child, BlockKind.HEADING, level, true);
    } else if (tag === 'p') {
      addOdtInlineBlock(state, child, BlockKind.PARAGRAPH, 0, false);
    } else if (tag === 'list' || tag === 'list-item' || tag === 'list-header' ||
      tag === 'section' || tag === 'table' || tag === 'table-row' || tag === 'table-cell' ||
      tag === 'table-header-rows' || tag === 'table-rows' || tag === 'table-row-group' ||
      tag === 'table-columns' || tag === 'table-column' || tag === 'soft-page-break' ||
      tag === 'index-body' || tag === 'index-title') {
      if (tag === 'table-column' || tag === 'soft-page-break') {
        continue;
      }
      if (tag === 'list-item' || tag === 'list-header') {
        // List text is flattened to paragraph blocks; nested lists are handled
        // by recursion and never drop their paragraphs.
        processOdtContainer(state, child, depth + 1);
      } else if (tag === 'table-cell' || tag === 'table-row' || tag === 'table' ||
        tag === 'table-header-rows' || tag === 'table-rows' || tag === 'table-row-group' ||
        tag === 'section' || tag === 'list' || tag === 'index-body' || tag === 'index-title') {
        processOdtContainer(state, child, depth + 1);
      }
    } else if (tag === 'frame' || tag === 'image') {
      // A draw element placed directly at block level.
      const inline = readOdtInline(child, state, true);
      if (inline.images.length > 0) {
        const chapter = odtEnsureChapter(state);
        for (let k = 0; k < inline.images.length; k++) {
          state.builder.addImage(chapter, inline.images[k], inline.images[k].alt);
        }
      }
    } else if (child.children.length > 0) {
      processOdtContainer(state, child, depth + 1);
    }
  }
}

export class OdtParser extends BaseParser {
  readonly format: BookFormat = BookFormat.ODT;
  readonly extensions: string[] = ['odt'];

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    if (fileSize(context.filePath) > MAX_ARCHIVE_INPUT_BYTES) {
      throw new CorruptFileError('ODT 文件超过安全大小上限');
    }
    const extractRoot = `${context.cacheDir}/extracted`;
    if (!pathExists(`${extractRoot}/content.xml`)) {
      removePathRecursive(extractRoot);
      await ArchiveService.get().extractTo(context.filePath, extractRoot, context.cancel);
    }
    if (!pathExists(`${extractRoot}/content.xml`)) {
      throw new CorruptFileError('ODT 缺少 content.xml');
    }
    const content = readOdtXml(extractRoot, 'content.xml');
    if (content === undefined) {
      throw new CorruptFileError('ODT content.xml 无法解析');
    }
    const root = firstElement(content);
    const body = root !== undefined ? root.first('body') : undefined;
    const officeText = body !== undefined ? body.first('text') : undefined;
    if (officeText === undefined) {
      throw new CorruptFileError('ODT 缺少 office:text 正文');
    }
    const builder = new ParsedDocumentBuilder();
    const noteState = loadOdtNotes(content, builder);
    const state: OdtBuildState = {
      builder: builder,
      context: context,
      extractRoot: extractRoot,
      notes: noteState,
      currentChapter: -1
    };
    processOdtContainer(state, officeText, 0);
    if (builder.chapters.length === 0) {
      throw new CorruptFileError('ODT 未提取到可读正文');
    }
    builder.setTocFromChapters();
    const metadata: BookMetadata = makeEmptyMetadata(BookFormat.ODT, context.bookTitle);
    const metaDocument = readOdtXml(extractRoot, 'meta.xml');
    if (metaDocument !== undefined) {
      metadata.title = odtFirstText(metaDocument, 'title');
      metadata.author = odtFirstText(metaDocument, 'creator');
      if (metadata.author.length === 0) {
        metadata.author = odtFirstText(metaDocument, 'initial-creator');
      }
      metadata.language = odtFirstText(metaDocument, 'language');
      metadata.description = odtFirstText(metaDocument, 'description');
    }
    if (metadata.title.length === 0) {
      metadata.title = context.bookTitle;
    }
    metadata.coverPath = builder.images.length > 0 ? builder.images[0].path : '';
    builder.addDiagnostic(DiagnosticLevel.INFO, 'ODT_BASIC_SUPPORT',
      'ODT 采用 ZIP + XML 基础提取；复杂样式、域、批注和部分表格细节不保证。');
    return builder.build(metadata);
  }
}
