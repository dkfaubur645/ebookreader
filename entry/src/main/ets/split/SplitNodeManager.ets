import { boundaryOffset } from './SplitDocumentModel';
import {
  SplitConfig,
  SplitDocumentModel,
  SplitNode,
  SplitNodeType
} from './SplitModels';
import { cloneSplitConfig, cloneSplitNode } from './SplitModels';

export class SplitNodeManager {
  static sortedByDisplay(config: SplitConfig): SplitNode[] {
    const nodes = config.nodes.slice();
    nodes.sort((a: SplitNode, b: SplitNode): number => {
      if (a.sortOrder !== b.sortOrder) {
        return a.sortOrder - b.sortOrder;
      }
      if (a.unitIndex !== b.unitIndex) {
        return a.unitIndex - b.unitIndex;
      }
      return a.id < b.id ? -1 : (a.id > b.id ? 1 : 0);
    });
    return nodes;
  }

  private static renumber(config: SplitConfig, ordered: SplitNode[]): void {
    for (let i = 0; i < ordered.length; i++) {
      ordered[i].sortOrder = i * 10;
    }
    config.nodes = ordered;
    config.updatedAt = Date.now();
  }

  static normalized(config: SplitConfig): SplitConfig {
    const copy = cloneSplitConfig(config);
    SplitNodeManager.renumber(copy, SplitNodeManager.sortedByDisplay(copy));
    return copy;
  }

  static addNodes(config: SplitConfig, nodes: SplitNode[]): SplitConfig {
    const copy = cloneSplitConfig(config);
    let nextOrder = 0;
    for (let i = 0; i < copy.nodes.length; i++) {
      nextOrder = Math.max(nextOrder, copy.nodes[i].sortOrder + 10);
    }
    for (let i = 0; i < nodes.length; i++) {
      const node = cloneSplitNode(nodes[i]);
      node.sortOrder = nextOrder;
      nextOrder += 10;
      copy.nodes.push(node);
    }
    copy.updatedAt = Date.now();
    return copy;
  }

  static findNode(config: SplitConfig, nodeId: string): SplitNode | undefined {
    for (let i = 0; i < config.nodes.length; i++) {
      if (config.nodes[i].id === nodeId) {
        return config.nodes[i];
      }
    }
    return undefined;
  }

  static updateNode(config: SplitConfig, nodeId: string, title: string, note: string,
    enabled: boolean): SplitConfig {
    const copy = cloneSplitConfig(config);
    const node = SplitNodeManager.findNode(copy, nodeId);
    if (node !== undefined) {
      if (title.trim().length > 0) {
        node.title = title.trim();
      }
      node.note = note;
      node.enabled = enabled;
      copy.updatedAt = Date.now();
    }
    return copy;
  }

  static toggleNode(config: SplitConfig, nodeId: string): SplitConfig {
    const copy = cloneSplitConfig(config);
    const node = SplitNodeManager.findNode(copy, nodeId);
    if (node !== undefined) {
      node.enabled = !node.enabled;
      copy.updatedAt = Date.now();
    }
    return copy;
  }

  static removeNode(config: SplitConfig, nodeId: string): SplitConfig {
    const copy = cloneSplitConfig(config);
    copy.nodes = copy.nodes.filter((node: SplitNode): boolean => node.id !== nodeId);
    copy.updatedAt = Date.now();
    return copy;
  }

  static moveNode(config: SplitConfig, nodeId: string, delta: number): SplitConfig {
    const copy = cloneSplitConfig(config);
    const ordered = SplitNodeManager.sortedByDisplay(copy);
    let index = -1;
    for (let i = 0; i < ordered.length; i++) {
      if (ordered[i].id === nodeId) {
        index = i;
        break;
      }
    }
    const target = index + delta;
    if (index < 0 || target < 0 || target >= ordered.length) {
      return copy;
    }
    const temporary = ordered[index];
    ordered[index] = ordered[target];
    ordered[target] = temporary;
    SplitNodeManager.renumber(copy, ordered);
    return copy;
  }

  // Removes the next enabled boundary after nodeId, merging the following
  // interval into the current one. Node positions are never rewritten, so no
  // character content can be lost by a merge.
  static mergeWithNext(config: SplitConfig, nodeId: string): SplitConfig {
    const copy = cloneSplitConfig(config);
    const current = SplitNodeManager.findNode(copy, nodeId);
    if (current === undefined) {
      return copy;
    }
    let nextNode: SplitNode | undefined = undefined;
    for (let i = 0; i < copy.nodes.length; i++) {
      const candidate = copy.nodes[i];
      if (!candidate.enabled || candidate.id === current.id) {
        continue;
      }
      if (candidate.unitIndex < current.unitIndex) {
        continue;
      }
      if (candidate.unitIndex === current.unitIndex && candidate.sortOrder <= current.sortOrder) {
        continue;
      }
      if (nextNode === undefined || candidate.unitIndex < nextNode.unitIndex ||
        (candidate.unitIndex === nextNode.unitIndex && candidate.sortOrder < nextNode.sortOrder)) {
        nextNode = candidate;
      }
    }
    if (nextNode !== undefined) {
      nextNode.enabled = false;
      copy.updatedAt = Date.now();
    }
    return copy;
  }

  // Clamp persisted unit indices after a parser update and recompute offsets.
  static refreshOffsets(config: SplitConfig, model: SplitDocumentModel): SplitConfig {
    const copy = cloneSplitConfig(config);
    for (let i = 0; i < copy.nodes.length; i++) {
      const node = copy.nodes[i];
      node.unitIndex = Math.max(0, Math.min(model.units.length, node.unitIndex));
      node.startOffset = boundaryOffset(model, node.unitIndex);
      if (node.type === SplitNodeType.FREE) {
        node.endOffset = node.startOffset;
      } else if (node.endOffset < node.startOffset) {
        node.endOffset = node.startOffset;
      }
    }
    copy.updatedAt = Date.now();
    return copy;
  }
}
