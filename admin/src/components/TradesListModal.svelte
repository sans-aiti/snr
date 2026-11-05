<script lang="ts">
  import { 
    X, 
    TrendingUp, 
    AlertTriangle, 
    Zap, 
    ShieldAlert, 
    Search, 
    Download, 
    ArrowDown, 
    ArrowUp, 
    ArrowUpDown, 
    ArrowLeft,
    Layers,
    ChevronLeft,
    ChevronRight,
    ChevronsLeft,
    ChevronsRight
  } from 'lucide-svelte';
  import type { TradeRecord } from '../types/trade';
  import { formatCurrency, calculateStreaks, exportTradesToCsv, DEFAULT_INSTRUMENT, fastChronologicalSort } from '../data/sampleBacktest';

  interface Props {
    trades: TradeRecord[];
    title: string;
    isOpen: boolean;
    parentModalTitle?: string;
    onClose: () => void;
    onSelectTrade?: (trade: TradeRecord) => void;
    onOpenEquityModal?: (tab: 'EQUITY' | 'UNDERWATER', trades: TradeRecord[], title: string) => void;
    onOpenStreakModal?: (type: 'WIN' | 'LOSS', trades: TradeRecord[], title: string) => void;
  }

  let { 
    trades, 
    title, 
    isOpen, 
    parentModalTitle,
    onClose, 
    onSelectTrade, 
    onOpenEquityModal, 
    onOpenStreakModal 
  }: Props = $props();

  // Local filter states
  let searchQuery = $state('');
  let selectedType = $state('ALL');
  let selectedOrderMode = $state('ALL');
  let selectedStatus = $state('ALL');

  // Sorting state
  let sortBy = $state('openTime');
  let sortDesc = $state(true);

  // Column definitions matching TradeTable Level 3
  const TRADE_COLUMNS = [
    { key: 'ticket', label: 'Ticket', align: 'left', px: 'px-3.5' },
    { key: 'symbol', label: 'Symbol', align: 'left', px: 'px-3' },
    { key: 'type', label: 'Type', align: 'center', px: 'px-3' },
    { key: 'orderMode', label: 'Order Mode', align: 'left', px: 'px-3' },
    { key: 'openTime', label: 'Open Time', align: 'left', px: 'px-3' },
    { key: 'closeTime', label: 'Close Time', align: 'left', px: 'px-3' },
    { key: 'duration', label: 'Duration', align: 'left', px: 'px-3' },
    { key: 'openPrice', label: 'Open Price', align: 'right', px: 'px-3' },
    { key: 'closePrice', label: 'Close Price', align: 'right', px: 'px-3' },
    { key: 'sl', label: 'SL', align: 'center', px: 'px-3' },
    { key: 'tp', label: 'TP', align: 'center', px: 'px-3' },
    { key: 'mae', label: 'MAE', align: 'right', px: 'px-3' },
    { key: 'mfe', label: 'MFE', align: 'right', px: 'px-3' },
    { key: 'rr', label: 'Risk-Reward Ratio', align: 'center', px: 'px-3' },
    { key: 'commission', label: 'Commission', align: 'right', px: 'px-3' },
    { key: 'swap', label: 'Swap', align: 'right', px: 'px-3' },
    { key: 'profit', label: 'Profit', align: 'right', px: 'px-4' },
    { key: 'status', label: 'Status', align: 'center', px: 'px-3' },
    { key: 'exitReason', label: 'Exit Reason', align: 'left', px: 'px-3' },
    { key: 'notes', label: 'Notes', align: 'left', px: 'px-3' },
  ] as const;

  // Filtered & sorted trades
  const filteredTrades = $derived.by<TradeRecord[]>(() => {
    let list = trades;

    if (searchQuery.trim()) {
      const q = searchQuery.toLowerCase().trim();
      list = list.filter(
        (t) =>
          t.ticket.toLowerCase().includes(q) ||
          t.symbol.toLowerCase().includes(q) ||
          t.orderMode.toLowerCase().includes(q) ||
          t.openTime.toLowerCase().includes(q) ||
          t.closeTime.toLowerCase().includes(q) ||
          t.duration.toLowerCase().includes(q) ||
          t.exitReason.toLowerCase().includes(q) ||
          (t.notes && t.notes.toLowerCase().includes(q))
      );
    }

    if (selectedType !== 'ALL') {
      list = list.filter((t) => t.type === selectedType);
    }

    if (selectedOrderMode !== 'ALL') {
      list = list.filter((t) => t.orderMode === selectedOrderMode);
    }

    if (selectedStatus !== 'ALL') {
      list = list.filter((t) => t.status === selectedStatus);
    }

    // Sort list
    const copy = [...list];
    copy.sort((a, b) => {
      let valA: any = (a as any)[sortBy];
      let valB: any = (b as any)[sortBy];

      if (sortBy === 'ticket') {
        valA = parseInt(String(a.ticket).replace(/\D/g, ''), 10) || 0;
        valB = parseInt(String(b.ticket).replace(/\D/g, ''), 10) || 0;
      }

      if (typeof valA === 'number' && typeof valB === 'number') {
        return sortDesc ? valB - valA : valA - valB;
      }

      const strA = String(valA ?? '').toLowerCase();
      const strB = String(valB ?? '').toLowerCase();
      if (strA < strB) return sortDesc ? 1 : -1;
      if (strA > strB) return sortDesc ? -1 : 1;
      return 0;
    });

    return copy;
  });

  // Pagination states
  let currentPage = $state(1);
  let pageSize = $state(25);

  function resetPagination() {
    currentPage = 1;
  }

  // Reset pagination when search query or filter changes or trades changes
  $effect(() => {
    searchQuery;
    selectedType;
    selectedOrderMode;
    selectedStatus;
    sortBy;
    sortDesc;
    trades;
    currentPage = 1;
  });

  const totalTradesCount = $derived(filteredTrades.length);
  const totalPages = $derived(Math.max(1, Math.ceil(totalTradesCount / pageSize)));

  $effect(() => {
    if (currentPage > totalPages) {
      currentPage = totalPages;
    }
  });

  const paginatedTrades = $derived.by(() => {
    const start = (currentPage - 1) * pageSize;
    return filteredTrades.slice(start, start + pageSize);
  });

  const startIndex = $derived(totalTradesCount === 0 ? 0 : (currentPage - 1) * pageSize + 1);
  const endIndex = $derived(Math.min(currentPage * pageSize, totalTradesCount));

  function goToPage(p: number) {
    currentPage = Math.max(1, Math.min(p, totalPages));
  }

  // Summary stats calculated for the filtered trades
  const summaryStats = $derived.by(() => {
    let grossProfit = 0;
    let grossLoss = 0;
    let netProfit = 0;
    let commission = 0;
    let swap = 0;
    let wins = 0;
    let losses = 0;

    // Peak-to-trough drawdown (using fast chronological sort)
    const chronTrades = fastChronologicalSort(filteredTrades);
    let peak = 0;
    let cum = 0;
    let maxDD = 0;

    for (const t of chronTrades) {
      if (t.profit > 0) grossProfit += t.profit;
      else if (t.profit < 0) grossLoss += t.profit;

      netProfit += t.netProfit;
      commission += t.commission;
      swap += t.swap;

      if (t.status === 'WIN') wins++;
      else losses++;

      cum += t.netProfit;
      if (cum > peak) peak = cum;
      const dd = peak - cum;
      if (dd > maxDD) maxDD = dd;
    }

    const total = filteredTrades.length;
    const winRate = total > 0 ? (wins / total) * 100 : 0;
    const absLoss = Math.abs(grossLoss);
    const profitFactor = absLoss > 0 ? grossProfit / absLoss : (grossProfit > 0 ? 99.99 : 0);
    const streaks = calculateStreaks(chronTrades);

    return {
      total,
      wins,
      losses,
      winRate,
      grossProfit,
      grossLoss,
      netProfit,
      commission,
      swap,
      profitFactor,
      maxDrawdown: maxDD,
      maxConsecutiveWins: streaks.maxConsecutiveWins,
      maxConsecutiveWinProfit: streaks.maxConsecutiveWinProfit,
      maxConsecutiveLosses: streaks.maxConsecutiveLosses,
      maxConsecutiveLossDrawdown: streaks.maxConsecutiveLossDrawdown
    };
  });

  const isFilterActive = $derived(
    searchQuery.trim() !== '' || selectedType !== 'ALL' || selectedOrderMode !== 'ALL' || selectedStatus !== 'ALL'
  );

  function resetFilters() {
    searchQuery = '';
    selectedType = 'ALL';
    selectedOrderMode = 'ALL';
    selectedStatus = 'ALL';
  }

  function handleSortChange(colKey: string) {
    if (sortBy === colKey) {
      sortDesc = !sortDesc;
    } else {
      sortBy = colKey;
      sortDesc = true;
    }
  }

  function handleExportCsv() {
    const slug = title.toLowerCase().replace(/[^a-z0-9]+/g, '_');
    const filename = `backtest_${DEFAULT_INSTRUMENT}_trades_${slug}_${new Date().toISOString().slice(0, 10)}.csv`;
    exportTradesToCsv(filteredTrades, filename);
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
    class="fixed inset-0 z-50 bg-slate-900/60 backdrop-blur-xs flex items-center justify-center p-2 sm:p-4 transition-all"
    onclick={onClose}
    role="presentation"
  >
    <!-- Modal Dialog Window -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="w-full max-w-[96vw] xl:max-w-7xl bg-white border border-sky-300 rounded-2xl shadow-2xl shadow-sky-950/25 overflow-hidden flex flex-col max-h-[95vh]"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header Toolbar -->
      <div class="px-5 py-3 bg-gradient-to-r from-sky-100 via-sky-50 to-blue-50 border-b border-sky-200 flex flex-wrap items-center justify-between gap-3 flex-none">
        <div class="flex items-center gap-3">
          <div class="p-2.5 rounded-xl bg-sky-100 text-sky-700 border border-sky-300 shadow-2xs">
            <Layers class="w-5 h-5" />
          </div>
          <div>
            <div class="flex items-center gap-2">
              <h2 class="text-base font-extrabold text-sky-950 tracking-tight">
                Transactions Detail List
              </h2>
              <span class="px-2.5 py-0.5 rounded-full text-[11px] font-extrabold bg-sky-600 text-white shadow-2xs font-mono">
                {title}
              </span>
              <span class="px-2 py-0.5 rounded text-[10.5px] font-mono font-bold bg-sky-100 text-sky-800 border border-sky-200">
                {#if isFilterActive}
                  {filteredTrades.length} of {trades.length} trades
                {:else}
                  {trades.length} trades
                {/if}
              </span>
            </div>
            <p class="text-xs text-slate-600 mt-0.5">
              Complete transaction log with TP, SL, MAE, MFE, and execution diagnostics for {title}
            </p>
          </div>
        </div>

        <!-- Quick Action Metric Badges & Export -->
        <div class="flex flex-wrap items-center gap-2">
          <!-- PnL button (opens Equity Growth modal) -->
          <button
            type="button"
            onclick={(e) => {
              e.stopPropagation();
              onOpenEquityModal?.('EQUITY', filteredTrades, title);
            }}
            class="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-bold {summaryStats.netProfit >= 0 ? 'bg-emerald-50 hover:bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-300'} cursor-pointer transition-colors shadow-2xs"
            title="Click to view Cumulative Equity Growth for {title}"
          >
            <TrendingUp class="w-3.5 h-3.5 {summaryStats.netProfit >= 0 ? 'text-emerald-600' : 'text-rose-600'}" />
            <span>Net: {formatCurrency(summaryStats.netProfit)}</span>
          </button>

          <!-- Max Drawdown button (opens Underwater Drawdown modal) -->
          <button
            type="button"
            onclick={(e) => {
              e.stopPropagation();
              onOpenEquityModal?.('UNDERWATER', filteredTrades, title);
            }}
            class="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-lg text-xs font-bold bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-300 cursor-pointer transition-colors shadow-2xs"
            title="Click to view Underwater Drawdown Profile for {title}"
          >
            <AlertTriangle class="w-3.5 h-3.5 text-rose-600" />
            <span>Max Drawdown: {summaryStats.maxDrawdown > 0 ? formatCurrency(-summaryStats.maxDrawdown) : '$0.00'}</span>
          </button>

          <!-- Win Streak -->
          <button
            type="button"
            onclick={(e) => {
              e.stopPropagation();
              onOpenStreakModal?.('WIN', filteredTrades, title);
            }}
            class="inline-flex items-center gap-1 px-2 py-1 rounded-lg text-xs font-bold bg-emerald-50 hover:bg-emerald-100 text-emerald-800 border border-emerald-300 cursor-pointer transition-colors shadow-2xs"
            title="Click to view full winning streak breakdown for {title}"
          >
            <Zap class="w-3.5 h-3.5 text-emerald-600" />
            <span>{summaryStats.maxConsecutiveWins}W</span>
          </button>

          <!-- Loss Streak -->
          <button
            type="button"
            onclick={(e) => {
              e.stopPropagation();
              onOpenStreakModal?.('LOSS', filteredTrades, title);
            }}
            class="inline-flex items-center gap-1 px-2 py-1 rounded-lg text-xs font-bold bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-300 cursor-pointer transition-colors shadow-2xs"
            title="Click to view full losing streak breakdown for {title}"
          >
            <ShieldAlert class="w-3.5 h-3.5 text-rose-600" />
            <span>{summaryStats.maxConsecutiveLosses}L</span>
          </button>

          <!-- Export CSV -->
          <button
            type="button"
            onclick={(e) => {
              e.stopPropagation();
              handleExportCsv();
            }}
            class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-white hover:bg-sky-50 border border-sky-300 text-sky-800 text-xs font-bold shadow-2xs hover:border-sky-400 transition-colors cursor-pointer"
            title="Export filtered transactions to CSV"
          >
            <Download class="w-3.5 h-3.5 text-sky-600" />
            <span>CSV</span>
          </button>

          <!-- Back to Parent Modal (if opened from Annual Distribution or other modal) -->
          {#if parentModalTitle}
            <button 
              type="button"
              onclick={(e) => {
                e.stopPropagation();
                onClose();
              }}
              class="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-sky-600 hover:bg-sky-700 text-white text-xs font-bold transition-all cursor-pointer shadow-xs ml-1"
              title="Return to {parentModalTitle}"
            >
              <ArrowLeft class="w-3.5 h-3.5" />
              <span>Back to {parentModalTitle}</span>
            </button>
          {/if}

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

      <!-- Local Filter Toolbar -->
      <div class="px-5 py-2.5 bg-slate-50/80 border-b border-sky-100 flex flex-wrap items-center justify-between gap-3 text-xs flex-none">
        <div class="flex flex-wrap items-center gap-2">
          <!-- Search input -->
          <div class="relative w-64">
            <Search class="w-3.5 h-3.5 text-slate-400 absolute left-2.5 top-1/2 -translate-y-1/2 pointer-events-none" />
            <input
              type="text"
              placeholder="Search ticket, order, exit, notes..."
              bind:value={searchQuery}
              class="w-full pl-8 pr-7 py-1 bg-white border border-slate-200 rounded-lg text-xs placeholder:text-slate-400 focus:outline-none focus:border-sky-400 focus:ring-1 focus:ring-sky-400 transition-all font-sans"
            />
            {#if searchQuery}
              <button
                onclick={() => searchQuery = ''}
                class="absolute right-2 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600 cursor-pointer"
              >
                <X class="w-3.5 h-3.5" />
              </button>
            {/if}
          </div>

          <!-- Type filter -->
          <div class="flex items-center gap-1 bg-white p-0.5 rounded-lg border border-slate-200 text-xs">
            <span class="text-[10px] font-bold text-slate-400 pl-1.5 pr-0.5">Type:</span>
            <button
              onclick={() => selectedType = 'ALL'}
              class="px-2 py-0.5 rounded text-[11px] font-semibold transition-all {selectedType === 'ALL' ? 'bg-sky-500 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
            >
              All
            </button>
            <button
              onclick={() => selectedType = 'BUY'}
              class="px-2 py-0.5 rounded text-[11px] font-semibold transition-all {selectedType === 'BUY' ? 'bg-sky-600 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
            >
              BUY
            </button>
            <button
              onclick={() => selectedType = 'SELL'}
              class="px-2 py-0.5 rounded text-[11px] font-semibold transition-all {selectedType === 'SELL' ? 'bg-sky-600 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
            >
              SELL
            </button>
          </div>

          <!-- Status filter -->
          <div class="flex items-center gap-1 bg-white p-0.5 rounded-lg border border-slate-200 text-xs">
            <span class="text-[10px] font-bold text-slate-400 pl-1.5 pr-0.5">Status:</span>
            <button
              onclick={() => selectedStatus = 'ALL'}
              class="px-2 py-0.5 rounded text-[11px] font-semibold transition-all {selectedStatus === 'ALL' ? 'bg-sky-500 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
            >
              All
            </button>
            <button
              onclick={() => selectedStatus = 'WIN'}
              class="px-2 py-0.5 rounded text-[11px] font-semibold transition-all {selectedStatus === 'WIN' ? 'bg-emerald-600 text-white font-bold' : 'text-slate-600 hover:text-emerald-700'}"
            >
              WIN
            </button>
            <button
              onclick={() => selectedStatus = 'LOSS'}
              class="px-2 py-0.5 rounded text-[11px] font-semibold transition-all {selectedStatus === 'LOSS' ? 'bg-rose-600 text-white font-bold' : 'text-slate-600 hover:text-rose-700'}"
            >
              LOSS
            </button>
          </div>

          <!-- Reset button -->
          {#if isFilterActive}
            <button
              onclick={resetFilters}
              class="flex items-center gap-1 px-2 py-1 rounded-md text-xs font-semibold text-rose-600 hover:bg-rose-50 border border-rose-200 transition-colors cursor-pointer"
            >
              <X class="w-3 h-3" />
              <span>Reset Filters</span>
            </button>
          {/if}
        </div>

        <div class="text-[11px] font-sans text-slate-500 flex items-center gap-3">
          <span>Win Rate: <strong class="text-slate-800 font-mono">{summaryStats.winRate.toFixed(1)}%</strong> ({summaryStats.wins}W / {summaryStats.losses}L)</span>
          <span>PF: <strong class="text-slate-800 font-mono">{summaryStats.profitFactor >= 99 ? '∞' : summaryStats.profitFactor.toFixed(2)}</strong></span>
        </div>
      </div>

      <!-- Main Transaction Table Container -->
      <div class="flex-1 min-h-0 overflow-auto table-scrollbar bg-white">
        <table class="w-full text-left border-collapse text-xs">
          <thead class="sticky top-0 z-20 bg-sky-100/95 backdrop-blur-xs text-sky-950 font-bold text-[11px] border-b border-sky-200 shadow-2xs">
            <tr>
              <th class="py-2.5 px-3 whitespace-nowrap text-center text-slate-400 font-semibold w-10">
                #
              </th>
              {#each TRADE_COLUMNS as col}
                <th class="py-2.5 {col.px} whitespace-nowrap {col.align === 'center' ? 'text-center' : col.align === 'right' ? 'text-right' : ''}">
                  <button 
                    onclick={() => handleSortChange(col.key)}
                    class="inline-flex items-center gap-1 hover:text-sky-700 transition-colors font-bold cursor-pointer {col.align === 'center' ? 'justify-center mx-auto' : col.align === 'right' ? 'ml-auto' : ''}"
                  >
                    <span>{col.label}</span>
                    {#if sortBy === col.key}
                      {#if sortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                    {:else}
                      <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                    {/if}
                  </button>
                </th>
              {/each}
              <th class="py-2.5 px-3 whitespace-nowrap text-center font-bold text-sky-950">
                Action
              </th>
            </tr>
          </thead>
          <tbody class="divide-y divide-sky-100 font-mono text-slate-700">
            {#if filteredTrades.length === 0}
              <tr>
                <td colspan={TRADE_COLUMNS.length + 2} class="py-12 text-center text-slate-500 font-sans text-xs">
                  No trades match the current filter.
                  {#if isFilterActive}
                    <button onclick={resetFilters} class="text-sky-600 hover:underline font-bold ml-1 cursor-pointer">
                      Reset filters
                    </button>
                  {/if}
                </td>
              </tr>
            {:else}
              {#each paginatedTrades as trade, idx (trade.id ?? trade.ticket + idx)}
                {@const rowNumber = (currentPage - 1) * pageSize + idx + 1}
                <!-- svelte-ignore a11y_click_events_have_key_events -->
                <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
                <tr 
                  onclick={() => onSelectTrade?.(trade)}
                  class="hover:bg-sky-50 transition-colors group cursor-pointer border-l-4 bg-white {trade.status === 'WIN' ? 'border-l-emerald-500' : 'border-l-rose-500'}"
                >
                  <!-- Row Number -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-center text-slate-400 text-[10.5px]">
                    {rowNumber}
                  </td>

                  <!-- Ticket -->
                  <td class="py-2.5 px-3.5 whitespace-nowrap text-sky-800 font-bold group-hover:text-sky-950">
                    {trade.ticket}
                  </td>

                  <!-- Symbol & Timeframe -->
                  <td class="py-2.5 px-3 whitespace-nowrap font-sans font-bold text-slate-900 flex items-center gap-1.5">
                    <span class="w-2 h-2 rounded-full bg-amber-500 shadow-2xs"></span>
                    <span>{trade.symbol}</span>
                    <span class="px-1.5 py-0.5 rounded text-[10px] font-extrabold bg-sky-100 text-sky-800 border border-sky-200 uppercase tracking-wider font-mono">
                      {trade.timeframe || 'm15'}
                    </span>
                  </td>

                  <!-- Type -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-center font-sans">
                    {#if trade.type === 'BUY'}
                      <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-extrabold bg-emerald-100 text-emerald-800 border border-emerald-300">
                        BUY
                      </span>
                    {:else}
                      <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-extrabold bg-rose-100 text-rose-800 border border-rose-300">
                        SELL
                      </span>
                    {/if}
                  </td>

                  <!-- Order Mode -->
                  <td class="py-2.5 px-3 whitespace-nowrap font-sans">
                    {#if trade.orderMode === 'Buy Limit'}
                      <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-emerald-50 text-emerald-800 border border-emerald-200">
                        Buy Limit
                      </span>
                    {:else if trade.orderMode === 'Buy Stop'}
                      <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-sky-100 text-sky-800 border border-sky-300">
                        Buy Stop
                      </span>
                    {:else if trade.orderMode === 'Sell Limit'}
                      <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-amber-50 text-amber-800 border border-amber-200">
                        Sell Limit
                      </span>
                    {:else}
                      <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-purple-50 text-purple-800 border border-purple-200">
                        Sell Stop
                      </span>
                    {/if}
                  </td>

                  <!-- Open Time -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-slate-600 text-[11px]">
                    {trade.openTime}
                  </td>

                  <!-- Close Time -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-slate-600 text-[11px]">
                    {trade.closeTime}
                  </td>

                  <!-- Duration -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-slate-600 text-[11px] font-sans">
                    <span class="px-1.5 py-0.5 rounded bg-sky-50 text-sky-800 border border-sky-200 font-semibold font-mono">
                      {trade.duration}
                    </span>
                  </td>

                  <!-- Open Price -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-right text-slate-800 font-medium">
                    {trade.openPrice.toLocaleString(undefined, { minimumFractionDigits: 2 })}
                  </td>

                  <!-- Close Price -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-right font-semibold {trade.status === 'WIN' ? 'text-emerald-700' : 'text-rose-700'}">
                    {trade.closePrice.toLocaleString(undefined, { minimumFractionDigits: 2 })}
                  </td>

                  <!-- S/L -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-center text-rose-600 font-medium">
                    {trade.sl > 0 ? trade.sl.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                  </td>

                  <!-- T/P -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-center text-emerald-700 font-medium">
                    {trade.tp > 0 ? trade.tp.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                  </td>

                  <!-- MAE (Maximum Adverse Excursion Price) -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-right text-rose-600 font-mono font-medium" title="Maximum Adverse Excursion: {trade.mae.toLocaleString(undefined, { minimumFractionDigits: 2 })}">
                    {trade.mae > 0 ? trade.mae.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                  </td>

                  <!-- MFE (Maximum Favorable Excursion Price) -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-right text-emerald-700 font-mono font-medium" title="Maximum Favorable Excursion: {trade.mfe.toLocaleString(undefined, { minimumFractionDigits: 2 })}">
                    {trade.mfe > 0 ? trade.mfe.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                  </td>

                  <!-- Risk-Reward Ratio -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-center font-mono">
                    <span class="px-1.5 py-0.5 rounded text-[11px] font-bold bg-amber-50 text-amber-900 border border-amber-200">
                      {trade.rrRatio}
                    </span>
                  </td>

                  <!-- Commission -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-right text-slate-600">
                    {formatCurrency(trade.commission)}
                  </td>

                  <!-- Swap -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-right text-slate-600">
                    {formatCurrency(trade.swap)}
                  </td>

                  <!-- Profit ($) -->
                  <td class="py-2.5 px-4 whitespace-nowrap text-right">
                    <div class="flex flex-col items-end">
                      <span class="font-bold text-[12.5px] {trade.profit > 0 ? 'text-emerald-600' : 'text-rose-600'}">
                        {formatCurrency(trade.profit)}
                      </span>
                      <span class="text-[10px] text-slate-400 font-sans">
                        Net: {formatCurrency(trade.netProfit)}
                      </span>
                    </div>
                  </td>

                  <!-- Status Badge -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-center font-sans">
                    {#if trade.status === 'WIN'}
                      <span class="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-emerald-100 text-emerald-800 border border-emerald-300">
                        WIN
                      </span>
                    {:else}
                      <span class="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-rose-100 text-rose-800 border border-rose-300">
                        LOSS
                      </span>
                    {/if}
                  </td>

                  <!-- Exit Reason -->
                  <td class="py-2.5 px-3 whitespace-nowrap font-sans">
                    <span class="px-2 py-0.5 rounded text-[10.5px] font-semibold {trade.exitReason === 'TP Hit' ? 'bg-emerald-50 text-emerald-800 border border-emerald-200' : trade.exitReason === 'SL Hit' ? 'bg-rose-50 text-rose-800 border border-rose-200' : trade.exitReason === 'Trailing Stop' ? 'bg-sky-50 text-sky-800 border border-sky-200' : 'bg-slate-100 text-slate-700 border border-slate-200'}">
                      {trade.exitReason || '-'}
                    </span>
                  </td>

                  <!-- Notes -->
                  <td class="py-2.5 px-3 whitespace-nowrap font-sans text-slate-600 max-w-[200px] truncate" title={trade.notes}>
                    {trade.notes || '-'}
                  </td>

                  <!-- Action / Details Button -->
                  <td class="py-2.5 px-3 whitespace-nowrap text-center font-sans">
                    <button
                      onclick={(e) => { e.stopPropagation(); onSelectTrade?.(trade); }}
                      class="px-2.5 py-1 rounded bg-sky-50 hover:bg-sky-100 border border-sky-300 text-sky-800 text-[11px] font-bold transition-all group-hover:border-sky-400 shadow-2xs cursor-pointer"
                    >
                      Details
                    </button>
                  </td>
                </tr>
              {/each}
            {/if}
          </tbody>
        </table>
      </div>

      <!-- Pagination Toolbar -->
      {#if totalTradesCount > 0}
        <div class="px-5 py-2 bg-gradient-to-r from-sky-50 via-sky-100/40 to-white border-t border-sky-200 flex flex-wrap items-center justify-between gap-3 text-xs flex-none">
          <div class="flex items-center gap-2 text-slate-600 font-medium">
            <span>
              Showing <strong class="text-sky-950 font-mono font-bold">{startIndex.toLocaleString()}</strong> – <strong class="text-sky-950 font-mono font-bold">{endIndex.toLocaleString()}</strong> of <strong class="text-sky-950 font-mono font-bold">{totalTradesCount.toLocaleString()}</strong> transactions
            </span>
            <div class="h-3.5 w-px bg-sky-200 mx-1"></div>
            <div class="flex items-center gap-1.5">
              <span class="text-[11px] text-slate-500">Rows per page:</span>
              <select 
                bind:value={pageSize}
                onchange={() => resetPagination()}
                class="px-2 py-0.5 rounded border border-sky-300 bg-white text-sky-950 text-xs font-mono font-bold focus:outline-none focus:ring-1 focus:ring-sky-500 cursor-pointer shadow-2xs"
              >
                <option value={25}>25</option>
                <option value={50}>50</option>
                <option value={100}>100</option>
                <option value={200}>200</option>
              </select>
            </div>
          </div>

          <div class="flex items-center gap-1 font-sans">
            <button
              type="button"
              onclick={() => goToPage(1)}
              disabled={currentPage === 1}
              title="First Page"
              class="p-1.5 rounded-lg border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
            >
              <ChevronsLeft class="w-3.5 h-3.5" />
            </button>
            <button
              type="button"
              onclick={() => goToPage(currentPage - 1)}
              disabled={currentPage === 1}
              title="Previous Page"
              class="p-1.5 rounded-lg border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
            >
              <ChevronLeft class="w-3.5 h-3.5" />
            </button>

            <div class="px-3 py-1 rounded-lg bg-white border border-sky-300 font-mono text-xs font-bold text-sky-950 shadow-2xs">
              Page <span class="text-sky-700">{currentPage}</span> of {totalPages}
            </div>

            <button
              type="button"
              onclick={() => goToPage(currentPage + 1)}
              disabled={currentPage === totalPages}
              title="Next Page"
              class="p-1.5 rounded-lg border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
            >
              <ChevronRight class="w-3.5 h-3.5" />
            </button>
            <button
              type="button"
              onclick={() => goToPage(totalPages)}
              disabled={currentPage === totalPages}
              title="Last Page"
              class="p-1.5 rounded-lg border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
            >
              <ChevronsRight class="w-3.5 h-3.5" />
            </button>
          </div>
        </div>
      {/if}

      <!-- Modal Footer Summary -->
      <div class="px-5 py-3 bg-slate-50 border-t border-sky-200 flex flex-wrap items-center justify-between gap-3 text-xs flex-none">
        <div class="flex flex-wrap items-center gap-4 text-slate-600 font-sans">
          <div>
            <span class="text-slate-400">Total Filtered:</span>
            <strong class="text-slate-800 font-mono ml-1">{totalTradesCount.toLocaleString()} trades</strong>
          </div>
          <div>
            <span class="text-slate-400">Gross Profit:</span>
            <strong class="text-emerald-700 font-mono ml-1">{formatCurrency(summaryStats.grossProfit)}</strong>
          </div>
          <div>
            <span class="text-slate-400">Gross Loss:</span>
            <strong class="text-rose-600 font-mono ml-1">{formatCurrency(summaryStats.grossLoss)}</strong>
          </div>
          <div>
            <span class="text-slate-400">Commission & Swap:</span>
            <strong class="text-slate-700 font-mono ml-1">{formatCurrency(summaryStats.commission + summaryStats.swap)}</strong>
          </div>
          <div>
            <span class="text-slate-400">Net Profit:</span>
            <strong class="font-mono text-sm ml-1 {summaryStats.netProfit >= 0 ? 'text-emerald-600' : 'text-rose-600'}">
              {formatCurrency(summaryStats.netProfit)}
            </strong>
          </div>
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
