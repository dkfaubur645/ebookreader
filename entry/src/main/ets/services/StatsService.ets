import {
  AppData,
  Book,
  BookStat,
  DailyStat
} from '../model/Models';
import { dateKey } from '../common/Util';

export interface ReadingStatsSummary {
  totalSeconds: number;
  totalPages: number;
  totalWords: number;
  todaySeconds: number;
  todayPages: number;
  todayWords: number;
  streakDays: number;
  activeDays: number;
  // Words per minute over all effective reading time. 0 means "not available"
  // (there were no effective seconds); the UI displays it as "—".
  averageWordsPerMinute: number;
  recentWordsPerMinute: number;
  recentSeconds: number;
  recentWords: number;
  recentAt: number;
}

export interface BookReadingMetrics {
  bookId: string;
  totalSeconds: number;
  totalPages: number;
  totalWords: number;
  averageWordsPerMinute: number;
  lastSessionSeconds: number;
  lastSessionWords: number;
  lastSessionAt: number;
  lastSessionWordsPerMinute: number;
}

export interface LatestSessionSummary {
  bookId: string;
  seconds: number;
  words: number;
  at: number;
}

// All speed metrics use the same numerator/denominator: countable words read
// during effective foreground + non-idle time, divided by that effective time.
// A zero denominator returns 0 so callers never divide by zero.
export function wordsPerMinute(words: number, seconds: number): number {
  if (!isFinite(words) || !isFinite(seconds) || words <= 0 || seconds <= 0) {
    return 0;
  }
  return Math.round((words * 60 / seconds) * 10) / 10;
}

export function formatSpeed(words: number, seconds: number): string {
  const speed = wordsPerMinute(words, seconds);
  if (speed <= 0) {
    return '—';
  }
  return `${speed.toFixed(1)} 字/分钟`;
}

export function findBookStat(stats: BookStat[], bookId: string): BookStat | undefined {
  for (let i = 0; i < stats.length; i++) {
    if (stats[i].bookId === bookId) {
      return stats[i];
    }
  }
  return undefined;
}

export function findBookReadingMetrics(data: AppData, bookId: string): BookReadingMetrics {
  const stat = findBookStat(data.bookStats, bookId);
  if (stat === undefined) {
    return {
      bookId: bookId, totalSeconds: 0, totalPages: 0, totalWords: 0,
      averageWordsPerMinute: 0, lastSessionSeconds: 0, lastSessionWords: 0,
      lastSessionAt: 0, lastSessionWordsPerMinute: 0
    };
  }
  const lastSeconds = stat.lastSessionSeconds !== undefined ? stat.lastSessionSeconds : 0;
  const lastWords = stat.lastSessionWords !== undefined ? stat.lastSessionWords : 0;
  return {
    bookId: bookId,
    totalSeconds: stat.seconds,
    totalPages: stat.pages,
    totalWords: stat.words,
    averageWordsPerMinute: wordsPerMinute(stat.words, stat.seconds),
    lastSessionSeconds: lastSeconds,
    lastSessionWords: lastWords,
    lastSessionAt: stat.lastSessionAt !== undefined ? stat.lastSessionAt : 0,
    lastSessionWordsPerMinute: wordsPerMinute(lastWords, lastSeconds)
  };
}

export function latestReadingSession(data: AppData): LatestSessionSummary | undefined {
  let best: BookStat | undefined = undefined;
  for (let i = 0; i < data.bookStats.length; i++) {
    const stat = data.bookStats[i];
    const at = stat.lastSessionAt !== undefined ? stat.lastSessionAt : 0;
    const seconds = stat.lastSessionSeconds !== undefined ? stat.lastSessionSeconds : 0;
    if (at <= 0 || seconds <= 0) {
      continue;
    }
    if (best === undefined ||
      at > (best.lastSessionAt !== undefined ? best.lastSessionAt : 0)) {
      best = stat;
    }
  }
  if (best === undefined) {
    return undefined;
  }
  return {
    bookId: best.bookId,
    seconds: best.lastSessionSeconds !== undefined ? best.lastSessionSeconds : 0,
    words: best.lastSessionWords !== undefined ? best.lastSessionWords : 0,
    at: best.lastSessionAt !== undefined ? best.lastSessionAt : 0
  };
}

function sumDaily(data: AppData): DailyStat[] {
  if (Array.isArray(data.dailyStats) && data.dailyStats.length > 0) {
    return data.dailyStats;
  }
  // Graceful fallback for a migrated backup that only contains dailyBookStats.
  const totals: DailyStat[] = [];
  if (Array.isArray(data.dailyBookStats)) {
    for (let i = 0; i < data.dailyBookStats.length; i++) {
      const row = data.dailyBookStats[i];
      let day: DailyStat | undefined = undefined;
      for (let j = 0; j < totals.length; j++) {
        if (totals[j].date === row.date) {
          day = totals[j];
          break;
        }
      }
      if (day === undefined) {
        day = { date: row.date, seconds: 0, pages: 0, words: 0 };
        totals.push(day);
      }
      day.seconds += row.seconds;
      day.pages += row.pages;
      day.words += row.words;
    }
  }
  return totals;
}

export function summarizeStats(data: AppData, nowMs: number = Date.now()): ReadingStatsSummary {
  let totalSeconds = 0;
  let totalPages = 0;
  let totalWords = 0;
  const today = dateKey(nowMs);
  let todaySeconds = 0;
  let todayPages = 0;
  let todayWords = 0;
  const activeDays = new Set<string>();
  const daily = sumDaily(data);
  for (let i = 0; i < daily.length; i++) {
    const stat = daily[i];
    totalSeconds += stat.seconds;
    totalPages += stat.pages;
    totalWords += stat.words;
    if (stat.date === today) {
      todaySeconds += stat.seconds;
      todayPages += stat.pages;
      todayWords += stat.words;
    }
    if (stat.seconds > 0 || stat.pages > 0 || stat.words > 0) {
      activeDays.add(stat.date);
    }
  }
  let streak = 0;
  const cursor = new Date(nowMs);
  cursor.setHours(12, 0, 0, 0);
  if (!activeDays.has(dateKey(cursor.getTime()))) {
    cursor.setDate(cursor.getDate() - 1);
  }
  while (activeDays.has(dateKey(cursor.getTime()))) {
    streak++;
    cursor.setDate(cursor.getDate() - 1);
  }
  const recent = latestReadingSession(data);
  return {
    totalSeconds: totalSeconds,
    totalPages: totalPages,
    totalWords: totalWords,
    todaySeconds: todaySeconds,
    todayPages: todayPages,
    todayWords: todayWords,
    streakDays: streak,
    activeDays: activeDays.size,
    averageWordsPerMinute: wordsPerMinute(totalWords, totalSeconds),
    recentWordsPerMinute: recent !== undefined ? wordsPerMinute(recent.words, recent.seconds) : 0,
    recentSeconds: recent !== undefined ? recent.seconds : 0,
    recentWords: recent !== undefined ? recent.words : 0,
    recentAt: recent !== undefined ? recent.at : 0
  };
}

// The book title for export/UI is resolved separately (AppService.getBook).
export function bookTitle(books: Book[], bookId: string): string {
  for (let i = 0; i < books.length; i++) {
    if (books[i].id === bookId) {
      return books[i].title;
    }
  }
  return bookId;
}
