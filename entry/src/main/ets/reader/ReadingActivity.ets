import { dateKey } from '../common/Util';

export interface ReadingDayMilliseconds {
  date: string;
  milliseconds: number;
}

export interface ReadingDaySeconds {
  date: string;
  seconds: number;
}

export interface ReadingActivityDelta {
  seconds: number;
  byDay: ReadingDaySeconds[];
}

// Splits a wall-clock interval at local midnights. ReadingActivityTracker only
// passes intervals that are eligible (foreground + visible + not idle); this
// helper guarantees midnight and year/month boundaries are attributed to the
// correct local day.
export function splitIntervalByLocalDay(startMs: number, endMs: number): ReadingDayMilliseconds[] {
  const result: ReadingDayMilliseconds[] = [];
  if (!isFinite(startMs) || !isFinite(endMs) || endMs <= startMs) {
    return result;
  }
  let cursor = startMs;
  while (cursor < endMs) {
    const date = new Date(cursor);
    const nextMidnight = new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1,
      0, 0, 0, 0).getTime();
    if (nextMidnight <= cursor) {
      break;
    }
    const segmentEnd = Math.min(endMs, nextMidnight);
    if (segmentEnd <= cursor) {
      break;
    }
    result.push({ date: dateKey(cursor), milliseconds: segmentEnd - cursor });
    cursor = segmentEnd;
  }
  return result;
}

// Pure, event-driven active reading timer. It never reads the system clock
// itself: the caller supplies `now` (Date.now()), which makes idle expiry,
// background pauses and midnight splitting deterministic in unit tests.
//
// Eligibility requires:
//   foreground === true && pageVisible === true
//   and (idle threshold == 0 or now - lastInteractionAt < threshold).
// Backgrounding, hiding the page or leaving the reader calls the matching
// setter, which settles the eligible time up to `now` and stops accrual.
export class ReadingActivityTracker {
  private foreground: boolean = false;
  private pageVisible: boolean = false;
  private idleThresholdMs: number = 60000;
  private lastInteractionAt: number = 0;
  private lastAccrualAt: number = 0;
  private pending: ReadingDayMilliseconds[] = [];

  constructor(idleThresholdSeconds: number = 60) {
    this.idleThresholdMs = Math.max(0, Math.floor(idleThresholdSeconds)) * 1000;
  }

  setIdleThresholdSeconds(seconds: number): void {
    const safe = Math.max(0, Math.floor(isFinite(seconds) ? seconds : 60));
    this.idleThresholdMs = safe * 1000;
  }

  getIdleThresholdSeconds(): number {
    return Math.floor(this.idleThresholdMs / 1000);
  }

  isForeground(): boolean {
    return this.foreground;
  }

  isPageVisible(): boolean {
    return this.pageVisible;
  }

  isIdle(now: number): boolean {
    if (this.idleThresholdMs <= 0 || this.lastInteractionAt <= 0) {
      return false;
    }
    return now - this.lastInteractionAt >= this.idleThresholdMs;
  }

  isEligible(now: number): boolean {
    return this.foreground && this.pageVisible && !this.isIdle(now);
  }

  private addAccrued(startMs: number, endMs: number): void {
    const parts = splitIntervalByLocalDay(startMs, endMs);
    for (let i = 0; i < parts.length; i++) {
      let existing: ReadingDayMilliseconds | undefined = undefined;
      for (let j = 0; j < this.pending.length; j++) {
        if (this.pending[j].date === parts[i].date) {
          existing = this.pending[j];
          break;
        }
      }
      if (existing !== undefined) {
        existing.milliseconds += parts[i].milliseconds;
      } else {
        this.pending.push({ date: parts[i].date, milliseconds: parts[i].milliseconds });
      }
    }
  }

  // Accrues eligible time up to `now`. Crucially, if the idle deadline was
  // crossed, accrual stops exactly at lastInteractionAt + threshold, never
  // including the idle gap. If this was already crossed, lastAccrualAt is
  // cleared so later ticks do not accrue again.
  private accrue(now: number): void {
    if (!this.foreground || !this.pageVisible) {
      this.lastAccrualAt = 0;
      return;
    }
    if (this.lastAccrualAt <= 0) {
      return;
    }
    if (now <= this.lastAccrualAt) {
      return;
    }
    let end = now;
    let deadline = 0;
    if (this.idleThresholdMs > 0) {
      deadline = this.lastInteractionAt + this.idleThresholdMs;
      if (end > deadline) {
        end = deadline;
      }
    }
    if (end > this.lastAccrualAt) {
      this.addAccrued(this.lastAccrualAt, end);
      this.lastAccrualAt = end;
    }
    if (this.idleThresholdMs > 0 && now >= deadline) {
      this.lastAccrualAt = 0;
    }
  }

  private takeDelta(): ReadingActivityDelta {
    const byDay: ReadingDaySeconds[] = [];
    let totalSeconds = 0;
    const remaining: ReadingDayMilliseconds[] = [];
    for (let i = 0; i < this.pending.length; i++) {
      const entry = this.pending[i];
      const wholeSeconds = Math.floor(entry.milliseconds / 1000);
      if (wholeSeconds > 0) {
        byDay.push({ date: entry.date, seconds: wholeSeconds });
        totalSeconds += wholeSeconds;
      }
      const remainder = entry.milliseconds - wholeSeconds * 1000;
      if (remainder > 0) {
        remaining.push({ date: entry.date, milliseconds: remainder });
      }
    }
    this.pending = remaining;
    return { seconds: totalSeconds, byDay: byDay };
  }

  // Reads and clears pending whole seconds without consuming the sub-second
  // remainders (those stay for the next interval). Used when a lifecycle event
  // needs the already-accrued amount without another clock tick.
  takePendingDelta(): ReadingActivityDelta {
    return this.takeDelta();
  }

  tick(now: number): ReadingActivityDelta {
    this.accrue(now);
    return this.takeDelta();
  }

  setForeground(value: boolean, now: number): ReadingActivityDelta {
    if (this.foreground && !value) {
      this.accrue(now);
    }
    this.foreground = value;
    if (value) {
      if (this.pageVisible) {
        this.lastInteractionAt = now;
        this.lastAccrualAt = now;
      }
    } else {
      this.lastAccrualAt = 0;
    }
    return this.takeDelta();
  }

  setPageVisible(value: boolean, now: number): ReadingActivityDelta {
    if (this.pageVisible && !value) {
      this.accrue(now);
    }
    this.pageVisible = value;
    if (value) {
      if (this.foreground) {
        this.lastInteractionAt = now;
        this.lastAccrualAt = now;
      }
    } else {
      this.lastAccrualAt = 0;
    }
    return this.takeDelta();
  }

  markInteraction(now: number): ReadingActivityDelta {
    this.accrue(now);
    this.lastInteractionAt = now;
    if (this.foreground && this.pageVisible) {
      this.lastAccrualAt = now;
    }
    return this.takeDelta();
  }

  // Stops accrual without changing foreground/pageVisible state (for example
  // when leaving the reader or before a forced persistence flush).
  pause(now: number): ReadingActivityDelta {
    this.accrue(now);
    this.lastAccrualAt = 0;
    return this.takeDelta();
  }

  reset(): void {
    this.foreground = false;
    this.pageVisible = false;
    this.lastInteractionAt = 0;
    this.lastAccrualAt = 0;
    this.pending = [];
  }
}
