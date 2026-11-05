<script lang="ts">
  import { 
    X, 
    Zap, 
    ShieldAlert, 
    Download, 
    ChevronDown, 
    Calendar, 
    TrendingUp, 
    TrendingDown, 
    Layers, 
    Activity, 
    RotateCcw,
    ExternalLink,
    ArrowLeft,
    ChevronLeft,
    ChevronRight,
    ChevronsLeft,
    ChevronsRight
  } from 'lucide-svelte';
  import type { TradeRecord, StreakAnalysisReport, MonthlyStreakAnalysisReport } from '../types/trade';
  import { 
    formatCurrency, 
    analyzeStreakDistribution, 
    exportStreakReportToCsv,
    analyzeMonthlyStreakDistribution,
    exportMonthlyStreakReportToCsv
  } from '../data/sampleBacktest';

  interface Props {
    trades: TradeRecord[];
    initialType: 'WIN' | 'LOSS' | null;
    initialMode?: 'TRADES' | 'MONTHLY';
    scopeTitle?: string;
    isOpen?: boolean;
    parentModalTitle?: string;
    onClose: () => void;
    onOpenTradesModal?: (trades: TradeRecord[], title: string) => void;
  }

  let { 
    trades, 
    initialType, 
    initialMode = 'TRADES', 
    scopeTitle = 'Entire Backtest', 
    isOpen,
    parentModalTitle,
    onClose,
    onOpenTradesModal
  }: Props = $props();

  const isModalVisible = $derived(isOpen !== undefined ? (isOpen && initialType !== null) : initialType !== null);

  let mode = $state<'TRADES' | 'MONTHLY'>('TRADES');
  let activeType = $state<'WIN' | 'LOSS'>('WIN');
  let selectedLengthFilter = $state<number | null>(null);
  let expandedRunId = $state<string | null>(null);
  let currentPage = $state(1);
  let pageSize = $state(25);

  function resetPagination() {
    currentPage = 1;
    expandedRunId = null;
  }

  function setMode(newMode: 'TRADES' | 'MONTHLY') {
    mode = newMode;
    selectedLengthFilter = null;
    resetPagination();
  }

  function setActiveType(newType: 'WIN' | 'LOSS') {
    activeType = newType;
    selectedLengthFilter = null;
    resetPagination();
  }

  function setLengthFilter(len: number | null) {
    selectedLengthFilter = len;
    resetPagination();
  }

  // Sync activeType when initialType changes
  $effect(() => {
    if (initialType) {
      activeType = initialType;
      selectedLengthFilter = null;
      resetPagination();
    }
  });

  // Sync mode when initialMode changes
  $effect(() => {
    if (initialMode) {
      mode = initialMode;
      selectedLengthFilter = null;
      resetPagination();
    }
  });

  function handleKeydown(event: KeyboardEvent) {
    if (!isModalVisible) return;
    if (event.key === 'Escape') {
      onClose();
    }
  }

  const fallbackTradeReport: StreakAnalysisReport = {
    type: 'WIN',
    totalRuns: 0,
    maxStreak: 0,
    maxStreakPnL: 0,
    avgStreakLength: 0,
    mostFrequentLength: 0,
    mostFrequentCount: 0,
    totalPnL: 0,
    distribution: [],
    runs: [],
  };

  const fallbackMonthlyReport: MonthlyStreakAnalysisReport = {
    type: 'WIN',
    totalRuns: 0,
    maxStreak: 0,
    maxStreakPnL: 0,
    avgStreakLength: 0,
    mostFrequentLength: 0,
    mostFrequentCount: 0,
    totalPnL: 0,
    distribution: [],
    runs: [],
    monthlyBreakdown: [],
  };

  // Derived analysis reports: only compute active mode when modal is visible
  const tradeReport = $derived.by<StreakAnalysisReport>(() => {
    if (!isModalVisible || mode !== 'TRADES') {
      return { ...fallbackTradeReport, type: activeType };
    }
    return analyzeStreakDistribution(trades, activeType);
  });

  const monthlyReport = $derived.by<MonthlyStreakAnalysisReport>(() => {
    if (!isModalVisible || mode !== 'MONTHLY') {
      return { ...fallbackMonthlyReport, type: activeType };
    }
    return analyzeMonthlyStreakDistribution(trades, activeType);
  });

  // Hoisted max occurrences for fast distribution bar rendering
  const maxTradeOccurrences = $derived(
    tradeReport.distribution.length > 0
      ? Math.max(...tradeReport.distribution.map((d) => d.occurrences))
      : 1
  );

  const maxMonthlyOccurrences = $derived(
    monthlyReport.distribution.length > 0
      ? Math.max(...monthlyReport.distribution.map((d) => d.occurrences))
      : 1
  );

  const filteredTradeRuns = $derived.by(() => {
    if (selectedLengthFilter === null) {
      return tradeReport.runs;
    }
    return tradeReport.runs.filter((r) => r.length === selectedLengthFilter);
  });

  const filteredMonthlyRuns = $derived.by(() => {
    if (selectedLengthFilter === null) {
      return monthlyReport.runs;
    }
    return monthlyReport.runs.filter((r) => r.length === selectedLengthFilter);
  });

  const currentRunsCount = $derived(mode === 'TRADES' ? filteredTradeRuns.length : filteredMonthlyRuns.length);
  const totalPages = $derived(Math.max(1, Math.ceil(currentRunsCount / pageSize)));

  $effect(() => {
    if (currentPage > totalPages) {
      currentPage = totalPages;
    }
  });

  const paginatedTradeRuns = $derived.by(() => {
    const start = (currentPage - 1) * pageSize;
    return filteredTradeRuns.slice(start, start + pageSize);
  });

  const paginatedMonthlyRuns = $derived.by(() => {
    const start = (currentPage - 1) * pageSize;
    return filteredMonthlyRuns.slice(start, start + pageSize);
  });

  const startIndex = $derived(currentRunsCount === 0 ? 0 : (currentPage - 1) * pageSize + 1);
  const endIndex = $derived(Math.min(currentPage * pageSize, currentRunsCount));

  function goToPage(p: number) {
    currentPage = Math.max(1, Math.min(p, totalPages));
    expandedRunId = null;
  }

  function toggleExpandRun(runId: string) {
    expandedRunId = expandedRunId === runId ? null : runId;
  }

  function handleExport() {
    const isWin = activeType === 'WIN';
    const dateStr = new Date().toISOString().slice(0, 10);
    const scopeSlug = scopeTitle ? scopeTitle.toLowerCase().replace(/[^a-z0-9]+/g, '_') + '_' : '';

    if (mode === 'MONTHLY') {
      const filename = `monthly_streak_distribution_${scopeSlug}${isWin ? 'winning_months' : 'losing_months'}_${dateStr}.csv`;
      exportMonthlyStreakReportToCsv(monthlyReport, filename);
    } else {
      const filename = `trade_streak_distribution_${scopeSlug}${isWin ? 'winning_profit' : 'losing_drawdown'}_${dateStr}.csv`;
      exportStreakReportToCsv(tradeReport, filename);
    }
  }
