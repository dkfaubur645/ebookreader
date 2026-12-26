import {
  Annotation,
  AppData,
  AppSettings,
  Book,
  BookStat,
  Bookmark,
  DailyBookStat,
  DailyStat,
  ReadingProgress
} from '../model/Models';
import { SplitConfig } from '../split/SplitModels';

export const USER_DATA_SCHEMA: string = 'myane-reader-userdata';
export const USER_DATA_VERSION: number = 1;

export interface ExportBookRef {
  id: string;
  title: string;
  author: string;
  contentHash: string;
  group?: string;
}

export interface UserDataExport {
  schema: string;
  version: number;
  exportedAt: string;
  books: ExportBookRef[];
  folders?: string[];
  settings: AppSettings;
  progress: ReadingProgress[];
  bookmarks: Bookmark[];
  annotations: Annotation[];
  dailyStats: DailyStat[];
  dailyBookStats?: DailyBookStat[];
  bookStats: BookStat[];
  splitConfigs: SplitConfig[];
}

export function buildUserDataExport(data: AppData, splitConfigs: SplitConfig[],
  bookIds: string[] = []): UserDataExport {
  const all = bookIds.length === 0;
  const books: ExportBookRef[] = [];
  const progress: ReadingProgress[] = [];
  const bookmarks: Bookmark[] = [];
  const annotations: Annotation[] = [];
  const bookStats: BookStat[] = [];
  const dailyBookStats: DailyBookStat[] = Array.isArray(data.dailyBookStats) ? data.dailyBookStats : [];
  const configs: SplitConfig[] = [];
  const selected = new Set<string>();
  for (let i = 0; i < data.books.length; i++) {
    const book = data.books[i];
    if (!all && bookIds.indexOf(book.id) < 0) {
      continue;
    }
    selected.add(book.id);
    books.push({
      id: book.id,
      title: book.title,
      author: book.author,
      contentHash: book.contentHash,
      group: book.group
    });
    progress.push({
      bookId: book.id,
      chapterIndex: book.lastChapter,
      blockIndex: book.lastBlock,
      percent: book.progress,
      updatedAt: book.lastOpenedAt,
      charOffset: book.lastCharOffset,
      blockCharOffset: book.lastBlockCharOffset,
      totalCharCount: book.totalCharCount
    });
  }
  for (let i = 0; i < data.bookmarks.length; i++) {
    if (all || selected.has(data.bookmarks[i].bookId)) {
      bookmarks.push(data.bookmarks[i]);
    }
  }
  for (let i = 0; i < data.annotations.length; i++) {
    if (all || selected.has(data.annotations[i].bookId)) {
      annotations.push(data.annotations[i]);
    }
  }
  for (let i = 0; i < data.bookStats.length; i++) {
    if (all || selected.has(data.bookStats[i].bookId)) {
      bookStats.push(data.bookStats[i]);
    }
  }
  const exportedDailyBookStats: DailyBookStat[] = [];
  for (let i = 0; i < dailyBookStats.length; i++) {
    if (all || selected.has(dailyBookStats[i].bookId)) {
      exportedDailyBookStats.push(dailyBookStats[i]);
    }
  }
  for (let i = 0; i < splitConfigs.length; i++) {
    if (all || selected.has(splitConfigs[i].bookId)) {
      configs.push(splitConfigs[i]);
    }
  }
  return {
    schema: USER_DATA_SCHEMA,
    version: USER_DATA_VERSION,
    exportedAt: new Date().toISOString(),
    books: books,
    folders: data.folders.slice(),
    settings: data.settings,
    progress: progress,
    bookmarks: bookmarks,
    annotations: annotations,
    dailyStats: all ? data.dailyStats.slice() : [],
    dailyBookStats: exportedDailyBookStats,
    bookStats: bookStats,
    splitConfigs: configs
  };
}

export function isUserDataExport(value: UserDataExport | undefined): boolean {
  if (value === undefined) {
    return false;
  }
  return value.schema === USER_DATA_SCHEMA && value.version === USER_DATA_VERSION &&
    Array.isArray(value.progress) && Array.isArray(value.bookmarks) &&
    Array.isArray(value.annotations) && value.settings !== undefined;
}

export function describeExport(value: UserDataExport): string {
  return `备份包含 ${value.books.length} 本书的引用、${value.progress.length} 条进度、` +
    `${value.bookmarks.length} 个书签、${value.annotations.length} 条批注。`;
}
