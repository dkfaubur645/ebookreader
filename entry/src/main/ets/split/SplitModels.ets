import { EncodingName } from '../encoding/EncodingTypes';
import {
  ConversionOptions,
  NewlineMode,
  NoteStyle,
  UnencodablePolicy,
  defaultNoteStyle
} from '../model/Options';
import { PlainBlock } from '../model/Models';

export enum SplitMode {
  CHAPTERS = 'chapters',
  FREE = 'free',
  MIXED = 'mixed'
}

export enum SplitNodeType {
  CHAPTER = 'chapter',
  FREE = 'free'
}

export enum SplitSide {
  BEFORE = 'before',
  AFTER = 'after'
}

export enum ConflictPolicy {
  APPEND = 'append',
  OVERWRITE = 'overwrite',
  SKIP = 'skip'
}

// Node fields required by the prompt are all persisted in SplitConfig.
// unitIndex is an execution cache: a boundary before units[unitIndex]; it is
// always snapped to a canonical block boundary.
export interface SplitNode {
  id: string;
  type: SplitNodeType;
  title: string;
  startOffset: number;
  endOffset: number;
  level: number;
  source: string;
  enabled: boolean;
  sortOrder: number;
  note: string;
  unitIndex: number;
  side: string;
}

export interface SplitConfig {
  bookId: string;
  nodes: SplitNode[];
  updatedAt: number;
}

export interface SplitUnit {
  unitIndex: number;
  chapterIndex: number;
  blockIndex: number;
  chapterTitle: string;
  startOffset: number;
  endOffset: number;
  textLength: number;
  block: PlainBlock;
}

export interface SplitDocumentModel {
  bookId: string;
  chapterTitles: string[];
  units: SplitUnit[];
  totalChars: number;
}

export interface SplitOptions {
  mode: SplitMode;
  includeMetadata: boolean;
  includeToc: boolean;
  includeNotes: boolean;
  noteStyle: NoteStyle;
  outputEncoding: EncodingName;
  includeBom: boolean;
  sourceEncoding: EncodingName;
  newline: NewlineMode;
  unencodablePolicy: UnencodablePolicy;
  chapterSeparator: string;
  keepChapterTitle: boolean;
  namingTemplate: string;
  conflictPolicy: ConflictPolicy;
  imagePlaceholders: boolean;
  blankLineCleanupMode: string;
  blankLineMaxConsecutive: number;
}

export function defaultSplitOptions(): SplitOptions {
  return {
    mode: SplitMode.MIXED,
    includeMetadata: false,
    includeToc: false,
    includeNotes: true,
    noteStyle: defaultNoteStyle(),
    outputEncoding: EncodingName.UTF8,
    includeBom: false,
    sourceEncoding: EncodingName.AUTO,
    newline: NewlineMode.LF,
    unencodablePolicy: UnencodablePolicy.REPLACE,
    chapterSeparator: '\n\n────────\n\n',
    keepChapterTitle: true,
    namingTemplate: '{title}_{index}_{node}',
    conflictPolicy: ConflictPolicy.APPEND,
    imagePlaceholders: true,
    blankLineCleanupMode: 'keep',
    blankLineMaxConsecutive: 1
  };
}

export function cloneSplitOptions(source: SplitOptions): SplitOptions {
  return {
    mode: source.mode,
    includeMetadata: source.includeMetadata,
    includeToc: source.includeToc,
    includeNotes: source.includeNotes,
    noteStyle: {
      kind: source.noteStyle.kind,
      openText: source.noteStyle.openText,
      closeText: source.noteStyle.closeText
    },
    outputEncoding: source.outputEncoding,
    includeBom: source.includeBom,
    sourceEncoding: source.sourceEncoding,
    newline: source.newline,
    unencodablePolicy: source.unencodablePolicy,
    chapterSeparator: source.chapterSeparator,
    keepChapterTitle: source.keepChapterTitle,
    namingTemplate: source.namingTemplate,
    conflictPolicy: source.conflictPolicy,
    imagePlaceholders: source.imagePlaceholders,
    blankLineCleanupMode: source.blankLineCleanupMode === 'all' || source.blankLineCleanupMode === 'limit' ?
      source.blankLineCleanupMode : 'keep',
    blankLineMaxConsecutive: typeof source.blankLineMaxConsecutive === 'number' ?
      Math.max(0, Math.min(50, Math.round(source.blankLineMaxConsecutive))) : 1
  };
}

export function splitOptionsToConversion(options: SplitOptions): ConversionOptions {
  return {
    outputEncoding: options.outputEncoding,
    includeBom: options.includeBom,
    sourceEncoding: options.sourceEncoding,
    newline: options.newline,
    includeMetadata: options.includeMetadata,
    includeToc: options.includeToc,
    includeNotes: options.includeNotes,
    noteStyle: options.noteStyle,
    chapterSeparator: options.chapterSeparator,
    splitByChapter: true,
    unencodablePolicy: options.unencodablePolicy,
    imagePlaceholders: options.imagePlaceholders,
    blankLineCleanupMode: options.blankLineCleanupMode,
    blankLineMaxConsecutive: options.blankLineMaxConsecutive
  };
}

export function cloneSplitNode(node: SplitNode): SplitNode {
  return {
    id: node.id,
    type: node.type,
    title: node.title,
    startOffset: node.startOffset,
    endOffset: node.endOffset,
    level: node.level,
    source: node.source,
    enabled: node.enabled,
    sortOrder: node.sortOrder,
    note: node.note,
    unitIndex: node.unitIndex,
    side: node.side
  };
}

export function cloneSplitConfig(config: SplitConfig): SplitConfig {
  const nodes: SplitNode[] = [];
  for (let i = 0; i < config.nodes.length; i++) {
    nodes.push(cloneSplitNode(config.nodes[i]));
  }
  return { bookId: config.bookId, nodes: nodes, updatedAt: config.updatedAt };
}

export function emptySplitConfig(bookId: string): SplitConfig {
  return { bookId: bookId, nodes: [], updatedAt: Date.now() };
}

export function splitModeLabel(mode: SplitMode): string {
  if (mode === SplitMode.CHAPTERS) {
    return '仅按章节节点';
  }
  if (mode === SplitMode.FREE) {
    return '仅按自由节点';
  }
  return '混合节点';
}

export function splitSourceLabel(source: string): string {
  switch (source) {
    case 'toc':
      return '目录';
    case 'heading':
      return '标题';
    case 'regex':
      return '正则';
    case 'keyword':
      return '关键词';
    case 'page':
      return '页码';
    case 'offset':
      return '字符偏移';
    case 'paragraph':
      return '段落序号';
    case 'bookmark':
      return '书签';
    case 'annotation':
      return '批注';
    case 'reader-position':
      return '阅读位置';
    case 'selection':
      return '预览选择';
    case 'periodic-paragraph':
      return '段落规则';
    case 'periodic-page':
      return '分页规则';
    default:
      return source.length > 0 ? source : '自定义';
  }
}
