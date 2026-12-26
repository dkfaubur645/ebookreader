// Pure image header dimension probing. No HarmonyOS image API is assumed here:
// these parsers only read a small header from the extracted file bytes and let
// the Reader classify images by real resolution. Unknown/corrupt headers return
// undefined and the UI falls back to the old block-image layout.

export interface ImageDimensions {
  width: number;
  height: number;
  // 'png' | 'jpeg' | 'gif' | 'bmp' | 'webp' | 'svg'
  format: string;
}

function ascii(bytes: Uint8Array, offset: number, length: number): string {
  let text = '';
  for (let i = 0; i < length; i++) {
    if (offset + i >= bytes.length) {
      return '';
    }
    text += String.fromCharCode(bytes[offset + i]);
  }
  return text;
}

function u16LE(bytes: Uint8Array, offset: number): number {
  return bytes[offset] + bytes[offset + 1] * 256;
}

function u16BE(bytes: Uint8Array, offset: number): number {
  return bytes[offset] * 256 + bytes[offset + 1];
}

function u24LE(bytes: Uint8Array, offset: number): number {
  return bytes[offset] + bytes[offset + 1] * 256 + bytes[offset + 2] * 65536;
}

function u32LE(bytes: Uint8Array, offset: number): number {
  return bytes[offset] + bytes[offset + 1] * 256 + bytes[offset + 2] * 65536 +
    bytes[offset + 3] * 16777216;
}

function u32BE(bytes: Uint8Array, offset: number): number {
  return bytes[offset] * 16777216 + bytes[offset + 1] * 65536 + bytes[offset + 2] * 256 +
    bytes[offset + 3];
}

function i32LE(bytes: Uint8Array, offset: number): number {
  const raw = u32LE(bytes, offset);
  return raw >= 2147483648 ? raw - 4294967296 : raw;
}

function valid(width: number, height: number, format: string): ImageDimensions | undefined {
  if (!isFinite(width) || !isFinite(height) || width <= 0 || height <= 0) {
    return undefined;
  }
  return { width: Math.round(width), height: Math.round(height), format: format };
}

function isJpegStartOfFrame(marker: number): boolean {
  return (marker >= 0xC0 && marker <= 0xC3) || (marker >= 0xC5 && marker <= 0xC7) ||
    (marker >= 0xC9 && marker <= 0xCB) || (marker >= 0xCD && marker <= 0xCF);
}

function readPng(bytes: Uint8Array): ImageDimensions | undefined {
  if (bytes.length < 24) {
    return undefined;
  }
  const signature = '89504e470d0a1a0a';
  let hex = '';
  for (let i = 0; i < 8; i++) {
    hex += (bytes[i] < 16 ? '0' : '') + bytes[i].toString(16);
  }
  if (hex !== signature || ascii(bytes, 12, 4) !== 'IHDR') {
    return undefined;
  }
  return valid(u32BE(bytes, 16), u32BE(bytes, 20), 'png');
}

function readJpeg(bytes: Uint8Array): ImageDimensions | undefined {
  if (bytes.length < 4 || bytes[0] !== 0xFF || bytes[1] !== 0xD8) {
    return undefined;
  }
  let offset = 2;
  while (offset + 3 < bytes.length) {
    if (bytes[offset] !== 0xFF) {
      offset++;
      continue;
    }
    while (offset < bytes.length && bytes[offset] === 0xFF) {
      offset++;
    }
    if (offset >= bytes.length) {
      break;
    }
    const marker = bytes[offset];
    offset++;
    if (marker === 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
      continue;
    }
    if (marker === 0xD9 || marker === 0xDA) {
      break; // End or start-of-scan; SOF must precede SOS in a normal JPEG.
    }
    if (offset + 2 > bytes.length) {
      break;
    }
    const segmentLength = u16BE(bytes, offset);
    if (segmentLength < 2) {
      break;
    }
    if (isJpegStartOfFrame(marker)) {
      if (offset + 7 > bytes.length) {
        break;
      }
      // offset: length(2), precision(1), height(2), width(2)
      return valid(u16BE(bytes, offset + 5), u16BE(bytes, offset + 3), 'jpeg');
    }
    offset += segmentLength;
  }
  return undefined;
}

function readGif(bytes: Uint8Array): ImageDimensions | undefined {
  if (bytes.length < 10) {
    return undefined;
  }
  const header = ascii(bytes, 0, 6);
  if (header !== 'GIF87a' && header !== 'GIF89a') {
    return undefined;
  }
  return valid(u16LE(bytes, 6), u16LE(bytes, 8), 'gif');
}

