import { AppError } from '../common/Errors';
import { snippet, newId } from '../common/Util';
import { BlockKind, PlainDocument } from '../model/Models';
import { plainBlockText } from '../parser/DocumentBuilder';
import {
  boundaryOffset,
  firstUnitOfChapter,
  unitTitleAt
} from './SplitDocumentModel';
import {
  SplitDocumentModel,
  SplitNode,
  SplitNodeType,
  SplitSide
} from './SplitModels';
import { MAX_REGEX_MATCHES, MAX_SPLIT_NODES } from '../common/Constants';

export class SplitNodeGenerator {
  static generateChapterNodes(document: PlainDocument, model: SplitDocumentModel): SplitNode[] {
    const nodes: SplitNode[] = [];
    let order = 0;
    for (let c = 0; c < document.chapters.length; c++) {
      const startUnit = firstUnitOfChapter(model, c);
      if (startUnit < 0) {
        continue;
      }
      let endUnit = model.units.length;
      for (let i = startUnit + 1; i < model.units.length; i++) {
        if (model.units[i].chapterIndex !== c) {
          endUnit = i;
          break;
        }
      }
      const chapter = document.chapters[c];
      nodes.push({
        id: `chapter_${c}`,
        type: SplitNodeType.CHAPTER,
        title: chapter.title,
        startOffset: boundaryOffset(model, startUnit),
        endOffset: boundaryOffset(model, endUnit),
        level: Math.max(1, chapter.level),
        source: 'toc',
        enabled: true,
        sortOrder: order * 10,
        note: '',
        unitIndex: startUnit,
        side: SplitSide.BEFORE
      });
      order++;
    }
    return nodes;
  }

  static createFreeNodeAtBoundary(model: SplitDocumentModel, unitIndex: number, title: string,
    source: string, side: string = SplitSide.BEFORE, note: string = ''): SplitNode {
    const safeUnit = Math.max(0, Math.min(model.units.length, unitIndex));
    const offset = boundaryOffset(model, safeUnit);
    return {
      id: newId('free'),
      type: SplitNodeType.FREE,
      title: title.trim().length > 0 ? title.trim() : unitTitleAt(model, safeUnit),
      startOffset: offset,
      endOffset: offset,
      level: 0,
      source: source,
      enabled: true,
      sortOrder: 0,
      note: note,
      unitIndex: safeUnit,
      side: side
    };
  }

  static generateRegexNodes(model: SplitDocumentModel, pattern: string, side: string,
    existingCount: number = 0): SplitNode[] {
    const result: SplitNode[] = [];
    if (pattern.trim().length === 0) {
      throw new AppError('SPLIT_REGEX_EMPTY', '正则表达式不能为空。');
    }
    let regex: RegExp;
    try {
      regex = new RegExp(pattern, 'g');
    } catch (error) {
      throw new AppError('SPLIT_REGEX_INVALID', `正则表达式无效：${String(error)}`);
    }
    let added = 0;
    for (let i = 0; i < model.units.length && added < MAX_REGEX_MATCHES &&
      existingCount + added < MAX_SPLIT_NODES; i++) {
      const unit = model.units[i];
      const text = plainBlockText(unit.block);
      if (text.length === 0) {
        continue;
      }
      regex.lastIndex = 0;
      const match = regex.exec(text);
      if (match === null) {
        continue;
      }
      let boundary = side === SplitSide.AFTER ? unit.unitIndex + 1 : unit.unitIndex;
      if (boundary >= model.units.length) {
        continue;
      }
      const titlePart = match[0].trim().length > 0 ? match[0] : snippet(text, 20);
      const node = SplitNodeGenerator.createFreeNodeAtBoundary(model, boundary,
        `正则：${snippet(titlePart, 24)}`, 'regex', side,
        `匹配“${snippet(match[0], 60)}”于：${snippet(text, 80)}`);
      result.push(node);
      added++;
    }
    return result;
  }

  static generateKeywordNodes(model: SplitDocumentModel, keyword: string, side: string,
    existingCount: number = 0): SplitNode[] {
    const needle = keyword.trim();
    if (needle.length === 0) {
      throw new AppError('SPLIT_KEYWORD_EMPTY', '搜索关键词不能为空。');
    }
    const result: SplitNode[] = [];
    const lowerNeedle = needle.toLowerCase();
    for (let i = 0; i < model.units.length && result.length < 100 &&
      existingCount + result.length < MAX_SPLIT_NODES; i++) {
      const unit = model.units[i];
      const text = plainBlockText(unit.block);
      const position = text.toLowerCase().indexOf(lowerNeedle);
      if (position < 0) {
        continue;
      }
      const boundary = side === SplitSide.AFTER ? unit.unitIndex + 1 : unit.unitIndex;
      if (boundary >= model.units.length) {
        continue;
      }
      const from = Math.max(0, position - 18);
      const to = Math.min(text.length, position + needle.length + 24);
      result.push(SplitNodeGenerator.createFreeNodeAtBoundary(model, boundary,
        `关键词：${needle}`, 'keyword', side, `上下文：…${snippet(text.substring(from, to), 70)}…`));
    }
    return result;
  }

  static generatePeriodicNodes(model: SplitDocumentModel, step: number, paragraphRule: boolean,
    prefix: string, existingCount: number = 0): SplitNode[] {
    const result: SplitNode[] = [];
    if (step < 1) {
      throw new AppError('SPLIT_STEP_INVALID', '间隔必须是不小于 1 的整数。');
    }
    let count = 0;
    for (let i = 0; i < model.units.length && existingCount + result.length < MAX_SPLIT_NODES; i++) {
      const unit = model.units[i];
      if (paragraphRule) {
        if (unit.block.kind !== BlockKind.PARAGRAPH) {
          continue;
        }
        count++;
        if (count % step !== 0) {
          continue;
        }
      } else if ((i + 1) % step !== 0) {
        continue;
      }
      const boundary = unit.unitIndex + 1;
      if (boundary >= model.units.length) {
        continue;
      }
      result.push(SplitNodeGenerator.createFreeNodeAtBoundary(model, boundary,
        `${prefix} #${result.length + 1}`, paragraphRule ? 'periodic-paragraph' : 'periodic-page',
        SplitSide.AFTER, `在第 ${boundary} 个内容块之前拆分`));
    }
    return result;
  }

  static applyLevelGranularity(nodes: SplitNode[], maxLevel: number): SplitNode[] {
    const result: SplitNode[] = [];
    for (let i = 0; i < nodes.length; i++) {
      const node = nodes[i];
      if (node.type === SplitNodeType.CHAPTER) {
        node.enabled = node.level <= maxLevel;
      }
      result.push(node);
    }
    return result;
  }
}
