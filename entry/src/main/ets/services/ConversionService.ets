import { AppService } from './AppService';
import {
  Book,
  BookFormat,
  CancelToken,
  PlainDocument
} from '../model/Models';
import { ConversionOptions } from '../model/Options';
import {
  CancelledError,
  ConversionUnsupportedError,
  describeError
} from '../common/Errors';
import {
  convertNewlines,
  safeFileName,
  yieldToUi
} from '../common/Util';
import { EncodingCodec } from '../encoding/EncodingCodec';
import {
  ConversionQueue,
  ConversionTaskStatus
} from '../convert/ConversionQueue';
import { ConverterRegistry } from '../convert/ConverterRegistry';
import { ensureDir, writeBytes } from './FileService';
import { encodingLabel } from '../encoding/EncodingTypes';

export interface ConversionResult {
  bookId: string;
  bookTitle: string;
  outputPath: string;
  outputFileName: string;
  outputBytes: number;
  encoding: string;
  unresolvedNotes: number;
  replacedChars: number;
  skippedChars: number;
  warnings: string[];
}

export class ConversionService {
  private static checkFormat(book: Book): void {
    if (book.format === BookFormat.CBZ || book.format === BookFormat.CBR ||
      book.format === BookFormat.DJVU) {
      throw new ConversionUnsupportedError('图片漫画不支持文本转换（图片内容不支持转 TXT）。');
    }
    if (book.format === BookFormat.PDF) {
      throw new ConversionUnsupportedError('PDF 未实现/需系统能力，不能转换为 TXT。');
    }
  }

  static async convertOne(app: AppService, book: Book, options: ConversionOptions,
    cancel?: CancelToken, discriminator: string = '0'): Promise<ConversionResult> {
    ConversionService.checkFormat(book);
    if (cancel !== undefined && cancel.isCancelled()) {
      throw new CancelledError(cancel.reason());
    }
    // Always go through the parser plugin's extractPlainText contract; no UI
    // text is scraped here.
    const document: PlainDocument = await app.getDocument(book, options.sourceEncoding, cancel, false);
    if (options.splitByChapter) {
      throw new ConversionUnsupportedError('“按章节拆分为多个 TXT”由拆分文档模块执行，请在拆分文档页或拆分模式中运行。');
    }
    const converter = ConverterRegistry.get().txt();
    const output = await converter.convert(document, options);
    if (output.text.trim().length === 0) {
      throw new ConversionUnsupportedError('该文档没有可转换的文本内容。');
    }
    const withNewlines = convertNewlines(output.text, options.newline);
    const encoded = EncodingCodec.get().encode(withNewlines, options.outputEncoding, options.includeBom,
      options.unencodablePolicy);
    ensureDir(app.convertedDir());
    const stamp = Date.now();
    const fileName = `${safeFileName(book.title, 'book', 60)}_${stamp}_${discriminator}.txt`;
    const outputPath = `${app.convertedDir()}/${fileName}`;
    writeBytes(outputPath, encoded.bytes);
    return {
      bookId: book.id,
      bookTitle: book.title,
      outputPath: outputPath,
      outputFileName: fileName,
      outputBytes: encoded.bytes.length,
      encoding: encodingLabel(options.outputEncoding),
      unresolvedNotes: output.unresolvedNotes,
      replacedChars: encoded.replacedCount,
      skippedChars: encoded.skippedCount,
      warnings: output.warnings
    };
  }

  static async runQueue(app: AppService, queue: ConversionQueue, options: ConversionOptions,
    onUpdate?: (queue: ConversionQueue) => void): Promise<void> {
    queue.beginRun();
    if (onUpdate !== undefined) {
      onUpdate(queue);
    }
    for (let i = 0; i < queue.tasks.length; i++) {
      const task = queue.tasks[i];
      if (task.status !== ConversionTaskStatus.PENDING) {
        continue;
      }
      if (queue.cancelled) {
        task.status = ConversionTaskStatus.CANCELLED;
        task.errorMessage = '已取消';
        continue;
      }
      task.status = ConversionTaskStatus.RUNNING;
      task.errorMessage = '';
      if (onUpdate !== undefined) {
        onUpdate(queue);
      }
      const book = app.getBook(task.bookId);
      if (book === undefined) {
        task.status = ConversionTaskStatus.FAILED;
        task.errorMessage = '找不到书籍，可能已被删除。';
        queue.failed++;
        if (onUpdate !== undefined) {
          onUpdate(queue);
        }
        continue;
      }
      try {
        const result = await ConversionService.convertOne(app, book, options, queue.cancelToken,
          `${i}_${Date.now()}`);
        task.status = ConversionTaskStatus.SUCCESS;
        task.outputPath = result.outputPath;
        task.outputFileName = result.outputFileName;
        task.outputBytes = result.outputBytes;
        task.encoding = result.encoding;
        task.unresolvedNotes = result.unresolvedNotes;
        task.replacedChars = result.replacedChars;
        task.skippedChars = result.skippedChars;
        queue.completed++;
      } catch (error) {
        if (error instanceof CancelledError || queue.cancelled) {
          task.status = ConversionTaskStatus.CANCELLED;
          task.errorMessage = '已取消';
        } else {
          task.status = ConversionTaskStatus.FAILED;
          task.errorMessage = describeError(error as Object);
          queue.failed++;
        }
      }
      if (onUpdate !== undefined) {
        onUpdate(queue);
      }
      await yieldToUi();
    }
    if (queue.cancelled) {
      for (let i = 0; i < queue.tasks.length; i++) {
        if (queue.tasks[i].status === ConversionTaskStatus.PENDING) {
          queue.tasks[i].status = ConversionTaskStatus.CANCELLED;
          queue.tasks[i].errorMessage = '已取消';
        }
      }
    }
    queue.finishRun();
    if (onUpdate !== undefined) {
      onUpdate(queue);
    }
  }
}
