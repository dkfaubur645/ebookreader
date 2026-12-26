import { util } from '@kit.ArkTS';
import { ImageAsset, DiagnosticLevel } from '../model/Models';
import { ParserContext } from './FormatParser';
import { ParsedDocumentBuilder } from './DocumentBuilder';
import { fileBaseName, fileExtension } from '../common/Util';
import { ensureDir, pathExists, writeBytes } from '../services/FileService';
import { fileIo as fs } from '@kit.CoreFileKit';
import { ImageDimensions, readImageDimensions } from './ImageDimensions';

export interface DataUriPayload {
  mimeType: string;
  bytes: Uint8Array;
  extension: string;
}

// Reads only the header area of an extracted image. This is enough for the
// PNG/JPEG/GIF/BMP/WebP/SVG dimension readers and avoids decoding full image
// files while parsing large books.
export function readImageDimensionsFromFile(path: string): ImageDimensions | undefined {
  try {
    const stat = fs.statSync(path);
    if (stat.size <= 0) {
      return undefined;
    }
    const limit = Math.min(stat.size, 65536);
    const bytes = new Uint8Array(limit);
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    let total = 0;
    try {
      while (total < limit) {
        const desired = Math.min(limit - total, 8192);
        const buffer = new ArrayBuffer(desired);
        const read = fs.readSync(file.fd, buffer, { length: desired });
        if (read <= 0) {
          break;
        }
        bytes.set(new Uint8Array(buffer, 0, read), total);
        total += read;
      }
    } finally {
      fs.closeSync(file);
    }
    return readImageDimensions(bytes.subarray(0, total));
  } catch (error) {
    return undefined;
  }
}

// Parser-independent hydration for formats that construct ImageAsset records
// directly (CBZ/DOCX/MOBI/FB2/ODT/RTF). Unknown/corrupt headers remain 0/0 and
// the Reader falls back to its old safe block-image layout.
export function hydrateImageDimensions(images: ImageAsset[]): void {
  for (let i = 0; i < images.length; i++) {
    if (images[i].width > 0 && images[i].height > 0) {
      continue;
    }
    const dimensions = readImageDimensionsFromFile(images[i].path);
    if (dimensions !== undefined) {
      images[i].width = dimensions.width;
      images[i].height = dimensions.height;
    }
  }
}

export function mimeFromExtension(ext: string): string {
  const lower = ext.toLowerCase();
  if (lower === 'jpg' || lower === 'jpeg') {
    return 'image/jpeg';
  }
  if (lower === 'png') {
    return 'image/png';
  }
  if (lower === 'gif') {
    return 'image/gif';
  }
  if (lower === 'webp') {
    return 'image/webp';
  }
  if (lower === 'bmp') {
    return 'image/bmp';
  }
  if (lower === 'svg') {
    return 'image/svg+xml';
  }
  return 'application/octet-stream';
}

export function extensionFromMime(mime: string): string {
  const lower = mime.toLowerCase();
  if (lower === 'image/jpeg' || lower === 'image/jpg') {
    return 'jpg';
  }
  if (lower === 'image/png') {
    return 'png';
  }
  if (lower === 'image/gif') {
    return 'gif';
  }
  if (lower === 'image/webp') {
    return 'webp';
  }
  if (lower === 'image/bmp') {
    return 'bmp';
  }
  if (lower === 'image/svg+xml') {
    return 'svg';
  }
  return 'bin';
}

export function parseDataUri(uri: string): DataUriPayload | undefined {
  if (!uri.startsWith('data:')) {
    return undefined;
  }
  const comma = uri.indexOf(',');
  if (comma < 0) {
    return undefined;
  }
  const header = uri.substring(5, comma);
  const payload = uri.substring(comma + 1);
  if (header.toLowerCase().indexOf(';base64') < 0) {
    return undefined;
  }
  const mime = header.split(';')[0].trim().toLowerCase();
  if (!mime.startsWith('image/')) {
    return undefined;
  }
  try {
    const helper = new util.Base64Helper();
    let cleaned = payload.replace(/\s+/g, '');
    const bytes = helper.decodeSync(cleaned);
    return {
      mimeType: mime,
      bytes: bytes,
      extension: extensionFromMime(mime)
    };
  } catch (error) {
    return undefined;
  }
}

export function cleanRelativeHref(href: string): string {
  let value = href.trim();
  const hash = value.indexOf('#');
  if (hash >= 0) {
    value = value.substring(0, hash);
  }
  const query = value.indexOf('?');
  if (query >= 0) {
    value = value.substring(0, query);
  }
  try {
    value = decodeURIComponent(value);
  } catch (error) {
    // Keep the original text if it is not valid percent encoding.
  }
  return value.replace(/\\/g, '/').replace(/^\.\//, '');
}

function safeRelativePath(value: string): string {
  const parts = value.replace(/^\/+/, '').split('/');
  const kept: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    if (part.length === 0 || part === '.') {
      continue;
    }
    if (part === '..') {
      if (kept.length > 0) {
        kept.pop();
      }
      continue;
    }
    kept.push(part);
  }
  return kept.join('/');
}

