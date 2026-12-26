import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { systemShare } from '@kit.ShareKit';
import { AppError, describeError } from '../common/Errors';
import { MAX_TEXT_CHUNK_BYTES } from '../common/Constants';
import { sleep, safeFileName, stripExtension } from '../common/Util';
import { albumExtensionForImage, shareUtdForImage } from '../common/ImageOutputUtil';
import { pathExists, uriForPath } from './FileService';

async function copyToAuthorizedUri(sourcePath: string, destinationUri: string): Promise<void> {
  const source = fs.openSync(sourcePath, fs.OpenMode.READ_ONLY);
  try {
    const destination = fs.openSync(destinationUri, fs.OpenMode.WRITE_ONLY);
    try {
      while (true) {
        const buffer = new ArrayBuffer(MAX_TEXT_CHUNK_BYTES);
        const read = fs.readSync(source.fd, buffer, { length: MAX_TEXT_CHUNK_BYTES });
        if (read <= 0) {
          break;
        }
        fs.writeSync(destination.fd, buffer.slice(0, read));
        await sleep(0);
      }
    } finally {
      fs.closeSync(destination);
    }
  } finally {
    fs.closeSync(source);
  }
}

/**
 * Save a sandbox image into the system photo library via the API 12+
 * user-confirmation dialog. Returns false when the user dismisses the dialog.
 * No photo-library permission is declared or requested; the returned URI is
 * already authorized for this app to write.
 */
export async function saveImageToAlbum(context: common.UIAbilityContext, sourcePath: string,
  fileName: string): Promise<boolean> {
  if (!pathExists(sourcePath)) {
    throw new AppError('IMAGE_SOURCE_MISSING', '图片文件不存在，请重新打开书籍后再试。');
  }
  const extension = albumExtensionForImage(fileName, sourcePath);
  if (extension.length === 0) {
    throw new AppError('IMAGE_ALBUM_UNSUPPORTED', '当前图片格式不支持保存到相册，请使用“保存图片到文件”。');
  }
  const titleSource = fileName.trim().length > 0 ? fileName : sourcePath;
  const title = stripExtension(safeFileName(titleSource, 'image.jpg', 90));
  const config: photoAccessHelper.PhotoCreationConfig = {
    title: title,
    fileNameExtension: extension,
    photoType: photoAccessHelper.PhotoType.IMAGE
  };
  let targets: string[] = [];
  try {
    const helper = photoAccessHelper.getPhotoAccessHelper(context);
    targets = await helper.showAssetsCreationDialog([uriForPath(sourcePath)], [config]);
  } catch (error) {
    throw new AppError('IMAGE_ALBUM_DIALOG_FAILED', `无法打开相册保存确认：${describeError(error as Object)}`);
  }
  if (targets === undefined || targets === null || targets.length === 0 || targets[0].length === 0) {
    return false;
  }
  try {
    await copyToAuthorizedUri(sourcePath, targets[0]);
  } catch (error) {
    throw new AppError('IMAGE_ALBUM_WRITE_FAILED', `写入相册失败：${describeError(error as Object)}`);
  }
  return true;
}

/**
 * Open the HarmonyOS system share panel (Share Kit) with this sandbox image.
 * The resolved promise only means the panel was shown; the target app chosen
 * and its result are controlled by the system share UI.
 */
export async function shareImageWithSystem(context: common.UIAbilityContext, sourcePath: string,
  fileName: string, description: string = ''): Promise<void> {
  if (!pathExists(sourcePath)) {
    throw new AppError('IMAGE_SOURCE_MISSING', '图片文件不存在，请重新打开书籍后再试。');
  }
  const title = safeFileName(fileName.trim().length > 0 ? fileName : sourcePath, 'image', 90);
  const record: systemShare.SharedRecord = {
    utd: shareUtdForImage(fileName, sourcePath),
    uri: uriForPath(sourcePath),
    title: title
  };
  const desc = description.trim();
  if (desc.length > 0) {
    record.description = desc.substring(0, 180);
  }
  try {
    const data = new systemShare.SharedData(record);
    const controller = new systemShare.ShareController(data);
    await controller.show(context, {
      selectionMode: systemShare.SelectionMode.SINGLE,
      previewMode: systemShare.SharePreviewMode.DETAIL
    });
  } catch (error) {
    throw new AppError('IMAGE_SHARE_FAILED', `无法打开系统分享：${describeError(error as Object)}`);
  }
}
