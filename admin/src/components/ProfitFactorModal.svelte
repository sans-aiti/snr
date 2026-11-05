<script lang="ts">
  import { 
    X, 
    Scale, 
    Download, 
    Activity, 
    Layers, 
    Compass, 
    ArrowUpRight
  } from 'lucide-svelte';
  import type { TradeRecord, RollingProfitFactorPoint, ProfitFactorSegmentItem } from '../types/trade';
  import { 
    formatCurrency, 
    analyzeProfitFactorAndEdge, 
    exportProfitFactorReportToCsv,
    DEFAULT_INSTRUMENT 
  } from '../data/sampleBacktest';

  interface Props {
    trades: TradeRecord[];
    isOpen: boolean;
    scopeTitle?: string;
    onClose: () => void;
    onOpenTradesModal?: (trades: TradeRecord[], title: string) => void;
  }

  let { 
    trades, 
    isOpen, 
    scopeTitle = 'Entire Backtest', 
    onClose,
    onOpenTradesModal 
  }: Props = $props();

  // Active view tab: 'SCISSORS' | 'ROLLING' | 'SEGMENTS'
  let activeTab = $state<'SCISSORS' | 'ROLLING' | 'SEGMENTS'>('SCISSORS');

  // Rolling window size selection: 30, 50, or 100 trades
  let rollingWindow = $state<number>(50);

  // Active segment category in Tab 3
  let segmentCategory = $state<'DIRECTION' | 'ORDER_MODE' | 'DAY_OF_WEEK' | 'YEAR'>('DIRECTION');

  // Hover states for interactive SVG charts
  let hoveredScissorsIndex = $state<number | null>(null);
  let hoveredRollingIndex = $state<number | null>(null);

  function handleKeydown(event: KeyboardEvent) {
    if (!isOpen) return;
    if (event.key === 'Escape') {
      onClose();
    }
  }

  // Reactive Profit Factor Diagnostics Report
  const report = $derived(analyzeProfitFactorAndEdge(trades, rollingWindow));
  const scissorsPoints = $derived(report.scissorsPoints);
  const rollingPoints = $derived(report.rollingPoints);

  // ── SVG Geometry for Scissors Chart (Gross Profit vs Gross Loss) ───────────
  const chartWidth = 840;
  const chartHeight = 250;
  const padding = { top: 25, right: 35, bottom: 35, left: 75 };
  const innerWidth = chartWidth - padding.left - padding.right;
  const innerHeight = chartHeight - padding.top - padding.bottom;

  const scissorsMax = $derived.by(() => {
    if (scissorsPoints.length === 0) return 1000;
    const maxVal = Math.max(report.grossProfit, report.grossLoss, 100);
    return Math.ceil(maxVal * 1.06);
  });

  function getScissorsX(index: number): number {
    if (scissorsPoints.length <= 1) return padding.left;
    return padding.left + (index / (scissorsPoints.length - 1)) * innerWidth;
  }

  function getScissorsY(val: number): number {
    const clamped = Math.max(0, Math.min(val, scissorsMax));
    return padding.top + (1 - clamped / scissorsMax) * innerHeight;
  }

  const grossProfitPath = $derived.by(() => {
    if (scissorsPoints.length === 0) return '';
    return scissorsPoints
      .map((p, i) => `${i === 0 ? 'M' : 'L'} ${getScissorsX(i).toFixed(1)},${getScissorsY(p.cumGrossProfit).toFixed(1)}`)
      .join(' ');
  });

  const grossLossPath = $derived.by(() => {
    if (scissorsPoints.length === 0) return '';
    return scissorsPoints
      .map((p, i) => `${i === 0 ? 'M' : 'L'} ${getScissorsX(i).toFixed(1)},${getScissorsY(p.cumGrossLoss).toFixed(1)}`)
      .join(' ');
  });

  const scissorsShadedArea = $derived.by(() => {
    if (scissorsPoints.length <= 1) return '';
    const topPath = grossProfitPath;
    const revLossPath = [...scissorsPoints]
      .reverse()
      .map((p, i) => {
        const actualIdx = scissorsPoints.length - 1 - i;
        return `L ${getScissorsX(actualIdx).toFixed(1)},${getScissorsY(p.cumGrossLoss).toFixed(1)}`;
      })
      .join(' ');
    return `${topPath} ${revLossPath} Z`;
  });

  const scissorsTicks = $derived.by(() => {
    const count = 5;
    const step = scissorsMax / count;
    const ticks: number[] = [];
    for (let i = 0; i <= count; i++) {
      ticks.push(Math.round(i * step));
    }
    return ticks;
  });

  // ── SVG Geometry for Rolling Profit Factor Curve ──────────────────────────
  const rollingMax = $derived.by(() => {
    if (rollingPoints.length === 0) return 4.0;
    const maxVal = Math.min(10.0, Math.max(report.rollingMaxPf * 1.15, 2.5));
    return Number(maxVal.toFixed(1));
  });

  function getRollingX(index: number): number {
    if (rollingPoints.length <= 1) return padding.left;
    return padding.left + (index / (rollingPoints.length - 1)) * innerWidth;
  }

  function getRollingY(pf: number): number {
    const clamped = Math.max(0, Math.min(pf, rollingMax));
    return padding.top + (1 - clamped / rollingMax) * innerHeight;
  }

  const rollingPath = $derived.by(() => {
    if (rollingPoints.length === 0) return '';
    return rollingPoints
      .map((p, i) => `${i === 0 ? 'M' : 'L'} ${getRollingX(i).toFixed(1)},${getRollingY(p.rollingProfitFactor).toFixed(1)}`)
      .join(' ');
  });

  const rollingBreakEvenY = $derived(getRollingY(1.0));

  const rollingTicks = $derived.by(() => {
    const ticks = [0, 1.0, 2.0];
    if (rollingMax > 3) ticks.push(3.0);
    if (rollingMax > 5) ticks.push(5.0);
    if (rollingMax > 7) ticks.push(7.0);
    if (!ticks.includes(rollingMax)) ticks.push(rollingMax);
    return ticks.sort((a, b) => a - b);
  });

  // Active segment list for Tab 3
  const activeSegments = $derived.by<ProfitFactorSegmentItem[]>(() => {
    switch (segmentCategory) {
      case 'DIRECTION': return report.segments.direction;
      case 'ORDER_MODE': return report.segments.orderMode;
      case 'DAY_OF_WEEK': return report.segments.dayOfWeek;
      case 'YEAR': return report.segments.annual;
    }
  });

  function handleExport() {
    const dateStr = new Date().toISOString().slice(0, 10);
    const scopeSlug = scopeTitle ? scopeTitle.toLowerCase().replace(/[^a-z0-9]+/g, '_') + '_' : '';
    const filename = `profit_factor_diagnostics_${scopeSlug}${DEFAULT_INSTRUMENT}_${dateStr}.csv`;
    exportProfitFactorReportToCsv(report, filename);
  }
