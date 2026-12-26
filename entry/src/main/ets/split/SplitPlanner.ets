import { RenderUnit } from '../convert/TextRenderer';
import { unitTitleAt } from './SplitDocumentModel';
import {
  SplitConfig,
  SplitDocumentModel,
  SplitMode,
  SplitNode,
  SplitNodeType
} from './SplitModels';

export interface SplitSection {
  index: number;
  title: string;
  boundaryNodeId: string;
  startUnit: number;
  endUnit: number;
  startOffset: number;
  endOffset: number;
  isEmpty: boolean;
  units: RenderUnit[];
}

export interface SplitPlan {
  sections: SplitSection[];
  totalUnits: number;
  totalChars: number;
  boundaryCount: number;
  emptyIntervalCount: number;
  warnings: string[];
}

function eligibleNodes(config: SplitConfig, mode: SplitMode): SplitNode[] {
  const result: SplitNode[] = [];
  for (let i = 0; i < config.nodes.length; i++) {
    const node = config.nodes[i];
    if (!node.enabled) {
      continue;
    }
    if (mode === SplitMode.CHAPTERS && node.type !== SplitNodeType.CHAPTER) {
      continue;
    }
    if (mode === SplitMode.FREE && node.type !== SplitNodeType.FREE) {
      continue;
    }
    result.push(node);
  }
  return result;
}

export function planSplit(model: SplitDocumentModel, config: SplitConfig, mode: SplitMode): SplitPlan {
  const nodes = eligibleNodes(config, mode);
  const warnings: string[] = [];
  const byBoundary = new Map<number, SplitNode[]>();
  let ignored = 0;
  for (let i = 0; i < nodes.length; i++) {
    const node = nodes[i];
    if (node.unitIndex < 0 || node.unitIndex >= model.units.length) {
      ignored++;
      continue;
    }
    const list = byBoundary.get(node.unitIndex);
    if (list === undefined) {
      byBoundary.set(node.unitIndex, [node]);
    } else {
      list.push(node);
    }
  }
  byBoundary.forEach((list: SplitNode[]) => {
    list.sort((a: SplitNode, b: SplitNode): number => {
      if (a.sortOrder !== b.sortOrder) {
        return a.sortOrder - b.sortOrder;
      }
      return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0);
    });
  });
  const boundaries: number[] = [];
  if (model.units.length > 0) {
    boundaries.push(0);
  }
  byBoundary.forEach((list: SplitNode[], boundary: number) => {
    if (boundaries.indexOf(boundary) < 0) {
      boundaries.push(boundary);
    }
  });
  boundaries.sort((a: number, b: number): number => a - b);
  if (byBoundary.size === 0) {
    warnings.push('没有可用的启用节点，将把整本书作为单个 TXT 输出。');
  }
  if (ignored > 0) {
    warnings.push(`有 ${ignored} 个节点位于文末或无效位置，已忽略。`);
  }
  if (model.units.length === 0) {
    warnings.push('文档没有可用内容块，将生成空区间报告。');
  }
  const sections: SplitSection[] = [];
  const boundaryCount = boundaries.length;
  if (boundaries.length === 0) {
    sections.push({
      index: 0,
      title: '空文档',
      boundaryNodeId: '',
      startUnit: 0,
      endUnit: 0,
      startOffset: 0,
      endOffset: 0,
      isEmpty: true,
      units: []
    });
  } else {
    for (let i = 0; i < boundaries.length; i++) {
      const startUnit = boundaries[i];
      const endUnit = i + 1 < boundaries.length ? boundaries[i + 1] : model.units.length;
      const attached = byBoundary.get(startUnit);
      let title = '';
      let nodeId = '';
      if (attached !== undefined && attached.length > 0) {
        title = attached[0].title.trim();
        nodeId = attached[0].id;
      }
      if (title.length === 0) {
        title = startUnit === 0 ? '开篇' : unitTitleAt(model, startUnit);
      }
      const units: RenderUnit[] = [];
      for (let u = startUnit; u < endUnit; u++) {
        const unit = model.units[u];
        units.push({ chapterIndex: unit.chapterIndex, blockIndex: unit.blockIndex, block: unit.block });
      }
      const startOffset = startUnit < model.units.length ? model.units[startUnit].startOffset : model.totalChars;
      const endOffset = endUnit <= startUnit || endUnit > model.units.length ||
        endUnit === model.units.length && model.units.length === 0 ? startOffset :
        model.units[endUnit - 1].endOffset;
      sections.push({
        index: sections.length,
        title: title,
        boundaryNodeId: nodeId,
        startUnit: startUnit,
        endUnit: endUnit,
        startOffset: startOffset,
        endOffset: endOffset,
        isEmpty: units.length === 0,
        units: units
      });
    }
  }
  let emptyCount = 0;
  for (let i = 0; i < sections.length; i++) {
    if (sections[i].isEmpty) {
      emptyCount++;
    }
  }
  return {
    sections: sections,
    totalUnits: model.units.length,
    totalChars: model.totalChars,
    boundaryCount: boundaryCount,
    emptyIntervalCount: emptyCount,
    warnings: warnings
  };
}