function collapsePath(value: string): string {
  const parts = value.replace(/\\/g, '/').split('/');
  const kept: string[] = [];
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    if (part.length === 0 || part === '.') {
      continue;
    }
    if (part === '..') {
      if (kept.length > 0) {
        kept.pop();
      }
      continue;
    }
    kept.push(part);
  }
  return '/' + kept.join('/');
}

// Resolve a relative image reference against a directory and, when not found
// there, against the optional companion resources directory.
export function resolveLocalImagePath(context: ParserContext, href: string, baseDir: string = ''): string {
  const cleaned = safeRelativePath(cleanRelativeHref(href));
  if (cleaned.length === 0) {
    return '';
  }
  const candidates: string[] = [];
  if (baseDir.length > 0) {
    const candidate = collapsePath(`${baseDir}/${cleanRelativeHref(href)}`);
    const cacheRoot = collapsePath(context.cacheDir);
    if (candidate === cacheRoot || candidate.startsWith(`${cacheRoot}/`)) {
      candidates.push(candidate);
    }
  }
  if (context.resourcesDir.length > 0) {
    const relative = safeRelativePath(cleanRelativeHref(href));
    candidates.push(`${context.resourcesDir}/${relative}`);
    candidates.push(`${context.resourcesDir}/${fileBaseName(relative)}`);
  }
  for (let i = 0; i < candidates.length; i++) {
    if (pathExists(candidates[i])) {
      return candidates[i];
    }
  }
  return '';
}

export function addImageByHref(builder: ParsedDocumentBuilder, context: ParserContext, href: string,
  alt: string, baseDir: string = ''): ImageAsset | undefined {
  const trimmed = href.trim();
  if (trimmed.length === 0) {
    return undefined;
  }
  for (let i = 0; i < builder.images.length; i++) {
    if (builder.images[i].originalHref === trimmed) {
      return builder.images[i];
    }
  }
  const id = `img_${builder.images.length}`;
  if (trimmed.startsWith('data:')) {
    const payload = parseDataUri(trimmed);
    if (payload === undefined) {
      builder.addDiagnostic(DiagnosticLevel.WARNING, 'IMAGE_DATA_URI_INVALID', '有一张内嵌 data URI 图片无法解码。');
      return undefined;
    }
    const directory = `${context.cacheDir}/images`;
    ensureDir(directory);
    const path = `${directory}/${id}.${payload.extension}`;
    try {
      writeBytes(path, payload.bytes);
    } catch (error) {
      builder.addDiagnostic(DiagnosticLevel.WARNING, 'IMAGE_WRITE_FAILED', '内嵌图片写入缓存失败。');
      return undefined;
    }
    const dimensions = readImageDimensions(payload.bytes);
    const asset: ImageAsset = {
      id: id,
      fileName: `${id}.${payload.extension}`,
      originalHref: trimmed,
      path: path,
      mimeType: payload.mimeType,
      alt: alt,
      width: dimensions !== undefined ? dimensions.width : 0,
      height: dimensions !== undefined ? dimensions.height : 0
    };
    builder.ensureImage(asset);
    return asset;
  }
  if (/^[a-zA-Z][a-zA-Z0-9+.-]*:/.test(trimmed) && !/^file:/i.test(trimmed)) {
    builder.addDiagnostic(DiagnosticLevel.INFO, 'REMOTE_IMAGE_SKIPPED',
      '已跳过需要联网的远程图片（应用保持离线）。');
    return undefined;
  }
  let path = '';
  if (/^file:/i.test(trimmed)) {
    let candidate = trimmed.replace(/^file:\/\//i, '');
    try {
      candidate = decodeURIComponent(candidate);
    } catch (error) {
      // use raw candidate
    }
    if (pathExists(candidate)) {
      path = candidate;
    }
  } else {
    path = resolveLocalImagePath(context, trimmed, baseDir);
  }
  if (path.length === 0) {
    builder.addDiagnostic(DiagnosticLevel.INFO, 'IMAGE_NOT_FOUND',
      `未找到相对图片资源：${trimmed}（请与文档一同多选导入）。`);
    return undefined;
  }
  const ext = fileExtension(path);
  const dimensions = readImageDimensionsFromFile(path);
  const asset: ImageAsset = {
    id: id,
    fileName: fileBaseName(path),
    originalHref: trimmed,
    path: path,
    mimeType: mimeFromExtension(ext),
    alt: alt,
    width: dimensions !== undefined ? dimensions.width : 0,
    height: dimensions !== undefined ? dimensions.height : 0
  };
  builder.ensureImage(asset);
  return asset;
}

// Keep the fs import referenced in environments that tree-shake imports.
export function localImageExists(path: string): boolean {
  try {
    return fs.accessSync(path);
  } catch (error) {
    return false;
  }
}
