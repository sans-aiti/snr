<script lang="ts">
  import { onMount, onDestroy } from 'svelte';
  import {
    createChart,
    CandlestickSeries,
    HistogramSeries,
    LineSeries,
    AreaSeries,
    BarSeries,
    createSeriesMarkers,
    type IChartApi,
    type ISeriesApi,
    type UTCTimestamp,
    ColorType,
    CrosshairMode,
    LineStyle
  } from 'lightweight-charts';
  import {
    computeMarketStructure,
    type MarketStructureResult
  } from '../services/marketStructure';
  import { BOSPrimitive } from '../services/bosPrimitive';
  import {
    CandlestickChart,
    Activity,
    ArrowLeft,
    RotateCcw,
    Maximize2,
    Minimize2,
    SlidersHorizontal,
    Layers,
    Clock,
    Zap,
    TrendingUp,
    BarChart3,
    Eye,
    EyeOff,
    Check,
    Sparkles,
    Calendar,
    ChevronDown,
    Database,
    Timer,
    Coins
  } from 'lucide-svelte';
  import {
    fetchCandles,
    fetchTicks,
    AVAILABLE_INSTRUMENTS,
    type CandleRecord,
    type TickRecord
  } from '../services/marketData';
  import { TIMEFRAMES } from '../data/sampleBacktest';
  import type { TradeRecord, StrategyProfile } from '../types/trade';

  interface Props {
    currentTimeframe?: string;
    trades?: TradeRecord[];
    activeStrategy?: StrategyProfile | null;
    onClose?: () => void;
    onTimeframeChange?: (tf: string) => void;
  }

  let {
    currentTimeframe = 'm15',
    trades = [],
    activeStrategy = null,
    onClose,
    onTimeframeChange
  }: Props = $props();

  // Component state
  let chartContainer: HTMLDivElement;
  let chart: IChartApi | null = null;
  let mainSeries: any = null;
  let volumeSeries: any = null;
  let zigzagSeries: any = null;
  let bosPrimitive: BOSPrimitive | null = null;
  let bidSeries: any = null;
  let askSeries: any = null;
  let seriesMarkers: any = null;

  // Market Structure Result (Master.mq5 Engine)
  let marketStructureResult = $state<MarketStructureResult | null>(null);

  // Configuration state
  let selectedInstrument = $state('XAUUSD');
  let selectedTf = $state('m15');
  let viewMode = $state<'candles' | 'ticks'>('candles');

  $effect(() => {
    if (currentTimeframe && selectedTf !== currentTimeframe) {
      selectedTf = currentTimeframe;
    }
  });
  let chartType = $state<'candlestick' | 'bar' | 'line' | 'area'>('candlestick');
  let barLimit = $state(1000);
  let isFullscreen = $state(false);

  // Indicators toggle
  let showVolume = $state(true);
  let showTradesOverlay = $state(true);
  let showIndicatorsMenu = $state(false);

  // Master.mq5 Market Structure settings
  let showMarketStructure = $state(true);
  let showZigZagLine = $state(true);
  let showStructureLabels = $state(true);
  let showBOS = $state(true);
  let msHighBefore = $state(2);
  let msHighAfter = $state(2);
  let msLowBefore = $state(2);
  let msLowAfter = $state(2);

  // Data state
  let candles = $state<CandleRecord[]>([]);
  let ticks = $state<TickRecord[]>([]);
  let isLoading = $state(false);
  let errorMessage = $state<string | null>(null);
  let loadStats = $state<{ count: number; elapsedMs: number } | null>(null);

  // Crosshair hover data
  let hoveredCandle = $state<CandleRecord | null>(null);
  let hoveredTick = $state<TickRecord | null>(null);

  // Quick timeframe options
  const quickTimeframes = ['m1', 'm5', 'm15', 'm30', 'h1', 'h4', 'd1'];

  // Latest candle for fallback display
  const activeCandle = $derived.by<CandleRecord | null>(() => {
    if (hoveredCandle) return hoveredCandle;
    return candles.length > 0 ? candles[candles.length - 1] : null;
  });

  const candleChange = $derived.by<{ diff: number; pct: number } | null>(() => {
    if (!activeCandle) return null;
    const diff = activeCandle.close - activeCandle.open;
    const pct = activeCandle.open !== 0 ? (diff / activeCandle.open) * 100 : 0;
    return { diff, pct };
  });

  // Calculate ticks statistics
  const ticksStats = $derived.by(() => {
    if (ticks.length === 0) return null;
    let minSpread = Infinity;
    let maxSpread = -Infinity;
    let totalSpread = 0;
    for (const t of ticks) {
      if (t.spread < minSpread) minSpread = t.spread;
      if (t.spread > maxSpread) maxSpread = t.spread;
      totalSpread += t.spread;
    }
    const avgSpread = totalSpread / ticks.length;
    return {
      count: ticks.length,
      latestBid: ticks[ticks.length - 1].bid,
      latestAsk: ticks[ticks.length - 1].ask,
      latestSpread: ticks[ticks.length - 1].spread,
      minSpread,
      maxSpread,
      avgSpread
    };
  });

  function initChart() {
    if (!chartContainer) return;
    if (chart) {
      chart.remove();
      chart = null;
    }

    const isDark = true;
    const bgGradient = isDark ? '#080d1a' : '#ffffff';
    const textColor = isDark ? '#94a3b8' : '#334155';
    const gridColor = isDark ? '#1e293b33' : '#f1f5f9';

    chart = createChart(chartContainer, {
      width: chartContainer.clientWidth || 800,
      height: chartContainer.clientHeight || 500,
      layout: {
        background: { type: ColorType.Solid, color: bgGradient },
        textColor: textColor,
        fontSize: 11,
        fontFamily: "'JetBrains Mono', 'Fira Code', 'Consolas', monospace"
      },
      grid: {
        vertLines: { color: gridColor },
        horzLines: { color: gridColor }
      },
      crosshair: {
        mode: CrosshairMode.Normal,
        vertLine: {
          color: '#38bdf888',
          width: 1,
          style: 3,
          labelBackgroundColor: '#0284c7'
        },
        horzLine: {
          color: '#38bdf888',
          width: 1,
          style: 3,
          labelBackgroundColor: '#0284c7'
        }
      },
      rightPriceScale: {
        borderColor: '#334155',
        autoScale: true,
        scaleMargins: {
          top: 0.1,
          bottom: showVolume ? 0.22 : 0.1
        }
      },
      timeScale: {
        borderColor: '#334155',
        timeVisible: true,
        secondsVisible: selectedTf === 'm1' || viewMode === 'ticks'
      }
    });

    // Crosshair movement listener
    chart.subscribeCrosshairMove((param) => {
      if (!param.time || !param.seriesData) {
        hoveredCandle = null;
        hoveredTick = null;
        return;
      }

      if (viewMode === 'candles' && mainSeries) {
        const bar = param.seriesData.get(mainSeries) as any;
        if (bar && bar.open !== undefined) {
          const match = candles.find((c) => c.time === param.time);
          hoveredCandle = match || {
            time: Number(param.time),
            open: bar.open,
            high: bar.high,
            low: bar.low,
            close: bar.close,
            volume: bar.volume || 0
          };
        }
      } else if (viewMode === 'ticks' && bidSeries) {
        const bidBar = param.seriesData.get(bidSeries) as any;
        const askBar = askSeries ? (param.seriesData.get(askSeries) as any) : null;
        if (bidBar) {
          const match = ticks.find((t) => Math.floor(t.time_ms / 1000) === param.time);
          if (match) {
            hoveredTick = match;
          } else {
            hoveredTick = {
              time_ms: Number(param.time) * 1000,
              time_str: new Date(Number(param.time) * 1000).toISOString(),
              bid: bidBar.value,
              ask: askBar ? askBar.value : bidBar.value,
              spread: askBar ? Number((askBar.value - bidBar.value).toFixed(3)) : 0,
              bid_volume: 0,
              ask_volume: 0
            };
          }
        }
      }
    });

    // Responsive resize
    const resizeObserver = new ResizeObserver((entries) => {
      if (!chart || entries.length === 0) return;
      const { width, height } = entries[0].contentRect;
      if (width > 0 && height > 0) {
        chart.applyOptions({ width, height });
      }
    });
    resizeObserver.observe(chartContainer);
  }

  async function loadData() {
    isLoading = true;
    errorMessage = null;

    try {
      if (viewMode === 'candles') {
        const res = await fetchCandles({
          instrument: selectedInstrument,
          timeframe: selectedTf,
          limit: barLimit
        });

        candles = res.candles || [];
        loadStats = { count: res.count, elapsedMs: res.elapsedMs };
        renderCandleChart();
      } else {
        const res = await fetchTicks({
          instrument: selectedInstrument,
          limit: barLimit
        });

        ticks = res.ticks || [];
        loadStats = { count: res.count, elapsedMs: res.elapsedMs };
        renderTicksChart();
      }
    } catch (err: any) {
      console.error('Failed to load market data:', err);
      errorMessage = err?.message || 'Failed to load market data from ClickHouse';
    } finally {
      isLoading = false;
    }
  }

  function renderCandleChart() {
    if (!chart || candles.length === 0) return;

    // Reset existing series
    clearAllSeries();

    // 1. Add Main Series (Candlestick, Bar, Line, or Area)
    if (chartType === 'candlestick') {
      mainSeries = chart.addSeries(CandlestickSeries, {
        upColor: '#10b981',
        downColor: '#ef4444',
        borderVisible: false,
        wickUpColor: '#10b981',
        wickDownColor: '#ef4444'
      });
      mainSeries.setData(
        candles.map((c) => ({
          time: c.time as UTCTimestamp,
          open: c.open,
          high: c.high,
          low: c.low,
          close: c.close
        }))
      );
    } else if (chartType === 'bar') {
      mainSeries = chart.addSeries(BarSeries, {
        upColor: '#10b981',
        downColor: '#ef4444'
      });
      mainSeries.setData(
        candles.map((c) => ({
          time: c.time as UTCTimestamp,
          open: c.open,
          high: c.high,
          low: c.low,
          close: c.close
        }))
      );
    } else if (chartType === 'line') {
      mainSeries = chart.addSeries(LineSeries, {
        color: '#38bdf8',
        lineWidth: 2
      });
      mainSeries.setData(
        candles.map((c) => ({
          time: c.time as UTCTimestamp,
          value: c.close
        }))
      );
    } else if (chartType === 'area') {
      mainSeries = chart.addSeries(AreaSeries, {
        topColor: 'rgba(56, 189, 248, 0.4)',
        bottomColor: 'rgba(56, 189, 248, 0.0)',
        lineColor: '#38bdf8',
        lineWidth: 2
      });
      mainSeries.setData(
        candles.map((c) => ({
          time: c.time as UTCTimestamp,
          value: c.close
        }))
      );
    }

    // 2. Add Volume Histogram (Sub-scale)
    if (showVolume) {
      volumeSeries = chart.addSeries(HistogramSeries, {
        color: '#38bdf8',
        priceFormat: { type: 'volume' },
        priceScaleId: '', // overlay
      });
      volumeSeries.priceScale().applyOptions({
        scaleMargins: {
          top: 0.8,
          bottom: 0
        }
      });
      volumeSeries.setData(
        candles.map((c) => ({
          time: c.time as UTCTimestamp,
          value: c.volume,
          color: c.close >= c.open ? 'rgba(16, 185, 129, 0.35)' : 'rgba(239, 68, 68, 0.35)'
        }))
      );
    }

    // 3. Compute and Render Market Structure (from Master.mq5)
    if (showMarketStructure && candles.length >= 10) {
      marketStructureResult = computeMarketStructure(candles, {
        highBefore: msHighBefore,
        highAfter: msHighAfter,
        lowBefore: msLowBefore,
        lowAfter: msLowAfter
      });

      // A. Draw ZigZag Line
      if (showZigZagLine && marketStructureResult.zigzagPoints.length > 0) {
        zigzagSeries = chart.addSeries(LineSeries, {
          color: '#38bdf8', // DodgerBlue / Sky
          lineWidth: 2,
          lineStyle: LineStyle.Solid,
          title: 'Structure (Master.mq5)'
        });
        zigzagSeries.setData(
          marketStructureResult.zigzagPoints.map((p) => ({
            time: p.time as UTCTimestamp,
            value: p.value
          }))
        );
      }

      // B. Draw BOS Lines (exact segment from broken pivot to breakout candle, matching Master.mq5)
      if (showBOS && marketStructureResult.bosLines.length > 0 && mainSeries) {
        if (!bosPrimitive) {
          bosPrimitive = new BOSPrimitive();
          mainSeries.attachPrimitive(bosPrimitive);
        }
        bosPrimitive.setBOSLines(marketStructureResult.bosLines);
      } else if (bosPrimitive) {
        bosPrimitive.setBOSLines([]);
      }
    } else {
      marketStructureResult = null;
    }

    // 4. Combined Markers (Structure HH/LH/HL/LL + Strategy Trades)
    plotCombinedMarkers();

    chart.timeScale().fitContent();
  }

  function renderTicksChart() {
    if (!chart || ticks.length === 0) return;

    clearAllSeries();

    // Group or sample ticks by unique second
    const secondMap = new Map<number, { bid: number; ask: number; volume: number }>();
    for (const t of ticks) {
      const sec = Math.floor(t.time_ms / 1000);
      secondMap.set(sec, {
        bid: t.bid,
        ask: t.ask,
        volume: (secondMap.get(sec)?.volume || 0) + (t.bid_volume + t.ask_volume)
      });
    }

    const sortedSeconds = Array.from(secondMap.entries()).sort((a, b) => a[0] - b[0]);

    // Bid Line (Teal/Emerald)
    bidSeries = chart.addSeries(LineSeries, {
      color: '#10b981',
      lineWidth: 2,
      title: 'BID'
    });
    bidSeries.setData(
      sortedSeconds.map(([sec, data]) => ({
        time: sec as UTCTimestamp,
        value: data.bid
      }))
    );

    // Ask Line (Coral/Rose)
    askSeries = chart.addSeries(LineSeries, {
      color: '#f43f5e',
      lineWidth: 2,
      title: 'ASK'
    });
    askSeries.setData(
      sortedSeconds.map(([sec, data]) => ({
        time: sec as UTCTimestamp,
        value: data.ask
      }))
    );

    // Volume sub-scale
    if (showVolume) {
      volumeSeries = chart.addSeries(HistogramSeries, {
        color: '#6366f1',
        priceFormat: { type: 'volume' },
        priceScaleId: ''
      });
      volumeSeries.priceScale().applyOptions({
        scaleMargins: {
          top: 0.8,
          bottom: 0
        }
      });
      volumeSeries.setData(
        sortedSeconds.map(([sec, data]) => ({
          time: sec as UTCTimestamp,
          value: data.volume,
          color: 'rgba(99, 102, 241, 0.4)'
        }))
      );
    }

    chart.timeScale().fitContent();
  }

  function plotCombinedMarkers() {
    if (!mainSeries || candles.length === 0) return;

    const minTime = candles[0].time;
    const maxTime = candles[candles.length - 1].time;

    const markers: any[] = [];

    // A. Market Structure Labels (HH, LH, HL, LL from Master.mq5)
    if (showMarketStructure && showStructureLabels && marketStructureResult) {
      for (const m of marketStructureResult.markers) {
        if (m.time >= minTime && m.time <= maxTime) {
          markers.push({
            time: m.time as UTCTimestamp,
            position: m.position,
            color: m.color,
            shape: m.shape,
            text: m.text
          });
        }
      }
    }

    // B. Backtest Strategy Trades
    if (showTradesOverlay && trades.length > 0) {
      for (const trade of trades) {
        if (!trade.openTime) continue;

        const openSec = Math.floor(new Date(trade.openTime).getTime() / 1000);
        const closeSec = trade.closeTime ? Math.floor(new Date(trade.closeTime).getTime() / 1000) : null;

        // Check if entry falls in candle time range
        if (openSec >= minTime && openSec <= maxTime) {
          markers.push({
            time: openSec as UTCTimestamp,
            position: trade.type === 'BUY' ? 'belowBar' : 'aboveBar',
            color: trade.type === 'BUY' ? '#10b981' : '#f43f5e',
            shape: trade.type === 'BUY' ? 'arrowUp' : 'arrowDown',
            text: `${trade.type} #${trade.ticket || ''} @ ${trade.openPrice}`
          });
        }

        // Check if exit falls in candle time range
        if (closeSec && closeSec >= minTime && closeSec <= maxTime) {
          const isWin = trade.status === 'WIN';
          markers.push({
            time: closeSec as UTCTimestamp,
            position: isWin ? 'aboveBar' : 'belowBar',
            color: isWin ? '#34d399' : '#fb7185',
            shape: 'circle',
            text: `${isWin ? '✓' : '✗'} ${isWin ? '+' : ''}$${trade.profit.toFixed(0)}`
          });
        }
      }
    }

    // Sort markers by time ASC
    markers.sort((a, b) => a.time - b.time);

    if (markers.length > 0) {
      seriesMarkers = createSeriesMarkers(mainSeries, markers);
    }
  }

  function clearAllSeries() {
    if (!chart) return;
    if (mainSeries) {
      chart.removeSeries(mainSeries);
      mainSeries = null;
    }
    if (volumeSeries) {
      chart.removeSeries(volumeSeries);
      volumeSeries = null;
    }
    if (zigzagSeries) {
      chart.removeSeries(zigzagSeries);
      zigzagSeries = null;
    }
    if (bosPrimitive) {
      if (mainSeries) {
        try {
          mainSeries.detachPrimitive(bosPrimitive);
        } catch {}
      }
      bosPrimitive = null;
    }
    if (bidSeries) {
      chart.removeSeries(bidSeries);
      bidSeries = null;
    }
    if (askSeries) {
      chart.removeSeries(askSeries);
      askSeries = null;
    }
    seriesMarkers = null;
  }

  function handleSelectTimeframe(tf: string) {
    selectedTf = tf;
    viewMode = 'candles';
    onTimeframeChange?.(tf);
    loadData();
  }

  function handleSelectMode(mode: 'candles' | 'ticks') {
    viewMode = mode;
    loadData();
  }

  function handleResetZoom() {
    if (chart) {
      chart.timeScale().fitContent();
    }
  }

  function toggleFullscreen() {
    isFullscreen = !isFullscreen;
  }

  onMount(() => {
    initChart();
    loadData();
  });

  onDestroy(() => {
    if (chart) {
      chart.remove();
      chart = null;
    }
  });
