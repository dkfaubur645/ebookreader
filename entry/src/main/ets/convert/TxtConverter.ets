import { PlainDocument } from '../model/Models';
import { ConversionOptions } from '../model/Options';
import { Converter, ConversionOutput } from './Converter';
import { renderDocumentText } from './TextRenderer';
import {
  BlankLineCleanupMode,
  cleanupBlankLinesWithStats,
  cleanupModeFromString
} from '../common/TextCleanup';

export class TxtConverter implements Converter {
  readonly id: string = 'txt';
  readonly targetExtension: string = 'txt';
  readonly displayName: string = 'TXT 纯文本';

  async convert(document: PlainDocument, options: ConversionOptions): Promise<ConversionOutput> {
    const rendered = renderDocumentText(document, options);
    let text = rendered.text;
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
    return {
      text: text,
      warnings: [],
      unresolvedNotes: rendered.unresolvedNotes,
      unresolvedMarkers: rendered.unresolvedMarkers
    };
  }
}