function readBmp(bytes: Uint8Array): ImageDimensions | undefined {
  if (bytes.length < 26 || bytes[0] !== 0x42 || bytes[1] !== 0x4D) {
    return undefined;
  }
  const dibSize = u32LE(bytes, 14);
  if (dibSize === 12) {
    return valid(u16LE(bytes, 18), u16LE(bytes, 20), 'bmp');
  }
  if (dibSize >= 40 && bytes.length >= 26) {
    const width = i32LE(bytes, 18);
    const height = i32LE(bytes, 22);
    return valid(Math.abs(width), Math.abs(height), 'bmp');
  }
  return undefined;
}

function readWebp(bytes: Uint8Array): ImageDimensions | undefined {
  if (bytes.length < 30 || ascii(bytes, 0, 4) !== 'RIFF' || ascii(bytes, 8, 4) !== 'WEBP') {
    return undefined;
  }
  const chunk = ascii(bytes, 12, 4);
  if (chunk === 'VP8X') {
    const width = u24LE(bytes, 24) + 1;
    const height = u24LE(bytes, 27) + 1;
    return valid(width, height, 'webp');
  }
  if (chunk === 'VP8L') {
    if (bytes[20] !== 0x2F) {
      return undefined;
    }
    const bits = u32LE(bytes, 21);
    const width = (bits & 0x3FFF) + 1;
    const height = ((bits >>> 14) & 0x3FFF) + 1;
    return valid(width, height, 'webp');
  }
  if (chunk === 'VP8 ') {
    if (bytes[23] !== 0x9D || bytes[24] !== 0x01 || bytes[25] !== 0x2A) {
      return undefined;
    }
    const width = u16LE(bytes, 26) & 0x3FFF;
    const height = u16LE(bytes, 28) & 0x3FFF;
    return valid(width, height, 'webp');
  }
  return undefined;
}

// Reads width/height from the extracted file bytes. PNG/JPEG/GIF/BMP/WebP are
// parsed from their binary headers. Other formats return undefined.
export function readImageDimensions(bytes: Uint8Array): ImageDimensions | undefined {
  if (bytes === undefined || bytes === null || bytes.length < 2) {
    return undefined;
  }
  if (bytes[0] === 0x89 && bytes[1] === 0x50) {
    return readPng(bytes);
  }
  if (bytes[0] === 0xFF && bytes[1] === 0xD8) {
    return readJpeg(bytes);
  }
  if (bytes[0] === 0x47 && bytes[1] === 0x49) {
    return readGif(bytes);
  }
  if (bytes[0] === 0x42 && bytes[1] === 0x4D) {
    return readBmp(bytes);
  }
  if (bytes.length >= 12 && ascii(bytes, 0, 4) === 'RIFF' && ascii(bytes, 8, 4) === 'WEBP') {
    return readWebp(bytes);
  }
  return undefined;
}

function numericAttribute(tag: string, name: string): number {
  const expression = new RegExp(name + '\\s*=\\s*["\\\']\\s*([^"\\\']+?)\\s*["\\\']', 'i');
  const match = expression.exec(tag);
  if (match === null) {
    return 0;
  }
  const value = parseFloat(match[1]);
  return isFinite(value) && value > 0 ? value : 0;
}

// Best-effort SVG dimension extraction from its text header. Handles numeric
// width/height and falls back to the viewBox when dimensions are percentages
// or missing. It does not execute or fetch anything.
export function readSvgDimensions(svgText: string): ImageDimensions | undefined {
  const svgMatch = /<svg\b[^>]*>/i.exec(svgText);
  if (svgMatch === null) {
    return undefined;
  }
  const tag = svgMatch[0];
  const width = numericAttribute(tag, 'width');
  const height = numericAttribute(tag, 'height');
  if (width > 0 && height > 0) {
    return valid(width, height, 'svg');
  }
  const viewBox = /viewBox\s*=\s*["']\s*[-+0-9.eE]+\s+[-+0-9.eE]+\s+([0-9.eE+]+)\s+([0-9.eE+]+)\s*["']/i.exec(tag);
  if (viewBox !== null) {
    const viewWidth = parseFloat(viewBox[1]);
    const viewHeight = parseFloat(viewBox[2]);
    return valid(viewWidth, viewHeight, 'svg');
  }
  return undefined;
}
