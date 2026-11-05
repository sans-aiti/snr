<script lang="ts">
  import { 
    X, 
    TrendingUp, 
    AlertTriangle, 
    Download,
    ChevronLeft,
    ChevronRight,
    ChevronsLeft,
    ChevronsRight
  } from 'lucide-svelte';
  import type { TradeRecord, EquityPoint, EquityAnalysisReport } from '../types/trade';
  import { 
    formatCurrency, 
    analyzeEquityAndDrawdown, 
    exportEquityReportToCsv,
    DEFAULT_INSTRUMENT 
  } from '../data/sampleBacktest';

  interface Props {
    trades: TradeRecord[];
    initialTab: 'EQUITY' | 'UNDERWATER' | null;
    initialDeposit?: number;
    scopeTitle?: string;
    onClose: () => void;
  }

  let { 
    trades, 
    initialTab, 
    initialDeposit = 10000, 
    scopeTitle = 'Entire Backtest', 
    onClose 
  }: Props = $props();

  let activeTab = $state<'EQUITY' | 'UNDERWATER'>('EQUITY');
  let hoveredPoint = $state<EquityPoint | null>(null);
  let chartContainer = $state<HTMLDivElement | null>(null);
  let chartWidth = $state<number>(760);
  let activeTableTab = $state<'DEEP_MAE' | 'HIGH_MFE' | 'ALL'>('DEEP_MAE');
  let searchQuery = $state<string>('');

  $effect(() => {
    if (initialTab) {
      activeTab = initialTab;
      hoveredPoint = null;
    }
  });

  function handleKeydown(event: KeyboardEvent) {
    if (initialTab === null) return;
    if (event.key === 'Escape') {
      onClose();
    }
  }

  // Generate complete equity & drawdown analytics report
  const report = $derived.by<EquityAnalysisReport>(() => {
    return analyzeEquityAndDrawdown(trades, initialDeposit);
  });

  const points = $derived(report.points);

  // SVG Chart Geometry
  const chartHeight = 260;
  const padding = { top: 25, right: 30, bottom: 35, left: 65 };

  // Calculate scales for Equity Growth Chart
  const equityMin = $derived.by(() => {
    if (points.length === 0) return initialDeposit * 0.9;
    let min = initialDeposit;
    for (const p of points) {
      if (p.equityLow < min) min = p.equityLow;
      if (p.balance < min) min = p.balance;
    }
    return Math.floor(min * 0.98);
  });

  const equityMax = $derived.by(() => {
    if (points.length === 0) return initialDeposit * 1.1;
    let max = initialDeposit;
    for (const p of points) {
      if (p.equityHigh > max) max = p.equityHigh;
      if (p.balance > max) max = p.balance;
    }
    return Math.ceil(max * 1.02);
  });

  function getEquityX(index: number): number {
    if (points.length <= 1) return padding.left;
    const innerWidth = chartWidth - padding.left - padding.right;
    return padding.left + (index / (points.length - 1)) * innerWidth;
  }

  function getEquityY(val: number): number {
    const range = equityMax - equityMin || 1;
    const innerHeight = chartHeight - padding.top - padding.bottom;
    return padding.top + (1 - (val - equityMin) / range) * innerHeight;
  }

  // Underwater Drawdown scales (0% down to maxDrawdownPercent)
  const maxDdPercent = $derived.by(() => {
    const maxVal = Math.max(report.maxDrawdownIntraPercent, report.maxDrawdownClosedPercent, 5);
    return Math.ceil(maxVal * 1.15);
  });

  function getUnderwaterY(percentVal: number): number {
    const innerHeight = chartHeight - padding.top - padding.bottom;
    const clamped = Math.max(0, Math.min(percentVal, maxDdPercent));
    return padding.top + (clamped / maxDdPercent) * innerHeight;
  }

  // Precomputed SVG Path Strings
  const equityRealizedPath = $derived.by(() => {
    if (points.length === 0) return '';
    return points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getEquityY(p.balance).toFixed(1)}`).join(' ');
  });

  const equityAreaPath = $derived.by(() => {
    if (points.length === 0) return '';
    const baseLineY = getEquityY(equityMin);
    const linePath = points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getEquityY(p.balance).toFixed(1)}`).join(' ');
    const lastX = getEquityX(points.length - 1);
    const firstX = getEquityX(0);
    return `${linePath} L ${lastX.toFixed(1)},${baseLineY.toFixed(1)} L ${firstX.toFixed(1)},${baseLineY.toFixed(1)} Z`;
  });

  const mfeHighPath = $derived.by(() => {
    if (points.length === 0) return '';
    return points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getEquityY(p.equityHigh).toFixed(1)}`).join(' ');
  });

  const maeLowPath = $derived.by(() => {
    if (points.length === 0) return '';
    return points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getEquityY(p.equityLow).toFixed(1)}`).join(' ');
  });

  // Underwater Paths
  const underwaterClosedPath = $derived.by(() => {
    if (points.length === 0) return '';
    return points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getUnderwaterY(p.drawdownClosedPercent).toFixed(1)}`).join(' ');
  });

  const underwaterClosedArea = $derived.by(() => {
    if (points.length === 0) return '';
    const topY = getUnderwaterY(0);
    const linePath = points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getUnderwaterY(p.drawdownClosedPercent).toFixed(1)}`).join(' ');
    const lastX = getEquityX(points.length - 1);
    const firstX = getEquityX(0);
    return `${linePath} L ${lastX.toFixed(1)},${topY.toFixed(1)} L ${firstX.toFixed(1)},${topY.toFixed(1)} Z`;
  });

  const underwaterIntraPath = $derived.by(() => {
    if (points.length === 0) return '';
    return points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getUnderwaterY(p.drawdownIntraPercent).toFixed(1)}`).join(' ');
  });

  const underwaterIntraArea = $derived.by(() => {
    if (points.length === 0) return '';
    const topY = getUnderwaterY(0);
    const linePath = points.map((p, i) => `${i === 0 ? 'M' : 'L'} ${getEquityX(i).toFixed(1)},${getUnderwaterY(p.drawdownIntraPercent).toFixed(1)}`).join(' ');
    const lastX = getEquityX(points.length - 1);
    const firstX = getEquityX(0);
    return `${linePath} L ${lastX.toFixed(1)},${topY.toFixed(1)} L ${firstX.toFixed(1)},${topY.toFixed(1)} Z`;
  });

  // Top excursion breakdown lists
  const deepestMaeTrades = $derived.by(() => {
    return [...points].sort((a, b) => a.maeDollar - b.maeDollar).slice(0, 10);
  });

  const highestMfeTrades = $derived.by(() => {
    return [...points].sort((a, b) => b.mfeDollar - a.mfeDollar).slice(0, 10);
  });

  const filteredAllTrades = $derived.by(() => {
    if (!searchQuery.trim()) return points;
    const q = searchQuery.toLowerCase().trim();
    return points.filter((p) => p.ticket.toLowerCase().includes(q) || p.exitReason.toLowerCase().includes(q) || p.type.toLowerCase().includes(q));
  });

  const currentTableList = $derived.by(() => {
    if (activeTableTab === 'DEEP_MAE') return deepestMaeTrades;
    if (activeTableTab === 'HIGH_MFE') return highestMfeTrades;
    return filteredAllTrades;
  });

  let tablePage = $state(1);
  let tablePageSize = $state(25);

  $effect(() => {
    activeTableTab;
    searchQuery;
    points;
    tablePage = 1;
  });

  const totalTableRows = $derived(currentTableList.length);
  const totalTablePages = $derived(Math.max(1, Math.ceil(totalTableRows / tablePageSize)));

  $effect(() => {
    if (tablePage > totalTablePages) {
      tablePage = totalTablePages;
    }
  });

  const displayedTrades = $derived.by(() => {
    if (activeTableTab !== 'ALL') return currentTableList;
    const start = (tablePage - 1) * tablePageSize;
    return currentTableList.slice(start, start + tablePageSize);
  });

  const tableStartIdx = $derived(totalTableRows === 0 ? 0 : (tablePage - 1) * tablePageSize + 1);
  const tableEndIdx = $derived(Math.min(tablePage * tablePageSize, totalTableRows));

  function goToTablePage(p: number) {
    tablePage = Math.max(1, Math.min(p, totalTablePages));
  }

  const currentDrawdownPercent = $derived(
    points.length > 0 ? points[points.length - 1].drawdownClosedPercent : 0
  );

  function handleMouseMove(e: MouseEvent) {
    if (!chartContainer || points.length === 0) return;
    const rect = chartContainer.getBoundingClientRect();
    const mouseX = e.clientX - rect.left;
    const innerWidth = chartWidth - padding.left - padding.right;
    const relX = Math.max(0, Math.min(mouseX - padding.left, innerWidth));
    const fraction = relX / innerWidth;
    const index = Math.round(fraction * (points.length - 1));
    hoveredPoint = points[index] ?? null;
  }

  function handleMouseLeave() {
    hoveredPoint = null;
  }

  function handleExportCsv() {
    const isEq = activeTab === 'EQUITY';
    const dateStr = new Date().toISOString().slice(0, 10);
    const scopeSlug = scopeTitle ? scopeTitle.toLowerCase().replace(/[^a-z0-9]+/g, '_') + '_' : '';
    const filename = `backtest_${DEFAULT_INSTRUMENT}_${scopeSlug}${isEq ? 'equity_growth' : 'underwater_drawdown'}_${dateStr}.csv`;
    exportEquityReportToCsv(report, filename);
  }

  // Y-axis tick intervals
  const equityTicks = $derived.by(() => {
    const count = 5;
    const step = (equityMax - equityMin) / count;
    const ticks: number[] = [];
    for (let i = 0; i <= count; i++) {
      ticks.push(Math.round(equityMin + i * step));
    }
    return ticks;
  });

  const underwaterTicks = $derived.by(() => {
    const count = 4;
    const step = maxDdPercent / count;
    const ticks: number[] = [];
    for (let i = 0; i <= count; i++) {
      ticks.push(Number((i * step).toFixed(1)));
    }
    return ticks;
  });
</script>

<svelte:window onkeydown={handleKeydown} />

{#if initialTab !== null}
  <!-- Modal Backdrop -->
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
  <div 
    class="fixed inset-0 z-[60] bg-slate-900/60 backdrop-blur-xs flex items-center justify-center p-3 sm:p-5 transition-all"
    onclick={onClose}
    role="presentation"
  >
    <!-- Modal Dialog Window -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="w-full max-w-5xl bg-white border border-sky-300 rounded-2xl shadow-2xl shadow-sky-950/25 overflow-hidden flex flex-col max-h-[94vh]"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header Toolbar -->
      <div class="px-6 py-3.5 bg-gradient-to-r from-sky-100 via-sky-50 to-blue-50 border-b border-sky-200 flex flex-wrap items-center justify-between gap-3 flex-none">
        <div class="flex items-center gap-3">
          <div class="p-2.5 rounded-xl {activeTab === 'EQUITY' ? 'bg-emerald-100 text-emerald-700 border border-emerald-300' : 'bg-rose-100 text-rose-700 border border-rose-300'} shadow-2xs">
            {#if activeTab === 'EQUITY'}
              <TrendingUp class="w-5 h-5" />
            {:else}
              <AlertTriangle class="w-5 h-5" />
            {/if}
          </div>
          <div>
            <div class="flex items-center gap-2">
              <h2 class="text-base font-extrabold text-sky-950 tracking-tight">
                {activeTab === 'EQUITY' ? 'Cumulative Equity Growth' : 'Underwater Drawdown Profile'}
              </h2>
              {#if scopeTitle}
                <span class="px-2 py-0.5 rounded text-[10.5px] font-extrabold bg-sky-100 text-sky-800 border border-sky-300 font-mono">
                  {scopeTitle}
                </span>
              {/if}
              <span class="px-2 py-0.5 rounded text-[10.5px] font-extrabold bg-sky-200/80 text-sky-900 border border-sky-300 font-mono uppercase">
                MAE/MFE Grounded
              </span>
            </div>
            <p class="text-xs text-slate-600 mt-0.5">
              Intra-trade execution excursion analytics based on TP, SL, MAE, and MFE ({points.length.toLocaleString()} trades)
            </p>
          </div>
        </div>

        <div class="flex items-center gap-2">
          <!-- Tab Switcher -->
          <div class="flex items-center p-1 bg-white/90 border border-sky-300 rounded-xl shadow-2xs">
            <button
              onclick={() => { activeTab = 'EQUITY'; hoveredPoint = null; }}
              class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold transition-all cursor-pointer {activeTab === 'EQUITY' ? 'bg-emerald-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-900 hover:bg-sky-50'}"
            >
              <TrendingUp class="w-3.5 h-3.5" />
              <span>Equity Growth</span>
            </button>
            <button
              onclick={() => { activeTab = 'UNDERWATER'; hoveredPoint = null; }}
              class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-xs font-bold transition-all cursor-pointer {activeTab === 'UNDERWATER' ? 'bg-rose-600 text-white shadow-xs' : 'text-slate-600 hover:text-rose-900 hover:bg-rose-50'}"
            >
              <AlertTriangle class="w-3.5 h-3.5" />
              <span>Underwater Drawdown</span>
            </button>
          </div>

          <!-- Export CSV -->
          <button
            onclick={handleExportCsv}
            class="flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-white hover:bg-sky-50 border border-sky-300 text-sky-800 text-xs font-bold transition-all shadow-2xs cursor-pointer"
            title="Export complete equity & drawdown time-series to CSV"
          >
            <Download class="w-3.5 h-3.5 text-sky-600" />
            <span class="hidden sm:inline">Export CSV</span>
          </button>

          <!-- Close Modal Button -->
          <button
            onclick={onClose}
            class="p-1.5 rounded-xl text-slate-400 hover:text-slate-700 hover:bg-sky-100 transition-colors cursor-pointer border border-transparent hover:border-sky-200"
            title="Close modal (Esc)"
          >
            <X class="w-5 h-5" />
          </button>
        </div>
      </div>

      <!-- Modal Body (Scrollable) -->
      <div class="p-5 overflow-y-auto space-y-4 text-xs text-slate-700 bg-slate-50/40">
        
        <!-- Quick KPI Header Banners -->
        <div class="grid grid-cols-2 sm:grid-cols-3 md:grid-cols-5 gap-2.5">
          {#if activeTab === 'EQUITY'}
            <!-- Ending Balance -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wider">Ending Balance</span>
              <div class="text-base font-bold font-mono text-emerald-700 mt-1">
                {formatCurrency(report.endingBalance)}
              </div>
              <div class="text-[10px] text-slate-500 font-mono mt-0.5">
                Initial: {formatCurrency(report.initialCapital)}
              </div>
            </div>

            <!-- Net Profit & ROI -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wider">Total Net Profit</span>
              <div class="text-base font-bold font-mono {report.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'} mt-1">
                {formatCurrency(report.netProfit)}
              </div>
              <div class="text-[10.5px] font-bold font-mono {report.totalRoiPercent >= 0 ? 'text-emerald-600' : 'text-rose-600'} mt-0.5">
                {report.totalRoiPercent >= 0 ? `+${report.totalRoiPercent}%` : `${report.totalRoiPercent}%`} ROI
              </div>
            </div>

            <!-- Peak MFE Potential Equity -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs" title="Theoretical maximum equity if all favorable excursion was captured at exact peak">
              <span class="text-[10.5px] font-bold text-sky-800 uppercase tracking-wider">Peak MFE Potential</span>
              <div class="text-base font-bold font-mono text-teal-700 mt-1">
                {formatCurrency(report.peakMfeEquity)}
              </div>
              <div class="text-[10px] text-teal-600 font-mono mt-0.5">
                Max Potential Run-up
              </div>
            </div>

            <!-- MFE Realization Efficiency -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs" title="Percentage of peak profit actually realized at exit">
              <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wider">Exit Efficiency</span>
              <div class="text-base font-bold font-mono text-sky-950 mt-1">
                {report.mfeRealizationEfficiency}%
              </div>
              <div class="text-[10px] text-slate-500 font-sans mt-0.5">
                Realized vs Peak MFE
              </div>
            </div>

            <!-- Average Adverse Heat -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs" title="Average dollar drawdown heat suffered per active trade">
              <span class="text-[10.5px] font-bold text-rose-800 uppercase tracking-wider">Avg MAE Heat</span>
              <div class="text-base font-bold font-mono text-rose-600 mt-1">
                {formatCurrency(-report.maeAverageHeat)}
              </div>
              <div class="text-[10px] text-slate-500 font-sans mt-0.5">
                Adverse heat per trade
              </div>
            </div>
          {:else}
            <!-- Max Closed Drawdown -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wider">Max Closed DD</span>
              <div class="text-base font-bold font-mono text-rose-600 mt-1">
                -{report.maxDrawdownClosedPercent}%
              </div>
              <div class="text-[10px] text-slate-500 font-mono mt-0.5">
                {formatCurrency(-report.maxDrawdownClosed)}
              </div>
            </div>

            <!-- Max Intra-Trade (MAE) Drawdown -->
            <div class="bg-white p-3 rounded-xl border border-rose-300 bg-rose-50/20 shadow-2xs" title="Maximum adverse drawdown experienced while trades were open">
              <span class="text-[10.5px] font-bold text-rose-800 uppercase tracking-wider">Max Intra (MAE) DD</span>
              <div class="text-base font-bold font-mono text-rose-700 mt-1">
                -{report.maxDrawdownIntraPercent}%
              </div>
              <div class="text-[10px] text-rose-600 font-mono mt-0.5 font-bold">
                {formatCurrency(-report.maxDrawdownIntra)} (True Heat)
              </div>
            </div>

            <!-- Longest Recovery Period -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wider">Longest Recovery</span>
              <div class="text-base font-bold font-mono text-sky-950 mt-1">
                {report.longestDrawdownDays} <span class="text-xs font-sans font-normal text-slate-500">days</span>
              </div>
              <div class="text-[10px] text-slate-500 font-mono mt-0.5">
                {report.longestDrawdownTrades} trades underwater
              </div>
            </div>

            <!-- Peak Historical Equity -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wider">Peak High-Water</span>
              <div class="text-base font-bold font-mono text-emerald-700 mt-1">
                {formatCurrency(report.peakEquity)}
              </div>
              <div class="text-[10px] text-slate-500 font-sans mt-0.5">
                All-Time High Balance
              </div>
            </div>

            <!-- Current Drawdown Status -->
            <div class="bg-white p-3 rounded-xl border border-sky-200 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wider">Current DD</span>
              <div class="text-base font-bold font-mono {currentDrawdownPercent === 0 ? 'text-emerald-700' : 'text-rose-600'} mt-1">
                {currentDrawdownPercent === 0 ? '0.0% (ATH)' : `-${currentDrawdownPercent}%`}
              </div>
              <div class="text-[10px] text-slate-500 font-sans mt-0.5">
                {currentDrawdownPercent === 0 ? 'At peak equity' : 'In drawdown phase'}
              </div>
            </div>
          {/if}
        </div>

        <!-- Interactive High-DPI Chart Card -->
        <div class="bg-white p-4 rounded-xl border border-sky-200 shadow-xs relative">
          <!-- Chart Legend & Controls Header -->
          <div class="flex flex-wrap items-center justify-between gap-3 mb-2">
            <div class="flex items-center gap-4 text-xs font-medium">
              {#if activeTab === 'EQUITY'}
                <div class="flex items-center gap-1.5">
                  <span class="w-3 h-1 bg-emerald-600 rounded-full"></span>
                  <span class="font-bold text-slate-800">Realized Balance</span>
                </div>
                <div class="flex items-center gap-1.5" title="Maximum favorable excursion peak envelope">
                  <span class="w-3 h-0.5 border-t-2 border-dashed border-teal-500"></span>
                  <span class="font-bold text-teal-700">MFE Peak Envelope</span>
                </div>
                <div class="flex items-center gap-1.5" title="Maximum adverse excursion drawdown envelope">
                  <span class="w-3 h-0.5 border-t-2 border-dashed border-rose-400"></span>
                  <span class="font-bold text-rose-600">MAE Low Envelope</span>
                </div>
                <div class="flex items-center gap-1.5">
                  <span class="w-3 h-0.5 border-t border-slate-300"></span>
                  <span class="text-slate-500 font-mono text-[11px]">$10k Base</span>
                </div>
              {:else}
                <div class="flex items-center gap-1.5">
                  <span class="w-3 h-2 bg-sky-500/50 border border-sky-600 rounded-xs"></span>
                  <span class="font-bold text-sky-900">Closed Drawdown (%)</span>
                </div>
                <div class="flex items-center gap-1.5">
                  <span class="w-3 h-2 bg-rose-400/40 border border-rose-500 rounded-xs"></span>
                  <span class="font-bold text-rose-800">Intra-Trade (MAE) Drawdown (%)</span>
                </div>
                <div class="text-slate-500 text-[11px] font-sans">
                  Deepest point: <strong class="text-rose-700 font-mono">-{report.maxDrawdownIntraPercent}%</strong>
                </div>
              {/if}
            </div>

            <div class="text-[11px] text-slate-500 font-mono">
              Hover along curve to inspect trade execution points
            </div>
          </div>

          <!-- SVG Chart Canvas Container -->
          <div 
            bind:this={chartContainer}
            bind:clientWidth={chartWidth}
            onmousemove={handleMouseMove}
            onmouseleave={handleMouseLeave}
            role="region"
            aria-label="Interactive Equity & Drawdown Chart Canvas"
            class="w-full relative overflow-hidden select-none cursor-crosshair rounded-lg bg-gradient-to-b from-sky-50/20 to-white"
            style="height: {chartHeight}px;"
          >
            <svg 
              class="w-full h-full block" 
              viewBox="0 0 {chartWidth} {chartHeight}" 
              preserveAspectRatio="none"
            >
              <defs>
                <!-- Equity gradient fill -->
                <linearGradient id="equityGradient" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="0%" stop-color="#10b981" stop-opacity="0.25" />
                  <stop offset="100%" stop-color="#10b981" stop-opacity="0.0" />
                </linearGradient>

                <!-- Underwater closed gradient -->
                <linearGradient id="underwaterClosedGrad" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="0%" stop-color="#0284c7" stop-opacity="0.1" />
                  <stop offset="100%" stop-color="#0284c7" stop-opacity="0.45" />
                </linearGradient>

                <!-- Underwater intra MAE gradient -->
                <linearGradient id="underwaterIntraGrad" x1="0" y1="0" x2="0" y2="1">
                  <stop offset="0%" stop-color="#e11d48" stop-opacity="0.08" />
                  <stop offset="100%" stop-color="#e11d48" stop-opacity="0.35" />
                </linearGradient>
              </defs>

              <!-- Grid lines -->
              {#if activeTab === 'EQUITY'}
                {#each equityTicks as tick}
                  {@const y = getEquityY(tick)}
                  <line 
                    x1={padding.left} 
                    y1={y} 
                    x2={chartWidth - padding.right} 
                    y2={y} 
                    stroke="#e2e8f0" 
                    stroke-width="1" 
                    stroke-dasharray="3,3"
                  />
                  <text 
                    x={padding.left - 8} 
                    y={y + 4} 
                    text-anchor="end" 
                    class="font-mono text-[10px] fill-slate-500"
                  >
                    ${tick.toLocaleString()}
                  </text>
                {/each}

                <!-- Initial Capital baseline -->
                <line 
                  x1={padding.left} 
                  y1={getEquityY(initialDeposit)} 
                  x2={chartWidth - padding.right} 
                  y2={getEquityY(initialDeposit)} 
                  stroke="#94a3b8" 
                  stroke-width="1" 
                  stroke-dasharray="4,4"
                />

                <!-- Curves -->
                <!-- MAE Low Envelope -->
                <path d={maeLowPath} fill="none" stroke="#f43f5e" stroke-width="1.2" stroke-dasharray="3,2" opacity="0.65" />
                <!-- MFE High Envelope -->
                <path d={mfeHighPath} fill="none" stroke="#0d9488" stroke-width="1.2" stroke-dasharray="3,2" opacity="0.75" />
                <!-- Realized Area Fill -->
                <path d={equityAreaPath} fill="url(#equityGradient)" />
                <!-- Realized Line -->
                <path d={equityRealizedPath} fill="none" stroke="#059669" stroke-width="2.2" stroke-linejoin="round" />
              {:else}
                {#each underwaterTicks as tick}
                  {@const y = getUnderwaterY(tick)}
                  <line 
                    x1={padding.left} 
                    y1={y} 
                    x2={chartWidth - padding.right} 
                    y2={y} 
                    stroke="#e2e8f0" 
                    stroke-width="1" 
                    stroke-dasharray="3,3"
                  />
                  <text 
                    x={padding.left - 8} 
                    y={y + 4} 
                    text-anchor="end" 
                    class="font-mono text-[10px] fill-slate-500"
                  >
                    -{tick}%
                  </text>
                {/each}

                <!-- Zero Drawdown Top Line -->
                <line 
                  x1={padding.left} 
                  y1={getUnderwaterY(0)} 
                  x2={chartWidth - padding.right} 
                  y2={getUnderwaterY(0)} 
                  stroke="#64748b" 
                  stroke-width="1.5" 
                />

                <!-- Intra MAE Drawdown Area & Line -->
                <path d={underwaterIntraArea} fill="url(#underwaterIntraGrad)" />
                <path d={underwaterIntraPath} fill="none" stroke="#e11d48" stroke-width="1.8" stroke-dasharray="3,2" opacity="0.85" />

                <!-- Closed Drawdown Area & Line -->
                <path d={underwaterClosedArea} fill="url(#underwaterClosedGrad)" />
                <path d={underwaterClosedPath} fill="none" stroke="#0284c7" stroke-width="2" stroke-linejoin="round" />
              {/if}

              <!-- Active hover scrubber crosshair -->
              {#if hoveredPoint}
                {@const hx = getEquityX(hoveredPoint.index - 1)}
                {@const hy = activeTab === 'EQUITY' ? getEquityY(hoveredPoint.balance) : getUnderwaterY(hoveredPoint.drawdownClosedPercent)}
                <!-- Vertical scrubber hairline -->
                <line 
                  x1={hx} 
                  y1={padding.top} 
                  x2={hx} 
                  y2={chartHeight - padding.bottom} 
                  stroke="#0284c7" 
                  stroke-width="1.5" 
                  stroke-dasharray="3,2"
                />
                <!-- Marker point on line -->
                <circle 
                  cx={hx} 
                  cy={hy} 
                  r="5" 
                  class="{activeTab === 'EQUITY' ? 'fill-emerald-600 stroke-white' : 'fill-rose-600 stroke-white'}" 
                  stroke-width="2" 
                />
              {/if}
            </svg>

            <!-- Floating Scrubber Tooltip Overlay -->
            {#if hoveredPoint}
              {@const hx = getEquityX(hoveredPoint.index - 1)}
              {@const isNearRight = hx > chartWidth - 220}
              <div 
                class="absolute z-30 pointer-events-none p-3 rounded-xl bg-slate-900/95 text-white shadow-xl border border-slate-700/80 text-[11px] backdrop-blur-md transition-transform"
                style="top: 15px; left: {isNearRight ? `${hx - 220}px` : `${hx + 15}px`}; width: 210px;"
              >
                <div class="flex items-center justify-between border-b border-slate-700 pb-1.5 mb-1.5">
                  <div class="flex items-center gap-1.5">
                    <span class="font-bold text-sky-400 font-mono">{hoveredPoint.ticket}</span>
                    <span class="px-1.5 py-0.2 rounded text-[9px] font-extrabold {hoveredPoint.type === 'BUY' ? 'bg-sky-900 text-sky-200' : 'bg-indigo-900 text-indigo-200'}">
                      {hoveredPoint.type}
                    </span>
                  </div>
                  <span class="text-[10px] text-slate-400 font-mono">#{hoveredPoint.index}</span>
                </div>

                <div class="space-y-1 font-mono">
                  <div class="flex justify-between">
                    <span class="text-slate-400">Balance:</span>
                    <strong class="text-emerald-400 font-bold">{formatCurrency(hoveredPoint.balance)}</strong>
                  </div>
                  <div class="flex justify-between">
                    <span class="text-slate-400">Net Profit:</span>
                    <span class="font-bold {hoveredPoint.netProfit > 0 ? 'text-emerald-400' : 'text-rose-400'}">
                      {formatCurrency(hoveredPoint.netProfit)}
                    </span>
                  </div>
                  <div class="flex justify-between border-t border-slate-800 pt-1">
                    <span class="text-slate-400">MFE Run-up:</span>
                    <span class="text-teal-300 font-bold">+{formatCurrency(hoveredPoint.mfeDollar)}</span>
                  </div>
                  <div class="flex justify-between">
                    <span class="text-slate-400">MAE Heat:</span>
                    <span class="text-rose-400 font-bold">{formatCurrency(hoveredPoint.maeDollar)}</span>
                  </div>
                  <div class="flex justify-between border-t border-slate-800 pt-1">
                    <span class="text-slate-400">Closed DD:</span>
                    <span class="text-sky-300">-{hoveredPoint.drawdownClosedPercent}% ({formatCurrency(-hoveredPoint.drawdownClosed)})</span>
                  </div>
                  <div class="flex justify-between">
                    <span class="text-slate-400">Intra DD:</span>
                    <span class="text-rose-400 font-bold">-{hoveredPoint.drawdownIntraPercent}%</span>
                  </div>
                </div>

                <div class="text-[9.5px] text-slate-400 mt-1.5 truncate">
                  Time: {hoveredPoint.closeTime || hoveredPoint.openTime}
                </div>
              </div>
            {/if}
          </div>
        </div>

        <!-- Excursion Diagnostics Breakdown Table -->
        <div class="bg-white rounded-xl border border-sky-200 shadow-xs overflow-hidden">
          <!-- Table Header Controls -->
          <div class="p-3.5 bg-gradient-to-r from-sky-50 to-white border-b border-sky-200 flex flex-wrap items-center justify-between gap-3">
            <div class="flex items-center gap-2">
              <span class="text-xs font-bold text-sky-950 uppercase tracking-wider">Excursion Diagnostics</span>
              <!-- Sub-tab switcher -->
              <div class="flex items-center p-0.5 bg-white border border-sky-200 rounded-lg text-xs">
                <button
                  onclick={() => activeTableTab = 'DEEP_MAE'}
                  class="px-2.5 py-1 rounded font-bold cursor-pointer transition-all {activeTableTab === 'DEEP_MAE' ? 'bg-rose-600 text-white' : 'text-slate-600 hover:text-rose-700'}"
                >
                  Deepest MAE Heat (10)
                </button>
                <button
                  onclick={() => activeTableTab = 'HIGH_MFE'}
                  class="px-2.5 py-1 rounded font-bold cursor-pointer transition-all {activeTableTab === 'HIGH_MFE' ? 'bg-teal-600 text-white' : 'text-slate-600 hover:text-teal-700'}"
                >
                  Highest MFE Run-ups (10)
                </button>
                <button
                  onclick={() => activeTableTab = 'ALL'}
                  class="px-2.5 py-1 rounded font-bold cursor-pointer transition-all {activeTableTab === 'ALL' ? 'bg-sky-600 text-white' : 'text-slate-600 hover:text-sky-700'}"
                >
                  All Trades
                </button>
              </div>
            </div>

            {#if activeTableTab === 'ALL'}
              <div class="w-48">
                <input 
                  type="text" 
                  bind:value={searchQuery}
                  placeholder="Filter ticket or exit..." 
                  class="w-full px-2.5 py-1 text-xs rounded-lg border border-sky-300 focus:outline-none focus:ring-1 focus:ring-sky-500 bg-white"
                />
              </div>
            {/if}
          </div>

          <!-- Table Container -->
          <div class="overflow-x-auto max-h-56 table-scrollbar">
            <table class="w-full text-left border-collapse text-xs">
              <thead class="bg-sky-100/70 text-sky-950 font-bold text-[11px] border-b border-sky-200 sticky top-0 z-10 backdrop-blur-sm">
                <tr>
                  <th class="py-2 px-3 text-center">#</th>
                  <th class="py-2 px-3">Ticket</th>
                  <th class="py-2 px-3 text-center">Type</th>
                  <th class="py-2 px-3 text-right">Open</th>
                  <th class="py-2 px-3 text-right">Close</th>
                  <th class="py-2 px-3 text-right">MAE Price</th>
                  <th class="py-2 px-3 text-right">MFE Price</th>
                  <th class="py-2 px-3 text-right text-rose-700">MAE Heat ($)</th>
                  <th class="py-2 px-3 text-right text-teal-700">MFE Run-up ($)</th>
                  <th class="py-2 px-3 text-right">Net Profit</th>
                  <th class="py-2 px-3 text-right">Balance</th>
                  <th class="py-2 px-3 text-center">Exit Reason</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-sky-100 font-mono text-slate-700">
                {#if displayedTrades.length === 0}
                  <tr>
                    <td colspan="12" class="py-6 text-center text-slate-400 font-sans text-xs">
                      No trades found matching criteria.
                    </td>
                  </tr>
                {:else}
                  {#each displayedTrades as t}
                    <tr class="hover:bg-sky-50/70 transition-colors">
                      <td class="py-1.5 px-3 text-center text-slate-400 text-[10px]">{t.index}</td>
                      <td class="py-1.5 px-3 text-sky-900 font-bold">{t.ticket}</td>
                      <td class="py-1.5 px-3 text-center font-sans">
                        <span class="px-1.5 py-0.2 rounded text-[9.5px] font-extrabold {t.type === 'BUY' ? 'bg-sky-100 text-sky-800' : 'bg-indigo-100 text-indigo-800'}">
                          {t.type}
                        </span>
                      </td>
                      <td class="py-1.5 px-3 text-right text-slate-700">{t.openPrice.toFixed(2)}</td>
                      <td class="py-1.5 px-3 text-right text-slate-700">{t.closePrice.toFixed(2)}</td>
                      <td class="py-1.5 px-3 text-right text-rose-600 font-semibold">{t.mae.toFixed(2)}</td>
                      <td class="py-1.5 px-3 text-right text-teal-700 font-semibold">{t.mfe.toFixed(2)}</td>
                      <td class="py-1.5 px-3 text-right text-rose-600 font-bold">{formatCurrency(t.maeDollar)}</td>
                      <td class="py-1.5 px-3 text-right text-teal-700 font-bold">+{formatCurrency(t.mfeDollar)}</td>
                      <td class="py-1.5 px-3 text-right font-bold {t.netProfit > 0 ? 'text-emerald-600' : 'text-rose-600'}">
                        {formatCurrency(t.netProfit)}
                      </td>
                      <td class="py-1.5 px-3 text-right text-slate-900 font-bold">{formatCurrency(t.balance)}</td>
                      <td class="py-1.5 px-3 text-center font-sans">
                        <span class="px-1.5 py-0.2 rounded text-[10px] font-semibold {t.exitReason === 'TP Hit' ? 'bg-emerald-50 text-emerald-800 border border-emerald-200' : t.exitReason === 'SL Hit' ? 'bg-rose-50 text-rose-800 border border-rose-200' : 'bg-slate-100 text-slate-700'}">
                          {t.exitReason}
                        </span>
                      </td>
                    </tr>
                  {/each}
                {/if}
              </tbody>
            </table>
          </div>

          <!-- Pagination Toolbar for Table -->
          {#if activeTableTab === 'ALL' && totalTableRows > 0}
            <div class="px-4 py-2 bg-gradient-to-r from-sky-50 via-sky-100/40 to-white border-t border-sky-200 flex flex-wrap items-center justify-between gap-2 text-xs">
              <div class="flex items-center gap-2 text-slate-600 font-medium">
                <span>
                  Showing <strong class="text-sky-950 font-mono font-bold">{tableStartIdx.toLocaleString()}</strong> – <strong class="text-sky-950 font-mono font-bold">{tableEndIdx.toLocaleString()}</strong> of <strong class="text-sky-950 font-mono font-bold">{totalTableRows.toLocaleString()}</strong> trades
                </span>
                <div class="h-3 w-px bg-sky-200 mx-1"></div>
                <div class="flex items-center gap-1">
                  <span class="text-[10.5px] text-slate-500">Per page:</span>
                  <select
                    bind:value={tablePageSize}
                    onchange={() => tablePage = 1}
                    class="px-1.5 py-0.5 rounded border border-sky-300 bg-white text-sky-950 text-[11px] font-mono font-bold focus:outline-none focus:ring-1 focus:ring-sky-500 cursor-pointer shadow-2xs"
                  >
                    <option value={25}>25</option>
                    <option value={50}>50</option>
                    <option value={100}>100</option>
                  </select>
                </div>
              </div>

              <div class="flex items-center gap-1 font-sans">
                <button
                  type="button"
                  onclick={() => goToTablePage(1)}
                  disabled={tablePage === 1}
                  title="First Page"
                  class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                >
                  <ChevronsLeft class="w-3 h-3" />
                </button>
                <button
                  type="button"
                  onclick={() => goToTablePage(tablePage - 1)}
                  disabled={tablePage === 1}
                  title="Previous Page"
                  class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                >
                  <ChevronLeft class="w-3 h-3" />
                </button>

                <div class="px-2 py-0.5 rounded bg-white border border-sky-300 font-mono text-[11px] font-bold text-sky-950 shadow-2xs">
                  Page <span class="text-sky-700">{tablePage}</span> of {totalTablePages}
                </div>

                <button
                  type="button"
                  onclick={() => goToTablePage(tablePage + 1)}
                  disabled={tablePage === totalTablePages}
                  title="Next Page"
                  class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                >
                  <ChevronRight class="w-3 h-3" />
                </button>
                <button
                  type="button"
                  onclick={() => goToTablePage(totalTablePages)}
                  disabled={tablePage === totalTablePages}
                  title="Last Page"
                  class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                >
                  <ChevronsRight class="w-3 h-3" />
                </button>
              </div>
            </div>
          {/if}
        </div>
      </div>

      <!-- Modal Footer -->
      <div class="px-6 py-3 bg-sky-50 border-t border-sky-200 flex flex-wrap items-center justify-between gap-2 flex-none">
        <div class="text-[11px] text-slate-500 font-sans flex items-center gap-2">
          <span>Formula:</span>
          <span class="font-mono text-slate-700">MFE = Max Favorable Excursion</span>
          <span>•</span>
          <span class="font-mono text-slate-700">MAE = Max Adverse Excursion</span>
        </div>
        <button
          onclick={onClose}
          class="px-5 py-1.5 rounded-xl bg-sky-500 hover:bg-sky-600 text-white font-bold text-xs transition-colors shadow-xs cursor-pointer"
        >
          Close
        </button>
      </div>
    </div>
  </div>
{/if}
