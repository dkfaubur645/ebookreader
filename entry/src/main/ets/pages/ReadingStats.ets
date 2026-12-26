import { router, promptAction } from '@kit.ArkUI';
import { AppService } from '../services/AppService';
import { dateKey, formatDuration } from '../common/Util';
import { describeError } from '../common/Errors';
import {
  buildReadingChartData,
  buildReadingChartStack,
  filterReadingChartSeries,
  parseLocalDateKey,
  ReadingChartData,
  ReadingChartMetric,
  ReadingChartSeries,
  resolveReadingDateRange
} from '../reader/ReadingChartData';
import {
  buildReadingHistoryData,
  exportReadingHistory,
  ReadingHistoryExportFormat,
  ReadingHistoryTotals
} from '../services/ReadingHistoryExportService';

function emptyChartData(metric: ReadingChartMetric): ReadingChartData {
  return { dates: [], series: [], totals: [], maxTotal: 0, grandTotal: 0, metric: metric };
}

function emptyTotals(): ReadingHistoryTotals {
  return { recordCount: 0, words: 0, seconds: 0, averageWordsPerMinute: 0 };
}

const CHART_COLORS: string[] = [
  '#A96068', '#5B8FA8', '#7C9B66', '#D19B52', '#8A6B86',
  '#4F8E8A', '#B76E79', '#6C7FA3', '#C08B5C', '#7E9A9A'
];

