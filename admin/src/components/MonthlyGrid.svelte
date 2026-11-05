<script lang="ts">
  import { 
    ChevronDown, 
    ChevronUp, 
    BarChart2, 
    Calendar, 
    MousePointerClick,
    Zap,
    ShieldAlert
  } from 'lucide-svelte';
  import type { TradeRecord } from '../types/trade';
  import { formatCurrency, calculateStreaks, calculateMonthlyStreakSummary } from '../data/sampleBacktest';

  interface Props {
    trades: TradeRecord[];
    fullHeight?: boolean;
    onOpenTradesModal?: (trades: TradeRecord[], title: string) => void;
    onOpenEquityModal?: (tab: 'EQUITY' | 'UNDERWATER', trades: TradeRecord[], title: string) => void;
    onOpenStreakModal?: (type: 'WIN' | 'LOSS', trades: TradeRecord[], title: string, mode?: 'TRADES' | 'MONTHLY') => void;
  }

  let { trades, fullHeight = false, onOpenTradesModal, onOpenEquityModal, onOpenStreakModal }: Props = $props();

  const monthlyStreakStats = $derived(calculateMonthlyStreakSummary(trades));

  // ── Collapse toggle (hidden when fullHeight=true) ─────────────────────────
  let collapsed = $state(false);

  // ── Metric selector ───────────────────────────────────────────────────────
  type Metric = 'netProfit' | 'winRate' | 'totalTrades' | 'profitFactor' | 'maxDrawdown';
  const METRICS: { key: Metric; label: string }[] = [
    { key: 'netProfit',     label: 'Net P/L'         },
    { key: 'winRate',       label: 'Win Rate'         },
    { key: 'totalTrades',   label: 'Total Trades'     },
    { key: 'profitFactor',  label: 'Profit Factor'    },
    { key: 'maxDrawdown',   label: 'Max Drawdown'     },
  ];
  let selectedMetric = $state<Metric>('netProfit');
  let metricDropdownOpen = $state(false);

  const MONTH_LABELS = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  // ── Cell data ─────────────────────────────────────────────────────────────
  interface CellData {
    trades: TradeRecord[];
    totalTrades: number;
    wins: number;
    losses: number;
    winRate: number;
    grossProfit: number;
    grossLoss: number;
    netProfit: number;
    profitFactor: number;
    maxDrawdown: number;
    avgRR: number;
    bestTrade: number;
    worstTrade: number;
    commission: number;
    swap: number;
    maxConsecutiveWins: number;
    maxConsecutiveLosses: number;
  }

  interface GridRow {
    year: string;
    months: (CellData | null)[];   // index 0–11 = Jan–Dec
    annual: CellData;
  }

  // ── Derived grid ──────────────────────────────────────────────────────────
  const grid = $derived.by<GridRow[]>(() => {
    // Group trades by year → monthIndex (0-based)
    // Use string slicing (same as TradeTable.svelte) — avoids timezone issues
    // with non-ISO datetime strings (e.g. "2003.01.15 10:30:00")
    const map = new Map<string, Map<number, TradeRecord[]>>();

    for (const t of trades) {
      if (!t.openTime) continue;
      const norm = t.openTime.replace(/\./g, '-'); // "2003-01-15 10:30:00"
      const yr = norm.slice(0, 4);
      const moStr = norm.slice(5, 7);
      const mo = parseInt(moStr, 10) - 1; // convert 1-based → 0-based
      if (!yr || isNaN(mo) || mo < 0 || mo > 11) continue;

      if (!map.has(yr)) map.set(yr, new Map());
      const yMap = map.get(yr)!;
      if (!yMap.has(mo)) yMap.set(mo, []);
      yMap.get(mo)!.push(t);
    }

    const years = [...map.keys()].sort((a, b) => b.localeCompare(a)); // newest first

    return years.map(yr => {
      const yMap = map.get(yr)!;
      const monthCells: (CellData | null)[] = [];
      const annualTrades: TradeRecord[] = [];

      for (let mo = 0; mo < 12; mo++) {
        const mTrades = yMap.get(mo);
        if (!mTrades || mTrades.length === 0) {
          monthCells.push(null);
        } else {
          monthCells.push(buildCell(mTrades));
          annualTrades.push(...mTrades);
        }
      }

      return { year: yr, months: monthCells, annual: buildCell(annualTrades) };
    });
  });

  function buildCell(ts: TradeRecord[]): CellData {
    let grossProfit = 0, grossLoss = 0, wins = 0, sumRR = 0;
    let commission = 0, swap = 0;
    let peak = 0, cum = 0, maxDD = 0;
    let bestTrade = -Infinity;
    let worstTrade = Infinity;
    const sorted = [...ts].sort((a, b) => (a.openTime || '').localeCompare(b.openTime || ''));
    for (const t of sorted) {
      if (t.profit > 0) grossProfit += t.profit; else grossLoss += t.profit;
      if (t.status === 'WIN') wins++;
      sumRR += (t.rr || 2.0);
      commission += t.commission;
      swap += t.swap;
      cum += t.netProfit;
      if (cum > peak) peak = cum;
      const dd = peak - cum;
      if (dd > maxDD) maxDD = dd;
      if (t.netProfit > bestTrade) bestTrade = t.netProfit;
      if (t.netProfit < worstTrade) worstTrade = t.netProfit;
    }
    const n = ts.length;
    const netProfit = ts.reduce((s, t) => s + t.netProfit, 0);
    const absLoss   = Math.abs(grossLoss);
    const streaks = calculateStreaks(sorted);
    return {
      trades: sorted,
      totalTrades: n,
      wins,
      losses: n - wins,
      winRate: n > 0 ? (wins / n) * 100 : 0,
      grossProfit,
      grossLoss,
      netProfit,
      profitFactor: absLoss > 0 ? grossProfit / absLoss : (grossProfit > 0 ? 99.99 : 0),
      maxDrawdown: maxDD,
      avgRR: n > 0 ? sumRR / n : 0,
      bestTrade: n > 0 && bestTrade !== -Infinity ? bestTrade : 0,
      worstTrade: n > 0 && worstTrade !== Infinity ? worstTrade : 0,
      commission,
      swap,
      maxConsecutiveWins: streaks.maxConsecutiveWins,
      maxConsecutiveLosses: streaks.maxConsecutiveLosses
    };
  }

  // ── Heat-map logic ────────────────────────────────────────────────────────
  const allValues = $derived.by<number[]>(() => {
    const vals: number[] = [];
    for (const row of grid) {
      for (const c of row.months) {
        if (c) vals.push(metricValue(c, selectedMetric));
      }
    }
    return vals;
  });

  const metricMin = $derived(allValues.length ? Math.min(...allValues) : 0);
  const metricMax = $derived(allValues.length ? Math.max(...allValues) : 1);

  function metricValue(c: CellData, m: Metric): number {
    switch (m) {
      case 'netProfit':    return c.netProfit;
      case 'winRate':      return c.winRate;
      case 'totalTrades':  return c.totalTrades;
      case 'profitFactor': return c.profitFactor;
      case 'maxDrawdown':  return -c.maxDrawdown; // negate so less drawdown = greener
    }
  }

  function heatClass(c: CellData): string {
    const v = metricValue(c, selectedMetric);
    const range = metricMax - metricMin;

    // For netProfit, color by sign rather than relative scale
    if (selectedMetric === 'netProfit' || selectedMetric === 'maxDrawdown') {
      if (v > 0) {
        const intensity = range > 0 ? Math.min((v - Math.max(0, metricMin)) / Math.max(range, 1), 1) : 0.5;
        if (intensity > 0.66) return 'bg-emerald-200 text-emerald-900 border-emerald-300';
        if (intensity > 0.33) return 'bg-emerald-100 text-emerald-800 border-emerald-200';
        return 'bg-emerald-50 text-emerald-700 border-emerald-200';
      } else if (v < 0) {
        const absV = Math.abs(v);
        const absMin = Math.abs(Math.min(0, metricMin));
        const intensity = absMin > 0 ? Math.min(absV / absMin, 1) : 0.5;
        if (intensity > 0.66) return 'bg-rose-200 text-rose-900 border-rose-300';
        if (intensity > 0.33) return 'bg-rose-100 text-rose-800 border-rose-200';
        return 'bg-rose-50 text-rose-700 border-rose-200';
      }
      return 'bg-slate-50 text-slate-500 border-slate-200';
    }

    // For other metrics, relative scale
    const intensity = range > 0 ? (v - metricMin) / range : 0.5;
    if (intensity > 0.75) return 'bg-emerald-200 text-emerald-900 border-emerald-300';
    if (intensity > 0.5)  return 'bg-emerald-100 text-emerald-800 border-emerald-200';
    if (intensity > 0.25) return 'bg-amber-50 text-amber-800 border-amber-200';
    return 'bg-rose-50 text-rose-700 border-rose-200';
  }

  function annualHeatClass(c: CellData): string {
    const v = c.netProfit;
    if (v > 0) return 'bg-emerald-100 text-emerald-900 border-emerald-300';
    if (v < 0) return 'bg-rose-100 text-rose-900 border-rose-300';
    return 'bg-slate-100 text-slate-600 border-slate-300';
  }

  // ── Display value ─────────────────────────────────────────────────────────
  function displayValue(c: CellData, m: Metric): string {
    switch (m) {
      case 'netProfit':    return formatCurrency(c.netProfit);
      case 'winRate':      return `${c.winRate.toFixed(0)}%`;
      case 'totalTrades':  return String(c.totalTrades);
      case 'profitFactor': return c.profitFactor >= 99 ? '∞' : c.profitFactor.toFixed(2);
      case 'maxDrawdown':  return formatCurrency(-c.maxDrawdown);
    }
  }

  // ── Hover Tooltip State & Handlers ───────────────────────────────────────
  interface HoverTooltipData {
    cell: CellData;
    label: string;
    x: number;
    y: number;
    alignTop: boolean;
  }
  let hoveredCell = $state<HoverTooltipData | null>(null);

  function handleCellMouseEnter(e: MouseEvent, cell: CellData, label: string) {
    const target = e.currentTarget as HTMLElement;
    const rect = target.getBoundingClientRect();

    // Check space below: card height ~280px
    const spaceBelow = window.innerHeight - rect.bottom;
    const alignTop = spaceBelow < 290;

    const y = alignTop ? rect.top - 8 : rect.bottom + 8;

    // Center horizontally, clamped to viewport margins
    let x = rect.left + rect.width / 2;
    if (x + 165 > window.innerWidth) {
      x = window.innerWidth - 175;
    } else if (x - 165 < 10) {
      x = 175;
    }

    hoveredCell = {
      cell,
      label,
      x,
      y,
      alignTop
    };
  }

  function handleCellMouseLeave() {
    hoveredCell = null;
  }

  // ── Cell click ────────────────────────────────────────────────────────────
  function handleCellClick(c: CellData, label: string) {
    handleCellMouseLeave();
    if (onOpenTradesModal) {
      onOpenTradesModal(c.trades, label);
    } else {
      onOpenEquityModal?.('EQUITY', c.trades, label);
    }
  }

  function handleAnnualClick(row: GridRow) {
    handleCellMouseLeave();
    if (onOpenTradesModal) {
      onOpenTradesModal(row.annual.trades, `${row.year} (Annual)`);
    } else {
      onOpenEquityModal?.('EQUITY', row.annual.trades, row.year);
    }
  }

  function closeDropdown() {
    metricDropdownOpen = false;
  }
