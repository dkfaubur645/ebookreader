// Explicit, user-facing error types. Parsers and services never silently
// convert a broken or encrypted input into an empty book.

export class AppError extends Error {
  code: string;
  userMessage: string;

  constructor(code: string, userMessage: string, technicalMessage: string = '') {
    super(technicalMessage.length > 0 ? technicalMessage : userMessage);
    this.name = 'AppError';
    this.code = code;
    this.userMessage = userMessage;
  }
}

export class UnsupportedFormatError extends AppError {
  constructor(formatName: string, detail: string = '') {
    const tail: string = detail.length > 0 ? `（${detail}）` : '';
    super('UNSUPPORTED_FORMAT', `暂不支持该格式：${formatName}${tail}`, detail);
    this.name = 'UnsupportedFormatError';
  }
}

export class DrmProtectedError extends AppError {
  constructor(detail: string = '') {
    super('DRM_PROTECTED', '检测到 DRM/加密内容，无法解析。请导入无 DRM 的版本。', detail);
    this.name = 'DrmProtectedError';
  }
}

export class CorruptFileError extends AppError {
  constructor(detail: string = '') {
    super('CORRUPT_FILE', `文件损坏或结构无效${detail.length > 0 ? '：' + detail : ''}`, detail);
    this.name = 'CorruptFileError';
  }
}

export class FileTooLargeError extends AppError {
  constructor(limitBytes: number) {
    const mb: number = Math.round(limitBytes / 1024 / 1024 * 10) / 10;
    super('FILE_TOO_LARGE', `文件过大，超过当前安全上限 ${mb} MB。`, `limit=${limitBytes}`);
    this.name = 'FileTooLargeError';
  }
}

export class EncodingError extends AppError {
  offset: number;
  charText: string;

  constructor(message: string, offset: number = -1, charText: string = '') {
    super('ENCODING_ERROR', message, `${message}; offset=${offset}; char=${charText}`);
    this.name = 'EncodingError';
    this.offset = offset;
    this.charText = charText;
  }
}

export class CancelledError extends AppError {
  constructor(reason: string = '操作已取消') {
    super('CANCELLED', reason, reason);
    this.name = 'CancelledError';
  }
}

export class ConversionUnsupportedError extends AppError {
  constructor(message: string) {
    super('CONVERSION_UNSUPPORTED', message, message);
    this.name = 'ConversionUnsupportedError';
  }
}

export class SplitUnsupportedError extends AppError {
  constructor(message: string) {
    super('SPLIT_UNSUPPORTED', message, message);
    this.name = 'SplitUnsupportedError';
  }
}

export class ResourceNotFoundError extends AppError {
  constructor(detail: string = '') {
    super('RESOURCE_NOT_FOUND', `找不到所需资源${detail.length > 0 ? '：' + detail : ''}`, detail);
    this.name = 'ResourceNotFoundError';
  }
}

export function describeError(error: Object | null | undefined): string {
  if (error === null || error === undefined) {
    return '未知错误';
  }
  if (error instanceof AppError) {
    return error.userMessage;
  }
  if (error instanceof Error) {
    return error.message.length > 0 ? error.message : '未知错误';
  }
  return String(error);
}

export function errorCode(error: Object | null | undefined): string {
  if (error instanceof AppError) {
    return error.code;
  }
  return 'UNKNOWN';
}
