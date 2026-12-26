import {
  CharRange,
  PlainDocument
} from '../model/Models';
import { plainBlockText } from '../parser/DocumentBuilder';

// A stable, layout-independent reading position. "Countable characters" use
// the same rule as DocumentBuilder's metadata.wordCount:
// plainBlockText(block).replace(/\s+/g, '').length. This includes image
// placeholder text exactly as the existing word counter does, so totalCharCount
// and metadata.wordCount always agree for the same parsed document.

export interface BlockCharRange {
  blockIndex: number;
  start: number;
  end: number;
  readableCount: number;
  rawTextLength: number;
}

export interface ChapterCharRange {
  chapterIndex: number;
  title: string;
  start: number;
  end: number;
  blocks: BlockCharRange[];
}

export interface ReadingCharIndex {
  totalCharCount: number;
  chapters: ChapterCharRange[];
}

export interface ReadingCharLocation {
  chapterIndex: number;
  blockIndex: number;
  // Countable characters before the anchor inside the block (whitespace not
  // counted). Use textOffsetAtBlockCharOffset() to obtain a raw text offset.
  blockCharOffset: number;
  // Absolute countable offset from the beginning of the document.
  absoluteCharOffset: number;
}

export function countReadableChars(text: string): number {
  return text.replace(/\s+/g, '').length;
}

export function buildReadingCharIndex(document: PlainDocument): ReadingCharIndex {
  const chapters: ChapterCharRange[] = [];
  let absolute = 0;
  for (let c = 0; c < document.chapters.length; c++) {
    const chapter = document.chapters[c];
    const chapterStart = absolute;
    const blocks: BlockCharRange[] = [];
    for (let b = 0; b < chapter.blocks.length; b++) {
      const text = plainBlockText(chapter.blocks[b]);
      const readable = countReadableChars(text);
      blocks.push({
        blockIndex: b,
        start: absolute,
        end: absolute + readable,
        readableCount: readable,
        rawTextLength: text.length
      });
      absolute += readable;
    }
    chapters.push({
      chapterIndex: c,
      title: chapter.title,
      start: chapterStart,
      end: absolute,
      blocks: blocks
    });
  }
  return { totalCharCount: absolute, chapters: chapters };
}

export function chapterCharRange(index: ReadingCharIndex, chapterIndex: number): ChapterCharRange | undefined {
  if (chapterIndex < 0 || chapterIndex >= index.chapters.length) {
    return undefined;
  }
  return index.chapters[chapterIndex];
}

export function blockCharRange(index: ReadingCharIndex, chapterIndex: number,
  blockIndex: number): BlockCharRange | undefined {
  const chapter = chapterCharRange(index, chapterIndex);
  if (chapter === undefined || blockIndex < 0 || blockIndex >= chapter.blocks.length) {
    return undefined;
  }
  return chapter.blocks[blockIndex];
}

// Countable characters before a raw UTF-16 offset inside one block's
// plainBlockText. The offset is clamped to [0, text.length].
export function blockCharOffsetAtTextOffset(text: string, rawTextOffset: number): number {
  const safe = Math.max(0, Math.min(text.length, rawTextOffset));
  return countReadableChars(text.substring(0, safe));
}

// Smallest raw UTF-16 offset whose countable prefix reaches blockCharOffset.
// With leading whitespace and offset 0 this returns 0 so an anchor at the very
// start of the block stays at the very start.
export function textOffsetAtBlockCharOffset(text: string, blockCharOffset: number): number {
  if (blockCharOffset <= 0) {
    return 0;
  }
  let seen = 0;
  for (let i = 0; i < text.length; i++) {
    if (/\s/.test(text.charAt(i))) {
      continue;
    }
    seen++;
    if (seen >= blockCharOffset) {
      return i + 1;
    }
  }
  return text.length;
}