</script>

<svelte:window onkeydown={handleKeydown} />

{#if isModalVisible}
  <!-- Modal Backdrop -->
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
  <div 
    class="fixed inset-0 z-[60] bg-slate-900/50 backdrop-blur-xs flex items-center justify-center p-3 sm:p-5 transition-all"
    onclick={onClose}
    role="presentation"
  >
    <!-- Modal Window -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="w-full max-w-4xl bg-white border border-sky-300 rounded-2xl shadow-2xl shadow-sky-950/20 overflow-hidden flex flex-col max-h-[92vh]"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header -->
      <div class="px-5 py-3.5 bg-gradient-to-r from-sky-100 via-sky-50 to-blue-50 border-b border-sky-200 flex flex-wrap items-center justify-between gap-3 flex-none">
        <div class="flex items-center gap-2.5">
          <div class="p-2 rounded-xl {activeType === 'WIN' ? 'bg-emerald-100 text-emerald-700 border border-emerald-300' : 'bg-rose-100 text-rose-700 border border-rose-300'} shadow-2xs">
            {#if mode === 'MONTHLY'}
              <Calendar class="w-5 h-5" />
            {:else if activeType === 'WIN'}
              <Zap class="w-5 h-5" />
            {:else}
              <ShieldAlert class="w-5 h-5" />
            {/if}
          </div>
          <div>
            <h3 class="text-sm sm:text-base font-extrabold text-sky-950 flex items-center gap-2">
              <span>{mode === 'MONTHLY' ? 'Monthly Streak Frequency & Calendar Analysis' : 'Streak Frequency & Distribution Analysis'}</span>
              {#if scopeTitle}
                <span class="px-2 py-0.5 rounded text-[10.5px] font-extrabold bg-sky-100 text-sky-800 border border-sky-300 font-mono">
                  {scopeTitle}
                </span>
              {/if}
            </h3>
            <p class="text-[11px] text-slate-500 font-medium">
              {#if mode === 'MONTHLY'}
                Consecutive profitable or losing months analysis, monthly clustering, and calendar sequence logs
              {:else}
                Detailed breakdown of consecutive trade runs, frequency occurrences, and execution timeline
              {/if}
            </p>
          </div>
        </div>

        <div class="flex items-center gap-2 flex-wrap sm:flex-nowrap">
          <!-- Granularity Toggle: Trade Streaks vs Monthly Streaks -->
          <div class="flex items-center bg-sky-200/60 p-0.5 rounded-lg border border-sky-300 shadow-2xs text-xs">
            <button
              onclick={() => setMode('TRADES')}
              class="flex items-center gap-1.5 px-2.5 py-1.5 rounded-md font-bold transition-all cursor-pointer {mode === 'TRADES' ? 'bg-white text-sky-950 shadow-xs' : 'text-slate-600 hover:text-sky-950 hover:bg-white/50'}"
            >
              <Zap class="w-3.5 h-3.5 text-amber-600" />
              <span>Trades</span>
            </button>
            <button
              onclick={() => setMode('MONTHLY')}
              class="flex items-center gap-1.5 px-2.5 py-1.5 rounded-md font-bold transition-all cursor-pointer {mode === 'MONTHLY' ? 'bg-white text-sky-950 shadow-xs' : 'text-slate-600 hover:text-sky-950 hover:bg-white/50'}"
            >
              <Calendar class="w-3.5 h-3.5 text-blue-600" />
              <span>Monthly</span>
            </button>
          </div>

          <!-- Type Tabs (Win Streaks vs Loss Streaks) -->
          <div class="flex items-center bg-white/95 p-0.5 rounded-lg border border-sky-200 shadow-2xs text-xs">
            <button
              onclick={() => setActiveType('WIN')}
              class="flex items-center gap-1.5 px-3 py-1.5 rounded-md font-bold transition-all cursor-pointer {activeType === 'WIN' ? 'bg-emerald-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-900 hover:bg-sky-50'}"
            >
              <TrendingUp class="w-3.5 h-3.5" />
              <span>{mode === 'MONTHLY' ? 'Win Months' : 'Win Streaks'}</span>
            </button>
            <button
              onclick={() => setActiveType('LOSS')}
              class="flex items-center gap-1.5 px-3 py-1.5 rounded-md font-bold transition-all cursor-pointer {activeType === 'LOSS' ? 'bg-rose-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-900 hover:bg-sky-50'}"
            >
              <TrendingDown class="w-3.5 h-3.5" />
              <span>{mode === 'MONTHLY' ? 'Loss Months' : 'Loss Streaks'}</span>
            </button>
          </div>

          <!-- Back button if opened from another modal (e.g. Transactions Detail List) -->
          {#if parentModalTitle}
            <button 
              type="button"
              onclick={onClose}
              class="inline-flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-sky-600 hover:bg-sky-700 text-white text-xs font-bold transition-all cursor-pointer shadow-xs ml-1"
              title="Return to {parentModalTitle}"
            >
              <ArrowLeft class="w-3.5 h-3.5" />
              <span>Back to {parentModalTitle}</span>
            </button>
          {/if}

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
      <div class="flex-1 min-h-0 overflow-y-auto p-5 space-y-4.5 text-xs text-slate-700">
        
        <!-- Summary Cards Row -->
        {#if mode === 'TRADES'}
          <div class="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
            <!-- Card 1: Max Trade Streak -->
            <div class="rounded-xl p-3 border {activeType === 'WIN' ? 'bg-emerald-50/70 border-emerald-200' : 'bg-rose-50/70 border-rose-200'}">
              <span class="text-[10.5px] font-bold {activeType === 'WIN' ? 'text-emerald-800' : 'text-rose-800'} uppercase tracking-wider block">
                Max {activeType === 'WIN' ? 'Win' : 'Loss'} Streak
              </span>
              <div class="mt-1 flex items-baseline justify-between gap-1">
                <span class="text-xl font-mono font-black {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                  {tradeReport.maxStreak} <span class="text-xs font-sans font-normal text-slate-500">{activeType === 'WIN' ? 'wins' : 'losses'}</span>
                </span>
                <span class="text-xs font-mono font-bold {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                  {formatCurrency(tradeReport.maxStreakPnL)}
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">Peak continuous trade run</div>
            </div>

            <!-- Card 2: Total Runs -->
            <div class="rounded-xl p-3 bg-sky-50/60 border border-sky-200">
              <span class="text-[10.5px] font-bold text-sky-900 uppercase tracking-wider block">
                Total Sequences
              </span>
              <div class="mt-1 flex items-baseline justify-between">
                <span class="text-xl font-mono font-black text-sky-950">
                  {tradeReport.totalRuns}
                </span>
                <span class="text-xs font-sans font-semibold text-slate-500">
                  clusters
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">Separate streak events</div>
            </div>

            <!-- Card 3: Average Streak Length -->
            <div class="rounded-xl p-3 bg-sky-50/60 border border-sky-200">
              <span class="text-[10.5px] font-bold text-sky-900 uppercase tracking-wider block">
                Average Length
              </span>
              <div class="mt-1 flex items-baseline justify-between">
                <span class="text-xl font-mono font-black text-sky-950">
                  {tradeReport.avgStreakLength}
                </span>
                <span class="text-xs font-sans font-semibold text-slate-500">
                  trades / run
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">Mean streak duration</div>
            </div>

            <!-- Card 4: Most Frequent Streak -->
            <div class="rounded-xl p-3 bg-sky-50/60 border border-sky-200">
              <span class="text-[10.5px] font-bold text-sky-900 uppercase tracking-wider block">
                Most Frequent Run
              </span>
              <div class="mt-1 flex items-baseline justify-between">
                <span class="text-xl font-mono font-black text-sky-950">
                  {tradeReport.mostFrequentLength}x
                </span>
                <span class="text-xs font-mono font-bold text-sky-700">
                  {tradeReport.mostFrequentCount} times
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">Highest occurrence length</div>
            </div>
          </div>
        {:else}
          <!-- Monthly Streaks Summary Cards -->
          <div class="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
            <!-- Card 1: Max Monthly Streak -->
            <div class="rounded-xl p-3 border {activeType === 'WIN' ? 'bg-emerald-50/70 border-emerald-200' : 'bg-rose-50/70 border-rose-200'}">
              <span class="text-[10.5px] font-bold {activeType === 'WIN' ? 'text-emerald-800' : 'text-rose-800'} uppercase tracking-wider block">
                Max {activeType === 'WIN' ? 'Profitable' : 'Losing'} Months
              </span>
              <div class="mt-1 flex items-baseline justify-between gap-1">
                <span class="text-xl font-mono font-black {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                  {monthlyReport.maxStreak} <span class="text-xs font-sans font-normal text-slate-500">months</span>
                </span>
                <span class="text-xs font-mono font-bold {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                  {formatCurrency(monthlyReport.maxStreakPnL)}
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">Peak continuous calendar run</div>
            </div>

            <!-- Card 2: Total Monthly Runs -->
            <div class="rounded-xl p-3 bg-sky-50/60 border border-sky-200">
              <span class="text-[10.5px] font-bold text-sky-900 uppercase tracking-wider block">
                Total Sequences
              </span>
              <div class="mt-1 flex items-baseline justify-between">
                <span class="text-xl font-mono font-black text-sky-950">
                  {monthlyReport.totalRuns}
                </span>
                <span class="text-xs font-sans font-semibold text-slate-500">
                  clusters
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">Separate monthly runs</div>
            </div>

            <!-- Card 3: Average Monthly Streak Length -->
            <div class="rounded-xl p-3 bg-sky-50/60 border border-sky-200">
              <span class="text-[10.5px] font-bold text-sky-900 uppercase tracking-wider block">
                Average Duration
              </span>
              <div class="mt-1 flex items-baseline justify-between">
                <span class="text-xl font-mono font-black text-sky-950">
                  {monthlyReport.avgStreakLength}
                </span>
                <span class="text-xs font-sans font-semibold text-slate-500">
                  months / run
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">Mean consecutive duration</div>
            </div>

            <!-- Card 4: Monthly Consistency Rate -->
            <div class="rounded-xl p-3 bg-sky-50/60 border border-sky-200">
              <span class="text-[10.5px] font-bold text-sky-900 uppercase tracking-wider block">
                Monthly Consistency
              </span>
              <div class="mt-1 flex items-baseline justify-between">
                <span class="text-xl font-mono font-black text-sky-950">
                  {monthlyReport.consistencyRate}%
                </span>
                <span class="text-xs font-mono font-bold text-emerald-700">
                  {monthlyReport.winningMonthsCount}W / {monthlyReport.losingMonthsCount}L
                </span>
              </div>
              <div class="text-[10px] text-slate-500 mt-0.5">{monthlyReport.totalMonthsAnalyzed} total active months</div>
            </div>
          </div>
        {/if}

        <!-- Section 1: Frequency Distribution Table & Bar -->
        <div class="rounded-xl border border-sky-200 bg-white overflow-hidden shadow-2xs">
          <div class="px-4 py-2.5 bg-gradient-to-r from-sky-100/90 via-sky-50 to-white border-b border-sky-200 flex items-center justify-between">
            <div class="flex items-center gap-2">
              <Activity class="w-4 h-4 text-sky-700" />
              <span class="font-extrabold text-sky-950 text-xs">
                {#if mode === 'TRADES'}
                  Trade Streak Frequency Distribution (How many times each streak length occurred)
                {:else}
                  Monthly Streak Frequency Distribution (How many times each consecutive month span occurred)
                {/if}
              </span>
            </div>
            {#if selectedLengthFilter !== null}
              <button
                onclick={() => setLengthFilter(null)}
                class="inline-flex items-center gap-1 text-[10.5px] font-bold text-sky-700 hover:text-sky-900 hover:underline cursor-pointer"
              >
                <RotateCcw class="w-3 h-3" />
                <span>Show All Lengths</span>
              </button>
            {/if}
          </div>

          <div class="overflow-x-auto">
            <table class="w-full text-left border-collapse text-xs">
              <thead class="bg-sky-50 text-sky-950 font-bold text-[11px] border-b border-sky-200">
                <tr>
                  <th class="py-2.5 px-3.5 whitespace-nowrap">{mode === 'TRADES' ? 'Streak Length' : 'Consecutive Duration'}</th>
                  <th class="py-2.5 px-3.5 whitespace-nowrap">Occurrences (Frequency)</th>
                  <th class="py-2.5 px-3 text-center whitespace-nowrap">Share</th>
                  <th class="py-2.5 px-3.5 text-right whitespace-nowrap">
                    {activeType === 'WIN' ? 'Total Profit' : 'Total Drawdown'}
                  </th>
                  <th class="py-2.5 px-3.5 text-right whitespace-nowrap">
                    {activeType === 'WIN' ? 'Avg Profit / Run' : 'Avg Drawdown / Run'}
                  </th>
                  <th class="py-2.5 px-3 text-center whitespace-nowrap">Filter</th>
                </tr>
              </thead>
              <tbody class="divide-y divide-sky-100 font-mono text-slate-700">
                {#if mode === 'TRADES'}
                  {#if tradeReport.distribution.length === 0}
                    <tr>
                      <td colspan="6" class="py-8 text-center text-slate-500 font-sans">
                        No streak data found for this filter.
                      </td>
                    </tr>
                  {:else}
                    {#each tradeReport.distribution as dist (dist.length)}
                      {@const isSelected = selectedLengthFilter === dist.length}
                      {@const barWidthPercent = (dist.occurrences / maxTradeOccurrences) * 100}
                      <tr 
                        onclick={() => setLengthFilter(isSelected ? null : dist.length)}
                        class="cursor-pointer transition-colors {isSelected ? 'bg-sky-100/90 font-bold' : 'hover:bg-sky-50/70'}"
                      >
                        <!-- Streak Length -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap">
                          <div class="flex items-center gap-2">
                            <span class="px-2 py-0.5 rounded text-[11px] font-black font-mono {activeType === 'WIN' ? 'bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-rose-100 text-rose-800 border border-rose-300'}">
                              {dist.length} {activeType === 'WIN' ? (dist.length === 1 ? 'Win' : 'Wins') : (dist.length === 1 ? 'Loss' : 'Losses')} ({dist.length}x)
                            </span>
                            {#if dist.length === tradeReport.maxStreak}
                              <span class="px-1.5 py-0.2 rounded text-[9.5px] font-extrabold bg-amber-100 text-amber-900 border border-amber-300 uppercase font-sans">
                                Record
                              </span>
                            {/if}
                          </div>
                        </td>

                        <!-- Occurrences / Frequency with bar -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap font-sans">
                          <div class="flex items-center gap-3">
                            <span class="font-mono font-bold text-slate-900 w-12 text-right">
                              {dist.occurrences} {dist.occurrences === 1 ? 'time' : 'times'}
                            </span>
                            <div class="w-32 sm:w-44 h-2.5 bg-slate-100 rounded-full overflow-hidden border border-slate-200">
                              <div 
                                class="h-full rounded-full transition-all {activeType === 'WIN' ? 'bg-emerald-500' : 'bg-rose-500'}" 
                                style="width: {barWidthPercent}%"
                              ></div>
                            </div>
                          </div>
                        </td>

                        <!-- Share (%) -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono text-slate-600">
                          {dist.percentage}%
                        </td>

                        <!-- Total Profit / Drawdown -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono font-extrabold {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                          {formatCurrency(dist.totalPnL)}
                        </td>

                        <!-- Avg Profit / Run -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-slate-700">
                          {formatCurrency(dist.avgPnL)}
                        </td>

                        <!-- Filter Button -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap font-sans">
                          <button
                            class="px-2 py-0.5 rounded text-[10.5px] font-bold border transition-colors cursor-pointer {isSelected ? 'bg-sky-600 text-white border-sky-700' : 'bg-white hover:bg-sky-100 text-sky-800 border-sky-300'}"
                          >
                            {isSelected ? 'Active' : 'Inspect'}
                          </button>
                        </td>
                      </tr>
                    {/each}
                  {/if}
                {:else}
                  <!-- Monthly Streaks Distribution Table -->
                  {#if monthlyReport.distribution.length === 0}
                    <tr>
                      <td colspan="6" class="py-8 text-center text-slate-500 font-sans">
                        No monthly streak data found for this filter.
                      </td>
                    </tr>
                  {:else}
                    {#each monthlyReport.distribution as dist (dist.length)}
                      {@const isSelected = selectedLengthFilter === dist.length}
                      {@const barWidthPercent = (dist.occurrences / maxMonthlyOccurrences) * 100}
                      <tr 
                        onclick={() => setLengthFilter(isSelected ? null : dist.length)}
                        class="cursor-pointer transition-colors {isSelected ? 'bg-sky-100/90 font-bold' : 'hover:bg-sky-50/70'}"
                      >
                        <!-- Streak Length -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap">
                          <div class="flex items-center gap-2">
                            <span class="px-2 py-0.5 rounded text-[11px] font-black font-mono {activeType === 'WIN' ? 'bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-rose-100 text-rose-800 border border-rose-300'}">
                              {dist.length} {dist.length === 1 ? 'Month' : 'Months'} ({dist.length} mos)
                            </span>
                            {#if dist.length === monthlyReport.maxStreak}
                              <span class="px-1.5 py-0.2 rounded text-[9.5px] font-extrabold bg-amber-100 text-amber-900 border border-amber-300 uppercase font-sans">
                                Record
                              </span>
                            {/if}
                          </div>
                        </td>

                        <!-- Occurrences / Frequency with bar -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap font-sans">
                          <div class="flex items-center gap-3">
                            <span class="font-mono font-bold text-slate-900 w-12 text-right">
                              {dist.occurrences} {dist.occurrences === 1 ? 'time' : 'times'}
                            </span>
                            <div class="w-32 sm:w-44 h-2.5 bg-slate-100 rounded-full overflow-hidden border border-slate-200">
                              <div 
                                class="h-full rounded-full transition-all {activeType === 'WIN' ? 'bg-emerald-500' : 'bg-rose-500'}" 
                                style="width: {barWidthPercent}%"
                              ></div>
                            </div>
                          </div>
                        </td>

                        <!-- Share (%) -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono text-slate-600">
                          {dist.percentage}%
                        </td>

                        <!-- Total Profit / Drawdown -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono font-extrabold {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                          {formatCurrency(dist.totalPnL)}
                        </td>

                        <!-- Avg Profit / Run -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-slate-700">
                          {formatCurrency(dist.avgPnL)}
                        </td>

                        <!-- Filter Button -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap font-sans">
                          <button
                            class="px-2 py-0.5 rounded text-[10.5px] font-bold border transition-colors cursor-pointer {isSelected ? 'bg-sky-600 text-white border-sky-700' : 'bg-white hover:bg-sky-100 text-sky-800 border-sky-300'}"
                          >
                            {isSelected ? 'Active' : 'Inspect'}
                          </button>
                        </td>
                      </tr>
                    {/each}
                  {/if}
                {/if}
              </tbody>
            </table>
          </div>
        </div>

        <!-- Section 2: Detailed Streak Run Event Log -->
        <div class="rounded-xl border border-sky-200 bg-white overflow-hidden shadow-2xs">
          <div class="px-4 py-2.5 bg-gradient-to-r from-sky-100/90 via-sky-50 to-white border-b border-sky-200 flex flex-wrap items-center justify-between gap-2">
            <div class="flex items-center gap-2">
              <Layers class="w-4 h-4 text-sky-700" />
              <span class="font-extrabold text-sky-950 text-xs">
                {mode === 'TRADES' ? 'Trade Streak Sequence Log' : 'Monthly Streak Sequence Log'}
              </span>
              <span class="px-2 py-0.5 rounded-full text-[10.5px] font-mono font-bold bg-sky-100 text-sky-800 border border-sky-200">
                {#if mode === 'TRADES'}
                  {#if selectedLengthFilter !== null}
                    Showing {filteredTradeRuns.length.toLocaleString()} runs of {selectedLengthFilter}x
                  {:else}
                    Showing all {filteredTradeRuns.length.toLocaleString()} runs
                  {/if}
                {:else}
                  {#if selectedLengthFilter !== null}
                    Showing {filteredMonthlyRuns.length.toLocaleString()} runs of {selectedLengthFilter} mos
                  {:else}
                    Showing all {filteredMonthlyRuns.length.toLocaleString()} runs
                  {/if}
                {/if}
              </span>
            </div>

            {#if selectedLengthFilter !== null}
              <div class="flex items-center gap-1.5">
                <span class="text-[11px] text-slate-600 font-medium">
                  Filtered by: <strong>{selectedLengthFilter}{mode === 'TRADES' ? 'x streak' : ' mos streak'}</strong>
                </span>
                <button
                  onclick={() => setLengthFilter(null)}
                  class="px-2 py-0.5 rounded bg-white hover:bg-rose-50 text-rose-700 border border-rose-200 text-[10.5px] font-bold transition-all cursor-pointer"
                >
                  Clear filter
                </button>
              </div>
            {/if}
          </div>

          <div class="overflow-x-auto max-h-80 table-scrollbar">
            <table class="w-full text-left border-collapse text-xs">
              <thead class="sticky top-0 z-10 bg-sky-50 text-sky-950 font-bold text-[11px] border-b border-sky-200 shadow-2xs">
                {#if mode === 'TRADES'}
                  <tr>
                    <th class="py-2.5 px-3 text-center whitespace-nowrap w-12">#</th>
                    <th class="py-2.5 px-3 whitespace-nowrap">Streak Length</th>
                    <th class="py-2.5 px-3.5 whitespace-nowrap">Execution Period</th>
                    <th class="py-2.5 px-3.5 text-right whitespace-nowrap">Net PnL</th>
                    <th class="py-2.5 px-3 text-right whitespace-nowrap">Best Trade</th>
                    <th class="py-2.5 px-3 text-right whitespace-nowrap">Worst Trade</th>
                    <th class="py-2.5 px-3 text-center whitespace-nowrap">Trades</th>
                  </tr>
                {:else}
                  <tr>
                    <th class="py-2.5 px-3 text-center whitespace-nowrap w-12">#</th>
                    <th class="py-2.5 px-3 whitespace-nowrap">Streak Duration</th>
                    <th class="py-2.5 px-3.5 whitespace-nowrap">Calendar Period</th>
                    <th class="py-2.5 px-3.5 text-right whitespace-nowrap">Net PnL</th>
                    <th class="py-2.5 px-3 text-right whitespace-nowrap">Best Month</th>
                    <th class="py-2.5 px-3 text-right whitespace-nowrap">Worst Month</th>
                    <th class="py-2.5 px-3 text-center whitespace-nowrap">Breakdown</th>
                  </tr>
                {/if}
              </thead>
              <tbody class="divide-y divide-sky-100 font-mono text-slate-700">
                {#if mode === 'TRADES'}
                  {#if filteredTradeRuns.length === 0}
                    <tr>
                      <td colspan="7" class="py-8 text-center text-slate-500 font-sans">
                        No streak sequences match the filter.
                      </td>
                    </tr>
                  {:else}
                    {#each paginatedTradeRuns as run, idx (run.id)}
                      {@const rowNumber = (currentPage - 1) * pageSize + idx + 1}
                      {@const isExpanded = expandedRunId === run.id}
                      <tr class="hover:bg-sky-50/70 transition-colors">
                        <!-- # -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap text-slate-400 font-mono text-[11px]">
                          {rowNumber}
                        </td>

                        <!-- Streak Length -->
                        <td class="py-2.5 px-3 whitespace-nowrap">
                          <span class="px-2 py-0.5 rounded text-[11px] font-black font-mono {activeType === 'WIN' ? 'bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-rose-100 text-rose-800 border border-rose-300'}">
                            {run.length} {activeType === 'WIN' ? (run.length === 1 ? 'Win' : 'Wins') : (run.length === 1 ? 'Loss' : 'Losses')}
                          </span>
                        </td>

                        <!-- Execution Period -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap font-sans text-slate-800">
                          <div class="flex items-center gap-1.5">
                            <Calendar class="w-3.5 h-3.5 text-sky-600" />
                            <span>{run.startDate}</span>
                            <span class="text-slate-400">→</span>
                            <span>{run.endDate}</span>
                          </div>
                        </td>

                        <!-- Net PnL -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono font-extrabold text-[12px] {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                          {formatCurrency(run.totalPnL)}
                        </td>

                        <!-- Best Trade -->
                        <td class="py-2.5 px-3 text-right whitespace-nowrap font-mono text-emerald-700 text-[11px]">
                          {formatCurrency(run.bestTrade)}
                        </td>

                        <!-- Worst Trade -->
                        <td class="py-2.5 px-3 text-right whitespace-nowrap font-mono text-rose-600 text-[11px]">
                          {formatCurrency(run.worstTrade)}
                        </td>

                        <!-- Expand Button -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap font-sans">
                          <button
                            onclick={() => toggleExpandRun(run.id)}
                            class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10px] font-bold bg-white hover:bg-sky-100 text-sky-800 border border-sky-300 transition-colors cursor-pointer"
                          >
                            <span>{run.trades.length} trades</span>
                            <ChevronDown class="w-3 h-3 transition-transform duration-200 {isExpanded ? 'rotate-180' : ''}" />
                          </button>
                        </td>
                      </tr>

                      <!-- Expanded Nested Trades Row -->
                      {#if isExpanded}
                        <tr class="bg-sky-50/70">
                          <td colspan="7" class="p-3 pl-10 border-b border-sky-200">
                            <div class="rounded-lg border border-sky-200 bg-white p-2.5 shadow-2xs space-y-2">
                              <div class="flex items-center justify-between text-[11px] font-sans font-bold text-sky-950">
                                <span>Trades included in {run.length}x streak run ({run.startDate} → {run.endDate})</span>
                                {#if onOpenTradesModal}
                                  <button
                                    onclick={() => onOpenTradesModal?.(run.trades, `${run.length}x Streak (${run.startDate} to ${run.endDate})`)}
                                    class="inline-flex items-center gap-1 text-[10.5px] text-sky-700 hover:text-sky-900 font-bold underline cursor-pointer"
                                  >
                                    <ExternalLink class="w-3 h-3" />
                                    <span>Open in Trade Inspector</span>
                                  </button>
                                {/if}
                              </div>

                              <div class="overflow-x-auto max-h-48 border border-sky-100 rounded">
                                <table class="w-full text-left border-collapse text-[10.5px]">
                                  <thead class="bg-sky-100/70 text-sky-950 font-bold sticky top-0">
                                    <tr>
                                      <th class="py-1 px-2">Ticket</th>
                                      <th class="py-1 px-2">Type</th>
                                      <th class="py-1 px-2">Open Time</th>
                                      <th class="py-1 px-2">Close Time</th>
                                      <th class="py-1 px-2 text-right">Net Profit</th>
                                      <th class="py-1 px-2 text-center">Status</th>
                                    </tr>
                                  </thead>
                                  <tbody class="divide-y divide-sky-100 font-mono">
                                    {#each run.trades as t (t.ticket)}
                                      <tr class="hover:bg-sky-50/60">
                                        <td class="py-1 px-2 font-bold text-sky-900">{t.ticket}</td>
                                        <td class="py-1 px-2 font-sans font-bold {t.type === 'BUY' ? 'text-emerald-700' : 'text-blue-700'}">{t.type}</td>
                                        <td class="py-1 px-2 text-slate-600">{t.openTime}</td>
                                        <td class="py-1 px-2 text-slate-600">{t.closeTime || '-'}</td>
                                        <td class="py-1 px-2 text-right font-bold {t.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                                          {formatCurrency(t.netProfit)}
                                        </td>
                                        <td class="py-1 px-2 text-center font-sans">
                                          <span class="px-1.5 py-0.2 rounded text-[9.5px] font-black {t.status === 'WIN' ? 'bg-emerald-100 text-emerald-800' : 'bg-rose-100 text-rose-800'}">
                                            {t.status}
                                          </span>
                                        </td>
                                      </tr>
                                    {/each}
                                  </tbody>
                                </table>
                              </div>
                            </div>
                          </td>
                        </tr>
                      {/if}
                    {/each}
                  {/if}
                {:else}
                  <!-- Monthly Streak Runs -->
                  {#if filteredMonthlyRuns.length === 0}
                    <tr>
                      <td colspan="7" class="py-8 text-center text-slate-500 font-sans">
                        No monthly streak sequences match the filter.
                      </td>
                    </tr>
                  {:else}
                    {#each paginatedMonthlyRuns as run, idx (run.id)}
                      {@const rowNumber = (currentPage - 1) * pageSize + idx + 1}
                      {@const isExpanded = expandedRunId === run.id}
                      <tr class="hover:bg-sky-50/70 transition-colors">
                        <!-- # -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap text-slate-400 font-mono text-[11px]">
                          {rowNumber}
                        </td>

                        <!-- Streak Duration -->
                        <td class="py-2.5 px-3 whitespace-nowrap">
                          <span class="px-2 py-0.5 rounded text-[11px] font-black font-mono {activeType === 'WIN' ? 'bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-rose-100 text-rose-800 border border-rose-300'}">
                            {run.length} {run.length === 1 ? 'Month' : 'Months'}
                          </span>
                        </td>

                        <!-- Calendar Period -->
                        <td class="py-2.5 px-3.5 whitespace-nowrap font-sans text-slate-800">
                          <div class="flex items-center gap-1.5 font-bold text-sky-950">
                            <Calendar class="w-3.5 h-3.5 text-sky-600" />
                            <span>{run.periodLabel}</span>
                          </div>
                        </td>

                        <!-- Net PnL -->
                        <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono font-extrabold text-[12px] {activeType === 'WIN' ? 'text-emerald-700' : 'text-rose-600'}">
                          {formatCurrency(run.totalPnL)}
                        </td>

                        <!-- Best Month -->
                        <td class="py-2.5 px-3 text-right whitespace-nowrap font-mono text-emerald-700 text-[11px]">
                          {formatCurrency(run.bestMonthProfit)}
                        </td>

                        <!-- Worst Month -->
                        <td class="py-2.5 px-3 text-right whitespace-nowrap font-mono text-rose-600 text-[11px]">
                          {formatCurrency(run.worstMonthProfit)}
                        </td>

                        <!-- Expand / Breakdown Button -->
                        <td class="py-2.5 px-3 text-center whitespace-nowrap font-sans">
                          <button
                            onclick={() => toggleExpandRun(run.id)}
                            class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10px] font-bold bg-white hover:bg-sky-100 text-sky-800 border border-sky-300 transition-colors cursor-pointer"
                          >
                            <span>{run.months.length} {run.months.length === 1 ? 'month' : 'months'}</span>
                            <ChevronDown class="w-3 h-3 transition-transform duration-200 {isExpanded ? 'rotate-180' : ''}" />
                          </button>
                        </td>
                      </tr>

                      <!-- Expanded Monthly Breakdown Row -->
                      {#if isExpanded}
                        <tr class="bg-sky-50/70">
                          <td colspan="7" class="p-3 pl-10 border-b border-sky-200">
                            <div class="rounded-lg border border-sky-200 bg-white p-2.5 shadow-2xs space-y-2.5">
                              <div class="flex items-center justify-between text-[11px] font-sans font-bold text-sky-950">
                                <span>Month-by-month breakdown for {run.periodLabel} ({run.totalTrades} total trades)</span>
                                {#if onOpenTradesModal}
                                  <button
                                    onclick={() => onOpenTradesModal?.(run.trades, `${run.periodLabel} (${run.length} mos streak)`)}
                                    class="inline-flex items-center gap-1 text-[10.5px] text-sky-700 hover:text-sky-900 font-bold underline cursor-pointer"
                                  >
                                    <ExternalLink class="w-3 h-3" />
                                    <span>View All {run.totalTrades} Trades</span>
                                  </button>
                                {/if}
                              </div>

                              <div class="overflow-x-auto border border-sky-100 rounded">
                                <table class="w-full text-left border-collapse text-[11px]">
                                  <thead class="bg-sky-100/70 text-sky-950 font-bold sticky top-0">
                                    <tr>
                                      <th class="py-1.5 px-2.5">Month</th>
                                      <th class="py-1.5 px-2.5 text-right">Net Profit</th>
                                      <th class="py-1.5 px-2.5 text-center">Win Rate</th>
                                      <th class="py-1.5 px-2.5 text-center">Trades</th>
                                      <th class="py-1.5 px-2.5 text-right">Gross Profit</th>
                                      <th class="py-1.5 px-2.5 text-right">Gross Loss</th>
                                      <th class="py-1.5 px-2.5 text-center">Action</th>
                                    </tr>
                                  </thead>
                                  <tbody class="divide-y divide-sky-100 font-mono">
                                    {#each run.months as m (m.monthKey)}
                                      <tr class="hover:bg-sky-50/60">
                                        <td class="py-1.5 px-2.5 font-bold font-sans text-sky-950 flex items-center gap-1.5">
                                          <span class="w-2 h-2 rounded-full {m.status === 'WIN' ? 'bg-emerald-500' : 'bg-rose-500'}"></span>
                                          <span>{m.label}</span>
                                        </td>
                                        <td class="py-1.5 px-2.5 text-right font-bold {m.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                                          {formatCurrency(m.netProfit)}
                                        </td>
                                        <td class="py-1.5 px-2.5 text-center text-slate-700">
                                          {m.winRate}% <span class="text-[10px] text-slate-500">({m.wins}W / {m.losses}L)</span>
                                        </td>
                                        <td class="py-1.5 px-2.5 text-center font-sans font-bold text-slate-800">
                                          {m.totalTrades}
                                        </td>
                                        <td class="py-1.5 px-2.5 text-right text-emerald-700">
                                          {formatCurrency(m.grossProfit)}
                                        </td>
                                        <td class="py-1.5 px-2.5 text-right text-rose-600">
                                          {formatCurrency(-m.grossLoss)}
                                        </td>
                                        <td class="py-1.5 px-2.5 text-center font-sans">
                                          {#if onOpenTradesModal}
                                            <button
                                              onclick={() => onOpenTradesModal?.(m.trades, `${m.label} Backtest Trades`)}
                                              class="px-2 py-0.5 rounded text-[10px] font-bold bg-white hover:bg-sky-100 text-sky-800 border border-sky-300 transition-colors cursor-pointer"
                                            >
                                              Inspect ({m.totalTrades})
                                            </button>
                                          {:else}
                                            <span class="text-slate-400">-</span>
                                          {/if}
                                        </td>
                                      </tr>
                                    {/each}
                                  </tbody>
                                </table>
                              </div>
                            </div>
                          </td>
                        </tr>
                      {/if}
                    {/each}
                  {/if}
                {/if}
              </tbody>
            </table>
          </div>

          <!-- Pagination Toolbar -->
          {#if currentRunsCount > 0}
            <div class="px-4 py-2 bg-gradient-to-r from-sky-50 via-sky-100/50 to-white border-t border-sky-200 flex flex-wrap items-center justify-between gap-3 text-xs">
              <div class="flex items-center gap-2 text-slate-600 font-medium">
                <span>
                  Showing <strong class="text-sky-950 font-mono font-bold">{startIndex.toLocaleString()}</strong> – <strong class="text-sky-950 font-mono font-bold">{endIndex.toLocaleString()}</strong> of <strong class="text-sky-950 font-mono font-bold">{currentRunsCount.toLocaleString()}</strong> {mode === 'TRADES' ? 'trade runs' : 'monthly runs'}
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
        </div>

      </div>

      <!-- Modal Footer -->
      <div class="px-5 py-3 bg-sky-50 border-t border-sky-200 flex flex-wrap items-center justify-between gap-3 flex-none">
        <div class="flex items-center gap-2 text-xs text-slate-500">
          <span class="font-bold text-slate-700">Tip:</span>
          <span>
            {#if mode === 'TRADES'}
              Click any streak length row to filter the event log, or switch to Monthly Streaks for calendar consistency analysis.
            {:else}
              Monthly streaks reflect consecutive calendar months with net positive or negative returns. Click Inspect to explore.
            {/if}
          </span>
        </div>

        <div class="flex items-center gap-2">
          <!-- Export Button -->
          <button
            onclick={handleExport}
            class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg bg-white hover:bg-sky-100 border border-sky-300 text-sky-800 text-xs font-bold transition-all shadow-2xs hover:border-sky-400 cursor-pointer"
            title="Export full streak distribution report to CSV"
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