</script>

<!-- svelte-ignore a11y_click_events_have_key_events -->
<!-- svelte-ignore a11y_no_static_element_interactions -->
<section class="{fullHeight ? 'flex-1 min-h-0 flex flex-col' : 'flex-none'} px-6 pb-2">

  <!-- Header bar -->
  <div class="flex items-center justify-between mb-1.5">
    {#if !fullHeight}
      <!-- Collapse toggle only in embedded mode -->
      <button
        onclick={() => collapsed = !collapsed}
        class="flex items-center gap-2 group focus:outline-none"
        aria-expanded={!collapsed}
      >
        <BarChart2 class="w-4 h-4 text-sky-600" />
        <span class="text-[11px] font-bold text-slate-700 uppercase tracking-wide group-hover:text-sky-700 transition-colors">
          Monthly Performance Grid
        </span>
        {#if collapsed}
          <ChevronDown class="w-3.5 h-3.5 text-slate-400 group-hover:text-sky-500 transition-colors" />
        {:else}
          <ChevronUp class="w-3.5 h-3.5 text-slate-400 group-hover:text-sky-500 transition-colors" />
        {/if}
      </button>
    {:else}
      <div class="flex items-center gap-2">
        <BarChart2 class="w-4 h-4 text-sky-600" />
        <span class="text-[11px] font-bold text-slate-700 uppercase tracking-wide">
          Monthly Performance Grid
        </span>
      </div>
    {/if}

    {#if !collapsed}
      <div class="flex items-center gap-2 flex-wrap">
        <!-- Monthly Win Streak button -->
        <button
          onclick={() => onOpenStreakModal?.('WIN', trades, 'Monthly Win Streaks', 'MONTHLY')}
          class="flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-emerald-50 hover:bg-emerald-100 border border-emerald-300 text-emerald-800 text-[11px] font-bold shadow-2xs transition-all cursor-pointer group"
          title="Click to inspect consecutive winning months and calendar distribution"
        >
          <Zap class="w-3.5 h-3.5 text-emerald-600 group-hover:scale-110 transition-transform" />
          <span>Win Streak: <strong>{monthlyStreakStats.maxConsecutiveWinMonths} mos</strong></span>
          <span class="text-[10px] text-emerald-700/80 font-mono hidden sm:inline">({formatCurrency(monthlyStreakStats.maxConsecutiveWinMonthsProfit)})</span>
        </button>

        <!-- Monthly Loss Streak button -->
        <button
          onclick={() => onOpenStreakModal?.('LOSS', trades, 'Monthly Loss Streaks', 'MONTHLY')}
          class="flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-rose-50 hover:bg-rose-100 border border-rose-300 text-rose-800 text-[11px] font-bold shadow-2xs transition-all cursor-pointer group"
          title="Click to inspect consecutive losing months and calendar drawdown"
        >
          <ShieldAlert class="w-3.5 h-3.5 text-rose-600 group-hover:scale-110 transition-transform" />
          <span>Loss Streak: <strong>{monthlyStreakStats.maxConsecutiveLossMonths} mos</strong></span>
          <span class="text-[10px] text-rose-700/80 font-mono hidden sm:inline">({formatCurrency(monthlyStreakStats.maxConsecutiveLossMonthsDrawdown)})</span>
        </button>

        <!-- Metric dropdown -->
        <div class="relative">
          <button
            onclick={() => metricDropdownOpen = !metricDropdownOpen}
            class="flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-white border border-slate-200 text-[11px] font-semibold text-slate-600 shadow-sm hover:border-sky-400 hover:text-sky-700 transition-all focus:outline-none"
          >
            {METRICS.find(m => m.key === selectedMetric)?.label}
            <ChevronDown class="w-3 h-3" />
          </button>

          {#if metricDropdownOpen}
            <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
            <div
              role="menu"
              tabindex="-1"
              onmouseleave={closeDropdown}
              class="absolute right-0 top-full mt-1 z-30 bg-white border border-slate-200 rounded-xl shadow-lg py-1 min-w-[152px]"
            >
              {#each METRICS as m}
                <button
                  role="menuitem"
                  onclick={() => { selectedMetric = m.key; metricDropdownOpen = false; }}
                  class="w-full text-left px-3 py-1.5 text-[11px] font-medium hover:bg-sky-50 hover:text-sky-700 transition-colors
                    {selectedMetric === m.key ? 'text-sky-700 bg-sky-50 font-bold' : 'text-slate-600'}"
                >
                  {m.label}
                </button>
              {/each}
            </div>
          {/if}
        </div>
      </div>
    {/if}
  </div>

  {#if (!collapsed || fullHeight) && grid.length > 0}
    <!-- Grid table: max-h in embedded mode; full flex height in grid-only mode -->
    <div class="overflow-x-auto overflow-y-auto rounded-xl border border-slate-200/80 shadow-sm bg-white/90
      {fullHeight ? 'flex-1 min-h-0' : 'max-h-[208px]'}">
      <table class="w-full text-[11px] border-collapse">
        <!-- Header row -->
        <thead class="sticky top-0 z-10">
          <tr class="bg-slate-100/80 border-b border-slate-200">
            <th class="py-2 px-3 text-left font-bold text-slate-500 uppercase tracking-wider whitespace-nowrap w-16 sticky left-0 z-20 bg-slate-100/80">
              Year
            </th>
            {#each MONTH_LABELS as mo}
              <th class="py-2 px-2 text-center font-semibold text-slate-500 uppercase tracking-wide whitespace-nowrap min-w-[96px] bg-slate-100/80">
                {mo}
              </th>
            {/each}
            <th class="py-2 px-3 text-center font-bold text-slate-600 uppercase tracking-wider whitespace-nowrap min-w-[108px] border-l border-slate-300 bg-slate-100/80">
              Annual
            </th>
          </tr>
        </thead>

        <tbody>
          {#each grid as row, ri}
            <tr class="border-b border-slate-100/80 last:border-0 hover:bg-sky-50/30 transition-colors group">
              <!-- Year label -->
              <td class="py-2 px-3 font-bold text-slate-700 whitespace-nowrap sticky left-0 bg-white/90 group-hover:bg-sky-50/50 transition-colors border-r border-slate-100">
                {row.year}
              </td>

              <!-- Month cells -->
              {#each row.months as cell, mi}
                <td class="py-1 px-1 text-center">
                  {#if cell}
                    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
                    <button
                      onclick={() => handleCellClick(cell, `${row.year} ${MONTH_LABELS[mi]}`)}
                      onmouseenter={(e) => handleCellMouseEnter(e, cell, `${row.year} ${MONTH_LABELS[mi]}`)}
                      onmouseleave={handleCellMouseLeave}
                      class="w-full rounded-lg border px-2 py-2 cursor-pointer hover:ring-2 hover:ring-sky-400/50 hover:scale-[1.03] transition-all active:scale-95 focus:outline-none focus:ring-2 focus:ring-sky-500 text-left {heatClass(cell)}"
                    >
                      <!-- Row 1: Net Profit (primary) -->
                      <div class="font-bold font-mono text-[13px] leading-tight">
                        {formatCurrency(cell.netProfit)}
                      </div>

                      <!-- Divider -->
                      <div class="border-t border-current opacity-10 my-1.5"></div>

                      <!-- Row 2: Trade count + W / L -->
                      <div class="flex items-center justify-between text-[11px] font-sans leading-none opacity-80">
                        <span class="font-semibold">{cell.totalTrades}T</span>
                        <span>
                          <span class="text-emerald-700 font-bold">{cell.wins}W</span>
                          <span class="opacity-50">/</span>
                          <span class="text-rose-600 font-bold">{cell.losses}L</span>
                        </span>
                      </div>

                      <!-- Row 3: Win Rate + Profit Factor -->
                      <div class="flex items-center justify-between text-[11px] font-sans leading-none mt-1 opacity-80">
                        <span>{cell.winRate.toFixed(0)}%</span>
                        <span>PF {cell.profitFactor >= 99 ? '∞' : cell.profitFactor.toFixed(2)}</span>
                      </div>
                    </button>
                  {:else}
                    <div class="w-full rounded-lg border border-dashed border-slate-200 px-2 py-4 bg-slate-50/50 text-slate-300 text-[11px] text-center select-none">
                      —
                    </div>
                  {/if}
                </td>
              {/each}

              <!-- Annual summary cell -->
              <td class="py-1 px-1.5 border-l border-slate-200">
                <button
                  onclick={() => handleAnnualClick(row)}
                  onmouseenter={(e) => handleCellMouseEnter(e, row.annual, `${row.year} (Annual)`)}
                  onmouseleave={handleCellMouseLeave}
                  class="w-full rounded-lg border px-2.5 py-2 cursor-pointer hover:ring-2 hover:ring-sky-400/50 hover:scale-[1.03] transition-all active:scale-95 focus:outline-none focus:ring-2 focus:ring-sky-500 text-left {annualHeatClass(row.annual)}"
                >
                  <!-- Net Profit -->
                  <div class="font-bold font-mono text-[13px] leading-tight">
                    {formatCurrency(row.annual.netProfit)}
                  </div>

                  <div class="border-t border-current opacity-10 my-1.5"></div>

                  <!-- Trade count + W/L -->
                  <div class="flex items-center justify-between text-[11px] font-sans leading-none opacity-80">
                    <span class="font-semibold">{row.annual.totalTrades}T</span>
                    <span>
                      <span class="text-emerald-700 font-bold">{row.annual.wins}W</span>
                      <span class="opacity-50">/</span>
                      <span class="text-rose-600 font-bold">{row.annual.losses}L</span>
                    </span>
                  </div>

                  <!-- Win Rate + PF -->
                  <div class="flex items-center justify-between text-[11px] font-sans leading-none mt-1 opacity-80">
                    <span>{row.annual.winRate.toFixed(0)}%</span>
                    <span>PF {row.annual.profitFactor >= 99 ? '∞' : row.annual.profitFactor.toFixed(2)}</span>
                  </div>
                </button>
              </td>
            </tr>
          {/each}
        </tbody>
      </table>
    </div>

    <!-- Legend -->
    <div class="flex items-center gap-3 mt-1.5 px-0.5">
      <span class="text-[9px] text-slate-400 font-medium uppercase tracking-wider">Legend:</span>
      <div class="flex items-center gap-1.5">
        <div class="w-3 h-3 rounded bg-emerald-200 border border-emerald-300"></div>
        <span class="text-[9px] text-slate-500">High</span>
      </div>
      <div class="flex items-center gap-1.5">
        <div class="w-3 h-3 rounded bg-emerald-50 border border-emerald-200"></div>
        <span class="text-[9px] text-slate-500">Positive</span>
      </div>
      <div class="flex items-center gap-1.5">
        <div class="w-3 h-3 rounded bg-rose-50 border border-rose-200"></div>
        <span class="text-[9px] text-slate-500">Negative</span>
      </div>
      <div class="flex items-center gap-1.5">
        <div class="w-3 h-3 rounded bg-rose-200 border border-rose-300"></div>
        <span class="text-[9px] text-slate-500">High Loss</span>
      </div>
      <div class="flex items-center gap-1.5">
        <div class="w-3 h-3 rounded border-dashed border border-slate-300 bg-slate-50"></div>
        <span class="text-[9px] text-slate-500">No Data</span>
      </div>
      <span class="text-[9px] text-slate-400 ml-1">· Click any cell to view transactions list</span>
    </div>

  {:else if !collapsed && grid.length === 0}
    <div class="text-center py-6 text-slate-400 text-[11px] bg-white/60 rounded-xl border border-dashed border-slate-200">
      No trades available for the current filter.
    </div>
  {/if}

  <!-- Floating Rich Hover Tooltip Card (Instant, Never Clipped) -->
  {#if hoveredCell}
    {@const c = hoveredCell.cell}
    <div 
      class="fixed z-50 pointer-events-none transition-all duration-150 transform -translate-x-1/2 {hoveredCell.alignTop ? '-translate-y-full' : ''}"
      style="left: {hoveredCell.x}px; top: {hoveredCell.y}px;"
    >
      <div class="w-[310px] bg-slate-900/95 backdrop-blur-md text-white border border-sky-400/50 rounded-2xl shadow-2xl shadow-slate-950/70 p-3.5 space-y-2.5">
        <!-- Header -->
        <div class="flex items-center justify-between border-b border-slate-700/80 pb-2">
          <div class="flex items-center gap-2">
            <Calendar class="w-4 h-4 text-sky-400" />
            <span class="font-extrabold text-xs text-sky-100 tracking-wide">{hoveredCell.label}</span>
          </div>
          <span class="px-2 py-0.5 rounded-full text-[10px] font-mono font-bold bg-sky-950/80 text-sky-300 border border-sky-800">
            {c.totalTrades} {c.totalTrades === 1 ? 'trade' : 'trades'}
          </span>
        </div>

        <!-- Net P/L & Profit Factor -->
        <div class="flex items-baseline justify-between">
          <div>
            <span class="text-[10px] text-slate-400 uppercase tracking-wider block font-semibold">Net Profit</span>
            <span class="font-mono text-base font-extrabold {c.netProfit >= 0 ? 'text-emerald-400' : 'text-rose-400'}">
              {formatCurrency(c.netProfit)}
            </span>
          </div>
          <div class="text-right">
            <span class="text-[10px] text-slate-400 uppercase tracking-wider block font-semibold">Profit Factor</span>
            <span class="font-mono text-xs font-bold text-sky-200">
              {c.profitFactor >= 99 ? '∞' : c.profitFactor.toFixed(2)}
            </span>
          </div>
        </div>

        <!-- Visual Win / Loss Bar -->
        <div>
          <div class="flex items-center justify-between text-[10px] font-sans font-semibold mb-1">
            <span class="text-emerald-400">{c.wins} Wins ({c.winRate.toFixed(1)}%)</span>
            <span class="text-rose-400">{c.losses} Losses ({(100 - c.winRate).toFixed(1)}%)</span>
          </div>
          <div class="w-full h-1.5 bg-slate-800 rounded-full overflow-hidden flex">
            <div class="bg-emerald-500 h-full transition-all duration-300" style="width: {c.winRate}%"></div>
            <div class="bg-rose-500 h-full transition-all duration-300" style="width: {100 - c.winRate}%"></div>
          </div>
        </div>

        <!-- Detailed Metrics Grid -->
        <div class="grid grid-cols-2 gap-2 text-[10.5px] bg-slate-800/60 rounded-xl p-2.5 border border-slate-700/60 font-sans">
          <div>
            <span class="text-slate-400 text-[10px] block">Max Drawdown:</span>
            <strong class="font-mono text-rose-400 font-bold">{c.maxDrawdown > 0 ? formatCurrency(-c.maxDrawdown) : '$0.00'}</strong>
          </div>
          <div>
            <span class="text-slate-400 text-[10px] block">Avg Risk-Reward:</span>
            <strong class="font-mono text-amber-300 font-bold">1:{c.avgRR.toFixed(1)}</strong>
          </div>
          <div>
            <span class="text-slate-400 text-[10px] block">Gross Profit:</span>
            <strong class="font-mono text-emerald-400 font-bold">{formatCurrency(c.grossProfit)}</strong>
          </div>
          <div>
            <span class="text-slate-400 text-[10px] block">Gross Loss:</span>
            <strong class="font-mono text-rose-400 font-bold">{formatCurrency(c.grossLoss)}</strong>
          </div>
          <div>
            <span class="text-slate-400 text-[10px] block">Best Trade:</span>
            <strong class="font-mono text-emerald-300">{formatCurrency(c.bestTrade)}</strong>
          </div>
          <div>
            <span class="text-slate-400 text-[10px] block">Worst Trade:</span>
            <strong class="font-mono text-rose-300">{formatCurrency(c.worstTrade)}</strong>
          </div>
          <div>
            <span class="text-slate-400 text-[10px] block">Win Streak:</span>
            <strong class="font-mono text-emerald-400">{c.maxConsecutiveWins}W</strong>
          </div>
          <div>
            <span class="text-slate-400 text-[10px] block">Loss Streak:</span>
            <strong class="font-mono text-rose-400">{c.maxConsecutiveLosses}L</strong>
          </div>
        </div>

        <!-- Footer Hint -->
        <div class="flex items-center gap-1.5 text-[9.5px] text-sky-300/80 font-medium pt-0.5">
          <MousePointerClick class="w-3 h-3 text-sky-400" />
          <span>Click cell to open detailed transactions list modal</span>
        </div>
      </div>
    </div>
  {/if}
</section>