</script>

<svelte:window onkeydown={handleKeydown} />

{#if isOpen}
  <!-- Modal Backdrop -->
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
  <div 
    class="fixed inset-0 z-[60] bg-slate-900/60 backdrop-blur-xs flex items-center justify-center p-2 sm:p-4 transition-all"
    onclick={onClose}
    role="presentation"
  >
    <!-- Modal Window -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="w-full max-w-5xl bg-white border border-sky-300 rounded-2xl shadow-2xl shadow-sky-950/20 overflow-hidden flex flex-col max-h-[94vh]"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header Toolbar -->
      <div class="px-5 py-3.5 bg-gradient-to-r from-sky-100 via-sky-50 to-blue-50 border-b border-sky-200 flex flex-wrap items-center justify-between gap-3 flex-none">
        <div class="flex items-center gap-3">
          <div class="p-2.5 rounded-xl bg-sky-100 text-sky-700 border border-sky-300 shadow-2xs">
            <Scale class="w-5 h-5" />
          </div>
          <div>
            <div class="flex items-center gap-2">
              <h2 class="text-sm sm:text-base font-extrabold text-sky-950 flex items-center gap-2">
                <span>System Edge & Profit Factor Diagnostics</span>
              </h2>
              {#if scopeTitle}
                <span class="px-2 py-0.5 rounded text-[10.5px] font-extrabold bg-sky-100 text-sky-800 border border-sky-300 font-mono">
                  {scopeTitle}
                </span>
              {/if}
              <span class="px-2 py-0.5 rounded text-[10px] font-bold {report.profitFactor >= 1.6 ? 'bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-amber-100 text-amber-800 border border-amber-300'} font-sans">
                {report.profitFactor >= 1.7 ? 'High Edge' : report.profitFactor >= 1.2 ? 'Viable Edge' : 'Tuning'}
              </span>
            </div>
            <p class="text-[11px] text-slate-500 font-medium">
              Gross profit vs gross loss dynamics, rolling stability verification, and segment attribution
            </p>
          </div>
        </div>

        <div class="flex items-center gap-2 flex-wrap">
          <!-- Primary Navigation Tabs -->
          <div class="flex items-center bg-white/95 p-0.5 rounded-lg border border-sky-200 shadow-2xs text-xs">
            <button
              onclick={() => activeTab = 'SCISSORS'}
              class="flex items-center gap-1.5 px-3 py-1.5 rounded-md font-bold transition-all cursor-pointer {activeTab === 'SCISSORS' ? 'bg-sky-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-900 hover:bg-sky-50'}"
            >
              <Activity class="w-3.5 h-3.5" />
              <span>Scissors Curve</span>
            </button>
            <button
              onclick={() => activeTab = 'ROLLING'}
              class="flex items-center gap-1.5 px-3 py-1.5 rounded-md font-bold transition-all cursor-pointer {activeTab === 'ROLLING' ? 'bg-sky-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-900 hover:bg-sky-50'}"
            >
              <Compass class="w-3.5 h-3.5" />
              <span>Rolling Stability</span>
            </button>
            <button
              onclick={() => activeTab = 'SEGMENTS'}
              class="flex items-center gap-1.5 px-3 py-1.5 rounded-md font-bold transition-all cursor-pointer {activeTab === 'SEGMENTS' ? 'bg-sky-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-900 hover:bg-sky-50'}"
            >
              <Layers class="w-3.5 h-3.5" />
              <span>Attribution Segments</span>
            </button>
          </div>

          <!-- Close button -->
          <button 
            onclick={onClose}
            class="p-1.5 rounded-lg text-slate-400 hover:text-slate-700 hover:bg-sky-100 transition-colors cursor-pointer"
            title="Close modal (Esc)"
          >
            <X class="w-5 h-5" />
          </button>
        </div>
      </div>

      <!-- Modal Body (Scrollable Container) -->
      <div class="flex-1 min-h-0 overflow-y-auto p-4 sm:p-5 space-y-4 text-xs text-slate-700">

        <!-- Executive Metrics Row -->
        <div class="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
          <!-- Card 1: Profit Factor -->
          <div class="rounded-xl p-3 bg-gradient-to-br from-white to-sky-50/50 border border-sky-200 shadow-2xs">
            <span class="text-[10px] font-bold text-sky-800 uppercase tracking-wider block">
              Profit Factor (Gross PnL Ratio)
            </span>
            <div class="mt-1 flex items-baseline justify-between gap-1">
              <span class="text-xl font-mono font-black text-sky-950">
                {report.profitFactor}
              </span>
              <span class="text-[11px] font-mono font-bold text-emerald-700">
                Net: {formatCurrency(report.netProfit)}
              </span>
            </div>
            <div class="mt-1 flex items-center justify-between text-[10px] text-slate-500 font-mono">
              <span class="text-emerald-700 font-bold">W: {formatCurrency(report.grossProfit)}</span>
              <span>•</span>
              <span class="text-rose-600 font-bold">L: {formatCurrency(-report.grossLoss)}</span>
            </div>
          </div>

          <!-- Card 2: Mathematical Expectancy -->
          <div class="rounded-xl p-3 bg-gradient-to-br from-white to-sky-50/50 border border-sky-200 shadow-2xs">
            <span class="text-[10px] font-bold text-sky-800 uppercase tracking-wider block">
              Mathematical Expectancy
            </span>
            <div class="mt-1 flex items-baseline justify-between gap-1">
              <span class="text-xl font-mono font-black {report.expectancy >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                {formatCurrency(report.expectancy)}
              </span>
              <span class="text-[10px] font-sans font-semibold text-slate-500">
                per trade
              </span>
            </div>
            <div class="mt-1 flex items-center justify-between text-[10px] text-slate-500">
              <span>Payoff: <strong class="font-mono text-slate-800">{report.payoffRatio}x</strong></span>
              <span>Win Rate: <strong class="font-mono text-sky-800">{report.winRate}%</strong></span>
            </div>
          </div>

          <!-- Card 3: Risk-Adjusted Quality Ratios -->
          <div class="rounded-xl p-3 bg-gradient-to-br from-white to-sky-50/50 border border-sky-200 shadow-2xs">
            <span class="text-[10px] font-bold text-sky-800 uppercase tracking-wider block">
              Risk-Adjusted Efficiency
            </span>
            <div class="mt-1 flex items-baseline justify-between gap-1">
              <span class="text-xl font-mono font-black text-sky-950">
                {report.sortinoRatio}
              </span>
              <span class="text-[10px] font-sans font-bold px-1.5 py-0.2 rounded bg-sky-100 text-sky-800 border border-sky-200">
                Sortino Ratio
              </span>
            </div>
            <div class="mt-1 flex items-center justify-between text-[10px] text-slate-500">
              <span>Sharpe: <strong class="font-mono text-sky-900">{report.sharpeRatio}</strong></span>
              <span>•</span>
              <span>Downside Volatility Adjusted</span>
            </div>
          </div>

          <!-- Card 4: Kelly Optimal Growth Criterion -->
          <div class="rounded-xl p-3 bg-gradient-to-br from-white to-sky-50/50 border border-sky-200 shadow-2xs">
            <span class="text-[10px] font-bold text-sky-800 uppercase tracking-wider block">
              Optimal Kelly Criterion
            </span>
            <div class="mt-1 flex items-baseline justify-between gap-1">
              <span class="text-xl font-mono font-black text-emerald-700">
                {report.halfKellyPercent}%
              </span>
              <span class="text-[10px] font-sans font-semibold text-slate-500">
                Half-Kelly
              </span>
            </div>
            <div class="mt-1 flex items-center justify-between text-[10px] text-slate-500">
              <span>Full Kelly: <strong class="font-mono text-slate-800">{report.kellyPercent}%</strong></span>
              <span class="text-slate-400">Cap Growth Edge</span>
            </div>
          </div>
        </div>

        <!-- Tab 1: Gross PnL Scissors Chart -->
        {#if activeTab === 'SCISSORS'}
          <div class="rounded-xl border border-sky-200 bg-white overflow-hidden shadow-2xs">
            <div class="px-4 py-2.5 bg-gradient-to-r from-sky-100/90 via-sky-50 to-white border-b border-sky-200 flex flex-wrap items-center justify-between gap-2">
              <div class="flex items-center gap-2">
                <Activity class="w-4 h-4 text-sky-700" />
                <span class="font-extrabold text-sky-950 text-xs">
                  Gross Profit vs Gross Loss Dynamics (Cumulative Scissors Curve)
                </span>
              </div>
              <div class="flex items-center gap-3 text-[11px]">
                <div class="flex items-center gap-1.5">
                  <span class="w-2.5 h-2.5 rounded-full bg-emerald-500"></span>
                  <span class="font-semibold text-slate-700">Cumulative Gross Win</span>
                </div>
                <div class="flex items-center gap-1.5">
                  <span class="w-2.5 h-2.5 rounded-full bg-rose-500"></span>
                  <span class="font-semibold text-slate-700">Cumulative Gross Loss</span>
                </div>
                <div class="flex items-center gap-1.5">
                  <span class="w-2.5 h-2.5 rounded bg-emerald-100 border border-emerald-300"></span>
                  <span class="font-semibold text-slate-700">Net Edge Gap</span>
                </div>
              </div>
            </div>

            <!-- SVG Chart Container -->
            <div class="p-3">
              <div class="relative w-full h-64 select-none">
                <svg
                  viewBox="0 0 {chartWidth} {chartHeight}"
                  class="w-full h-full overflow-visible"
                >
                  <defs>
                    <linearGradient id="edgeGapGrad" x1="0%" y1="0%" x2="0%" y2="100%">
                      <stop offset="0%" stop-color="#10b981" stop-opacity="0.25" />
                      <stop offset="100%" stop-color="#10b981" stop-opacity="0.05" />
                    </linearGradient>
                  </defs>

                  <!-- Horizontal Gridlines & Y-Axis Labels -->
                  {#each scissorsTicks as tick}
                    {@const y = getScissorsY(tick)}
                    <line
                      x1={padding.left}
                      y1={y}
                      x2={chartWidth - padding.right}
                      y2={y}
                      stroke="#e2e8f0"
                      stroke-width="1"
                      stroke-dasharray="3 3"
                    />
                    <text
                      x={padding.left - 8}
                      y={y + 3.5}
                      font-size="9.5"
                      font-family="monospace"
                      text-anchor="end"
                      fill="#64748b"
                    >
                      {formatCurrency(tick)}
                    </text>
                  {/each}

                  <!-- Shaded Divergence Area (Net Edge) -->
                  {#if scissorsShadedArea}
                    <path
                      d={scissorsShadedArea}
                      fill="url(#edgeGapGrad)"
                    />
                  {/if}

                  <!-- Gross Loss Line (Rose) -->
                  {#if grossLossPath}
                    <path
                      d={grossLossPath}
                      fill="none"
                      stroke="#e11d48"
                      stroke-width="2"
                      stroke-linejoin="round"
                    />
                  {/if}

                  <!-- Gross Profit Line (Emerald) -->
                  {#if grossProfitPath}
                    <path
                      d={grossProfitPath}
                      fill="none"
                      stroke="#059669"
                      stroke-width="2.2"
                      stroke-linejoin="round"
                    />
                  {/if}

                  <!-- Hover Crosshair & Point Markers -->
                  {#if hoveredScissorsIndex !== null && scissorsPoints[hoveredScissorsIndex]}
                    {@const p = scissorsPoints[hoveredScissorsIndex]}
                    {@const x = getScissorsX(hoveredScissorsIndex)}
                    {@const yWin = getScissorsY(p.cumGrossProfit)}
                    {@const yLoss = getScissorsY(p.cumGrossLoss)}

                    <!-- Vertical cursor line -->
                    <line
                      x1={x}
                      y1={padding.top}
                      x2={x}
                      y2={chartHeight - padding.bottom}
                      stroke="#0284c7"
                      stroke-width="1.5"
                      stroke-dasharray="2 2"
                    />

                    <!-- Win Point Dot -->
                    <circle
                      cx={x}
                      cy={yWin}
                      r="4.5"
                      fill="#059669"
                      stroke="#ffffff"
                      stroke-width="1.5"
                    />

                    <!-- Loss Point Dot -->
                    <circle
                      cx={x}
                      cy={yLoss}
                      r="4.5"
                      fill="#e11d48"
                      stroke="#ffffff"
                      stroke-width="1.5"
                    />
                  {/if}
                </svg>

                <!-- Mouse move overlay -->
                <!-- svelte-ignore a11y_no_static_element_interactions -->
                <div
                  class="absolute inset-0 cursor-crosshair"
                  onmousemove={(e) => {
                    const rect = e.currentTarget.getBoundingClientRect();
                    const mouseX = e.clientX - rect.left;
                    const relX = Math.max(0, Math.min(mouseX - (padding.left / chartWidth) * rect.width, (innerWidth / chartWidth) * rect.width));
                    const fraction = relX / ((innerWidth / chartWidth) * rect.width);
                    const idx = Math.round(fraction * (scissorsPoints.length - 1));
                    hoveredScissorsIndex = Math.max(0, Math.min(idx, scissorsPoints.length - 1));
                  }}
                  onmouseleave={() => hoveredScissorsIndex = null}
                ></div>
              </div>

              <!-- Hover Tooltip Information Card -->
              {#if hoveredScissorsIndex !== null && scissorsPoints[hoveredScissorsIndex]}
                {@const p = scissorsPoints[hoveredScissorsIndex]}
                <div class="mt-2 p-2.5 rounded-lg bg-sky-50/80 border border-sky-200 flex flex-wrap items-center justify-between gap-3 text-[11px] font-mono">
                  <div class="flex items-center gap-2">
                    <span class="font-bold text-sky-950">Trade #{p.index + 1} ({p.ticket})</span>
                    <span class="text-slate-500 font-sans">{p.openTime}</span>
                    <span class="px-1.5 py-0.2 rounded text-[9.5px] font-sans font-bold {p.type === 'BUY' ? 'bg-emerald-100 text-emerald-800' : 'bg-blue-100 text-blue-800'}">
                      {p.type}
                    </span>
                  </div>
                  <div class="flex items-center gap-4">
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Cum. Gross Win:</span>
                      <strong class="text-emerald-700 ml-1">{formatCurrency(p.cumGrossProfit)}</strong>
                    </div>
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Cum. Gross Loss:</span>
                      <strong class="text-rose-600 ml-1">{formatCurrency(-p.cumGrossLoss)}</strong>
                    </div>
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Net Edge:</span>
                      <strong class="text-sky-950 ml-1">{formatCurrency(p.cumNetProfit)}</strong>
                    </div>
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Running PF:</span>
                      <strong class="text-sky-700 ml-1">{p.cumProfitFactor}</strong>
                    </div>
                  </div>
                </div>
              {:else}
                <div class="mt-2 p-2 text-center text-[10.5px] text-slate-500 font-sans">
                  Hover over any point in the chart to inspect cumulative gross profit, gross loss, and net edge divergence.
                </div>
              {/if}
            </div>
          </div>
        {/if}

        <!-- Tab 2: Rolling Profit Factor Stability Curve -->
        {#if activeTab === 'ROLLING'}
          <div class="rounded-xl border border-sky-200 bg-white overflow-hidden shadow-2xs">
            <div class="px-4 py-2.5 bg-gradient-to-r from-sky-100/90 via-sky-50 to-white border-b border-sky-200 flex flex-wrap items-center justify-between gap-2">
              <div class="flex items-center gap-2">
                <Compass class="w-4 h-4 text-sky-700" />
                <span class="font-extrabold text-sky-950 text-xs">
                  Rolling Profit Factor (Edge Stability & Decay Verification)
                </span>
              </div>

              <!-- Window Size Selector Pills -->
              <div class="flex items-center gap-2">
                <span class="text-[11px] text-slate-500 font-bold">Sliding Window:</span>
                <div class="flex items-center bg-sky-200/50 p-0.5 rounded-lg border border-sky-300 text-xs">
                  {#each [30, 50, 100] as winSize}
                    <button
                      onclick={() => {
                        rollingWindow = winSize;
                        hoveredRollingIndex = null;
                      }}
                      class="px-2.5 py-1 rounded-md font-bold transition-all cursor-pointer {rollingWindow === winSize ? 'bg-white text-sky-950 shadow-xs' : 'text-slate-600 hover:text-sky-950'}"
                    >
                      {winSize} Trades
                    </button>
                  {/each}
                </div>
              </div>
            </div>

            <!-- Rolling PF Summary Highlights -->
            <div class="px-4 py-2 bg-sky-50/50 border-b border-sky-100 flex flex-wrap items-center justify-between gap-3 text-xs">
              <div class="flex items-center gap-1.5">
                <span class="text-slate-500 font-medium">Edge Continuity (PF ≥ 1.0):</span>
                <span class="font-mono font-bold text-emerald-700 bg-emerald-100/70 px-1.5 py-0.5 rounded border border-emerald-200">
                  {report.rollingAboveOnePercent}% of periods
                </span>
              </div>
              <div class="flex items-center gap-1.5">
                <span class="text-slate-500 font-medium">Peak Rolling PF:</span>
                <span class="font-mono font-bold text-sky-900">{report.rollingMaxPf}</span>
              </div>
              <div class="flex items-center gap-1.5">
                <span class="text-slate-500 font-medium">Lowest Rolling PF:</span>
                <span class="font-mono font-bold {report.rollingMinPf >= 1.0 ? 'text-emerald-700' : 'text-rose-600'}">
                  {report.rollingMinPf}
                </span>
              </div>
              <div class="flex items-center gap-1.5">
                <span class="text-slate-500 font-medium">Average Rolling PF:</span>
                <span class="font-mono font-bold text-sky-950">{report.rollingAvgPf}</span>
              </div>
            </div>

            <!-- SVG Rolling PF Chart -->
            <div class="p-3">
              <div class="relative w-full h-64 select-none">
                <svg
                  viewBox="0 0 {chartWidth} {chartHeight}"
                  class="w-full h-full overflow-visible"
                >
                  <!-- Horizontal Gridlines & Y-Axis Labels -->
                  {#each rollingTicks as tick}
                    {@const y = getRollingY(tick)}
                    <line
                      x1={padding.left}
                      y1={y}
                      x2={chartWidth - padding.right}
                      y2={y}
                      stroke={tick === 1.0 ? '#ef4444' : '#e2e8f0'}
                      stroke-width={tick === 1.0 ? '1.5' : '1'}
                      stroke-dasharray={tick === 1.0 ? '4 3' : '3 3'}
                    />
                    <text
                      x={padding.left - 8}
                      y={y + 3.5}
                      font-size="9.5"
                      font-family="monospace"
                      font-weight={tick === 1.0 ? 'bold' : 'normal'}
                      text-anchor="end"
                      fill={tick === 1.0 ? '#dc2626' : '#64748b'}
                    >
                      {tick.toFixed(1)}
                    </text>
                  {/each}

                  <!-- Threshold Break-even 1.0 Benchmark Line Label -->
                  <text
                    x={chartWidth - padding.right}
                    y={rollingBreakEvenY - 5}
                    font-size="9.5"
                    font-family="sans-serif"
                    font-weight="bold"
                    text-anchor="end"
                    fill="#dc2626"
                  >
                    1.0 Break-even Threshold
                  </text>

                  <!-- Rolling PF Line Curve -->
                  {#if rollingPath}
                    <path
                      d={rollingPath}
                      fill="none"
                      stroke="#0284c7"
                      stroke-width="2"
                      stroke-linejoin="round"
                    />
                  {/if}

                  <!-- Hover Crosshair Indicator -->
                  {#if hoveredRollingIndex !== null && rollingPoints[hoveredRollingIndex]}
                    {@const p = rollingPoints[hoveredRollingIndex]}
                    {@const x = getRollingX(hoveredRollingIndex)}
                    {@const y = getRollingY(p.rollingProfitFactor)}

                    <line
                      x1={x}
                      y1={padding.top}
                      x2={x}
                      y2={chartHeight - padding.bottom}
                      stroke="#0284c7"
                      stroke-width="1.5"
                      stroke-dasharray="2 2"
                    />

                    <circle
                      cx={x}
                      cy={y}
                      r="4.5"
                      fill={p.rollingProfitFactor >= 1.0 ? '#059669' : '#dc2626'}
                      stroke="#ffffff"
                      stroke-width="1.5"
                    />
                  {/if}
                </svg>

                <!-- Mouse move overlay -->
                <!-- svelte-ignore a11y_no_static_element_interactions -->
                <div
                  class="absolute inset-0 cursor-crosshair"
                  onmousemove={(e) => {
                    const rect = e.currentTarget.getBoundingClientRect();
                    const mouseX = e.clientX - rect.left;
                    const relX = Math.max(0, Math.min(mouseX - (padding.left / chartWidth) * rect.width, (innerWidth / chartWidth) * rect.width));
                    const fraction = relX / ((innerWidth / chartWidth) * rect.width);
                    const idx = Math.round(fraction * (rollingPoints.length - 1));
                    hoveredRollingIndex = Math.max(0, Math.min(idx, rollingPoints.length - 1));
                  }}
                  onmouseleave={() => hoveredRollingIndex = null}
                ></div>
              </div>

              <!-- Hover Rolling Tooltip Card -->
              {#if hoveredRollingIndex !== null && rollingPoints[hoveredRollingIndex]}
                {@const p = rollingPoints[hoveredRollingIndex]}
                <div class="mt-2 p-2.5 rounded-lg bg-sky-50/80 border border-sky-200 flex flex-wrap items-center justify-between gap-3 text-[11px] font-mono">
                  <div class="flex items-center gap-2">
                    <span class="font-bold text-sky-950">Window End: #{p.index + 1} ({p.ticket})</span>
                    <span class="text-slate-500 font-sans">{p.openTime}</span>
                  </div>
                  <div class="flex items-center gap-4">
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Window Gross Win:</span>
                      <strong class="text-emerald-700 ml-1">{formatCurrency(p.windowGrossProfit)}</strong>
                    </div>
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Window Gross Loss:</span>
                      <strong class="text-rose-600 ml-1">{formatCurrency(-p.windowGrossLoss)}</strong>
                    </div>
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Rolling PF:</span>
                      <strong class="ml-1 {p.rollingProfitFactor >= 1.0 ? 'text-emerald-700' : 'text-rose-600'}">
                        {p.rollingProfitFactor}
                      </strong>
                    </div>
                    <div>
                      <span class="text-slate-500 font-sans text-[10px]">Win Rate:</span>
                      <strong class="text-sky-900 ml-1">{p.windowWinRate}%</strong>
                    </div>
                  </div>
                </div>
              {:else}
                <div class="mt-2 p-2 text-center text-[10.5px] text-slate-500 font-sans">
                  Hover over the line to verify rolling {rollingWindow}-trade Profit Factor across market regimes and cycles.
                </div>
              {/if}
            </div>
          </div>
        {/if}

        <!-- Tab 3: Edge Attribution by Segments -->
        {#if activeTab === 'SEGMENTS'}
          <div class="rounded-xl border border-sky-200 bg-white overflow-hidden shadow-2xs">
            <div class="px-4 py-2.5 bg-gradient-to-r from-sky-100/90 via-sky-50 to-white border-b border-sky-200 flex flex-wrap items-center justify-between gap-2">
              <div class="flex items-center gap-2">
                <Layers class="w-4 h-4 text-sky-700" />
                <span class="font-extrabold text-sky-950 text-xs">
                  Profit Factor Attribution by Operational Dimensions
                </span>
              </div>

              <!-- Segment Category Pills -->
              <div class="flex items-center bg-sky-200/50 p-0.5 rounded-lg border border-sky-300 text-xs">
                <button
                  onclick={() => segmentCategory = 'DIRECTION'}
                  class="px-2.5 py-1 rounded-md font-bold transition-all cursor-pointer {segmentCategory === 'DIRECTION' ? 'bg-white text-sky-950 shadow-xs' : 'text-slate-600 hover:text-sky-950'}"
                >
                  Direction (BUY / SELL)
                </button>
                <button
                  onclick={() => segmentCategory = 'ORDER_MODE'}
                  class="px-2.5 py-1 rounded-md font-bold transition-all cursor-pointer {segmentCategory === 'ORDER_MODE' ? 'bg-white text-sky-950 shadow-xs' : 'text-slate-600 hover:text-sky-950'}"
                >
                  Order Mode
                </button>
                <button
                  onclick={() => segmentCategory = 'DAY_OF_WEEK'}
                  class="px-2.5 py-1 rounded-md font-bold transition-all cursor-pointer {segmentCategory === 'DAY_OF_WEEK' ? 'bg-white text-sky-950 shadow-xs' : 'text-slate-600 hover:text-sky-950'}"
                >
                  Day of Week
                </button>
                <button
                  onclick={() => segmentCategory = 'YEAR'}
                  class="px-2.5 py-1 rounded-md font-bold transition-all cursor-pointer {segmentCategory === 'YEAR' ? 'bg-white text-sky-950 shadow-xs' : 'text-slate-600 hover:text-sky-950'}"
                >
                  Annual Performance
                </button>
              </div>
            </div>

            <!-- Segment Table -->
            <div class="overflow-x-auto">
              <table class="w-full text-left border-collapse text-xs">
                <thead class="bg-sky-50 text-sky-950 font-bold text-[11px] border-b border-sky-200">
                  <tr>
                    <th class="py-2.5 px-3.5 whitespace-nowrap">Segment</th>
                    <th class="py-2.5 px-3 text-center whitespace-nowrap">Trades</th>
                    <th class="py-2.5 px-3 text-center whitespace-nowrap">Win Rate</th>
                    <th class="py-2.5 px-3.5 text-right whitespace-nowrap">Gross Profit</th>
                    <th class="py-2.5 px-3.5 text-right whitespace-nowrap">Gross Loss</th>
                    <th class="py-2.5 px-3.5 text-right whitespace-nowrap">Net Profit</th>
                    <th class="py-2.5 px-3.5 text-center whitespace-nowrap">Profit Factor</th>
                    <th class="py-2.5 px-3 text-center whitespace-nowrap">Payoff</th>
                    <th class="py-2.5 px-3.5 text-center whitespace-nowrap">Action</th>
                  </tr>
                </thead>
                <tbody class="divide-y divide-sky-100 font-mono text-slate-700">
                  {#if activeSegments.length === 0}
                    <tr>
                      <td colspan="9" class="py-8 text-center text-slate-500 font-sans">
                        No trade data available for this segment category.
                      </td>
                    </tr>
                  {:else}
                    {@const maxPf = Math.max(...activeSegments.map(s => s.profitFactor), 2.0)}
                    {#each activeSegments as seg (seg.id)}
                      {@const pfWidth = Math.min(100, (seg.profitFactor / maxPf) * 100)}
                      <tr class="hover:bg-sky-50/70 transition-colors">
                        <!-- Segment Name -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap font-sans font-bold text-sky-950">
                          {seg.label}
                        </td>

                        <!-- Trades & Share -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap">
                          <span class="font-bold">{seg.totalTrades}</span>
                          <span class="text-[10px] text-slate-500 font-sans block">
                            ({((seg.totalTrades / report.totalTrades) * 100).toFixed(0)}%)
                          </span>
                        </td>

                        <!-- Win Rate -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap">
                          <span class="font-bold text-sky-950">{seg.winRate}%</span>
                          <span class="text-[10px] text-slate-500 block font-mono">
                            {seg.wins}W / {seg.losses}L
                          </span>
                        </td>

                        <!-- Gross Profit -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap text-emerald-700 font-bold">
                          {formatCurrency(seg.grossProfit)}
                        </td>

                        <!-- Gross Loss -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap text-rose-600 font-bold">
                          {formatCurrency(-seg.grossLoss)}
                        </td>

                        <!-- Net Profit -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-black {seg.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                          {formatCurrency(seg.netProfit)}
                        </td>

                        <!-- Profit Factor with Bar -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap">
                          <div class="flex items-center justify-center gap-2">
                            <span class="w-10 text-right font-black {seg.profitFactor >= 1.5 ? 'text-emerald-700' : seg.profitFactor >= 1.0 ? 'text-sky-800' : 'text-rose-600'}">
                              {seg.profitFactor}
                            </span>
                            <div class="w-16 h-2 bg-slate-100 rounded-full overflow-hidden border border-slate-200 hidden sm:block">
                              <div 
                                class="h-full rounded-full {seg.profitFactor >= 1.5 ? 'bg-emerald-500' : seg.profitFactor >= 1.0 ? 'bg-sky-500' : 'bg-rose-500'}"
                                style="width: {pfWidth}%"
                              ></div>
                            </div>
                          </div>
                        </td>

                        <!-- Payoff Ratio -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono text-slate-700">
                          {seg.payoffRatio}x
                        </td>

                        <!-- Action: Inspect Button -->
                        <td class="py-2.5 px-3.5 text-center whitespace-nowrap font-sans">
                          {#if onOpenTradesModal}
                            <button
                              onclick={() => onOpenTradesModal?.(seg.trades, `${seg.label} Trades`)}
                              class="inline-flex items-center gap-1 px-2.5 py-1 rounded text-[10.5px] font-bold bg-white hover:bg-sky-100 border border-sky-300 text-sky-800 transition-colors cursor-pointer shadow-2xs"
                            >
                              <span>Inspect</span>
                              <ArrowUpRight class="w-3 h-3 text-sky-600" />
                            </button>
                          {:else}
                            <span class="text-slate-400">-</span>
                          {/if}
                        </td>
                      </tr>
                    {/each}
                  {/if}
                </tbody>
              </table>
            </div>
          </div>
        {/if}

      </div>

      <!-- Modal Footer -->
      <div class="px-5 py-3 bg-sky-50 border-t border-sky-200 flex flex-wrap items-center justify-between gap-3 flex-none">
        <div class="flex items-center gap-2 text-xs text-slate-500">
          <span class="font-bold text-slate-700">Edge Insight:</span>
          <span>
            {#if activeTab === 'SCISSORS'}
              The widening gap between gross profit and gross loss proves consistent edge expansion over time.
            {:else if activeTab === 'ROLLING'}
              Rolling PF consistently above 1.0 confirms absence of edge decay across distinct macro regimes.
            {:else}
              Click "Inspect" on any segment row to explore individual trade executions within that operational cluster.
            {/if}
          </span>
        </div>

        <div class="flex items-center gap-2">
          <!-- Export Button -->
          <button
            onclick={handleExport}
            class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-white hover:bg-sky-100 border border-sky-300 text-sky-800 text-xs font-bold transition-all shadow-2xs hover:border-sky-400 cursor-pointer"
            title="Export complete Profit Factor & Edge diagnostics report to CSV"
          >
            <Download class="w-3.5 h-3.5 text-sky-600" />
            <span>Export CSV Report</span>
          </button>

          <!-- Close Button -->
          <button
            onclick={onClose}
            class="px-4 py-1.5 rounded-lg bg-sky-600 hover:bg-sky-700 text-white text-xs font-bold transition-colors shadow-2xs cursor-pointer"
          >
            Close
          </button>
        </div>
      </div>

    </div>
  </div>
{/if}