@Entry
@Component
struct ReadingStats {
  @State preset: string = '30';
  @State metric: ReadingChartMetric = ReadingChartMetric.WORDS;
  @State chartStyle: string = 'bar';
  @State lineStyle: string = 'straight';
  @State chartData: ReadingChartData = emptyChartData(ReadingChartMetric.WORDS);
  @State hiddenBookIds: string[] = [];
  @State totals: ReadingHistoryTotals = emptyTotals();
  @State rangeStart: string = '';
  @State rangeEnd: string = '';
  @State customStart: string = '';
  @State customEnd: string = '';
  @State exporting: boolean = false;
  @State canvasWidth: number = 0;
  @State canvasReady: boolean = false;
  private canvasHeight: number = 240;
  private contextSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.contextSettings);

  aboutToAppear(): void {
    const today = dateKey(Date.now());
    this.customStart = today;
    this.customEnd = today;
    this.refreshChart();
  }

  onPageShow(): void {
    this.refreshChart();
  }

  onBackPress(): boolean {
    router.back();
    return true;
  }

  private refreshChart(): void {
    const app = AppService.get();
    const data = app.getData();
    const range = resolveReadingDateRange(this.preset, dateKey(Date.now()),
      Array.isArray(data.dailyBookStats) ? data.dailyBookStats : [],
      this.customStart, this.customEnd);
    this.rangeStart = range.start;
    this.rangeEnd = range.end;
    this.chartData = buildReadingChartData(Array.isArray(data.dailyBookStats) ? data.dailyBookStats : [],
      data.books, range.start, range.end, this.metric);
    this.totals = buildReadingHistoryData(data, range.start, range.end).totals;
    this.scheduleDraw();
  }

  private scheduleDraw(): void {
    setTimeout(() => {
      this.drawChart();
    }, 0);
  }

  private setPreset(value: string): void {
    this.preset = value;
    this.refreshChart();
  }

  private applyCustomRange(): void {
    if (parseLocalDateKey(this.customStart) === undefined ||
      parseLocalDateKey(this.customEnd) === undefined) {
      promptAction.showToast({ message: '日期格式应为 YYYY-MM-DD' });
      return;
    }
    this.preset = 'custom';
    this.refreshChart();
  }

  private setMetric(value: ReadingChartMetric): void {
    this.metric = value;
    this.refreshChart();
  }

  private isHidden(bookId: string): boolean {
    return this.hiddenBookIds.indexOf(bookId) >= 0;
  }

  private toggleHidden(bookId: string): void {
    if (this.isHidden(bookId)) {
      this.hiddenBookIds = this.hiddenBookIds.filter((id: string): boolean => id !== bookId);
    } else {
      this.hiddenBookIds = this.hiddenBookIds.concat([bookId]);
    }
    this.scheduleDraw();
  }

  private colorForSlot(slot: number): string {
    return CHART_COLORS[Math.max(0, slot) % CHART_COLORS.length];
  }

  private shortDate(value: string): string {
    if (value.length >= 10) {
      return value.substring(5, 10);
    }
    return value;
  }

  private axisValue(value: number): string {
    if (value >= 10000) {
      return `${Math.round(value / 1000) / 10}万`;
    }
    return `${Math.round(value)}`;
  }

  private tracePath(ctx: CanvasRenderingContext2D, xs: number[], ys: number[],
    smooth: boolean, closeToBaseline: boolean, baseline: number): void {
    ctx.beginPath();
    ctx.moveTo(xs[0], ys[0]);
    if (smooth && xs.length > 2) {
      for (let i = 1; i < xs.length; i++) {
        const previousX = xs[i - 1];
        const previousY = ys[i - 1];
        const middleX = (previousX + xs[i]) / 2;
        const middleY = (previousY + ys[i]) / 2;
        ctx.quadraticCurveTo(previousX, previousY, middleX, middleY);
      }
      ctx.lineTo(xs[xs.length - 1], ys[ys.length - 1]);
    } else {
      for (let i = 1; i < xs.length; i++) {
        ctx.lineTo(xs[i], ys[i]);
      }
    }
    if (closeToBaseline) {
      ctx.lineTo(xs[xs.length - 1], baseline);
      ctx.lineTo(xs[0], baseline);
      ctx.closePath();
    }
  }

  private drawChart(): void {
    if (!this.canvasReady || this.canvasWidth <= 0) {
      return;
    }
    const ctx = this.context;
    const width = this.canvasWidth;
    const height = this.canvasHeight;
    ctx.clearRect(0, 0, width, height);
    const data = filterReadingChartSeries(this.chartData, this.hiddenBookIds);
    const left = 44;
    const right = 10;
    const top = 16;
    const bottom = 30;
    const plotWidth = Math.max(10, width - left - right);
    const plotHeight = Math.max(10, height - top - bottom);
    const baseline = top + plotHeight;
    ctx.font = '11px sans-serif';
    if (data.dates.length === 0 || data.grandTotal <= 0) {
      ctx.fillStyle = '#9A8B81';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText('所选范围内暂无阅读记录', width / 2, height / 2);
      return;
    }
    const maxValue = Math.max(1, data.maxTotal);
    ctx.textAlign = 'right';
    ctx.textBaseline = 'middle';
    for (let i = 0; i <= 4; i++) {
      const y = baseline - plotHeight * i / 4;
      ctx.strokeStyle = i === 0 ? '#D9CCC2' : '#EFE6DF';
      ctx.lineWidth = 1;
      ctx.beginPath();
      ctx.moveTo(left, y);
      ctx.lineTo(left + plotWidth, y);
      ctx.stroke();
      ctx.fillStyle = '#9A8B81';
      ctx.fillText(this.axisValue(maxValue * i / 4), left - 5, y);
    }
    const step = plotWidth / data.dates.length;
    const tickStep = Math.max(1, Math.ceil(data.dates.length / 6));
    ctx.textAlign = 'center';
    ctx.textBaseline = 'top';
    for (let i = 0; i < data.dates.length; i++) {
      if (i === 0 || i === data.dates.length - 1 || i % tickStep === 0) {
        ctx.fillStyle = '#9A8B81';
        ctx.fillText(this.shortDate(data.dates[i]), left + step * (i + 0.5), baseline + 8);
      }
    }
    if (this.chartStyle === 'bar') {
      const stack = buildReadingChartStack(data, []);
      const barWidth = Math.max(2, Math.min(26, step * 0.62));
      for (let d = 0; d < stack.length; d++) {
        const centerX = left + step * (d + 0.5);
        for (let s = 0; s < stack[d].segments.length; s++) {
          const segment = stack[d].segments[s];
          const y = baseline - segment.stackEnd / maxValue * plotHeight;
          const segmentHeight = Math.max(1, (segment.stackEnd - segment.stackStart) / maxValue * plotHeight);
          ctx.fillStyle = this.colorForSlot(segment.colorSlot);
          ctx.fillRect(centerX - barWidth / 2, y, barWidth, segmentHeight);
        }
      }
      return;
    }
    const running: number[] = [];
    for (let d = 0; d < data.dates.length; d++) {
      running.push(0);
    }
    const series: ReadingChartSeries[] = data.series;
    for (let s = 0; s < series.length; s++) {
      const xs: number[] = [];
      const ys: number[] = [];
      for (let d = 0; d < data.dates.length; d++) {
        running[d] += series[s].values[d];
        xs.push(left + step * (d + 0.5));
        ys.push(baseline - running[d] / maxValue * plotHeight);
      }
      const color = this.colorForSlot(series[s].colorSlot);
      ctx.save();
      ctx.globalAlpha = 0.14;
      ctx.fillStyle = color;
      this.tracePath(ctx, xs, ys, this.lineStyle === 'smooth', true, baseline);
      ctx.fill();
      ctx.globalAlpha = 1;
      ctx.strokeStyle = color;
      ctx.lineWidth = 2;
      ctx.lineJoin = 'round';
      ctx.lineCap = 'round';
      this.tracePath(ctx, xs, ys, this.lineStyle === 'smooth', false, baseline);
      ctx.stroke();
      if (xs.length === 1) {
        ctx.beginPath();
        ctx.arc(xs[0], ys[0], 3, 0, Math.PI * 2);
        ctx.fillStyle = color;
        ctx.fill();
      }
      ctx.restore();
    }
  }

  private async exportHistory(format: ReadingHistoryExportFormat): Promise<void> {
    if (this.exporting) {
      return;
    }
    this.exporting = true;
    try {
      const uri = await exportReadingHistory(format, this.rangeStart, this.rangeEnd);
      if (uri.length > 0) {
        promptAction.showToast({ message: format === ReadingHistoryExportFormat.CSV ?
          '已导出 CSV 阅读记录' : '已导出 JSON 阅读记录' });
      }
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    } finally {
      this.exporting = false;
    }
  }

  @Builder
  private rangeButton(label: string, value: string) {
    Button(label)
      .height(32)
      .fontSize(12)
      .backgroundColor(this.preset === value ? '#A96068' : '#F1E4DE')
      .fontColor(this.preset === value ? '#FFFFFF' : '#6E4E4F')
      .margin({ right: 6 })
      .onClick(() => this.setPreset(value))
  }

  @Builder
  private metricButton(label: string, value: ReadingChartMetric) {
    Button(label)
      .height(32)
      .fontSize(12)
      .backgroundColor(this.metric === value ? '#A96068' : '#F1E4DE')
      .fontColor(this.metric === value ? '#FFFFFF' : '#6E4E4F')
      .margin({ right: 6 })
      .onClick(() => this.setMetric(value))
  }

  @Builder
  private styleButton(label: string, value: string) {
    Button(label)
      .height(32)
      .fontSize(12)
      .backgroundColor(this.chartStyle === value ? '#8A6B86' : '#F1E4DE')
      .fontColor(this.chartStyle === value ? '#FFFFFF' : '#6E4E4F')
      .margin({ right: 6 })
      .onClick(() => {
        this.chartStyle = value;
        this.scheduleDraw();
      })
  }

  @Builder
  private lineButton(label: string, value: string) {
    Button(label)
      .height(30)
      .fontSize(11)
      .backgroundColor(this.lineStyle === value ? '#7C9B66' : '#F1E4DE')
      .fontColor(this.lineStyle === value ? '#FFFFFF' : '#6E4E4F')
      .margin({ right: 6 })
      .onClick(() => {
        this.lineStyle = value;
        this.scheduleDraw();
      })
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .height(34)
          .fontSize(12)
          .backgroundColor('#F0E2DB')
          .fontColor('#71585A')
          .onClick(() => {
            router.back();
          })
        Text('阅读统计图表')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor('#302722')
          .margin({ left: 10 })
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 12, bottom: 8 })

      Scroll() {
        Column() {
          Row() {
            Text(`统计范围：${this.rangeStart} 至 ${this.rangeEnd}`)
              .fontSize(11)
              .fontColor('#8B7B72')
              .layoutWeight(1)
            Text(`${this.totals.recordCount} 条按书记录`)
              .fontSize(11)
              .fontColor('#8B7B72')
          }
          .width('100%')
          .margin({ bottom: 6 })
          Row() {
            this.rangeButton('7 天', '7')
            this.rangeButton('30 天', '30')
            this.rangeButton('全部', 'all')
            this.rangeButton('自定义', 'custom')
          }
          .width('100%')
          .margin({ bottom: 6 })
          if (this.preset === 'custom') {
            Row({ space: 6 }) {
              TextInput({ text: this.customStart, placeholder: 'YYYY-MM-DD' })
                .height(34)
                .fontSize(12)
                .layoutWeight(1)
                .onChange((value: string) => {
                  this.customStart = value;
                })
              Text('至')
                .fontSize(12)
                .fontColor('#75675F')
              TextInput({ text: this.customEnd, placeholder: 'YYYY-MM-DD' })
                .height(34)
                .fontSize(12)
                .layoutWeight(1)
                .onChange((value: string) => {
                  this.customEnd = value;
                })
              Button('应用')
                .height(34)
                .fontSize(12)
                .backgroundColor('#A96068')
                .fontColor('#FFFFFF')
                .onClick(() => this.applyCustomRange())
            }
            .width('100%')
            .margin({ bottom: 6 })
          }
          Row() {
            this.metricButton('字数', ReadingChartMetric.WORDS)
            this.metricButton('时长', ReadingChartMetric.SECONDS)
            this.styleButton('柱状', 'bar')
            this.styleButton('折线', 'line')
          }
          .width('100%')
          .margin({ bottom: 4 })
          if (this.chartStyle === 'line') {
            Row() {
              Text('线条：')
                .fontSize(12)
                .fontColor('#75675F')
                .margin({ right: 4 })
              this.lineButton('直线', 'straight')
              this.lineButton('平滑', 'smooth')
            }
            .width('100%')
            .margin({ bottom: 4 })
          }
          Row() {
            Text(`${this.metric === ReadingChartMetric.WORDS ? '区间阅读字数' : '区间阅读时长'}`)
              .fontSize(12)
              .fontColor('#8B7B72')
              .layoutWeight(1)
            Text(this.metric === ReadingChartMetric.WORDS ?
              `${this.totals.words} 字` : formatDuration(this.totals.seconds))
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#A15B67')
          }
          .width('100%')
          .margin({ top: 6, bottom: 4 })
          Text(`有效阅读 ${formatDuration(this.totals.seconds)} · 平均速度 ${this.totals.averageWordsPerMinute > 0 ? this.totals.averageWordsPerMinute.toFixed(1) : '—'} 字/分钟`)
            .fontSize(12)
            .fontColor('#75675F')
            .width('100%')
            .margin({ bottom: 8 })
          Canvas(this.context)
            .width('100%')
            .height(this.canvasHeight)
            .backgroundColor('#FFFBF7')
            .borderRadius(12)
            .onReady(() => {
              this.canvasReady = true;
              this.drawChart();
            })
            .onAreaChange((oldValue: Area, newValue: Area) => {
              const nextWidth = parseFloat(newValue.width.toString());
              if (!isNaN(nextWidth) && nextWidth > 0) {
                this.canvasWidth = nextWidth;
                this.drawChart();
              }
            })
          Text('按书堆叠着色。点击图例可隐藏/显示某一本书，图表和汇总随之重算；统计口径与导出/阅读计时相同。')
            .fontSize(11)
            .fontColor('#95857C')
            .lineHeight(18)
            .width('100%')
            .margin({ top: 6, bottom: 6 })
          if (this.chartData.series.length > 0) {
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              ForEach(this.chartData.series, (series: ReadingChartSeries) => {
                Row() {
                  Row()
                    .width(12)
                    .height(12)
                    .borderRadius(6)
                    .backgroundColor(this.colorForSlot(series.colorSlot))
                    .opacity(this.isHidden(series.bookId) ? 0.25 : 1)
                  Text(series.title)
                    .fontSize(12)
                    .fontColor(this.isHidden(series.bookId) ? '#B3A59C' : '#5A4D45')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .constraintSize({ maxWidth: 150 })
                    .margin({ left: 4 })
                }
                .padding({ left: 6, right: 8, top: 4, bottom: 4 })
                .margin({ right: 6, bottom: 6 })
                .backgroundColor('#F7EFE9')
                .borderRadius(12)
                .onClick(() => this.toggleHidden(series.bookId))
              }, (series: ReadingChartSeries) => series.bookId)
            }
            .width('100%')
          } else {
            Text('还没有按日按书的阅读统计。开始阅读后，本页会自动出现数据。')
              .fontSize(12)
              .fontColor('#95857C')
              .width('100%')
              .margin({ bottom: 8 })
          }
          Row() {
            Button(this.exporting ? '导出中…' : '导出 CSV')
              .height(36)
              .fontSize(12)
              .backgroundColor('#A96068')
              .fontColor('#FFFFFF')
              .enabled(!this.exporting)
              .onClick(() => {
                this.exportHistory(ReadingHistoryExportFormat.CSV);
              })
            Button(this.exporting ? '导出中…' : '导出 JSON')
              .height(36)
              .fontSize(12)
              .backgroundColor('#8A6B86')
              .fontColor('#FFFFFF')
              .margin({ left: 8 })
              .enabled(!this.exporting)
              .onClick(() => {
                this.exportHistory(ReadingHistoryExportFormat.JSON);
              })
          }
          .width('100%')
          .margin({ top: 4, bottom: 8 })
          Text('导出包含当前图表日期范围：日期、书名、字数、阅读秒数、平均速度、进度。CSV 带 UTF-8 BOM，可在表格软件中直接打开。')
            .fontSize(11)
            .fontColor('#95857C')
            .lineHeight(18)
            .width('100%')
            .margin({ bottom: 16 })
        }
        .width('100%')
        .padding({ left: 14, right: 14 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F1EA')
  }
}
