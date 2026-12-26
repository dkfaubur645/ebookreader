import { sleep } from './Util';

export enum BlankLineCleanupMode {
  KEEP = 'keep',
  REMOVE_ALL = 'all',
  LIMIT = 'limit'
}

export interface TextCleanupOptions {
  mode: BlankLineCleanupMode;
  // Only used for LIMIT. 0 behaves like REMOVE_ALL; 1 collapses runs of blank
  // lines to at most one blank line.
  maxConsecutive: number;
  // When true, fenced ```/~~~ code regions are copied byte-for-byte.
  preserveCodeBlocks: boolean;
}

export interface TextCleanupResult {
  text: string;
  removedBlankLines: number;
  originalLineCount: number;
  resultLineCount: number;
  mode: BlankLineCleanupMode;
  changed: boolean;
}

export interface TextCleanupPreview {
  result: TextCleanupResult;
  beforePreview: string;
  afterPreview: string;
  previewTruncated: boolean;
}

export function defaultTextCleanupOptions(): TextCleanupOptions {
  return { mode: BlankLineCleanupMode.KEEP, maxConsecutive: 1, preserveCodeBlocks: false };
}

export function cleanupModeFromString(value: string): BlankLineCleanupMode {
  if (value === BlankLineCleanupMode.REMOVE_ALL) {
    return BlankLineCleanupMode.REMOVE_ALL;
  }
  if (value === BlankLineCleanupMode.LIMIT) {
    return BlankLineCleanupMode.LIMIT;
  }
  return BlankLineCleanupMode.KEEP;
}

function normalizeLineBreaks(text: string): string {
  return text.replace(/\r\n/g, '\n').replace(/\r/g, '\n');
}

function isFenceLine(line: string): boolean {
  const trimmed = line.trim();
  return trimmed.startsWith('```') || trimmed.startsWith('~~~');
}

function effectiveAllowedBlankLines(options: TextCleanupOptions): number {
  if (options.mode === BlankLineCleanupMode.REMOVE_ALL) {
    return 0;
  }
  if (options.mode === BlankLineCleanupMode.LIMIT) {
    return Math.max(0, Math.min(50, Math.floor(options.maxConsecutive)));
  }
  return -1;
}

class CleanupState {
  private options: TextCleanupOptions;
  private allowed: number;
  private inCode: boolean = false;
  private blankRun: number = 0;
  public lines: string[] = [];
  public removed: number = 0;

  constructor(options: TextCleanupOptions) {
    this.options = options;
    this.allowed = effectiveAllowedBlankLines(options);
  }

  accept(line: string): void {
    if (this.options.mode === BlankLineCleanupMode.KEEP) {
      this.lines.push(line);
      return;
    }
    if (this.options.preserveCodeBlocks) {
      if (this.inCode) {
        this.lines.push(line);
        if (isFenceLine(line)) {
          this.inCode = false;
        }
        return;
      }
      if (isFenceLine(line)) {
        this.inCode = true;
        this.lines.push(line);
        this.blankRun = 0;
        return;
      }
    }
    if (line.trim().length === 0) {
      this.blankRun++;
      if (this.blankRun <= this.allowed) {
        this.lines.push('');
      } else {
        this.removed++;
      }
      return;
    }
    this.blankRun = 0;
    this.lines.push(line);
  }
}

function lineCountOf(text: string): number {
  return normalizeLineBreaks(text).split('\n').length;
}

export function cleanupBlankLinesWithStats(text: string, options: TextCleanupOptions): TextCleanupResult {
  const originalLineCount = lineCountOf(text);
  if (options.mode === BlankLineCleanupMode.KEEP) {
    return {
      text: text, removedBlankLines: 0, originalLineCount: originalLineCount,
      resultLineCount: originalLineCount, mode: BlankLineCleanupMode.KEEP, changed: false
    };
  }
  const state = new CleanupState(options);
  const lines = normalizeLineBreaks(text).split('\n');
  for (let i = 0; i < lines.length; i++) {
    state.accept(lines[i]);
  }
  const resultText = state.lines.join('\n');
  return {
    text: resultText,
    removedBlankLines: state.removed,
    originalLineCount: originalLineCount,
    resultLineCount: state.lines.length,
    mode: options.mode,
    changed: state.removed > 0 || resultText !== text
  };
}

export function cleanupBlankLines(text: string, options: TextCleanupOptions): string {
  return cleanupBlankLinesWithStats(text, options).text;
}

// Large-file entry point: scans line by line and yields to the UI event loop
// after roughly 64K characters. It never writes files and does not modify the
// original string; callers can preview the returned text before replacing a
// displayed copy or exporting it.
export async function cleanupBlankLinesAsync(text: string, options: TextCleanupOptions,
  onProgress?: (processedChars: number, totalChars: number) => void): Promise<TextCleanupResult> {
  const originalLineCount = lineCountOf(text);
  if (options.mode === BlankLineCleanupMode.KEEP) {
    return {
      text: text, removedBlankLines: 0, originalLineCount: originalLineCount,
      resultLineCount: originalLineCount, mode: BlankLineCleanupMode.KEEP, changed: false
    };
  }
  const normalized = normalizeLineBreaks(text);
  const total = normalized.length;
  const state = new CleanupState(options);
  let index = 0;
  let sinceYield = 0;
  while (index <= total) {
    const newline = normalized.indexOf('\n', index);
    const lineEnd = newline >= 0 ? newline : total;
    const line = normalized.substring(index, lineEnd);
    state.accept(line);
    sinceYield += line.length + 1;
    if (newline < 0) {
      break;
    }
    index = newline + 1;
    if (sinceYield >= 65536) {
      if (onProgress !== undefined) {
        onProgress(Math.min(index, total), total);
      }
      await sleep(0);
      sinceYield = 0;
    }
  }
  if (onProgress !== undefined) {
    onProgress(total, total);
  }
  const resultText = state.lines.join('\n');
  return {
    text: resultText,
    removedBlankLines: state.removed,
    originalLineCount: originalLineCount,
    resultLineCount: state.lines.length,
    mode: options.mode,
    changed: state.removed > 0 || resultText !== text
  };
}

export function previewTextCleanup(text: string, options: TextCleanupOptions,
  maxPreviewChars: number = 1600): TextCleanupPreview {
  const result = cleanupBlankLinesWithStats(text, options);
  const limit = Math.max(80, maxPreviewChars);
  return {
    result: result,
    beforePreview: text.substring(0, limit),
    afterPreview: result.text.substring(0, limit),
    previewTruncated: text.length > limit || result.text.length > limit
  };
}
