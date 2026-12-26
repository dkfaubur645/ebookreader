export interface ReaderRouteParams {
  bookId: string;
  chapterIndex?: number;
  blockIndex?: number;
}

export interface ConversionRouteParams {
  bookIds?: string[];
  startTab?: string;
}

export interface SearchRouteParams {
  bookId: string;
}

export interface SplitRouteParams {
  bookId?: string;
  bookIds?: string[];
  chapterIndex?: number;
  blockIndex?: number;
}