export function absoluteOffsetForBlock(index: ReadingCharIndex, chapterIndex: number,
  blockIndex: number): number {
  const range = blockCharRange(index, chapterIndex, blockIndex);
  if (range !== undefined) {
    return range.start;
  }
  const chapter = chapterCharRange(index, chapterIndex);
  if (chapter !== undefined) {
    return chapter.start;
  }
  return 0;
}

export function absoluteOffsetAtBlockTextOffset(index: ReadingCharIndex, chapterIndex: number,
  blockIndex: number, text: string, rawTextOffset: number): number {
  const range = blockCharRange(index, chapterIndex, blockIndex);
  if (range === undefined) {
    return absoluteOffsetForBlock(index, chapterIndex, blockIndex);
  }
  return range.start + blockCharOffsetAtTextOffset(text, rawTextOffset);
}

export function absoluteOffsetForLocation(index: ReadingCharIndex, chapterIndex: number,
  blockIndex: number, blockCharOffset: number): number {
  const range = blockCharRange(index, chapterIndex, blockIndex);
  if (range === undefined) {
    return 0;
  }
  const safe = Math.max(0, Math.min(range.readableCount, blockCharOffset));
  return range.start + safe;
}

// Maps an absolute countable offset to a chapter/block/block-local offset.
// An offset exactly at a block boundary belongs to the next non-empty block.
// At end-of-book it returns the end of the final block (useful for last page).
export function locationAtAbsolute(index: ReadingCharIndex, absoluteCharOffset: number): ReadingCharLocation {
  const total = index.totalCharCount;
  if (index.chapters.length === 0) {
    return { chapterIndex: 0, blockIndex: 0, blockCharOffset: 0, absoluteCharOffset: 0 };
  }
  if (total <= 0) {
    const first = index.chapters[0];
    const firstBlock: BlockCharRange | undefined = first.blocks.length > 0 ? first.blocks[0] : undefined;
    return {
      chapterIndex: 0,
      blockIndex: firstBlock !== undefined ? firstBlock.blockIndex : 0,
      blockCharOffset: 0,
      absoluteCharOffset: 0
    };
  }
  const offset = Math.max(0, Math.min(total, absoluteCharOffset));
  for (let c = 0; c < index.chapters.length; c++) {
    const chapter = index.chapters[c];
    for (let b = 0; b < chapter.blocks.length; b++) {
      const block = chapter.blocks[b];
      if (offset < block.end) {
        return {
          chapterIndex: c,
          blockIndex: b,
          blockCharOffset: offset - block.start,
          absoluteCharOffset: offset
        };
      }
    }
  }
  const lastChapter = index.chapters.length - 1;
  const lastBlocks = index.chapters[lastChapter].blocks;
  const lastBlock = Math.max(0, lastBlocks.length - 1);
  return {
    chapterIndex: lastChapter,
    blockIndex: lastBlock,
    blockCharOffset: lastBlocks.length > 0 ? lastBlocks[lastBlock].readableCount : 0,
    absoluteCharOffset: total
  };
}

export function progressPercentForAbsolute(index: ReadingCharIndex, absoluteCharOffset: number): number {
  if (index.totalCharCount <= 0) {
    return 0;
  }
  const safe = Math.max(0, Math.min(index.totalCharCount, absoluteCharOffset));
  return Math.max(0, Math.min(1, safe / index.totalCharCount));
}

// Progress represented by a page that covers [startAbsolute, endAbsolute).
// The page covering the final characters therefore reaches 1.0.
export function progressPercentForRange(index: ReadingCharIndex, startAbsolute: number,
  endAbsolute: number): number {
  const end = Math.max(startAbsolute, endAbsolute);
  return progressPercentForAbsolute(index, end);
}

export function clampCharRange(index: ReadingCharIndex, range: CharRange): CharRange {
  const start = Math.max(0, Math.min(index.totalCharCount, range.start));
  const end = Math.max(start, Math.min(index.totalCharCount, range.end));
  return { start: start, end: end };
}
