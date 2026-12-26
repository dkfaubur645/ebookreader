import { CancelToken } from '../model/Models';

export enum ConversionTaskStatus {
  PENDING = 'pending',
  RUNNING = 'running',
  SUCCESS = 'success',
  FAILED = 'failed',
  CANCELLED = 'cancelled'
}

export interface ConversionTask {
  taskId: string;
  bookId: string;
  bookTitle: string;
  status: ConversionTaskStatus;
  outputPath: string;
  outputFileName: string;
  outputBytes: number;
  encoding: string;
  unresolvedNotes: number;
  errorMessage: string;
  replacedChars: number;
  skippedChars: number;
}

export interface ConversionQueueBook {
  bookId: string;
  bookTitle: string;
}

// Mutable batch state shared by UI and ConversionService. Failed or cancelled
// tasks can be retried without discarding successful outputs.
export class ConversionQueue {
  tasks: ConversionTask[] = [];
  completed: number = 0;
  failed: number = 0;
  cancelled: boolean = false;
  running: boolean = false;
  cancelToken: CancelToken = new CancelToken();

  constructor() {
    this.tasks = [];
  }

  initialize(books: ConversionQueueBook[]): void {
    this.tasks = [];
    for (let i = 0; i < books.length; i++) {
      this.tasks.push({
        taskId: `task_${i}_${Date.now()}`,
        bookId: books[i].bookId,
        bookTitle: books[i].bookTitle,
        status: ConversionTaskStatus.PENDING,
        outputPath: '',
        outputFileName: '',
        outputBytes: 0,
        encoding: '',
        unresolvedNotes: 0,
        errorMessage: '',
        replacedChars: 0,
        skippedChars: 0
      });
    }
    this.completed = 0;
    this.failed = 0;
    this.cancelled = false;
  }

  retryFailed(): void {
    for (let i = 0; i < this.tasks.length; i++) {
      const task = this.tasks[i];
      if (task.status === ConversionTaskStatus.FAILED || task.status === ConversionTaskStatus.CANCELLED) {
        task.status = ConversionTaskStatus.PENDING;
        task.errorMessage = '';
      }
    }
    this.failed = 0;
    this.cancelled = false;
    this.cancelToken = new CancelToken();
  }

  pendingTasks(): ConversionTask[] {
    const result: ConversionTask[] = [];
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].status === ConversionTaskStatus.PENDING) {
        result.push(this.tasks[i]);
      }
    }
    return result;
  }

  beginRun(): void {
    this.cancelToken = new CancelToken();
    this.cancelled = false;
    this.running = true;
    let completedCount = 0;
    let failedCount = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].status === ConversionTaskStatus.SUCCESS) {
        completedCount++;
      } else if (this.tasks[i].status === ConversionTaskStatus.FAILED) {
        failedCount++;
      }
    }
    this.completed = completedCount;
    this.failed = failedCount;
  }

  cancel(): void {
    this.cancelled = true;
    this.cancelToken.cancel('用户取消了批量转换');
  }

  finishRun(): void {
    this.running = false;
  }
}
