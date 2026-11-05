import type {
  ISeriesPrimitive,
  SeriesAttachedParameter,
  IPrimitivePaneView,
  IPrimitivePaneRenderer,
  Time,
  SeriesType,
  IChartApiBase,
  ISeriesApi,
  Coordinate
} from 'lightweight-charts';
import type { CanvasRenderingTarget2D } from 'fancy-canvas';
import type { BOSLine } from './marketStructure';

class BOSPaneView implements IPrimitivePaneView {
  private _primitive: BOSPrimitive;

  constructor(primitive: BOSPrimitive) {
    this._primitive = primitive;
  }

  zOrder(): 'normal' {
    return 'normal';
  }

  renderer(): IPrimitivePaneRenderer {
    return {
      draw: (target: CanvasRenderingTarget2D) => {
        const chart = this._primitive.chart;
        const series = this._primitive.series;
        const bosLines = this._primitive.bosLines;

        if (!chart || !series || bosLines.length === 0) return;

        target.useMediaCoordinateSpace((scope) => {
          const ctx = scope.context;
          const timeScale = chart.timeScale();
          const mediaWidth = scope.mediaSize.width;
          const mediaHeight = scope.mediaSize.height;

          for (const bos of bosLines) {
            const y = series.priceToCoordinate(bos.price);
            if (y === null || y < -20 || y > mediaHeight + 20) continue;

            const x1 = timeScale.timeToCoordinate(bos.fromTime as unknown as Time);
            const x2 = timeScale.timeToCoordinate(bos.toTime as unknown as Time);

            const visibleRange = timeScale.getVisibleRange();
            const fromSec = typeof visibleRange?.from === 'number' ? visibleRange.from : 0;
            const toSec = typeof visibleRange?.to === 'number' ? visibleRange.to : Infinity;

            let finalX1 = x1;
            let finalX2 = x2;

            if (finalX1 === null) {
              if (bos.fromTime < fromSec) {
                finalX1 = -50;
              } else {
                continue;
              }
            }

            if (finalX2 === null) {
              if (bos.toTime > toSec) {
                finalX2 = mediaWidth + 50;
              } else {
                continue;
              }
            }

            // Skip if completely outside viewport
            if (Math.max(finalX1, finalX2) < 0 || Math.min(finalX1, finalX2) > mediaWidth) continue;

            ctx.save();

            // 1. Draw horizontal dashed line matching Master.mq5
            ctx.strokeStyle = bos.isBull ? '#0284c7' : '#f43f5e'; // DodgerBlue / Sky for bull, rose for bear
            ctx.lineWidth = 2;
            ctx.setLineDash([5, 4]);

            ctx.beginPath();
            ctx.moveTo(finalX1, y);
            ctx.lineTo(finalX2, y);
            ctx.stroke();

            // 2. Small circle / endpoint tick at start & end
            ctx.setLineDash([]);
            ctx.fillStyle = ctx.strokeStyle;
            ctx.beginPath();
            ctx.arc(finalX1, y, 2.5, 0, Math.PI * 2);
            ctx.fill();

            // 3. Draw BOS Label in the midpoint
            const midX = (finalX1 + finalX2) / 2;
            if (midX >= 10 && midX <= mediaWidth - 10) {
              const labelText = bos.text;
              ctx.font = 'bold 10px -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif';
              const textMetrics = ctx.measureText(labelText);
              const paddingX = 4;
              const paddingY = 2;
              const textWidth = textMetrics.width;
              const textHeight = 12;

              // Label offset above line for Bull, below for Bear
              const textY = bos.isBull ? y - 6 : y + 6;
              const boxY = bos.isBull ? textY - textHeight : textY - 2;

              // Background pill for label clarity
              ctx.fillStyle = 'rgba(15, 23, 42, 0.85)';
              ctx.strokeStyle = bos.isBull ? '#0284c7' : '#f43f5e';
              ctx.lineWidth = 1;
              ctx.beginPath();
              ctx.roundRect(midX - textWidth / 2 - paddingX, boxY, textWidth + paddingX * 2, textHeight + paddingY, 3);
              ctx.fill();
              ctx.stroke();

              // Text
              ctx.fillStyle = bos.isBull ? '#38bdf8' : '#fb7185';
              ctx.textAlign = 'center';
              ctx.textBaseline = 'middle';
              ctx.fillText(labelText, midX, boxY + (textHeight + paddingY) / 2);
            }

            ctx.restore();
          }
        });
      }
    };
  }
}

export class BOSPrimitive implements ISeriesPrimitive<Time> {
  private _chart: IChartApiBase<Time> | null = null;
  private _series: ISeriesApi<SeriesType, Time> | null = null;
  private _bosLines: BOSLine[] = [];
  private _requestUpdate: (() => void) | null = null;
  private _paneViews: IPrimitivePaneView[];

  constructor() {
    this._paneViews = [new BOSPaneView(this)];
  }

  get chart(): IChartApiBase<Time> | null {
    return this._chart;
  }

  get series(): ISeriesApi<SeriesType, Time> | null {
    return this._series;
  }

  get bosLines(): BOSLine[] {
    return this._bosLines;
  }

  attached(param: SeriesAttachedParameter<Time, SeriesType>): void {
    this._chart = param.chart;
    this._series = param.series;
    this._requestUpdate = param.requestUpdate;
  }

  detached(): void {
    this._chart = null;
    this._series = null;
    this._requestUpdate = null;
  }

  updateAllViews(): void {
    // Called when viewport changes
  }

  paneViews(): readonly IPrimitivePaneView[] {
    return this._paneViews;
  }

  setBOSLines(lines: BOSLine[]): void {
    this._bosLines = lines;
    this._requestUpdate?.();
  }
}
