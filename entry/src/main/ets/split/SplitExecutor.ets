import {
  BlockKind,
  BookMetadata,
  CancelToken,
  DiagnosticLevel,
  PlainDocument
} from '../model/Models';
import {
  AppError,
  CancelledError,
  describeError
} from '../common/Errors';
import {
  convertNewlines,
  dateKey,
  fileExtension,
  formatDate,
  normalizeNewlinesToLf,
  safeFileName,
  snippet,
  yieldToUi
} from '../common/Util';
import { EncodingCodec } from '../encoding/EncodingCodec';
import {
  BlankLineCleanupMode,
  cleanupBlankLinesWithStats,
  cleanupModeFromString
} from '../common/TextCleanup';
import { renderMetadataHeader, renderTocText, renderUnits } from '../convert/TextRenderer';
import { plainBlockText } from '../parser/DocumentBuilder';
import { ensureDir, pathExists, writeBytes } from '../services/FileService';
import { planSplit, SplitPlan, SplitSection } from './SplitPlanner';
import {
  SplitConfig,
  SplitDocumentModel,
  SplitOptions,
  splitOptionsToConversion,
  ConflictPolicy
} from './SplitModels';
import {
  SplitFailure,
  SplitOutputFile,
  SplitPreview,
  SplitPreviewItem,
  SplitReport
} from './SplitReport';

interface ChosenOutputPath {
  path: string;
  fileName: string;
  skip: boolean;
}

export class SplitExecutor {
  static renderFileName(template: string, metadata: BookMetadata, index: number,
    nodeTitle: string, dateText: string = ''): string {
    const usedTemplate = template.trim().length > 0 ? template.trim() : '{title}_{index}_{node}';
    let name = usedTemplate;
    name = name.replace(/\{title\}/g, metadata.title.trim().length > 0 ? metadata.title.trim() : '未命名');
    name = name.replace(/\{author\}/g, metadata.author.trim().length > 0 ? metadata.author.trim() : '佚名');
    name = name.replace(/\{index\}/g, `${index + 1}`);
    name = name.replace(/\{node\}/g, nodeTitle.trim().length > 0 ? nodeTitle.trim() : `第${index + 1}部分`);
    name = name.replace(/\{date\}/g, dateText.length > 0 ? dateText : formatDate(Date.now()));
    name = name.replace(/[{}]/g, '');
    let safe = safeFileName(name, `split_${index + 1}`, 110);
    if (!safe.toLowerCase().endsWith('.txt')) {
      safe += '.txt';
    }
    return safe;
  }

  private static chooseOutputPath(outputDir: string, fileName: string,
    policy: ConflictPolicy): ChosenOutputPath {
    const ext = fileExtension(fileName);
    const stem = ext.length > 0 ? fileName.substring(0, fileName.length - ext.length - 1) : fileName;
    const suffix = ext.length > 0 ? `.${ext}` : '';
    const firstPath = `${outputDir}/${fileName}`;
    if (!pathExists(firstPath)) {
      return { path: firstPath, fileName: fileName, skip: false };
    }
    if (policy === ConflictPolicy.OVERWRITE) {
      return { path: firstPath, fileName: fileName, skip: false };
    }
    if (policy === ConflictPolicy.SKIP) {
      return { path: firstPath, fileName: fileName, skip: true };
    }
    for (let counter = 2; counter < 10000; counter++) {
      const candidateName = `${stem}_${counter}${suffix}`;
      const candidatePath = `${outputDir}/${candidateName}`;
      if (!pathExists(candidatePath)) {
        return { path: candidatePath, fileName: candidateName, skip: false };
      }
    }
    throw new AppError('SPLIT_NAME_EXHAUSTED', '同名文件过多，无法生成唯一文件名。');
  }

  static preview(document: PlainDocument, model: SplitDocumentModel, config: SplitConfig,
    options: SplitOptions): SplitPreview {
    const plan = planSplit(model, config, options.mode);
    const items: SplitPreviewItem[] = [];
    const today = dateKey(Date.now());
    for (let i = 0; i < plan.sections.length; i++) {
      const section = plan.sections[i];
      const fileName = SplitExecutor.renderFileName(options.namingTemplate, document.metadata,
        section.index, section.title, today);
      let excerpt = '';
      if (section.units.length > 0) {
        const first = plainBlockText(section.units[0].block).replace(/\s+/g, ' ').trim();
        const last = plainBlockText(section.units[section.units.length - 1].block).replace(/\s+/g, ' ').trim();
        excerpt = snippet(last.length > 0 ? `${first} … ${last}` : first, 110);
      }
      items.push({
        index: section.index,
        title: section.title,
        fileName: fileName,
        startOffset: section.startOffset,
        endOffset: section.endOffset,
        unitCount: section.units.length,
        empty: section.isEmpty,
        excerpt: excerpt
      });
    }
    return {
      items: items,
      totalFiles: items.length,
      emptyIntervals: plan.emptyIntervalCount,
      warnings: plan.warnings,
      unitCount: plan.totalUnits,
      charCount: plan.totalChars
    };
  }

