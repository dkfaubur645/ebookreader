import {
  Book,
  CancelToken,
  PlainBlock,
  PlainDocument,
  SearchResult
} from '../model/Models';
import { MAX_SEARCH_RESULTS } from '../common/Constants';
import { snippet, yieldToUi } from '../common/Util';
import { plainBlockText } from '../parser/DocumentBuilder';
import { CancelledError } from '../common/Errors';

export class SearchService {
  static async search(document: PlainDocument, query: string, cancel?: CancelToken,
    limit: number = MAX_SEARCH_RESULTS): Promise<SearchResult[]> {
    const needle = query.trim().toLowerCase();
    const results: SearchResult[] = [];
    if (needle.length === 0) {
      return results;
    }
    let visited = 0;
    for (let c = 0; c < document.chapters.length; c++) {
      const chapter = document.chapters[c];
      for (let b = 0; b < chapter.blocks.length; b++) {
        if (cancel !== undefined && cancel.isCancelled()) {
          throw new CancelledError(cancel.reason());
        }
        const block: PlainBlock = chapter.blocks[b];
        if (block.kind === 'image') {
          continue;
        }
        const text = plainBlockText(block);
        const lower = text.toLowerCase();
        let from = 0;
        while (results.length < limit) {
          const position = lower.indexOf(needle, from);
          if (position < 0) {
            break;
          }
          const windowStart = Math.max(0, position - 32);
          const windowEnd = Math.min(text.length, position + needle.length + 48);
          results.push({
            chapterIndex: c,
            blockIndex: b,
            chapterTitle: chapter.title,
            excerpt: snippet(text.substring(windowStart, windowEnd), 120),
            matchStart: position,
            matchLength: needle.length
          });
          from = position + Math.max(1, needle.length);
        }
        visited++;
        if (visited % 40 === 0) {
          await yieldToUi();
        }
        if (results.length >= limit) {
          return results;
        }
      }
    }
    return results;
  }
}
