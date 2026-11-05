<script lang="ts">
  import { 
    X, 
    BarChart3, 
    Calendar, 
    Download, 
    ArrowUpDown, 
    ArrowDown, 
    ArrowUp, 
    Layers
  } from 'lucide-svelte';
  import type { TradeRecord } from '../types/trade';
  import { formatCurrency, DEFAULT_INSTRUMENT } from '../data/sampleBacktest';

  interface Props {
    trades: TradeRecord[];
    isOpen: boolean;
    initialDeposit?: number;
    onClose: () => void;
    onOpenTradesModal?: (trades: TradeRecord[], title: string) => void;
    onOpenEquityModal?: (tab: 'EQUITY' | 'UNDERWATER', trades: TradeRecord[], title: string) => void;
  }

  let { 
    trades, 
    isOpen, 
    initialDeposit = 10000, 
    onClose, 
    onOpenTradesModal, 
    onOpenEquityModal 
  }: Props = $props();

  // Active view tab: 'TIMELINE' (Annual Bar Chart) or 'BRACKETS' (Distribution Tiers)
  let activeTab = $state<'TIMELINE' | 'BRACKETS'>('TIMELINE');

  // Sorting state for the table
  let tableSortBy = $state<string>('year');
  let tableSortDesc = $state<boolean>(true);

  // Hovered bar state in chart
  let hoveredYear = $state<AnnualProfitItem | null>(null);

  export interface AnnualProfitItem {
    year: string;
    trades: TradeRecord[];
    totalTrades: number;
    wins: number;
    losses: number;
    winRate: number;
    netProfit: number;
    grossProfit: number;
    grossLoss: number;
    profitFactor: number;
    maxDrawdown: number;
    roiPercent: number;
    profitableMonths: number;
    totalMonths: number;
  }

  // Group trades by year and compute all annual metrics
  const annualData = $derived.by<AnnualProfitItem[]>(() => {
    if (!trades || trades.length === 0) return [];

    const map = new Map<string, { trades: TradeRecord[]; monthMap: Map<string, number> }>();

    for (const t of trades) {
      if (!t.openTime) continue;
      const yr = t.openTime.replace(/\./g, '-').slice(0, 4);
      const mo = t.openTime.replace(/\./g, '-').slice(5, 7);
      if (!yr || isNaN(Number(yr))) continue;

      if (!map.has(yr)) {
        map.set(yr, { trades: [], monthMap: new Map() });
      }
      const entry = map.get(yr)!;
      entry.trades.push(t);
      const curMoProfit = entry.monthMap.get(mo) || 0;
      entry.monthMap.set(mo, curMoProfit + t.netProfit);
    }

    // Sort years chronologically ascending (for chart timeline)
    const sortedYears = [...map.keys()].sort((a, b) => a.localeCompare(b));

    return sortedYears.map((yr) => {
      const { trades: yrTrades, monthMap } = map.get(yr)!;
      let grossProfit = 0;
      let grossLoss = 0;
      let wins = 0;
      let peak = 0;
      let cum = 0;
      let maxDD = 0;

      const chronTrades = [...yrTrades].sort((a, b) => (a.openTime || '').localeCompare(b.openTime || ''));

      for (const t of chronTrades) {
        if (t.profit > 0) grossProfit += t.profit;
        else if (t.profit < 0) grossLoss += t.profit;

        if (t.status === 'WIN') wins++;

        cum += t.netProfit;
        if (cum > peak) peak = cum;
        const dd = peak - cum;
        if (dd > maxDD) maxDD = dd;
      }

      const totalTrades = yrTrades.length;
      const netProfit = yrTrades.reduce((acc, t) => acc + t.netProfit, 0);
      const absLoss = Math.abs(grossLoss);
      const profitFactor = absLoss > 0 ? grossProfit / absLoss : (grossProfit > 0 ? 99.99 : 0);
      const winRate = totalTrades > 0 ? (wins / totalTrades) * 100 : 0;
      const roiPercent = initialDeposit > 0 ? Number(((netProfit / initialDeposit) * 100).toFixed(1)) : 0;

      let profitableMonths = 0;
      for (const profit of monthMap.values()) {
        if (profit > 0) profitableMonths++;
      }

      return {
        year: yr,
        trades: chronTrades,
        totalTrades,
        wins,
        losses: totalTrades - wins,
        winRate,
        netProfit,
        grossProfit,
        grossLoss,
        profitFactor,
        maxDrawdown: maxDD,
        roiPercent,
        profitableMonths,
        totalMonths: monthMap.size
      };
    });
  });

  // Summary statistics across all years
  const stats = $derived.by(() => {
    const list = annualData;
    const totalYears = list.length;
    if (totalYears === 0) {
      return {
        totalYears: 0,
        profitableYears: 0,
        losingYears: 0,
        winYearRate: 0,
        totalNetProfit: 0,
        avgAnnualProfit: 0,
        bestYear: null,
        worstYear: null,
        medianProfit: 0,
        avgWinRate: 0
      };
    }

    let profitableYears = 0;
    let losingYears = 0;
    let totalNetProfit = 0;
    let totalWinRate = 0;

    let bestYear: AnnualProfitItem | null = null;
    let worstYear: AnnualProfitItem | null = null;

    const profits: number[] = [];

    for (const item of list) {
      if (item.netProfit > 0) profitableYears++;
      else if (item.netProfit < 0) losingYears++;

      totalNetProfit += item.netProfit;
      totalWinRate += item.winRate;
      profits.push(item.netProfit);

      if (!bestYear || item.netProfit > bestYear.netProfit) bestYear = item;
      if (!worstYear || item.netProfit < worstYear.netProfit) worstYear = item;
    }

    profits.sort((a, b) => a - b);
    const mid = Math.floor(profits.length / 2);
    const medianProfit = profits.length % 2 === 0 ? (profits[mid - 1] + profits[mid]) / 2 : profits[mid];

    return {
      totalYears,
      profitableYears,
      losingYears,
      winYearRate: (profitableYears / totalYears) * 100,
      totalNetProfit,
      avgAnnualProfit: totalNetProfit / totalYears,
      bestYear,
      worstYear,
      medianProfit,
      avgWinRate: totalWinRate / totalYears
    };
  });

  // Profit Distribution Brackets (Histogram)
  interface Bracket {
    label: string;
    description: string;
    color: string;
    years: AnnualProfitItem[];
    totalProfit: number;
  }

  const distributionBrackets = $derived.by<Bracket[]>(() => {
    const list = annualData;
    if (list.length === 0) return [];

    const b1: AnnualProfitItem[] = []; // > $10,000
    const b2: AnnualProfitItem[] = []; // $5,000 to $10,000
    const b3: AnnualProfitItem[] = []; // $2,000 to $5,000
    const b4: AnnualProfitItem[] = []; // $0 to $2,000
    const b5: AnnualProfitItem[] = []; // -$2,000 to $0
    const b6: AnnualProfitItem[] = []; // < -$2,000

    for (const item of list) {
      const p = item.netProfit;
      if (p >= 10000) b1.push(item);
      else if (p >= 5000) b2.push(item);
      else if (p >= 2000) b3.push(item);
      else if (p >= 0) b4.push(item);
      else if (p >= -2000) b5.push(item);
      else b6.push(item);
    }

    const brackets: Bracket[] = [
      {
        label: '≥ +$10,000',
        description: 'Exceptional Performance Years',
        color: 'bg-emerald-600',
        years: b1,
        totalProfit: b1.reduce((s, i) => s + i.netProfit, 0)
      },
      {
        label: '+$5,000 to +$10,000',
        description: 'High Profit Years',
        color: 'bg-emerald-500',
        years: b2,
        totalProfit: b2.reduce((s, i) => s + i.netProfit, 0)
      },
      {
        label: '+$2,000 to +$5,000',
        description: 'Solid Growth Years',
        color: 'bg-teal-500',
        years: b3,
        totalProfit: b3.reduce((s, i) => s + i.netProfit, 0)
      },
      {
        label: '$0 to +$2,000',
        description: 'Moderate / Break-even Years',
        color: 'bg-sky-500',
        years: b4,
        totalProfit: b4.reduce((s, i) => s + i.netProfit, 0)
      },
      {
        label: '-$2,000 to $0',
        description: 'Mild Drawdown Years',
        color: 'bg-amber-500',
        years: b5,
        totalProfit: b5.reduce((s, i) => s + i.netProfit, 0)
      },
      {
        label: '< -$2,000',
        description: 'High Loss / Adverse Years',
        color: 'bg-rose-500',
        years: b6,
        totalProfit: b6.reduce((s, i) => s + i.netProfit, 0)
      }
    ];

    return brackets;
  });

  // Table sorted list
  const sortedTableData = $derived.by(() => {
    const copy = [...annualData];
    copy.sort((a, b) => {
      let valA: any = (a as any)[tableSortBy];
      let valB: any = (b as any)[tableSortBy];

      if (typeof valA === 'number' && typeof valB === 'number') {
        return tableSortDesc ? valB - valA : valA - valB;
      }

      const strA = String(valA ?? '').toLowerCase();
      const strB = String(valB ?? '').toLowerCase();
      return tableSortDesc ? strB.localeCompare(strA) : strA.localeCompare(strB);
    });
    return copy;
  });

  function handleTableSort(key: string) {
    if (tableSortBy === key) {
      tableSortDesc = !tableSortDesc;
    } else {
      tableSortBy = key;
      tableSortDesc = true;
    }
  }

  // SVG Chart Dimensions & Scales
  const chartWidth = 920;
  const chartHeight = 240;
  const padding = { top: 25, right: 30, bottom: 35, left: 65 };
  const innerWidth = chartWidth - padding.left - padding.right;
  const innerHeight = chartHeight - padding.top - padding.bottom;

  const chartBounds = $derived.by(() => {
    if (annualData.length === 0) return { min: 0, max: 100, zeroY: innerHeight / 2 };
    let min = 0;
    let max = 0;
    for (const item of annualData) {
      if (item.netProfit < min) min = item.netProfit;
      if (item.netProfit > max) max = item.netProfit;
    }
    // Add 10% breathing headroom
    const range = max - min || 1;
    const pad = range * 0.1;
    const finalMin = Math.min(0, min - pad);
    const finalMax = Math.max(0, max + pad);

    const span = finalMax - finalMin || 1;
    const zeroRatio = (finalMax - 0) / span;
    const zeroY = padding.top + zeroRatio * innerHeight;

    return { min: finalMin, max: finalMax, zeroY };
  });

  function getY(val: number): number {
    const span = chartBounds.max - chartBounds.min || 1;
    const ratio = (chartBounds.max - val) / span;
    return padding.top + ratio * innerHeight;
  }

  const yTicks = 5;
  const avgY = $derived(getY(stats.avgAnnualProfit));
  const barGap = 6;
  const barWidth = $derived(Math.max(12, (innerWidth / (annualData.length || 1)) - barGap));

  function exportCsv() {
    if (annualData.length === 0) return;
    const headers = [
      'Year',
      'Net Profit',
      'ROI %',
      'Win Rate %',
      'Total Trades',
      'Wins',
      'Losses',
      'Profit Factor',
      'Max Drawdown',
      'Gross Profit',
      'Gross Loss',
      'Profitable Months'
    ];

    const rows = annualData.map((d) => [
      `"${d.year}"`,
      d.netProfit.toFixed(2),
      d.roiPercent.toFixed(1),
      d.winRate.toFixed(2),
      d.totalTrades,
      d.wins,
      d.losses,
      d.profitFactor.toFixed(2),
      (-d.maxDrawdown).toFixed(2),
      d.grossProfit.toFixed(2),
      d.grossLoss.toFixed(2),
      `"${d.profitableMonths}/${d.totalMonths}"`
    ]);

    const csvContent = [headers.join(','), ...rows.map((r) => r.join(','))].join('\n');
    const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const link = document.createElement('a');
    link.setAttribute('href', url);
    link.setAttribute(
      'download',
      `annual_net_profit_distribution_${DEFAULT_INSTRUMENT}_${new Date().toISOString().slice(0, 10)}.csv`
    );
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    URL.revokeObjectURL(url);
  }

  function handleKeydown(event: KeyboardEvent) {
    if (!isOpen) return;
    if (event.key === 'Escape') {
      onClose();
    }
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
    <!-- Modal Dialog Window -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="w-full max-w-[96vw] xl:max-w-7xl bg-white border border-sky-300 rounded-2xl shadow-2xl shadow-sky-950/25 overflow-hidden flex flex-col max-h-[94vh]"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header Toolbar -->
      <div class="px-6 py-3.5 bg-gradient-to-r from-sky-100 via-sky-50 to-blue-50 border-b border-sky-200 flex flex-wrap items-center justify-between gap-3 flex-none">
        <div class="flex items-center gap-3">
          <div class="p-2.5 rounded-xl bg-sky-100 text-sky-700 border border-sky-300 shadow-2xs">
            <BarChart3 class="w-5 h-5" />
          </div>
          <div>
            <div class="flex items-center gap-2">
              <h2 class="text-base font-extrabold text-sky-950 tracking-tight">
                Annual Net Profit Distribution
              </h2>
              <span class="px-2.5 py-0.5 rounded-full text-[11px] font-extrabold bg-sky-600 text-white shadow-2xs font-mono">
                {stats.totalYears} Years History
              </span>
              <span class="px-2 py-0.5 rounded text-[10.5px] font-mono font-bold bg-emerald-100 text-emerald-800 border border-emerald-300">
                {stats.winYearRate.toFixed(1)}% Profitable Years
              </span>
            </div>
            <p class="text-xs text-slate-600 mt-0.5">
              Historical year-by-year performance consistency, profit distribution tiers, and risk dispersion
            </p>
          </div>
        </div>

        <div class="flex items-center gap-2.5">
          <!-- View Switcher -->
          <div class="flex items-center bg-white/90 border border-sky-200 rounded-xl p-0.5 shadow-2xs">
            <button
              onclick={() => activeTab = 'TIMELINE'}
              class="px-3 py-1 rounded-lg text-xs font-bold transition-all cursor-pointer
                {activeTab === 'TIMELINE' ? 'bg-sky-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-700'}"
            >
              Timeline Chart
            </button>
            <button
              onclick={() => activeTab = 'BRACKETS'}
              class="px-3 py-1 rounded-lg text-xs font-bold transition-all cursor-pointer
                {activeTab === 'BRACKETS' ? 'bg-sky-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-700'}"
            >
              Distribution Tiers
            </button>
          </div>

          <!-- Export CSV -->
          <button
            onclick={exportCsv}
            class="flex items-center gap-1.5 px-3 py-1.5 rounded-xl bg-white hover:bg-sky-50 border border-sky-300 text-sky-800 text-xs font-bold shadow-2xs transition-colors cursor-pointer"
            title="Export annual breakdown to CSV"
          >
            <Download class="w-3.5 h-3.5 text-sky-600" />
            <span>CSV</span>
          </button>

          <!-- Close Modal -->
          <button 
            onclick={onClose}
            class="p-1.5 rounded-lg text-slate-400 hover:text-slate-700 hover:bg-sky-100 transition-colors cursor-pointer ml-1"
            title="Close (Esc)"
          >
            <X class="w-5 h-5" />
          </button>
        </div>
      </div>

      <!-- Scrollable Content Body -->
      <div class="flex-1 min-h-0 overflow-y-auto p-5 space-y-4 bg-slate-50/50">
        
        <!-- Top KPI Cards Grid -->
        <div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-3">
          <!-- Avg Annual Profit -->
          <div class="bg-white border border-sky-200 rounded-xl p-3 shadow-xs">
            <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wide block">Avg Annual Profit</span>
            <span class="text-base font-bold font-mono {stats.avgAnnualProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'} block mt-0.5">
              {formatCurrency(stats.avgAnnualProfit)}
            </span>
            <span class="text-[10px] text-slate-400 font-sans block mt-0.5">Per calendar year</span>
          </div>

          <!-- Win Years vs Loss Years -->
          <div class="bg-white border border-sky-200 rounded-xl p-3 shadow-xs">
            <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wide block">Profitable Years</span>
            <div class="flex items-baseline gap-1 mt-0.5">
              <span class="text-base font-bold font-mono text-emerald-700">{stats.profitableYears}</span>
              <span class="text-xs text-slate-400">/</span>
              <span class="text-xs font-mono text-rose-600 font-bold">{stats.losingYears} loss</span>
            </div>
            <span class="text-[10px] text-slate-400 font-sans block mt-0.5">{stats.winYearRate.toFixed(1)}% consistency</span>
          </div>

          <!-- Best Year -->
          <div class="bg-white border border-sky-200 rounded-xl p-3 shadow-xs">
            <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wide block">Best Year</span>
            {#if stats.bestYear}
              <div class="flex items-baseline justify-between mt-0.5">
                <span class="text-xs font-extrabold text-sky-950">{stats.bestYear.year}</span>
                <span class="text-sm font-bold font-mono text-emerald-600">+{formatCurrency(stats.bestYear.netProfit)}</span>
              </div>
              <span class="text-[10px] text-slate-400 font-sans block mt-0.5">{stats.bestYear.winRate.toFixed(0)}% WR • {stats.bestYear.totalTrades}T</span>
            {:else}
              <span class="text-xs text-slate-400">-</span>
            {/if}
          </div>

          <!-- Worst Year -->
          <div class="bg-white border border-sky-200 rounded-xl p-3 shadow-xs">
            <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wide block">Worst Year</span>
            {#if stats.worstYear}
              <div class="flex items-baseline justify-between mt-0.5">
                <span class="text-xs font-extrabold text-sky-950">{stats.worstYear.year}</span>
                <span class="text-sm font-bold font-mono {stats.worstYear.netProfit >= 0 ? 'text-emerald-600' : 'text-rose-600'}">
                  {formatCurrency(stats.worstYear.netProfit)}
                </span>
              </div>
              <span class="text-[10px] text-slate-400 font-sans block mt-0.5">Drawdown: {formatCurrency(-stats.worstYear.maxDrawdown)}</span>
            {:else}
              <span class="text-xs text-slate-400">-</span>
            {/if}
          </div>

          <!-- Median Annual Profit -->
          <div class="bg-white border border-sky-200 rounded-xl p-3 shadow-xs">
            <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wide block">Median Annual PnL</span>
            <span class="text-base font-bold font-mono {stats.medianProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'} block mt-0.5">
              {formatCurrency(stats.medianProfit)}
            </span>
            <span class="text-[10px] text-slate-400 font-sans block mt-0.5">50th percentile year</span>
          </div>

          <!-- Total Net Return -->
          <div class="bg-white border border-sky-200 rounded-xl p-3 shadow-xs">
            <span class="text-[10.5px] font-bold text-slate-500 uppercase tracking-wide block">Total Cumulative</span>
            <span class="text-base font-bold font-mono {stats.totalNetProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'} block mt-0.5">
              {formatCurrency(stats.totalNetProfit)}
            </span>
            <span class="text-[10px] text-slate-400 font-sans block mt-0.5">Across {stats.totalYears} years</span>
          </div>
        </div>

        <!-- Tab 1: Annual Timeline Bar Chart -->
        {#if activeTab === 'TIMELINE'}
          <div class="bg-white border border-sky-200 rounded-2xl p-4 shadow-xs space-y-3">
            <div class="flex items-center justify-between">
              <div class="flex items-center gap-2">
                <span class="font-extrabold text-xs text-sky-950 uppercase tracking-wide">Year-by-Year Net Profit Performance</span>
                <span class="text-[11px] text-slate-500">• Hover bar for details • Click bar to view year transactions</span>
              </div>

              <!-- Legend -->
              <div class="flex items-center gap-3 text-[11px] font-sans">
                <div class="flex items-center gap-1.5">
                  <div class="w-3 h-3 rounded bg-emerald-500"></div>
                  <span class="text-slate-600">Profitable Year</span>
                </div>
                <div class="flex items-center gap-1.5">
                  <div class="w-3 h-3 rounded bg-rose-500"></div>
                  <span class="text-slate-600">Loss Year</span>
                </div>
                <div class="flex items-center gap-1.5">
                  <div class="w-4 h-0 border-t-2 border-dashed border-sky-600"></div>
                  <span class="text-slate-600">Avg ({formatCurrency(stats.avgAnnualProfit)})</span>
                </div>
              </div>
            </div>

            <!-- SVG Bar Chart -->
            <div class="relative overflow-x-auto">
              <svg viewBox="0 0 {chartWidth} {chartHeight}" class="w-full h-auto min-w-[750px] font-mono text-[10px]">
                <!-- Grid lines & Y-axis labels -->
                {#each Array(yTicks) as _, i}
                  {@const val = chartBounds.min + (i / (yTicks - 1)) * (chartBounds.max - chartBounds.min)}
                  {@const yPos = getY(val)}
                  <line 
                    x1={padding.left} 
                    y1={yPos} 
                    x2={chartWidth - padding.right} 
                    y2={yPos} 
                    stroke="#e2e8f0" 
                    stroke-dasharray="3,3" 
                  />
                  <text 
                    x={padding.left - 8} 
                    y={yPos + 3} 
                    text-anchor="end" 
                    fill="#64748b" 
                    font-size="9"
                  >
                    {formatCurrency(val)}
                  </text>
                {/each}

                <!-- Zero Baseline Line -->
                <line 
                  x1={padding.left} 
                  y1={chartBounds.zeroY} 
                  x2={chartWidth - padding.right} 
                  y2={chartBounds.zeroY} 
                  stroke="#475569" 
                  stroke-width="1.5" 
                />

                <!-- Average Annual Profit Line -->
                <line 
                  x1={padding.left} 
                  y1={avgY} 
                  x2={chartWidth - padding.right} 
                  y2={avgY} 
                  stroke="#0284c7" 
                  stroke-width="1.5" 
                  stroke-dasharray="4,4" 
                />

                <!-- Annual Bars -->
                {#each annualData as item, idx}
                  {@const xPos = padding.left + idx * (barWidth + barGap)}
                  {@const yPos = getY(item.netProfit)}
                  {@const isPos = item.netProfit >= 0}
                  {@const barTop = isPos ? yPos : chartBounds.zeroY}
                  {@const barH = Math.max(3, Math.abs(chartBounds.zeroY - yPos))}
                  {@const isHovered = hoveredYear?.year === item.year}

                  <!-- svelte-ignore a11y_no_static_element_interactions -->
                  <g 
                    class="cursor-pointer group"
                    onmouseenter={() => hoveredYear = item}
                    onmouseleave={() => hoveredYear = null}
                    onclick={() => onOpenTradesModal?.(item.trades, `Year ${item.year}`)}
                  >
                    <!-- Hitbox -->
                    <rect 
                      x={xPos - barGap / 2} 
                      y={padding.top} 
                      width={barWidth + barGap} 
                      height={innerHeight} 
                      fill="transparent" 
                    />

                    <!-- Bar -->
                    <rect
                      x={xPos}
                      y={barTop}
                      width={barWidth}
                      height={barH}
                      rx="3"
                      class="transition-all duration-150 {isPos ? 'fill-emerald-500 group-hover:fill-emerald-400' : 'fill-rose-500 group-hover:fill-rose-400'} {isHovered ? 'stroke-2 stroke-sky-400 filter drop-shadow-md' : ''}"
                    />

                    <!-- Year label below axis -->
                    <text
                      x={xPos + barWidth / 2}
                      y={chartHeight - 12}
                      text-anchor="middle"
                      fill={isHovered ? '#0284c7' : '#475569'}
                      font-weight={isHovered ? 'bold' : 'normal'}
                      font-size="9"
                    >
                      {item.year.slice(2)}
                    </text>
                  </g>
                {/each}
              </svg>

              <!-- Hover details card -->
              {#if hoveredYear}
                <div class="mt-2 p-2.5 rounded-xl bg-sky-50 border border-sky-200 flex flex-wrap items-center justify-between gap-3 text-xs animate-in fade-in duration-100">
                  <div class="flex items-center gap-2">
                    <span class="px-2 py-0.5 rounded font-extrabold bg-sky-600 text-white font-mono">
                      Year {hoveredYear.year}
                    </span>
                    <span class="font-mono font-bold {hoveredYear.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                      Net: {formatCurrency(hoveredYear.netProfit)} ({hoveredYear.roiPercent}%)
                    </span>
                    <span class="text-slate-300">•</span>
                    <span class="text-slate-600 font-sans">
                      Win Rate: <strong class="font-mono text-slate-800">{hoveredYear.winRate.toFixed(1)}%</strong> ({hoveredYear.wins}W / {hoveredYear.losses}L)
                    </span>
                    <span class="text-slate-300">•</span>
                    <span class="text-slate-600 font-sans">
                      Trades: <strong class="font-mono text-slate-800">{hoveredYear.totalTrades}</strong>
                    </span>
                    <span class="text-slate-300">•</span>
                    <span class="text-slate-600 font-sans">
                      Max Drawdown: <strong class="font-mono text-rose-600">{formatCurrency(-hoveredYear.maxDrawdown)}</strong>
                    </span>
                    <span class="text-slate-300">•</span>
                    <span class="text-slate-600 font-sans">
                      Profitable Months: <strong class="font-mono text-slate-800">{hoveredYear.profitableMonths}/{hoveredYear.totalMonths}</strong>
                    </span>
                  </div>

                  <button
                    onclick={() => onOpenTradesModal?.(hoveredYear!.trades, `Year ${hoveredYear!.year}`)}
                    class="px-2.5 py-1 rounded-lg bg-sky-600 hover:bg-sky-700 text-white font-bold text-[11px] shadow-2xs transition-colors cursor-pointer inline-flex items-center gap-1"
                  >
                    <Layers class="w-3 h-3" />
                    <span>View Year {hoveredYear.year} Transactions</span>
                  </button>
                </div>
              {/if}
            </div>
          </div>
        {/if}

        <!-- Tab 2: Profit Distribution Brackets -->
        {#if activeTab === 'BRACKETS'}
          <div class="bg-white border border-sky-200 rounded-2xl p-4 shadow-xs space-y-3">
            <div class="flex items-center justify-between border-b border-slate-100 pb-2">
              <span class="font-extrabold text-xs text-sky-950 uppercase tracking-wide">
                Annual Profit Tier Distribution & Frequency Analysis
              </span>
              <span class="text-[11px] text-slate-500">
                Categorization of {stats.totalYears} historical years by profit magnitude
              </span>
            </div>

            <div class="grid grid-cols-1 md:grid-cols-2 gap-3">
              {#each distributionBrackets as b}
                {@const share = stats.totalYears > 0 ? (b.years.length / stats.totalYears) * 100 : 0}
                <div class="p-3.5 rounded-xl border border-slate-200 bg-slate-50/50 hover:bg-sky-50/40 transition-colors space-y-2">
                  <div class="flex items-center justify-between">
                    <div class="flex items-center gap-2">
                      <div class="w-3 h-3 rounded {b.color}"></div>
                      <span class="font-extrabold text-xs text-slate-800 font-mono">{b.label}</span>
                      <span class="text-[10px] text-slate-500">({b.description})</span>
                    </div>
                    <span class="px-2 py-0.5 rounded-full text-[10px] font-mono font-bold bg-white border border-slate-200 text-slate-700">
                      {b.years.length} {b.years.length === 1 ? 'year' : 'years'} ({share.toFixed(0)}%)
                    </span>
                  </div>

                  <!-- Distribution bar -->
                  <div class="w-full h-2 bg-slate-200 rounded-full overflow-hidden">
                    <div class="{b.color} h-full transition-all duration-300" style="width: {share}%"></div>
                  </div>

                  <!-- Years Chips -->
                  <div class="flex flex-wrap items-center gap-1.5 pt-1">
                    {#if b.years.length === 0}
                      <span class="text-[10.5px] text-slate-400 italic">No years in this tier</span>
                    {:else}
                      {#each b.years as item}
                        <button
                          onclick={() => onOpenTradesModal?.(item.trades, `Year ${item.year}`)}
                          class="px-2 py-0.5 rounded-md bg-white hover:bg-sky-100 border border-slate-200 text-slate-700 hover:text-sky-900 text-[10.5px] font-mono font-bold shadow-2xs transition-colors cursor-pointer flex items-center gap-1"
                          title="Click to view transactions for {item.year} ({formatCurrency(item.netProfit)})"
                        >
                          <span>{item.year}</span>
                          <span class="text-[9.5px] font-semibold {item.netProfit >= 0 ? 'text-emerald-600' : 'text-rose-600'}">
                            ({formatCurrency(item.netProfit)})
                          </span>
                        </button>
                      {/each}
                    {/if}
                  </div>
                </div>
              {/each}
            </div>
          </div>
        {/if}

        <!-- Full Annual Breakdown Table -->
        <div class="bg-white border border-sky-200 rounded-2xl overflow-hidden shadow-xs">
          <div class="px-4 py-2.5 bg-gradient-to-r from-sky-100/70 via-sky-50 to-white border-b border-sky-200 flex items-center justify-between text-xs">
            <div class="flex items-center gap-2">
              <Calendar class="w-4 h-4 text-sky-700" />
              <span class="font-extrabold text-sky-950 uppercase tracking-wide">Historical Annual Data Breakdown</span>
              <span class="text-slate-400">•</span>
              <span class="text-slate-500 font-mono text-[11px]">{annualData.length} Years Log</span>
            </div>
            <span class="text-[11px] text-slate-500 font-sans">
              Click header to sort • Click row to view transactions
            </span>
          </div>

          <div class="overflow-x-auto">
            <table class="w-full text-left border-collapse text-xs">
              <thead class="bg-sky-50/80 text-sky-950 font-bold text-[11px] border-b border-sky-200">
                <tr>
                  <th class="py-2.5 px-4 whitespace-nowrap">
                    <button onclick={() => handleTableSort('year')} class="inline-flex items-center gap-1 font-bold hover:text-sky-700 cursor-pointer">
                      <span>Year</span>
                      {#if tableSortBy === 'year'}
                        {#if tableSortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                      {:else}
                        <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                      {/if}
                    </button>
                  </th>

                  <th class="py-2.5 px-4 text-right whitespace-nowrap">
                    <button onclick={() => handleTableSort('netProfit')} class="inline-flex items-center gap-1 font-bold hover:text-sky-700 ml-auto cursor-pointer">
                      <span>Net Profit</span>
                      {#if tableSortBy === 'netProfit'}
                        {#if tableSortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                      {:else}
                        <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                      {/if}
                    </button>
                  </th>

                  <th class="py-2.5 px-3 text-center whitespace-nowrap">
                    <button onclick={() => handleTableSort('roiPercent')} class="inline-flex items-center gap-1 font-bold hover:text-sky-700 mx-auto cursor-pointer">
                      <span>ROI %</span>
                      {#if tableSortBy === 'roiPercent'}
                        {#if tableSortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                      {:else}
                        <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                      {/if}
                    </button>
                  </th>

                  <th class="py-2.5 px-3 text-center whitespace-nowrap">
                    <button onclick={() => handleTableSort('winRate')} class="inline-flex items-center gap-1 font-bold hover:text-sky-700 mx-auto cursor-pointer">
                      <span>Win Rate</span>
                      {#if tableSortBy === 'winRate'}
                        {#if tableSortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                      {:else}
                        <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                      {/if}
                    </button>
                  </th>

                  <th class="py-2.5 px-3 text-center whitespace-nowrap">
                    <button onclick={() => handleTableSort('totalTrades')} class="inline-flex items-center gap-1 font-bold hover:text-sky-700 mx-auto cursor-pointer">
                      <span>Trades (W/L)</span>
                      {#if tableSortBy === 'totalTrades'}
                        {#if tableSortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                      {:else}
                        <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                      {/if}
                    </button>
                  </th>

                  <th class="py-2.5 px-3 text-center whitespace-nowrap">
                    <button onclick={() => handleTableSort('profitFactor')} class="inline-flex items-center gap-1 font-bold hover:text-sky-700 mx-auto cursor-pointer">
                      <span>Profit Factor</span>
                      {#if tableSortBy === 'profitFactor'}
                        {#if tableSortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                      {:else}
                        <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                      {/if}
                    </button>
                  </th>

                  <th class="py-2.5 px-4 text-right whitespace-nowrap">
                    <button onclick={() => handleTableSort('maxDrawdown')} class="inline-flex items-center gap-1 font-bold hover:text-sky-700 ml-auto cursor-pointer">
                      <span>Max Drawdown</span>
                      {#if tableSortBy === 'maxDrawdown'}
                        {#if tableSortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                      {:else}
                        <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                      {/if}
                    </button>
                  </th>

                  <th class="py-2.5 px-3 text-center whitespace-nowrap">
                    <span>Profitable Months</span>
                  </th>

                  <th class="py-2.5 px-3 text-center whitespace-nowrap">
                    <span>Action</span>
                  </th>
                </tr>
              </thead>
              <tbody class="divide-y divide-slate-100 font-mono text-slate-700">
                {#each sortedTableData as item}
                  <!-- svelte-ignore a11y_click_events_have_key_events -->
                  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
                  <tr 
                    onclick={() => onOpenTradesModal?.(item.trades, `Year ${item.year}`)}
                    class="hover:bg-sky-50/60 transition-colors cursor-pointer group border-l-4 {item.netProfit >= 0 ? 'border-l-emerald-500' : 'border-l-rose-500'}"
                  >
                    <!-- Year -->
                    <td class="py-2.5 px-4 font-bold text-sky-950 font-sans text-xs">
                      {item.year}
                    </td>

                    <!-- Net Profit -->
                    <td class="py-2.5 px-4 text-right font-extrabold text-[12.5px] {item.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                      {formatCurrency(item.netProfit)}
                    </td>

                    <!-- ROI % -->
                    <td class="py-2.5 px-3 text-center font-bold {item.roiPercent >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                      {item.roiPercent >= 0 ? `+${item.roiPercent}%` : `${item.roiPercent}%`}
                    </td>

                    <!-- Win Rate -->
                    <td class="py-2.5 px-3 text-center font-bold">
                      <span class="px-2 py-0.5 rounded-full text-[10.5px] {item.winRate >= 50 ? 'bg-emerald-50 text-emerald-800 border border-emerald-200' : 'bg-rose-50 text-rose-800 border border-rose-200'}">
                        {item.winRate.toFixed(1)}%
                      </span>
                    </td>

                    <!-- Trades -->
                    <td class="py-2.5 px-3 text-center">
                      <span class="font-bold text-slate-800">{item.totalTrades}</span>
                      <span class="text-[10px] text-slate-400 font-sans ml-1">({item.wins}W / {item.losses}L)</span>
                    </td>

                    <!-- Profit Factor -->
                    <td class="py-2.5 px-3 text-center font-bold">
                      {item.profitFactor >= 99 ? '∞' : item.profitFactor.toFixed(2)}
                    </td>

                    <!-- Max Drawdown -->
                    <td class="py-2.5 px-4 text-right font-bold text-rose-600">
                      {item.maxDrawdown > 0 ? formatCurrency(-item.maxDrawdown) : '$0.00'}
                    </td>

                    <!-- Profitable Months -->
                    <td class="py-2.5 px-3 text-center">
                      <span class="px-2 py-0.5 rounded-md text-[10.5px] font-bold {item.profitableMonths >= 8 ? 'bg-emerald-50 text-emerald-800 border border-emerald-200' : 'bg-slate-100 text-slate-700 border border-slate-200'}">
                        {item.profitableMonths} / {item.totalMonths} mos
                      </span>
                    </td>

                    <!-- Action -->
                    <td class="py-2.5 px-3 text-center">
                      <button
                        onclick={(e) => { e.stopPropagation(); onOpenTradesModal?.(item.trades, `Year ${item.year}`); }}
                        class="px-2 py-1 rounded bg-sky-50 hover:bg-sky-100 border border-sky-300 text-sky-800 text-[10.5px] font-bold shadow-2xs transition-colors cursor-pointer inline-flex items-center gap-1"
                      >
                        <Layers class="w-3 h-3 text-sky-600" />
                        <span>Trades</span>
                      </button>
                    </td>
                  </tr>
                {/each}
              </tbody>
            </table>
          </div>
        </div>

      </div>

      <!-- Modal Footer -->
      <div class="px-6 py-3 bg-white border-t border-sky-200 flex flex-wrap items-center justify-between gap-3 text-xs flex-none">
        <div class="flex items-center gap-3 text-slate-600 font-sans text-xs">
          <span>Total Analyzed: <strong class="font-mono text-slate-900">{trades.length.toLocaleString()} trades</strong></span>
          <span>•</span>
          <span>Profitable Years: <strong class="font-mono text-emerald-700">{stats.profitableYears} of {stats.totalYears} ({stats.winYearRate.toFixed(1)}%)</strong></span>
          <span>•</span>
          <span>Avg Year: <strong class="font-mono text-sky-900">{formatCurrency(stats.avgAnnualProfit)}</strong></span>
        </div>

        <button
          onclick={onClose}
          class="px-4 py-1.5 rounded-lg bg-sky-600 hover:bg-sky-700 text-white font-bold text-xs shadow-xs transition-colors cursor-pointer"
        >
          Close
        </button>
      </div>
    </div>
  </div>
{/if}
