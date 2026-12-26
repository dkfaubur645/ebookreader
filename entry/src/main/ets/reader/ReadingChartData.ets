import { Book, DailyBookStat } from '../model/Models';
import { dateKey } from '../common/Util';

export enum ReadingChartMetric {
  WORDS = 'words',
  SECONDS = 'seconds'
}

export interface ReadingDateRange {
  start: string;
  end: string;
}

export interface ReadingChartSeries {
  bookId: string;
  title: string;
  colorSlot: number;
  values: number[];
  total: number;
}

export interface ReadingChartData {
  dates: string[];
  series: ReadingChartSeries[];
  totals: number[];
  maxTotal: number;
  grandTotal: number;
  metric: ReadingChartMetric;
}

export interface ReadingChartStackSegment {
  bookId: string;
  title: string;
  colorSlot: number;
  value: number;
  stackStart: number;
  stackEnd: number;
}

export interface ReadingChartStackPoint {
  date: string;
  total: number;
  segments: ReadingChartStackSegment[];
}

export function parseLocalDateKey(value: string): Date | undefined {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(value);
  if (match === null) {
    return undefined;
  }
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  if (month < 1 || month > 12 || day < 1 || day > 31) {
    return undefined;
  }
  const date = new Date(year, month - 1, day, 12, 0, 0, 0);
  if (date.getFullYear() !== year || date.getMonth() !== month - 1 || date.getDate() !== day) {
    return undefined;
  }
  return date;
}

export function formatLocalDateKey(date: Date): string {
  return dateKey(date.getTime());
}

export function addLocalDays(value: string, deltaDays: number): string {
  const date = parseLocalDateKey(value);
  if (date === undefined) {
    return value;
  }
  date.setDate(date.getDate() + deltaDays);
  return formatLocalDateKey(date);
}

// Enumerates local calendar dates inclusively. Using Date's calendar fields at
// noon avoids DST 23/25-hour day mistakes; cross-month/year rollovers are
// handled by setDate rather than arithmetic on milliseconds.
export function enumerateDateKeys(startKey: string, endKey: string): string[] {
  const start = parseLocalDateKey(startKey);
  const end = parseLocalDateKey(endKey);
  const result: string[] = [];
  if (start === undefined || end === undefined || start.getTime() > end.getTime()) {
    return result;
  }
  const cursor = new Date(start.getFullYear(), start.getMonth(), start.getDate(), 12, 0, 0, 0);
  while (cursor.getTime() <= end.getTime()) {
    result.push(formatLocalDateKey(cursor));
    cursor.setDate(cursor.getDate() + 1);
  }
  return result;
}

export function resolveReadingDateRange(preset: string, todayKey: string,
  stats: DailyBookStat[], customStart: string = '', customEnd: string = ''): ReadingDateRange {
  const today = parseLocalDateKey(todayKey) !== undefined ? todayKey : dateKey(Date.now());
  if (preset === '7') {
    return { start: addLocalDays(today, -6), end: today };
  }
  if (preset === '30') {
    return { start: addLocalDays(today, -29), end: today };
  }
  if (preset === 'all') {
    let earliest = '';
    for (let i = 0; i < stats.length; i++) {
      if (parseLocalDateKey(stats[i].date) === undefined) {
        continue;
      }
      if (earliest.length === 0 || stats[i].date < earliest) {
        earliest = stats[i].date;
      }
    }
    let start = earliest.length > 0 ? earliest : addLocalDays(today, -29);
    if (start > today) {
      start = today;
    }
    return { start: start, end: today };
  }
  if (preset === 'custom' && parseLocalDateKey(customStart) !== undefined &&
    parseLocalDateKey(customEnd) !== undefined) {
    return customStart <= customEnd ?
      { start: customStart, end: customEnd } : { start: customEnd, end: customStart };
  }
  return { start: addLocalDays(today, -29), end: today };
}

function includeString(values: string[], value: string): boolean {
  return values.indexOf(value) >= 0;
}