  static async execute(document: PlainDocument, model: SplitDocumentModel, config: SplitConfig,
    options: SplitOptions, outputDir: string, cancel?: CancelToken,
    onProgress?: (done: number, total: number, label: string) => void): Promise<SplitReport> {
    const startTime = Date.now();
    const plan: SplitPlan = planSplit(model, config, options.mode);
    const conv = splitOptionsToConversion(options);
    const report: SplitReport = {
      plannedCount: plan.sections.length,
      successCount: 0,
      failureCount: 0,
      skippedCount: 0,
      emptyIntervalCount: plan.emptyIntervalCount,
      unresolvedNotes: 0,
      replacedChars: 0,
      skippedChars: 0,
      totalBytes: 0,
      encoding: options.outputEncoding,
      outputDir: outputDir,
      outputs: [],
      failures: [],
      skippedFiles: [],
      cancelled: false,
      durationMs: 0
    };
    ensureDir(outputDir);
    const today = dateKey(startTime);
    for (let i = 0; i < plan.sections.length; i++) {
      if (cancel !== undefined && cancel.isCancelled()) {
        report.cancelled = true;
        break;
      }
      const section = plan.sections[i];
      if (onProgress !== undefined) {
        onProgress(i, plan.sections.length, section.title);
      }
      if (section.isEmpty || section.units.length === 0) {
        continue;
      }
      let renderableUnits = section.units;
      if (!options.keepChapterTitle) {
        renderableUnits = renderableUnits.filter((unit) =>
          unit.block.kind !== BlockKind.HEADING);
        if (renderableUnits.length === 0) {
          report.emptyIntervalCount = Math.min(plan.sections.length, report.emptyIntervalCount + 1);
          continue;
        }
      }
      try {
        const rendered = renderUnits(document, renderableUnits, conv, true);
        if (rendered.text.trim().length === 0) {
          report.emptyIntervalCount = Math.min(plan.sections.length, report.emptyIntervalCount + 1);
          continue;
        }
        const prefixes: string[] = [];
        if (options.includeMetadata) {
          prefixes.push(renderMetadataHeader(document.metadata));
        }
        if (options.includeToc) {
          prefixes.push(renderTocText(document));
        }
        let text = rendered.text;
        if (prefixes.length > 0) {
          text = `${prefixes.join('\n\n')}\n\n${text}`;
        }
        const cleanupMode = cleanupModeFromString(options.blankLineCleanupMode);
        if (cleanupMode !== BlankLineCleanupMode.KEEP) {
          const maxConsecutive = typeof options.blankLineMaxConsecutive === 'number' ?
            Math.max(0, Math.min(50, Math.round(options.blankLineMaxConsecutive))) : 1;
          text = cleanupBlankLinesWithStats(text, {
            mode: cleanupMode,
            maxConsecutive: maxConsecutive,
            preserveCodeBlocks: false
          }).text;
        }
        text = convertNewlines(normalizeNewlinesToLf(text).trim() + '\n', options.newline);
        const encoded = EncodingCodec.get().encode(text, options.outputEncoding, options.includeBom,
          options.unencodablePolicy);
        const fileName = SplitExecutor.renderFileName(options.namingTemplate, document.metadata,
          section.index, section.title, today);
        const chosen = SplitExecutor.chooseOutputPath(outputDir, fileName, options.conflictPolicy);
        if (chosen.skip) {
          report.skippedFiles.push(chosen.fileName);
          report.skippedCount++;
          continue;
        }
        writeBytes(chosen.path, encoded.bytes);
        const output: SplitOutputFile = {
          index: section.index,
          nodeTitle: section.title,
          fileName: chosen.fileName,
          path: chosen.path,
          size: encoded.bytes.length,
          encoding: options.outputEncoding,
          unresolvedNotes: rendered.unresolvedNotes,
          startOffset: section.startOffset,
          endOffset: section.endOffset
        };
        report.outputs.push(output);
        report.unresolvedNotes += rendered.unresolvedNotes;
        report.replacedChars += encoded.replacedCount;
        report.skippedChars += encoded.skippedCount;
        report.totalBytes += encoded.bytes.length;
      } catch (error) {
        if (error instanceof CancelledError) {
          report.cancelled = true;
          break;
        }
        const failure: SplitFailure = {
          index: section.index,
          nodeTitle: section.title,
          message: describeError(error as Object)
        };
        report.failures.push(failure);
      }
      await yieldToUi();
    }
    if (onProgress !== undefined && !report.cancelled) {
      onProgress(plan.sections.length, plan.sections.length, '完成');
    }
    report.successCount = report.outputs.length;
    report.failureCount = report.failures.length;
    report.durationMs = Date.now() - startTime;
    return report;
  }
}
