export enum EncodingName {
  AUTO = 'auto',
  UTF8 = 'utf-8',
  UTF8_BOM = 'utf-8-bom',
  GBK = 'gbk',
  GB18030 = 'gb18030',
  UTF16LE = 'utf-16le',
  UTF16BE = 'utf-16be'
}

export interface EncodedText {
  bytes: Uint8Array;
  encoding: EncodingName;
  bomWritten: boolean;
  replacedCount: number;
  skippedCount: number;
}

export interface DecodeResult {
  text: string;
  encoding: EncodingName;
  hadBom: boolean;
  errorCount: number;
}

export function outputEncodings(): EncodingName[] {
  return [
    EncodingName.UTF8,
    EncodingName.UTF8_BOM,
    EncodingName.GBK,
    EncodingName.GB18030,
    EncodingName.UTF16LE,
    EncodingName.UTF16BE
  ];
}

export function sourceEncodings(): EncodingName[] {
  return [
    EncodingName.AUTO,
    EncodingName.UTF8,
    EncodingName.GBK,
    EncodingName.GB18030,
    EncodingName.UTF16LE,
    EncodingName.UTF16BE
  ];
}

export function encodingLabel(encoding: EncodingName): string {
  switch (encoding) {
    case EncodingName.AUTO:
      return '自动检测';
    case EncodingName.UTF8:
      return 'UTF-8';
    case EncodingName.UTF8_BOM:
      return 'UTF-8 with BOM';
    case EncodingName.GBK:
      return 'GBK';
    case EncodingName.GB18030:
      return 'GB18030';
    case EncodingName.UTF16LE:
      return 'UTF-16LE';
    case EncodingName.UTF16BE:
      return 'UTF-16BE';
    default:
      return '未知编码';
  }
}

export function encodingFromString(value: string): EncodingName {
  if (value === EncodingName.AUTO) {
    return EncodingName.AUTO;
  }
  if (value === EncodingName.UTF8) {
    return EncodingName.UTF8;
  }
  if (value === EncodingName.UTF8_BOM) {
    return EncodingName.UTF8_BOM;
  }
  if (value === EncodingName.GBK) {
    return EncodingName.GBK;
  }
  if (value === EncodingName.GB18030) {
    return EncodingName.GB18030;
  }
  if (value === EncodingName.UTF16LE) {
    return EncodingName.UTF16LE;
  }
  if (value === EncodingName.UTF16BE) {
    return EncodingName.UTF16BE;
  }
  return EncodingName.AUTO;
}

export function isSourceEncoding(encoding: EncodingName): boolean {
  return encoding !== EncodingName.UTF8_BOM;
}

export function outputSupportsBom(encoding: EncodingName): boolean {
  return encoding === EncodingName.UTF8 || encoding === EncodingName.UTF8_BOM ||
    encoding === EncodingName.UTF16LE || encoding === EncodingName.UTF16BE;
}