</script>

<div
  class="flex flex-col h-full w-full bg-[#080d1a] text-slate-100 overflow-hidden select-none {isFullscreen ? 'fixed inset-0 z-50' : 'relative'}"
>
  <!-- TOP TOOLBAR -->
  <div class="flex-none bg-[#0e1626] border-b border-slate-800 px-4 py-2.5 flex flex-wrap items-center justify-between gap-3 shadow-md">
    <!-- Left Section: Navigation, Symbol & Mode -->
    <div class="flex items-center gap-3">
      <!-- Back Button -->
      {#if onClose}
        <button
          type="button"
          onclick={onClose}
          class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-semibold bg-slate-800 hover:bg-slate-700 text-slate-300 hover:text-white transition-all cursor-pointer border border-slate-700 shadow-2xs"
          title="Return to Backtest Dashboard"
        >
          <ArrowLeft class="w-3.5 h-3.5" />
          <span class="hidden sm:inline">Back</span>
        </button>
      {/if}

      <!-- Fixed Instrument Badge: XAUUSD (Gold) -->
      <div class="flex items-center gap-1.5 px-3 py-1 rounded-lg bg-amber-500/15 border border-amber-500/40 text-amber-300 shadow-2xs" title="Instrument locked to XAUUSD (Gold)">
        <Coins class="w-3.5 h-3.5 text-amber-400" />
        <span class="text-xs font-black tracking-wide font-mono">XAUUSD</span>
        <span class="text-[10px] text-amber-400/80 font-bold px-1.5 py-0.2 rounded bg-amber-500/20 border border-amber-500/30">Gold</span>
      </div>

      <div class="h-4 w-px bg-slate-800 hidden sm:block"></div>

      <!-- Mode Switch: Candles vs Ticks -->
      <div class="flex items-center bg-slate-900/90 p-0.5 rounded-lg border border-slate-700 text-xs shadow-inner">
        <button
          type="button"
          onclick={() => handleSelectMode('candles')}
          class="flex items-center gap-1 px-2.5 py-1 rounded-md font-bold transition-all cursor-pointer {viewMode === 'candles' ? 'bg-sky-600 text-white shadow-xs' : 'text-slate-400 hover:text-slate-200'}"
        >
          <CandlestickChart class="w-3.5 h-3.5" />
          <span>Candles</span>
        </button>
        <button
          type="button"
          onclick={() => handleSelectMode('ticks')}
          class="flex items-center gap-1 px-2.5 py-1 rounded-md font-bold transition-all cursor-pointer {viewMode === 'ticks' ? 'bg-indigo-600 text-white shadow-xs' : 'text-slate-400 hover:text-slate-200'}"
        >
          <Zap class="w-3.5 h-3.5 text-amber-300" />
          <span>Ticks</span>
        </button>
      </div>

      <!-- Timeframe Buttons (if in Candles mode) -->
      {#if viewMode === 'candles'}
        <div class="flex items-center bg-slate-900/70 border border-slate-800 rounded-lg p-0.5 gap-0.5">
          {#each quickTimeframes as tf}
            <button
              type="button"
              onclick={() => handleSelectTimeframe(tf)}
              class="px-2 py-0.8 rounded text-[11px] font-mono font-bold transition-all uppercase cursor-pointer {selectedTf === tf ? 'bg-sky-500 text-white shadow-2xs' : 'text-slate-400 hover:text-slate-100 hover:bg-slate-800'}"
            >
              {tf}
            </button>
          {/each}

          <!-- Full 19 ClickHouse timeframes dropdown -->
          <div class="ml-1 pl-1 border-l border-slate-800">
            <select
              value={selectedTf}
              onchange={(e) => handleSelectTimeframe((e.target as HTMLSelectElement).value)}
              class="bg-transparent text-[11px] font-mono font-bold text-sky-400 focus:outline-none cursor-pointer"
              title="All 19 ClickHouse timeframes"
            >
              {#each TIMEFRAMES as tf}
                <option value={tf.name} class="bg-[#0e1626] text-slate-200">
                  {tf.name.toUpperCase()} ({tf.label})
                </option>
              {/each}
            </select>
          </div>
        </div>
      {/if}
    </div>

    <!-- Center/Right Section: Chart Type, Indicators & Actions -->
    <div class="flex items-center gap-2">
      <!-- Chart Type Selector (Candlestick, Bar, Line, Area) -->
      {#if viewMode === 'candles'}
        <div class="flex items-center bg-slate-900 border border-slate-800 rounded-lg p-0.5 text-xs">
          <button
            type="button"
            onclick={() => { chartType = 'candlestick'; renderCandleChart(); }}
            class="px-2 py-1 rounded text-[11px] font-medium transition-all {chartType === 'candlestick' ? 'bg-slate-700 text-white' : 'text-slate-400 hover:text-slate-200'}"
            title="Candlestick Chart"
          >
            🕯️
          </button>
          <button
            type="button"
            onclick={() => { chartType = 'bar'; renderCandleChart(); }}
            class="px-2 py-1 rounded text-[11px] font-medium transition-all {chartType === 'bar' ? 'bg-slate-700 text-white' : 'text-slate-400 hover:text-slate-200'}"
            title="Bar Chart"
          >
            📊
          </button>
          <button
            type="button"
            onclick={() => { chartType = 'line'; renderCandleChart(); }}
            class="px-2 py-1 rounded text-[11px] font-medium transition-all {chartType === 'line' ? 'bg-slate-700 text-white' : 'text-slate-400 hover:text-slate-200'}"
            title="Line Chart"
          >
            📈
          </button>
          <button
            type="button"
            onclick={() => { chartType = 'area'; renderCandleChart(); }}
            class="px-2 py-1 rounded text-[11px] font-medium transition-all {chartType === 'area' ? 'bg-slate-700 text-white' : 'text-slate-400 hover:text-slate-200'}"
            title="Area Chart"
          >
            🌊
          </button>
        </div>
      {/if}

      <!-- Indicators Popover -->
      <div class="relative">
        <button
          type="button"
          onclick={() => showIndicatorsMenu = !showIndicatorsMenu}
          class="flex items-center gap-1.5 px-2.5 py-1.5 rounded-lg text-xs font-semibold bg-slate-900 hover:bg-slate-800 border border-slate-700 text-slate-300 transition-all cursor-pointer"
        >
          <SlidersHorizontal class="w-3.5 h-3.5 text-sky-400" />
          <span class="hidden sm:inline">Indicators</span>
          <ChevronDown class="w-3 h-3 text-slate-400" />
        </button>

        {#if showIndicatorsMenu}
          <div
            class="absolute right-0 top-full mt-1.5 w-56 bg-[#0e1626] border border-slate-700 rounded-xl shadow-xl p-3 z-50 text-xs space-y-2 backdrop-blur-md"
          >
            <div class="text-[10px] uppercase font-bold text-slate-400 tracking-wider pb-1 border-b border-slate-800">
              Chart Overlays
            </div>

            <label class="flex items-center justify-between cursor-pointer text-slate-200 hover:text-white">
              <span class="flex items-center gap-1.5">
                <BarChart3 class="w-3.5 h-3.5 text-sky-400" />
                Volume Sub-panel
              </span>
              <input
                type="checkbox"
                bind:checked={showVolume}
                onchange={() => (viewMode === 'candles' ? renderCandleChart() : renderTicksChart())}
                class="accent-sky-500 rounded"
              />
            </label>

            {#if viewMode === 'candles'}
              <label class="flex items-center justify-between cursor-pointer text-slate-200 hover:text-white">
                <span class="flex items-center gap-1.5">
                  <Sparkles class="w-3.5 h-3.5 text-emerald-400" />
                  Strategy Trades ({trades.length})
                </span>
                <input
                  type="checkbox"
                  bind:checked={showTradesOverlay}
                  onchange={renderCandleChart}
                  class="accent-emerald-500 rounded"
                />
              </label>

              <!-- Master.mq5 Market Structure Indicator -->
              <div class="pt-2 border-t border-slate-800 space-y-1.5">
                <label class="flex items-center justify-between cursor-pointer text-sky-300 hover:text-sky-200 font-bold">
                  <span class="flex items-center gap-1.5">
                    <TrendingUp class="w-3.5 h-3.5 text-sky-400" />
                    Market Structure (Master.mq5)
                  </span>
                  <input
                    type="checkbox"
                    bind:checked={showMarketStructure}
                    onchange={renderCandleChart}
                    class="accent-sky-500 rounded"
                  />
                </label>

                {#if showMarketStructure}
                  <div class="pl-2 space-y-1 text-[11px] text-slate-300">
                    <label class="flex items-center justify-between cursor-pointer hover:text-white">
                      <span>ZigZag Swings</span>
                      <input
                        type="checkbox"
                        bind:checked={showZigZagLine}
                        onchange={renderCandleChart}
                        class="accent-sky-500 rounded"
                      />
                    </label>
                    <label class="flex items-center justify-between cursor-pointer hover:text-white">
                      <span>HH / LH / HL / LL</span>
                      <input
                        type="checkbox"
                        bind:checked={showStructureLabels}
                        onchange={renderCandleChart}
                        class="accent-sky-500 rounded"
                      />
                    </label>
                    <label class="flex items-center justify-between cursor-pointer hover:text-white">
                      <span>BOS Levels (Dashed)</span>
                      <input
                        type="checkbox"
                        bind:checked={showBOS}
                        onchange={renderCandleChart}
                        class="accent-sky-500 rounded"
                      />
                    </label>

                    <!-- Dynamic 4-Metric Settings (Before / After) -->
                    <div class="pt-1.5 border-t border-slate-800/60 grid grid-cols-2 gap-1.5 text-[10px] text-slate-400">
                      <div>
                        <span>High Before:</span>
                        <select
                          bind:value={msHighBefore}
                          onchange={renderCandleChart}
                          class="w-full bg-slate-900 border border-slate-700 rounded px-1.5 py-0.5 text-slate-200 mt-0.5"
                        >
                          {#each [0, 1, 2, 3, 4, 5] as v}
                            <option value={v}>{v}</option>
                          {/each}
                        </select>
                      </div>
                      <div>
                        <span>High After:</span>
                        <select
                          bind:value={msHighAfter}
                          onchange={renderCandleChart}
                          class="w-full bg-slate-900 border border-slate-700 rounded px-1.5 py-0.5 text-slate-200 mt-0.5"
                        >
                          {#each [0, 1, 2, 3, 4, 5] as v}
                            <option value={v}>{v}</option>
                          {/each}
                        </select>
                      </div>
                      <div>
                        <span>Low Before:</span>
                        <select
                          bind:value={msLowBefore}
                          onchange={renderCandleChart}
                          class="w-full bg-slate-900 border border-slate-700 rounded px-1.5 py-0.5 text-slate-200 mt-0.5"
                        >
                          {#each [0, 1, 2, 3, 4, 5] as v}
                            <option value={v}>{v}</option>
                          {/each}
                        </select>
                      </div>
                      <div>
                        <span>Low After:</span>
                        <select
                          bind:value={msLowAfter}
                          onchange={renderCandleChart}
                          class="w-full bg-slate-900 border border-slate-700 rounded px-1.5 py-0.5 text-slate-200 mt-0.5"
                        >
                          {#each [0, 1, 2, 3, 4, 5] as v}
                            <option value={v}>{v}</option>
                          {/each}
                        </select>
                      </div>
                    </div>
                  </div>
                {/if}
              </div>
            {/if}
          </div>
        {/if}
      </div>

      <!-- Limit Selector -->
      <select
        value={barLimit}
        onchange={(e) => { barLimit = Number((e.target as HTMLSelectElement).value); loadData(); }}
        class="bg-slate-900 border border-slate-700 rounded-lg px-2 py-1 text-xs font-mono text-slate-300 focus:outline-none cursor-pointer"
        title="Number of data points to fetch from ClickHouse"
      >
        <option value={500}>500 bars</option>
        <option value={1000}>1,000 bars</option>
        <option value={2500}>2,500 bars</option>
        <option value={5000}>5,000 bars</option>
      </select>

      <!-- Reload Button -->
      <button
        type="button"
        onclick={loadData}
        disabled={isLoading}
        class="p-1.5 rounded-lg bg-slate-900 hover:bg-slate-800 border border-slate-700 text-slate-300 hover:text-white transition-all cursor-pointer disabled:opacity-50"
        title="Refresh data from ClickHouse"
      >
        <RotateCcw class="w-3.5 h-3.5 {isLoading ? 'animate-spin text-sky-400' : ''}" />
      </button>

      <!-- Auto Zoom / Fit Button -->
      <button
        type="button"
        onclick={handleResetZoom}
        class="px-2 py-1 rounded-lg bg-slate-900 hover:bg-slate-800 border border-slate-700 text-slate-300 hover:text-white text-xs font-medium transition-all cursor-pointer"
        title="Fit Chart to Viewport"
      >
        Fit
      </button>

      <!-- Fullscreen Button -->
      <button
        type="button"
        onclick={toggleFullscreen}
        class="p-1.5 rounded-lg bg-slate-900 hover:bg-slate-800 border border-slate-700 text-slate-300 hover:text-white transition-all cursor-pointer"
        title={isFullscreen ? 'Exit Fullscreen' : 'Enter Fullscreen'}
      >
        {#if isFullscreen}
          <Minimize2 class="w-3.5 h-3.5" />
        {:else}
          <Maximize2 class="w-3.5 h-3.5" />
        {/if}
      </button>
    </div>
  </div>

  <!-- HOVER STATS / CROSSHAIR LEGEND BAR -->
  <div class="flex-none bg-[#0b1120] border-b border-slate-800/80 px-4 py-1.5 flex flex-wrap items-center justify-between text-xs font-mono">
    <!-- Active Candle / Tick Values -->
    <div class="flex flex-wrap items-center gap-3">
      <div class="flex items-center gap-1.5">
        <span class="font-extrabold text-amber-400">{selectedInstrument}</span>
        <span class="px-1.5 py-0.2 rounded bg-slate-800 text-[10px] text-sky-400 font-bold uppercase">
          {viewMode === 'candles' ? selectedTf : 'TICKS'}
        </span>
      </div>

      {#if viewMode === 'candles' && activeCandle}
        <div class="flex items-center gap-2 text-slate-300">
          <span>O: <strong class="text-white">{activeCandle.open.toFixed(3)}</strong></span>
          <span>H: <strong class="text-white">{activeCandle.high.toFixed(3)}</strong></span>
          <span>L: <strong class="text-white">{activeCandle.low.toFixed(3)}</strong></span>
          <span>C: <strong class="text-white">{activeCandle.close.toFixed(3)}</strong></span>

          {#if candleChange}
            <span class="font-bold {candleChange.diff >= 0 ? 'text-emerald-400' : 'text-rose-400'}">
              {candleChange.diff >= 0 ? '+' : ''}{candleChange.diff.toFixed(3)} ({candleChange.diff >= 0 ? '+' : ''}{candleChange.pct.toFixed(2)}%)
            </span>
          {/if}

          {#if activeCandle.volume}
            <span class="text-slate-400">Vol: <strong class="text-slate-200">{activeCandle.volume.toLocaleString()}</strong></span>
          {/if}

          {#if activeCandle.avg_spread}
            <span class="text-slate-400">Spread: <strong class="text-amber-300">{activeCandle.avg_spread}</strong></span>
          {/if}
        </div>
      {:else if viewMode === 'ticks' && ticksStats}
        <div class="flex items-center gap-2 text-slate-300">
          <span>Bid: <strong class="text-emerald-400">{ticksStats.latestBid.toFixed(3)}</strong></span>
          <span>Ask: <strong class="text-rose-400">{ticksStats.latestAsk.toFixed(3)}</strong></span>
          <span>Spread: <strong class="text-amber-400">{ticksStats.latestSpread.toFixed(3)}</strong></span>
          <span>Avg Spread: <strong class="text-slate-300">{ticksStats.avgSpread.toFixed(3)}</strong></span>
          <span>Ticks: <strong class="text-indigo-300">{ticksStats.count.toLocaleString()}</strong></span>
        </div>
      {/if}
    </div>

    <!-- Right Side: ClickHouse Telemetry & Structure Indicator -->
    <div class="flex items-center gap-2 text-slate-500 text-[11px]">
      {#if viewMode === 'candles' && showMarketStructure && marketStructureResult}
        <div class="flex items-center gap-1.5 px-2 py-0.5 rounded bg-sky-950/70 border border-sky-800/80 text-sky-300 text-[10px]">
          <TrendingUp class="w-3 h-3 text-sky-400" />
          <span>Structure: <strong>{marketStructureResult.nodes.length}</strong> pivots • <strong>{marketStructureResult.bosLines.length}</strong> BOS</span>
        </div>
      {/if}

      <div class="flex items-center gap-1">
        <Database class="w-3 h-3 text-sky-500" />
        <span>ClickHouse geonera.{viewMode === 'candles' ? 'candles' : 'ticks'}</span>
      </div>
      {#if loadStats}
        <span>•</span>
        <span>{loadStats.count.toLocaleString()} rows</span>
        <span>•</span>
        <span class="text-emerald-400 font-semibold">{loadStats.elapsedMs}ms</span>
      {/if}
    </div>
  </div>

  <!-- MAIN CANVAS AREA -->
  <div class="flex-1 relative w-full h-full min-h-0 bg-[#080d1a]">
    <!-- Chart Container -->
    <div bind:this={chartContainer} class="w-full h-full"></div>

    <!-- Loading Overlay -->
    {#if isLoading}
      <div class="absolute inset-0 bg-[#080d1a]/70 backdrop-blur-xs flex items-center justify-center z-20">
        <div class="flex flex-col items-center gap-2 p-4 rounded-xl bg-slate-900 border border-slate-800 shadow-xl">
          <RotateCcw class="w-6 h-6 animate-spin text-sky-400" />
          <span class="text-xs font-mono text-slate-300">Fetching {selectedInstrument} {viewMode} from ClickHouse...</span>
        </div>
      </div>
    {/if}

    <!-- Error State Overlay -->
    {#if errorMessage}
      <div class="absolute inset-0 bg-[#080d1a]/90 flex items-center justify-center z-20">
        <div class="max-w-md p-6 rounded-2xl bg-rose-950/40 border border-rose-800 text-center space-y-3">
          <div class="text-rose-400 font-bold text-sm">Failed to Load Market Data</div>
          <p class="text-xs text-rose-200/80 font-mono">{errorMessage}</p>
          <button
            type="button"
            onclick={loadData}
            class="px-4 py-1.5 rounded-lg bg-rose-600 hover:bg-rose-500 text-white font-bold text-xs cursor-pointer shadow-md"
          >
            Retry Connection
          </button>
        </div>
      </div>
    {/if}
  </div>

  <!-- BOTTOM TICKS DRAWER (WHEN IN TICKS MODE) -->
  {#if viewMode === 'ticks' && ticks.length > 0}
    <div class="flex-none h-44 bg-[#0a0f1d] border-t border-slate-800 flex flex-col">
      <div class="flex-none px-4 py-1.5 bg-[#0e1626] border-b border-slate-800 flex items-center justify-between text-xs font-mono">
        <div class="flex items-center gap-2">
          <Zap class="w-3.5 h-3.5 text-amber-400" />
          <span class="font-bold text-slate-200">High-Frequency Tick Stream</span>
          <span class="text-slate-500 text-[10px]">({ticks.length} ticks loaded)</span>
        </div>
        <div class="text-slate-400 text-[10px]">
          Timestamps in UTC microsecond precision
        </div>
      </div>

      <div class="flex-1 overflow-y-auto font-mono text-[11px]">
        <table class="w-full text-left border-collapse">
          <thead class="sticky top-0 bg-[#0e1626] text-slate-400 text-[10px] uppercase border-b border-slate-800">
            <tr>
              <th class="px-4 py-1.5 font-bold">Time (UTC)</th>
              <th class="px-3 py-1.5 font-bold text-right">Bid</th>
              <th class="px-3 py-1.5 font-bold text-right">Ask</th>
              <th class="px-3 py-1.5 font-bold text-right">Spread</th>
              <th class="px-3 py-1.5 font-bold text-right">Bid Vol</th>
              <th class="px-3 py-1.5 font-bold text-right">Ask Vol</th>
            </tr>
          </thead>
          <tbody class="divide-y divide-slate-800/40">
            {#each ticks.slice().reverse().slice(0, 100) as tick}
              <tr class="hover:bg-slate-800/40 transition-colors">
                <td class="px-4 py-1 text-slate-400 whitespace-nowrap">{tick.time_str}</td>
                <td class="px-3 py-1 text-right text-emerald-400 font-semibold">{tick.bid.toFixed(3)}</td>
                <td class="px-3 py-1 text-right text-rose-400 font-semibold">{tick.ask.toFixed(3)}</td>
                <td class="px-3 py-1 text-right text-amber-400">{tick.spread.toFixed(3)}</td>
                <td class="px-3 py-1 text-right text-slate-300">{tick.bid_volume}</td>
                <td class="px-3 py-1 text-right text-slate-300">{tick.ask_volume}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    </div>
  {/if}
</div>