// Builds a complete date axis (including zero-value days) and one series per
// book that has at least one positive value in the selected range. colorSlot
// comes from the stable books catalog order, not from rank, so hiding a legend
// entry or switching metric/range does not shuffle the other books' colors.
export function buildReadingChartData(stats: DailyBookStat[], books: Book[],
  startKey: string, endKey: string, metric: ReadingChartMetric): ReadingChartData {
  const dates = enumerateDateKeys(startKey, endKey);
  const catalogIds: string[] = [];
  const catalogTitles: string[] = [];
  for (let i = 0; i < books.length; i++) {
    if (!includeString(catalogIds, books[i].id)) {
      catalogIds.push(books[i].id);
      catalogTitles.push(books[i].title);
    }
  }
  for (let i = 0; i < stats.length; i++) {
    if (!includeString(catalogIds, stats[i].bookId)) {
      catalogIds.push(stats[i].bookId);
      catalogTitles.push(stats[i].bookId);
    }
  }
  const valuesByBook: number[][] = [];
  for (let i = 0; i < catalogIds.length; i++) {
    const values: number[] = [];
    for (let d = 0; d < dates.length; d++) {
      values.push(0);
    }
    valuesByBook.push(values);
  }
  for (let i = 0; i < stats.length; i++) {
    const stat = stats[i];
    const dateIndex = dates.indexOf(stat.date);
    const bookIndex = catalogIds.indexOf(stat.bookId);
    if (dateIndex < 0 || bookIndex < 0) {
      continue;
    }
    const value = metric === ReadingChartMetric.SECONDS ? stat.seconds : stat.words;
    valuesByBook[bookIndex][dateIndex] += Math.max(0, value);
  }
  const series: ReadingChartSeries[] = [];
  for (let i = 0; i < catalogIds.length; i++) {
    let total = 0;
    for (let d = 0; d < dates.length; d++) {
      total += valuesByBook[i][d];
    }
    if (total > 0) {
      series.push({
        bookId: catalogIds[i],
        title: catalogTitles[i],
        colorSlot: i,
        values: valuesByBook[i],
        total: total
      });
    }
  }
  series.sort((a: ReadingChartSeries, b: ReadingChartSeries): number => a.colorSlot - b.colorSlot);
  const totals: number[] = [];
  let maxTotal = 0;
  let grandTotal = 0;
  for (let d = 0; d < dates.length; d++) {
    let total = 0;
    for (let s = 0; s < series.length; s++) {
      total += series[s].values[d];
    }
    totals.push(total);
    grandTotal += total;
    if (total > maxTotal) {
      maxTotal = total;
    }
  }
  return {
    dates: dates,
    series: series,
    totals: totals,
    maxTotal: maxTotal,
    grandTotal: grandTotal,
    metric: metric
  };
}

export function filterReadingChartSeries(data: ReadingChartData, hiddenBookIds: string[]):
  ReadingChartData {
  const visible: ReadingChartSeries[] = [];
  for (let i = 0; i < data.series.length; i++) {
    if (!includeString(hiddenBookIds, data.series[i].bookId)) {
      visible.push(data.series[i]);
    }
  }
  const totals: number[] = [];
  let maxTotal = 0;
  let grandTotal = 0;
  for (let d = 0; d < data.dates.length; d++) {
    let total = 0;
    for (let s = 0; s < visible.length; s++) {
      total += visible[s].values[d];
    }
    totals.push(total);
    grandTotal += total;
    if (total > maxTotal) {
      maxTotal = total;
    }
  }
  return {
    dates: data.dates, series: visible, totals: totals, maxTotal: maxTotal,
    grandTotal: grandTotal, metric: data.metric
  };
}

// Returns one stack point per date. Hidden legend entries are excluded from
// stacking; each visible segment carries an absolute [stackStart, stackEnd]
// vertical interval so a Canvas bar/line renderer can draw without recomputing
// semantics. Zero-value segments are omitted.
export function buildReadingChartStack(data: ReadingChartData, hiddenBookIds: string[] = []):
  ReadingChartStackPoint[] {
  const points: ReadingChartStackPoint[] = [];
  for (let d = 0; d < data.dates.length; d++) {
    const segments: ReadingChartStackSegment[] = [];
    let total = 0;
    for (let s = 0; s < data.series.length; s++) {
      const series = data.series[s];
      if (includeString(hiddenBookIds, series.bookId)) {
        continue;
      }
      const value = series.values[d];
      if (value <= 0) {
        continue;
      }
      segments.push({
        bookId: series.bookId,
        title: series.title,
        colorSlot: series.colorSlot,
        value: value,
        stackStart: total,
        stackEnd: total + value
      });
      total += value;
    }
    points.push({ date: data.dates[d], total: total, segments: segments });
  }
  return points;
}

export function chartMetricLabel(metric: ReadingChartMetric): string {
  return metric === ReadingChartMetric.SECONDS ? '阅读时长（秒）' : '阅读字数';
}
