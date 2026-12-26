import { AppData, DailyBookStat } from '../model/Models';
import { AppService } from './AppService';
import { saveBytesWithPicker } from './FileService';
import { EncodingCodec } from '../encoding/EncodingCodec';
import { EncodingName } from '../encoding/EncodingTypes';
import { UnencodablePolicy } from '../model/Options';
import { dateKey } from '../common/Util';
import { wordsPerMinute } from './StatsService';

export enum ReadingHistoryExportFormat {
  CSV = 'csv',
  JSON = 'json'
}

export interface ReadingHistoryRecord {
  date: string;
  bookId: string;
  bookTitle: string;
  words: number;
  seconds: number;
  averageWordsPerMinute: number;
  progressPercent: number;
  updatedAt: number;
}

export interface ReadingHistoryTotals {
  recordCount: number;
  words: number;
  seconds: number;
  averageWordsPerMinute: number;
}

export interface ReadingHistoryData {
  startDate: string;
  endDate: string;
  records: ReadingHistoryRecord[];
  totals: ReadingHistoryTotals;
}

export interface ReadingHistoryDateRange {
  startDate: string;
  endDate: string;
}

export interface ReadingHistoryJsonExport {
  schema: string;
  version: number;
  exportedAt: string;
  range: ReadingHistoryDateRange;
  totals: ReadingHistoryTotals;
  records: ReadingHistoryRecord[];
}

function titleFor(data: AppData, bookId: string): string {
  for (let i = 0; i < data.books.length; i++) {
    if (data.books[i].id === bookId) {
      return data.books[i].title;
    }
  }
  return bookId;
}

function round1(value: number): number {
  return Math.round(value * 10) / 10;
}

function compareRecord(a: ReadingHistoryRecord, b: ReadingHistoryRecord): number {
  if (a.date !== b.date) {
    return a.date < b.date ? -1 : 1;
  }
  if (a.bookTitle !== b.bookTitle) {
    return a.bookTitle < b.bookTitle ? -1 : 1;
  }
  return a.bookId < b.bookId ? -1 : (a.bookId > b.bookId ? 1 : 0);
}

// Converts daily per-book buckets into the export rows used by CSV/JSON and
// the chart page. Optional yyyy-mm-dd bounds filter inclusively. All speeds use
// the same effective-time denominator as StatsService.
export function buildReadingHistoryData(data: AppData, startDate: string = '',
  endDate: string = ''): ReadingHistoryData {
  const records: ReadingHistoryRecord[] = [];
  const rows: DailyBookStat[] = Array.isArray(data.dailyBookStats) ? data.dailyBookStats : [];
  let totalWords = 0;
  let totalSeconds = 0;
  for (let i = 0; i < rows.length; i++) {
    const row = rows[i];
    if (startDate.length > 0 && row.date < startDate) {
      continue;
    }
    if (endDate.length > 0 && row.date > endDate) {
      continue;
    }
    const words = Math.max(0, Math.round(row.words));
    const seconds = Math.max(0, Math.round(row.seconds));
    records.push({
      date: row.date,
      bookId: row.bookId,
      bookTitle: titleFor(data, row.bookId),
      words: words,
      seconds: seconds,
      averageWordsPerMinute: wordsPerMinute(words, seconds),
      progressPercent: round1(Math.max(0, Math.min(1, row.progress)) * 100),
      updatedAt: row.updatedAt
    });
    totalWords += words;
    totalSeconds += seconds;
  }
  records.sort(compareRecord);
  return {
    startDate: startDate,
    endDate: endDate,
    records: records,
    totals: {
      recordCount: records.length,
      words: totalWords,
      seconds: totalSeconds,
      averageWordsPerMinute: wordsPerMinute(totalWords, totalSeconds)
    }
  };
}

function csvEscape(value: string): string {
  if (value.indexOf('"') >= 0 || value.indexOf(',') >= 0 || value.indexOf('\n') >= 0 ||
    value.indexOf('\r') >= 0) {
    return '"' + value.replace(/"/g, '""') + '"';
  }
  return value;
}

export function buildReadingHistoryCsv(data: ReadingHistoryData): string {
  const lines: string[] = [];
  lines.push('日期,书名,阅读字数,阅读时长(秒),平均速度(字/分钟),进度(%),更新时间');
  for (let i = 0; i < data.records.length; i++) {
    const row = data.records[i];
    lines.push([
      csvEscape(row.date),
      csvEscape(row.bookTitle),
      `${row.words}`,
      `${row.seconds}`,
      `${row.averageWordsPerMinute}`,
      `${row.progressPercent}`,
      `${row.updatedAt}`
    ].join(','));
  }
  lines.push('');
  lines.push(`合计,,${data.totals.words},${data.totals.seconds},${data.totals.averageWordsPerMinute},,`);
  return lines.join('\r\n') + '\r\n';
}

export function buildReadingHistoryJson(data: ReadingHistoryData, exportedAt: string = ''): string {
  const payload: ReadingHistoryJsonExport = {
    schema: 'myane-reading-history',
    version: 1,
    exportedAt: exportedAt.length > 0 ? exportedAt : new Date().toISOString(),
    range: { startDate: data.startDate, endDate: data.endDate },
    totals: data.totals,
    records: data.records
  };
  return JSON.stringify(payload, null, 2);
}

export function readingHistoryFileName(format: ReadingHistoryExportFormat,
  nowMs: number = Date.now()): string {
  return `myane-reading-history-${dateKey(nowMs)}.${format}`;
}

// Saves through the system file picker. An empty return means the user
// cancelled; actual I/O/encoding errors are thrown to the caller for a clear
// message. CSV includes a UTF-8 BOM so spreadsheet tools detect Chinese text.
export async function exportReadingHistory(format: ReadingHistoryExportFormat,
  startDate: string = '', endDate: string = ''): Promise<string> {
  const data = buildReadingHistoryData(AppService.get().getData(), startDate, endDate);
  let text = '';
  let withBom = false;
  if (format === ReadingHistoryExportFormat.JSON) {
    text = buildReadingHistoryJson(data);
  } else {
    text = buildReadingHistoryCsv(data);
    withBom = true;
  }
  const encoded = EncodingCodec.get().encode(text, EncodingName.UTF8, withBom,
    UnencodablePolicy.REPLACE);
  return saveBytesWithPicker(AppService.get().getContext(), readingHistoryFileName(format),
    encoded.bytes);
}
