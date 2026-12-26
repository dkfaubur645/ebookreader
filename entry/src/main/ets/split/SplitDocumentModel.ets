import { BlockKind, PlainBlock, PlainDocument } from '../model/Models';
import { plainBlockText } from '../parser/DocumentBuilder';
import {
  SplitDocumentModel,
  SplitUnit
} from './SplitModels';

export function buildSplitDocumentModel(document: PlainDocument, bookId: string): SplitDocumentModel {
  const units: SplitUnit[] = [];
  const chapterTitles: string[] = [];
  let offset = 0;
  for (let c = 0; c < document.chapters.length; c++) {
    const chapter = document.chapters[c];
    chapterTitles.push(chapter.title);
    for (let b = 0; b < chapter.blocks.length; b++) {
      const block = chapter.blocks[b];
      const text = plainBlockText(block);
      const length = text.length;
      units.push({
        unitIndex: units.length,
        chapterIndex: c,
        blockIndex: b,
        chapterTitle: chapter.title,
        startOffset: offset,
        endOffset: offset + length,
        textLength: length,
        block: block
      });
      offset += length + 1;
    }
  }
  const totalChars = units.length > 0 ? units[units.length - 1].endOffset : 0;
  return {
    bookId: bookId,
    chapterTitles: chapterTitles,
    units: units,
    totalChars: totalChars
  };
}

export function boundaryOffset(model: SplitDocumentModel, unitIndex: number): number {
  if (model.units.length === 0) {
    return 0;
  }
  if (unitIndex <= 0) {
    return model.units[0].startOffset;
  }
  if (unitIndex >= model.units.length) {
    return model.units[model.units.length - 1].endOffset;
  }
  return model.units[unitIndex].startOffset;
}

export function firstUnitOfChapter(model: SplitDocumentModel, chapterIndex: number): number {
  for (let i = 0; i < model.units.length; i++) {
    if (model.units[i].chapterIndex === chapterIndex) {
      return i;
    }
  }
  return -1;
}

// Snap a character offset to a legal block boundary. Returns a unit boundary
// in [0, units.length]. preferAfter chooses the following boundary when the
// offset falls inside a block.
export function unitIndexForOffset(model: SplitDocumentModel, offset: number,
  preferAfter: boolean = false): number {
  if (model.units.length === 0) {
    return 0;
  }
  const safe = Math.max(0, Math.min(model.totalChars, offset));
  for (let i = 0; i < model.units.length; i++) {
    const unit = model.units[i];
    if (safe < unit.startOffset) {
      return i;
    }
    if (safe >= unit.startOffset && safe <= unit.endOffset) {
      if (safe === unit.startOffset && !preferAfter) {
        return i;
      }
      if (safe === unit.endOffset && preferAfter) {
        return i + 1;
      }
      if (safe > unit.startOffset) {
        return preferAfter ? i + 1 : i;
      }
      return i;
    }
  }
  return model.units.length;
}

export function unitTitleAt(model: SplitDocumentModel, unitIndex: number): string {
  if (model.units.length === 0 || unitIndex >= model.units.length) {
    return '文末';
  }
  const unit = model.units[unitIndex];
  const text = plainBlockText(unit.block).replace(/\s+/g, ' ').trim();
  if (text.length === 0) {
    return `第 ${unit.chapterIndex + 1} 章`;
  }
  if (text.length <= 24) {
    return text;
  }
  return `${text.substring(0, 23)}…`;
}

export function contextSnippetAt(model: SplitDocumentModel, unitIndex: number, radius: number = 1): string {
  if (model.units.length === 0) {
    return '（空文档）';
  }
  const center = Math.max(0, Math.min(model.units.length - 1, unitIndex));
  const start = Math.max(0, center - radius);
  const end = Math.min(model.units.length - 1, center + radius);
  const parts: string[] = [];
  for (let i = start; i <= end; i++) {
    const flat = plainBlockText(model.units[i].block).replace(/\s+/g, ' ').trim();
    if (flat.length > 0) {
      parts.push(flat.length > 48 ? `${flat.substring(0, 47)}…` : flat);
    }
  }
  return parts.join(' ｜ ');
}

export function isUnitHeading(block: PlainBlock): boolean {
  return block.kind === BlockKind.HEADING;
}
