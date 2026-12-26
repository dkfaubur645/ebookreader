// Pure helpers shared by the image save-to-album / system-share code paths.
// These do not touch HarmonyOS kits so they can be unit tested under Node.

export const ALBUM_IMAGE_EXTENSIONS: string[] = [
  'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif'
];

export function imageFileExtension(fileName: string, fallbackPath: string = ''): string {
  const name = fileName.trim().length > 0 ? fileName.trim() : fallbackPath.trim();
  const dot = name.lastIndexOf('.');
  if (dot < 0 || dot === name.length - 1) {
    return '';
  }
  return name.substring(dot + 1).toLowerCase();
}

export function albumExtensionForImage(fileName: string, fallbackPath: string = ''): string {
  const ext = imageFileExtension(fileName, fallbackPath);
  return ALBUM_IMAGE_EXTENSIONS.indexOf(ext) >= 0 ? ext : '';
}

// UTD (uniform type descriptor) values from @ohos.data.uniformTypeDescriptor.
// Prefer a precise type where an enum constant exists; otherwise let ShareKit
// match the generic image type.
export function shareUtdForImage(fileName: string, fallbackPath: string = ''): string {
  const ext = imageFileExtension(fileName, fallbackPath);
  if (ext === 'jpg' || ext === 'jpeg') {
    return 'general.jpeg';
  }
  if (ext === 'png') {
    return 'general.png';
  }
  if (ext === 'gif') {
    return 'general.gif';
  }
  if (ext === 'bmp') {
    return 'com.microsoft.bmp';
  }
  if (ext === 'tif' || ext === 'tiff') {
    return 'general.tiff';
  }
  if (ext === 'ico') {
    return 'com.microsoft.ico';
  }
  return 'general.image';
}
