import { BaseParser, ParserContext } from './FormatParser';
import { ParsedDocumentBuilder, makeEmptyMetadata } from './DocumentBuilder';
import { mimeFromExtension } from './ResourceHelper';
import {
  BlockKind,
  BookFormat,
  BookMetadata,
  ImageAsset,
  PlainDocument
} from '../model/Models';
import { CorruptFileError } from '../common/Errors';
import { MAX_ARCHIVE_INPUT_BYTES } from '../common/Constants';
import {
  fileBaseName,
  fileExtension,
  naturalCompare
} from '../common/Util';
import { ArchiveService } from '../services/ArchiveService';
import {
  fileSize,
  listFilesRecursive,
  removePathRecursive
} from '../services/FileService';

function isComicImage(path: string): boolean {
  const ext = fileExtension(path);
  return ext === 'jpg' || ext === 'jpeg' || ext === 'png' || ext === 'webp' || ext === 'bmp' ||
    ext === 'gif';
}

export class CbzParser extends BaseParser {
  readonly format: BookFormat = BookFormat.CBZ;
  readonly extensions: string[] = ['cbz'];

  protected async load(context: ParserContext): Promise<PlainDocument> {
    if (context.cancel !== undefined) {
      context.cancel.throwIfCancelled();
    }
    if (fileSize(context.filePath) > MAX_ARCHIVE_INPUT_BYTES) {
      throw new CorruptFileError('CBZ 文件超过安全大小上限');
    }
    const extractRoot = `${context.cacheDir}/extracted`;
    let files = listFilesRecursive(extractRoot).filter((path: string) => isComicImage(path));
    if (files.length === 0) {
      removePathRecursive(extractRoot);
      await ArchiveService.get().extractTo(context.filePath, extractRoot, context.cancel);
      files = listFilesRecursive(extractRoot).filter((path: string) => isComicImage(path));
    }
    if (files.length === 0) {
      throw new CorruptFileError('CBZ 压缩包内没有 JPG/PNG/WebP/BMP/GIF 图片');
    }
    files.sort((a: string, b: string): number => {
      return naturalCompare(a.substring(extractRoot.length + 1), b.substring(extractRoot.length + 1));
    });
    const builder = new ParsedDocumentBuilder();
    for (let i = 0; i < files.length; i++) {
      if (context.cancel !== undefined) {
        context.cancel.throwIfCancelled();
      }
      const pageNumber = i + 1;
      const chapterIndex = builder.addChapter(`第 ${pageNumber} 页`, 1);
      const relative = files[i].substring(extractRoot.length + 1);
      const ext = fileExtension(files[i]);
      const asset: ImageAsset = {
        id: `img_${builder.images.length}`,
        fileName: fileBaseName(files[i]),
        originalHref: relative,
        path: files[i],
        mimeType: mimeFromExtension(ext),
        alt: `漫画第 ${pageNumber} 页`,
        width: 0,
        height: 0
      };
      builder.ensureImage(asset);
      builder.addImage(chapterIndex, asset, asset.alt);
    }
    builder.setTocFromChapters();
    const metadata: BookMetadata = makeEmptyMetadata(BookFormat.CBZ, context.bookTitle);
    metadata.description = `图片漫画，共 ${files.length} 页`;
    metadata.coverPath = builder.images.length > 0 ? builder.images[0].path : '';
    return builder.build(metadata);
  }
}
