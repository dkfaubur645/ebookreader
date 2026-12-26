import { EncodingName } from '../encoding/EncodingTypes';

export enum UnencodablePolicy {
  REPLACE = 'replace',
  SKIP = 'skip',
  ERROR = 'error'
}

export enum NewlineMode {
  LF = 'lf',
  CRLF = 'crlf'
}

export enum NoteStyleKind {
  PARENTHESES = 'paren',
  BRACKET = 'bracket',
  LENTICULAR = 'lenticular',
  CUSTOM = 'custom'
}

export interface NoteStyle {
  kind: NoteStyleKind;
  openText: string;
  closeText: string;
}

export interface ConversionOptions {
  outputEncoding: EncodingName;
  includeBom: boolean;
  sourceEncoding: EncodingName;
  newline: NewlineMode;
  includeMetadata: boolean;
  includeToc: boolean;
  includeNotes: boolean;
  noteStyle: NoteStyle;
  chapterSeparator: string;
  splitByChapter: boolean;
  unencodablePolicy: UnencodablePolicy;
  imagePlaceholders: boolean;
  blankLineCleanupMode: string;
  blankLineMaxConsecutive: number;
}

export interface ParseOptions {
  sourceEncoding: EncodingName;
  txtChapterRegex: string;
  maxFileBytes: number;
  cancel?: CancelTokenLike;
}

// Kept as a structural interface here so Options.ets does not need to import
// the model layer (which imports encoding types). CancelToken satisfies it.
export interface CancelTokenLike {
  isCancelled(): boolean;
  reason(): string;
  throwIfCancelled(): void;
}

export function defaultNoteStyle(): NoteStyle {
  return {
    kind: NoteStyleKind.PARENTHESES,
    openText: '（注：',
    closeText: '）'
  };
}

export function noteStyleFromKind(kind: NoteStyleKind, openText: string, closeText: string): NoteStyle {
  if (kind === NoteStyleKind.PARENTHESES) {
    return { kind: kind, openText: '（注：', closeText: '）' };
  }
  if (kind === NoteStyleKind.BRACKET) {
    return { kind: kind, openText: '[注：', closeText: ']' };
  }
  if (kind === NoteStyleKind.LENTICULAR) {
    return { kind: kind, openText: '【注：', closeText: '】' };
  }
  return { kind: NoteStyleKind.CUSTOM, openText: openText, closeText: closeText };
}

export function defaultConversionOptions(): ConversionOptions {
  return {
    outputEncoding: EncodingName.UTF8,
    includeBom: false,
    sourceEncoding: EncodingName.AUTO,
    newline: NewlineMode.LF,
    includeMetadata: true,
    includeToc: true,
    includeNotes: true,
    noteStyle: defaultNoteStyle(),
    chapterSeparator: '\n\n────────\n\n',
    splitByChapter: false,
    unencodablePolicy: UnencodablePolicy.REPLACE,
    imagePlaceholders: true,
    blankLineCleanupMode: 'keep',
    blankLineMaxConsecutive: 1
  };
}

export function cloneConversionOptions(source: ConversionOptions): ConversionOptions {
  return {
    outputEncoding: source.outputEncoding,
    includeBom: source.includeBom,
    sourceEncoding: source.sourceEncoding,
    newline: source.newline,
    includeMetadata: source.includeMetadata,
    includeToc: source.includeToc,
    includeNotes: source.includeNotes,
    noteStyle: noteStyleFromKind(source.noteStyle.kind, source.noteStyle.openText, source.noteStyle.closeText),
    chapterSeparator: source.chapterSeparator,
    splitByChapter: source.splitByChapter,
    unencodablePolicy: source.unencodablePolicy,
    imagePlaceholders: source.imagePlaceholders,
    blankLineCleanupMode: source.blankLineCleanupMode === 'all' || source.blankLineCleanupMode === 'limit' ?
      source.blankLineCleanupMode : 'keep',
    blankLineMaxConsecutive: typeof source.blankLineMaxConsecutive === 'number' ?
      Math.max(0, Math.min(50, Math.round(source.blankLineMaxConsecutive))) : 1
  };
}

export function defaultTxtChapterRegex(): string {
  return '^(第[零〇一二三四五六七八九十百千万两0-9]+[章节回卷部篇集幕].{0,40}|Chapter\\s+[0-9IVXLC]+.{0,40}|CHAPTER\\s+[0-9IVXLC]+.{0,40}|序章.{0,30}|楔子.{0,30}|前言.{0,30}|后记.{0,30}|尾声.{0,30}|番外.{0,30})$';
}
