import { zlib } from '@kit.BasicServicesKit';
import { AppError, CancelledError, CorruptFileError, FileTooLargeError } from '../common/Errors';
import { MAX_ARCHIVE_EXTRACTED_BYTES, MAX_ARCHIVE_FILES } from '../common/Constants';
import { yieldToUi } from '../common/Util';
import { CancelToken } from '../model/Models';
import {
  copyFileToSandbox,
  deleteFileIfExists,
  directorySizeAndCount,
  ensureDir,
  removePathRecursive
} from '../services/FileService';

export class ArchiveService {
  private static shared: ArchiveService = new ArchiveService();

  static get(): ArchiveService {
    return ArchiveService.shared;
  }

  async extractTo(zipPath: string, targetDir: string, cancel?: CancelToken): Promise<void> {
    if (cancel !== undefined && cancel.isCancelled()) {
      throw new CancelledError(cancel.reason());
    }
    if (directorySizeAndCount(targetDir)[1] > 0) {
      // Keep a previously extracted cache when the caller reuses the same
      // directory. Callers remove it explicitly for a clean re-extract.
      return;
    }
    ensureDir(targetDir);
    // HarmonyOS zlib.decompressFile requires the input file name to end in
    // .zip. Books are stored with their real extensions (.epub/.cbz/.fbz/
    // .docx/.odt), so give the decompressor a temporary .zip-named copy.
    let decompressSource = zipPath;
    let temporaryZip = '';
    if (!zipPath.toLowerCase().endsWith('.zip')) {
      temporaryZip = `${targetDir}.source.zip`;
      copyFileToSandbox(zipPath, temporaryZip);
      decompressSource = temporaryZip;
    }
    try {
      await zlib.decompressFile(decompressSource, targetDir, {});
    } catch (error) {
      removePathRecursive(targetDir);
      throw new CorruptFileError(`ZIP 解压失败：${String(error)}`);
    } finally {
      if (temporaryZip.length > 0) {
        deleteFileIfExists(temporaryZip);
      }
    }
    if (cancel !== undefined && cancel.isCancelled()) {
      throw new CancelledError(cancel.reason());
    }
    await yieldToUi();
    const info = directorySizeAndCount(targetDir);
    if (info[1] > MAX_ARCHIVE_FILES) {
      removePathRecursive(targetDir);
      throw new AppError('TOO_MANY_ARCHIVE_FILES', `压缩包内文件数量超过安全上限（${MAX_ARCHIVE_FILES}）。`);
    }
    if (info[0] > MAX_ARCHIVE_EXTRACTED_BYTES) {
      removePathRecursive(targetDir);
      throw new FileTooLargeError(MAX_ARCHIVE_EXTRACTED_BYTES);
    }
    if (info[1] === 0) {
      removePathRecursive(targetDir);
      throw new CorruptFileError('ZIP 压缩包为空');
    }
  }

  safeJoin(root: string, relative: string): string {
    const cleaned = relative.replace(/\\/g, '/').replace(/^\/+/, '');
    const parts = cleaned.split('/');
    const safeParts: string[] = [];
    for (let i = 0; i < parts.length; i++) {
      const part = parts[i];
      if (part.length === 0 || part === '.') {
        continue;
      }
      if (part === '..') {
        if (safeParts.length > 0) {
          safeParts.pop();
        }
        continue;
      }
      safeParts.push(part);
    }
    const joined = safeParts.join('/');
    return joined.length > 0 ? `${root}/${joined}` : root;
  }
}
