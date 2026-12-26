export interface SplitOutputFile {
  index: number;
  nodeTitle: string;
  fileName: string;
  path: string;
  size: number;
  encoding: string;
  unresolvedNotes: number;
  startOffset: number;
  endOffset: number;
}

export interface SplitFailure {
  index: number;
  nodeTitle: string;
  message: string;
}

export interface SplitReport {
  plannedCount: number;
  successCount: number;
  failureCount: number;
  skippedCount: number;
  emptyIntervalCount: number;
  unresolvedNotes: number;
  replacedChars: number;
  skippedChars: number;
  totalBytes: number;
  encoding: string;
  outputDir: string;
  outputs: SplitOutputFile[];
  failures: SplitFailure[];
  skippedFiles: string[];
  cancelled: boolean;
  durationMs: number;
}

export interface SplitPreviewItem {
  index: number;
  title: string;
  fileName: string;
  startOffset: number;
  endOffset: number;
  unitCount: number;
  empty: boolean;
  excerpt: string;
}

export interface SplitPreview {
  items: SplitPreviewItem[];
  totalFiles: number;
  emptyIntervals: number;
  warnings: string[];
  unitCount: number;
  charCount: number;
}
