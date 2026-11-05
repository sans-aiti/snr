<script lang="ts">
  import Header from './components/Header.svelte';
  import KpiCards from './components/KpiCards.svelte';
  import FilterBar from './components/FilterBar.svelte';
  import MonthlyGrid from './components/MonthlyGrid.svelte';
  import TradeTable from './components/TradeTable.svelte';
  import TradeDetailModal from './components/TradeDetailModal.svelte';
  import StreakDetailModal from './components/StreakDetailModal.svelte';
  import EquityModal from './components/EquityModal.svelte';
  import TradesListModal from './components/TradesListModal.svelte';
  import AnnualDistributionModal from './components/AnnualDistributionModal.svelte';
  import ProfitFactorModal from './components/ProfitFactorModal.svelte';
  import StrategyLeaderboard from './components/StrategyLeaderboard.svelte';
  import StrategyDetailModal from './components/StrategyDetailModal.svelte';
  import SynergyCombinerModal from './components/SynergyCombinerModal.svelte';
  import ImportStrategyModal from './components/ImportStrategyModal.svelte';
  import TradingViewChart from './components/TradingViewChart.svelte';
  import { LayoutGrid, TableProperties, Trophy, Sparkles, CandlestickChart } from 'lucide-svelte';

  import { 
    getTradesForTimeframe, 
    getTradesForTimeframes,
    getTradesForStrategy,
    getTradesForMultipleStrategies,
    computeSummary, 
    normalizeTrade, 
    DEFAULT_INSTRUMENT, 
    exportTradesToCsv 
  } from './data/sampleBacktest';
  import { 
    getStrategyById, 
    getDefaultStrategyForTimeframe 
  } from './data/strategyCatalog';
  import type { TradeRecord, StrategyProfile, StrategyBacktestFile } from './types/trade';

  // State
  let timeframeMode = $state<'single' | 'combined'>('single');
  let selectedTimeframe = $state('m15');
  let selectedTimeframes = $state<string[]>(['m15', 'h1']);
  let customUploadedTrades = $state<TradeRecord[] | null>(null);
  let customUploadedStrategy = $state<StrategyProfile | null>(null);
  let isImportModalOpen = $state(false);
  let searchQuery = $state('');
  let selectedType = $state('ALL');
  let selectedOrderMode = $state('ALL');
  let selectedStatus = $state('ALL');
  let selectedYear = $state('ALL');
  let startDate = $state('');
  let endDate = $state('');
  let sortBy = $state('openTime');
  let sortDesc = $state(true);
  let selectedTrade = $state<TradeRecord | null>(null);
  let isAnnualDistributionModalOpen = $state(false);
  let isProfitFactorModalOpen = $state(false);
  let selectedTradesListModal = $state<{
    trades: TradeRecord[];
    title: string;
  } | null>(null);
  let selectedStreakModal = $state<{
    type: 'WIN' | 'LOSS';
    trades: TradeRecord[];
    title: string;
    mode?: 'TRADES' | 'MONTHLY';
  } | null>(null);
  let selectedEquityModal = $state<{
    tab: 'EQUITY' | 'UNDERWATER';
    trades: TradeRecord[];
    title: string;
  } | null>(null);
  let streakParentModalTitle = $state<string | null>(null);

  // Strategy and Portfolio Synthesis State
  let activeStrategyId = $state<string>('m15-strat-01');
  let customSynergyPortfolio = $state<{
    strategyIds: string[];
    title: string;
    trades: TradeRecord[];
  } | null>(null);
  let isStrategyDetailModalOpen = $state(false);
  let isSynergyLabModalOpen = $state(false);

  // View mode: 'table' = hierarchical rows, 'grid' = monthly heatmap, 'leaderboard' = strategy ranking, 'chart' = TradingView
  let viewMode = $state<'table' | 'grid' | 'leaderboard' | 'chart'>('table');

  // Active Strategy Profile derivation
  const activeStrategyProfile = $derived.by<StrategyProfile | null>(() => {
    if (customUploadedStrategy && customUploadedTrades) {
      return customUploadedStrategy;
    }
    if (customUploadedTrades) {
      return {
        id: `custom-upload-${selectedTimeframe}`,
        timeframe: selectedTimeframe,
        rank: 1,
        name: `Custom Uploaded Strategy (${selectedTimeframe.toUpperCase()})`,
        badgeLabel: 'Custom Upload 📁',
        params: {
          targetRR: 2.0,
          slPips: 20.0,
          tpPips: 40.0,
          entryFilter: 'Custom Imported Dataset',
          mitigationLevel: 'Standard',
          compressionRequired: true,
          minWickShare: 0.25,
          sessionFilter: 'All Sessions',
          orderMode: 'Standard Market/Limit',
          trailingTriggerRR: 1.5,
          optunaTrial: 1,
          optunaObjectiveScore: 3.0
        },
        metrics: {
          netProfit: summary.netProfit,
          winRate: summary.winRate,
          profitFactor: summary.profitFactor,
          maxDrawdown: summary.maxDrawdown,
          maxDrawdownPercent: summary.maxDrawdownPercent,
          totalTrades: summary.totalTrades,
          winCount: summary.winCount,
          lossCount: summary.lossCount,
          sharpeRatio: summary.sharpeRatio,
          calmarRatio: Number((summary.netProfit / Math.max(1, summary.maxDrawdown)).toFixed(2)),
          avgRR: summary.avgRR,
          expectancy: summary.expectancy
        }
      };
    }
    if (customSynergyPortfolio) {
      return {
        id: 'synergy-portfolio',
        timeframe: 'multi',
        rank: 1,
        name: customSynergyPortfolio.title,
        badgeLabel: 'Synthesized Portfolio 🧬',
        params: {
          targetRR: 3.4,
          slPips: 22.0,
          tpPips: 74.8,
          entryFilter: 'Cross-Timeframe Synergistic Blend',
          mitigationLevel: 'Multi-Asset Equilibrium',
          compressionRequired: true,
          minWickShare: 0.25,
          sessionFilter: 'All Sessions',
          orderMode: 'Hybrid Limit/Stop',
          trailingTriggerRR: 1.5,
          optunaTrial: 888,
          optunaObjectiveScore: 4.35
        },
        metrics: {
          netProfit: summary.netProfit,
          winRate: summary.winRate,
          profitFactor: summary.profitFactor,
          maxDrawdown: summary.maxDrawdown,
          maxDrawdownPercent: summary.maxDrawdownPercent,
          totalTrades: summary.totalTrades,
          winCount: summary.winCount,
          lossCount: summary.lossCount,
          sharpeRatio: summary.sharpeRatio,
          calmarRatio: Number((summary.netProfit / Math.max(1, summary.maxDrawdown)).toFixed(2)),
          avgRR: summary.avgRR,
          expectancy: summary.expectancy
        }
      };
    }
    if (timeframeMode === 'combined') {
      const tfNames = selectedTimeframes.map((t) => t.toUpperCase()).join(' + ');
      return {
        id: 'multi-tf-champions',
        timeframe: 'multi',
        rank: 1,
        name: `Multi-Timeframe Portfolio (${tfNames})`,
        badgeLabel: `Top #1 Champions (${selectedTimeframes.length} TFs)`,
        params: {
          targetRR: 3.2,
          slPips: 25.0,
          tpPips: 80.0,
          entryFilter: 'Multi-Timeframe Top #1 Champion Aggregate',
          mitigationLevel: 'Composite Order Flow',
          compressionRequired: true,
          minWickShare: 0.25,
          sessionFilter: 'All Sessions',
          orderMode: 'Multi-Timeframe Hybrid',
          trailingTriggerRR: 1.5,
          optunaTrial: 999,
          optunaObjectiveScore: 4.2
        },
        metrics: {
          netProfit: summary.netProfit,
          winRate: summary.winRate,
          profitFactor: summary.profitFactor,
          maxDrawdown: summary.maxDrawdown,
          maxDrawdownPercent: summary.maxDrawdownPercent,
          totalTrades: summary.totalTrades,
          winCount: summary.winCount,
          lossCount: summary.lossCount,
          sharpeRatio: summary.sharpeRatio,
          calmarRatio: Number((summary.netProfit / Math.max(1, summary.maxDrawdown)).toFixed(2)),
          avgRR: summary.avgRR,
          expectancy: summary.expectancy
        }
      };
    }
    return getStrategyById(activeStrategyId) || getDefaultStrategyForTimeframe(selectedTimeframe);
  });

  // Active dataset: loads strategy-specific trades, synergy blend, or multi-TF blend
  const currentDataset = $derived.by<TradeRecord[]>(() => {
    if (customUploadedTrades) return customUploadedTrades;
    if (customSynergyPortfolio) return customSynergyPortfolio.trades;
    if (timeframeMode === 'combined') {
      return getTradesForTimeframes(selectedTimeframes);
    }
    return getTradesForStrategy(activeStrategyId);
  });

  // Available unique years in the dataset (sorted newest to oldest)
  const availableYears = $derived.by<string[]>(() => {
    const set = new Set<string>();
    for (const t of currentDataset) {
      if (t.openTime) {
        const y = t.openTime.replace(/\./g, '-').slice(0, 4);
        if (y && !isNaN(Number(y))) set.add(y);
      }
    }
    return Array.from(set).sort().reverse();
  });

  // Boundary min and max dates of the active dataset
  const dateBounds = $derived.by(() => {
    let min = '';
    let max = '';
    for (const t of currentDataset) {
      const d = t.openTime ? t.openTime.slice(0, 10).replace(/\./g, '-') : '';
      if (d) {
        if (!min || d < min) min = d;
        if (!max || d > max) max = d;
      }
    }
    return { min, max };
  });

  // Reactive filtered and sorted trades
  const filteredTrades = $derived.by(() => {
    let list = currentDataset;

    // Search text filter
    if (searchQuery.trim()) {
      const q = searchQuery.toLowerCase().trim();
      list = list.filter(
        (t) =>
          t.ticket.toLowerCase().includes(q) ||
          t.symbol.toLowerCase().includes(q) ||
          t.orderMode.toLowerCase().includes(q) ||
          t.openTime.toLowerCase().includes(q) ||
          t.duration.toLowerCase().includes(q) ||
          t.exitReason.toLowerCase().includes(q) ||
          (t.notes && t.notes.toLowerCase().includes(q))
      );
    }

    // Order type filter (BUY/SELL)
    if (selectedType !== 'ALL') {
      list = list.filter((t) => t.type === selectedType);
    }

    // Order mode filter (Buy/Sell Limit/Stop)
    if (selectedOrderMode !== 'ALL') {
      list = list.filter((t) => t.orderMode === selectedOrderMode);
    }

    // Status filter (WIN/LOSS)
    if (selectedStatus !== 'ALL') {
      list = list.filter((t) => t.status === selectedStatus);
    }

    // Year filter (specific year)
    if (selectedYear !== 'ALL') {
      list = list.filter((t) => {
        const y = t.openTime ? t.openTime.replace(/\./g, '-').slice(0, 4) : 'Other';
        return y === selectedYear;
      });
    }

    // Date range filter
    if (startDate) {
      list = list.filter((t) => {
        const d = t.openTime ? t.openTime.slice(0, 10).replace(/\./g, '-') : '';
        return d >= startDate;
      });
    }
    if (endDate) {
      list = list.filter((t) => {
        const d = t.openTime ? t.openTime.slice(0, 10).replace(/\./g, '-') : '';
        return d <= endDate;
      });
    }

    // Sorting (default: newest trade first)
    return [...list].sort((a, b) => {
      const valA = a[sortBy as keyof TradeRecord];
      const valB = b[sortBy as keyof TradeRecord];

      if (sortBy === 'openTime' || sortBy === 'closeTime') {
        const timeA = new Date(String(valA)).getTime();
        const timeB = new Date(String(valB)).getTime();
        if (!isNaN(timeA) && !isNaN(timeB)) {
          return sortDesc ? timeB - timeA : timeA - timeB;
        }
      }

      if (typeof valA === 'string' && typeof valB === 'string') {
        return sortDesc ? valB.localeCompare(valA) : valA.localeCompare(valB);
      }
      const numA = Number(valA ?? 0);
      const numB = Number(valB ?? 0);
      return sortDesc ? numB - numA : numA - numB;
    });
  });

  // Active scope label used across KPI summary, export, and modal headers
  const activeScopeLabel = $derived(
    timeframeMode === 'combined'
      ? `Combined (${selectedTimeframes.map((t) => t.toUpperCase()).join(', ')})`
      : `Timeframe ${selectedTimeframe.toUpperCase()}`
  );

  // KPI Summary recalculation based on currently filtered trades and timeframe
  const summary = $derived(computeSummary(filteredTrades, activeScopeLabel));

  function handleTimeframeChange(newTf: string) {
    selectedTimeframe = newTf;
    customUploadedTrades = null;
    customUploadedStrategy = null;
    customSynergyPortfolio = null;
    timeframeMode = 'single';
    activeStrategyId = `${newTf}-strat-01`;
    handleResetFilters();
  }

  function handleSelectStrategy(strat: StrategyProfile) {
    customUploadedTrades = null;
    customUploadedStrategy = null;
    customSynergyPortfolio = null;
    timeframeMode = 'single';
    selectedTimeframe = strat.timeframe;
    activeStrategyId = strat.id;
    viewMode = 'table';
    handleResetFilters();
  }

  function handleActivateSynergyPortfolio(strategyIds: string[], customTitle: string) {
    customUploadedTrades = null;
    customUploadedStrategy = null;
    const blendedTrades = getTradesForMultipleStrategies(strategyIds);
    customSynergyPortfolio = {
      strategyIds,
      title: customTitle,
      trades: blendedTrades
    };
    timeframeMode = 'combined';
    viewMode = 'table';
    handleResetFilters();
  }

  function handleToggleTimeframeMode(mode: 'single' | 'combined') {
    timeframeMode = mode;
    customUploadedTrades = null;
    customUploadedStrategy = null;
    if (mode === 'single') {
      customSynergyPortfolio = null;
    }
    handleResetFilters();
  }

  function handleMultiTimeframeChange(tfs: string[]) {
    selectedTimeframes = tfs.length > 0 ? tfs : ['m15'];
    customUploadedTrades = null;
    customUploadedStrategy = null;
    customSynergyPortfolio = null;
    handleResetFilters();
  }

  function handleSortChange(column: string) {
    if (sortBy === column) {
      sortDesc = !sortDesc;
    } else {
      sortBy = column;
      sortDesc = true;
    }
  }

  function handleResetFilters() {
    searchQuery = '';
    selectedType = 'ALL';
    selectedOrderMode = 'ALL';
    selectedStatus = 'ALL';
    selectedYear = 'ALL';
    startDate = '';
    endDate = '';
    sortBy = 'openTime';
    sortDesc = true;
  }

  function handleApplyImportedStrategy(strategyFile: StrategyBacktestFile) {
    if (strategyFile && strategyFile.trades && strategyFile.trades.length > 0) {
      selectedTimeframe = strategyFile.timeframe;
      timeframeMode = 'single';
      activeStrategyId = strategyFile.id;
      customSynergyPortfolio = null;

      const normalized = strategyFile.trades.map((t, idx) => normalizeTrade(t, strategyFile.timeframe, idx));
      customUploadedTrades = normalized;

      customUploadedStrategy = {
        id: strategyFile.id,
        timeframe: strategyFile.timeframe,
        rank: strategyFile.rank,
        name: strategyFile.name,
        badgeLabel: strategyFile.badgeLabel || `Rank #${strategyFile.rank}`,
        description: strategyFile.description,
        params: strategyFile.params,
        metrics: strategyFile.metrics
      };

      viewMode = 'table';
      handleResetFilters();
    }
  }

  async function handleSaveImportedStrategyToFile(strategyFile: StrategyBacktestFile): Promise<{ success: boolean; relativePath?: string; error?: string }> {
    try {
      const res = await fetch('/api/save-backtest', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          timeframe: strategyFile.timeframe,
          rank: strategyFile.rank,
          fileData: strategyFile
        })
      });
      if (!res.ok) {
        const errJson = await res.json().catch(() => ({}));
        return { success: false, error: errJson.error || `HTTP error ${res.status}` };
      }
      const data = await res.json();
      return { success: true, relativePath: data.relativePath };
    } catch (err: any) {
      return { success: false, error: err?.message || 'Network error saving file' };
    }
  }

  function handleImportData(newTrades: any[]) {
    if (newTrades && newTrades.length > 0) {
      customUploadedTrades = newTrades.map((t, idx) => normalizeTrade(t, selectedTimeframe, idx));
      customUploadedStrategy = null;
      handleResetFilters();
    }
  }

  function handleExportCsv() {
    const tfSlug = timeframeMode === 'combined'
      ? `combined_${selectedTimeframes.join('_')}`
      : selectedTimeframe;
    const filename = `backtest_${DEFAULT_INSTRUMENT}_${tfSlug}_${new Date().toISOString().slice(0, 10)}.csv`;
    exportTradesToCsv(filteredTrades, filename);
  }
</script>

<!-- 
  Strict Layout Structure:
  h-screen w-screen overflow-hidden ensures absolutely zero global viewport scroll.
  Only the table container inside TradeTable scrolls.
-->
<main class="h-screen w-screen overflow-hidden flex flex-col bg-gradient-to-br from-sky-50 via-sky-100/50 to-blue-50 text-slate-800 relative">
  <!-- Ambient Bright Sky Blue Glow Effects in Background -->
  <div class="absolute top-0 left-1/4 w-96 h-96 bg-sky-300/25 rounded-full blur-3xl pointer-events-none"></div>
  <div class="absolute bottom-0 right-1/4 w-96 h-96 bg-sky-400/20 rounded-full blur-3xl pointer-events-none"></div>

  <!-- Top App Bar / Header with XAUUSD & ClickHouse Timeframe Selector -->
  <Header 
    {summary} 
    {selectedTimeframe}
    {timeframeMode}
    {selectedTimeframes}
    activeStrategy={activeStrategyProfile}
    onTimeframeChange={handleTimeframeChange}
    onToggleTimeframeMode={handleToggleTimeframeMode}
    onMultiTimeframeChange={handleMultiTimeframeChange}
    onOpenStrategyDetails={() => isStrategyDetailModalOpen = true}
    onOpenLeaderboard={() => viewMode = 'leaderboard'}
    onOpenSynergyLab={() => isSynergyLabModalOpen = true}
    onOpenMarketChart={() => viewMode = 'chart'}
    onExportCsv={handleExportCsv}
    onImportData={handleImportData}
    onOpenImportModal={() => isImportModalOpen = true}
  />

  <!-- Top KPI Stats Cards (hidden in chart mode to maximize TradingView canvas) -->
  {#if viewMode !== 'chart'}
    <KpiCards 
      {summary} 
      trades={filteredTrades}
      onOpenStreakModal={(type, mode) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        selectedTradesListModal = null;
        selectedEquityModal = null;
        selectedTrade = null;
        streakParentModalTitle = null;
        selectedStreakModal = { type, trades: filteredTrades, title: activeScopeLabel, mode: mode ?? 'TRADES' };
      }} 
      onOpenEquityModal={(tab) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        selectedTradesListModal = null;
        selectedStreakModal = null;
        selectedTrade = null;
        streakParentModalTitle = null;
        selectedEquityModal = { tab, trades: filteredTrades, title: activeScopeLabel };
      }}
      onOpenAnnualDistributionModal={() => {
        selectedTradesListModal = null;
        selectedEquityModal = null;
        selectedStreakModal = null;
        selectedTrade = null;
        streakParentModalTitle = null;
        isProfitFactorModalOpen = false;
        isAnnualDistributionModalOpen = true;
      }}
      onOpenProfitFactorModal={() => {
        selectedTradesListModal = null;
        selectedEquityModal = null;
        selectedStreakModal = null;
        selectedTrade = null;
        streakParentModalTitle = null;
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = true;
      }}
    />
  {/if}

  <!-- View Mode Toggle + Filter Bar -->
  <div class="flex-none px-6 pb-1 flex items-center gap-3">
    <!-- Segmented toggle pill: Grid | Table | Leaderboard | Chart -->
    <div class="flex items-center bg-white/80 border border-slate-200 rounded-xl p-0.5 shadow-sm gap-0.5 flex-none">
      <button
        onclick={() => viewMode = 'grid'}
        class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-[11px] font-semibold transition-all focus:outline-none
          {viewMode === 'grid'
            ? 'bg-sky-600 text-white shadow-sm'
            : 'text-slate-500 hover:text-sky-600 hover:bg-sky-50'}"
      >
        <LayoutGrid class="w-3.5 h-3.5" />
        Grid
      </button>
      <button
        onclick={() => viewMode = 'table'}
        class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-[11px] font-semibold transition-all focus:outline-none
          {viewMode === 'table'
            ? 'bg-sky-600 text-white shadow-sm'
            : 'text-slate-500 hover:text-sky-600 hover:bg-sky-50'}"
      >
        <TableProperties class="w-3.5 h-3.5" />
        Table
      </button>
      <button
        onclick={() => viewMode = 'leaderboard'}
        class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-[11px] font-semibold transition-all focus:outline-none
          {viewMode === 'leaderboard'
            ? 'bg-amber-600 text-white shadow-sm'
            : 'text-slate-500 hover:text-amber-600 hover:bg-amber-50'}"
      >
        <Trophy class="w-3.5 h-3.5 text-amber-300" />
        Leaderboard
      </button>
      <button
        onclick={() => viewMode = 'chart'}
        class="flex items-center gap-1.5 px-3 py-1.5 rounded-lg text-[11px] font-semibold transition-all focus:outline-none
          {viewMode === 'chart'
            ? 'bg-sky-600 text-white shadow-sm'
            : 'text-slate-500 hover:text-sky-600 hover:bg-sky-50'}"
        title="Interactive TradingView Chart (ClickHouse Candles & Ticks)"
      >
        <CandlestickChart class="w-3.5 h-3.5 {viewMode === 'chart' ? 'text-sky-200' : 'text-sky-600'}" />
        Chart
      </button>
    </div>

    <!-- Filter Bar (active in grid, table, leaderboard modes) -->
    {#if viewMode !== 'chart'}
      <div class="flex-1 min-w-0">
        <FilterBar 
          bind:searchQuery
          bind:selectedType
          bind:selectedOrderMode
          bind:selectedStatus
          bind:selectedYear
          bind:startDate
          bind:endDate
          minDate={dateBounds.min}
          maxDate={dateBounds.max}
          {availableYears}
          totalCount={currentDataset.length}
          filteredCount={filteredTrades.length}
          onResetFilters={handleResetFilters}
        />
      </div>
    {:else}
      <div class="flex-1 flex items-center justify-between px-3 py-1.5 bg-white/70 border border-slate-200 rounded-xl text-xs shadow-2xs">
        <div class="flex items-center gap-2">
          <span class="font-extrabold text-sky-950 flex items-center gap-1.5">
            <CandlestickChart class="w-4 h-4 text-sky-600" />
            TradingView Lightweight Charts
          </span>
          <span class="text-slate-300">•</span>
          <span class="text-slate-600 font-medium">ClickHouse <strong>geonera.candles</strong> & <strong>geonera.ticks</strong></span>
        </div>
        <div class="text-[11px] text-slate-500 hidden sm:block">
          Active: <strong class="text-slate-700">{activeStrategyProfile ? activeStrategyProfile.name : 'All Market Data'}</strong>
          <span class="text-slate-400">({filteredTrades.length} backtest trades available as overlay)</span>
        </div>
      </div>
    {/if}
  </div>

  <!-- Leaderboard View: Quantitative Strategy Ranking -->
  {#if viewMode === 'leaderboard'}
    <div class="flex-1 overflow-y-auto px-6 pb-6 pt-2">
      <StrategyLeaderboard
        {activeStrategyId}
        currentTimeframe={selectedTimeframe}
        onSelectStrategy={handleSelectStrategy}
        onOpenSynergyLab={() => isSynergyLabModalOpen = true}
      />
    </div>
  {/if}

  <!-- Grid View: Monthly heatmap (full remaining height) -->
  {#if viewMode === 'grid'}
    <MonthlyGrid
      trades={filteredTrades}
      fullHeight
      onOpenTradesModal={(trades, title) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        streakParentModalTitle = null;
        selectedTradesListModal = { trades, title };
      }}
      onOpenEquityModal={(tab, trades, title) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        streakParentModalTitle = null;
        selectedEquityModal = { tab, trades, title };
      }}
      onOpenStreakModal={(type, trades, title, mode) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        streakParentModalTitle = null;
        selectedStreakModal = { type, trades, title, mode: mode ?? 'MONTHLY' };
      }}
    />
  {/if}

  <!-- Table View: Hierarchical Year → Month → Trade rows -->
  {#if viewMode === 'table'}
    <TradeTable 
      trades={filteredTrades}
      {sortBy}
      {sortDesc}
      {selectedType}
      {selectedOrderMode}
      {selectedStatus}
      {selectedYear}
      {startDate}
      {endDate}
      onSortChange={handleSortChange}
      onSelectTrade={(trade) => selectedTrade = trade}
      onOpenStreakModal={(type, trades, title) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        streakParentModalTitle = null;
        selectedStreakModal = { type, trades: trades ?? filteredTrades, title: title ?? 'Selected Period', mode: 'TRADES' };
      }}
      onOpenEquityModal={(tab, trades, title) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        streakParentModalTitle = null;
        selectedEquityModal = { tab, trades: trades ?? filteredTrades, title: title ?? 'Selected Period' };
      }}
      onOpenTradesModal={(trades, title) => {
        isAnnualDistributionModalOpen = false;
        isProfitFactorModalOpen = false;
        streakParentModalTitle = null;
        selectedTradesListModal = { trades, title };
      }}
    />
  {/if}

  <!-- Chart View: Interactive TradingView Lightweight Charts with ClickHouse Candles & Ticks -->
  {#if viewMode === 'chart'}
    <div class="flex-1 min-h-0 w-full overflow-hidden px-6 pb-4 pt-1">
      <div class="w-full h-full rounded-2xl overflow-hidden border border-slate-700/60 shadow-2xl">
        <TradingViewChart
          currentTimeframe={selectedTimeframe}
          trades={filteredTrades}
          activeStrategy={activeStrategyProfile}
          onClose={() => viewMode = 'table'}
          onTimeframeChange={handleTimeframeChange}
        />
      </div>
    </div>
  {/if}

  <!-- Transactions Detail List Modal (Opened from Monthly Grid cells, Annual Modal, Streak Modal, or Profit Factor Modal) -->
  <TradesListModal 
    trades={selectedTradesListModal ? selectedTradesListModal.trades : []}
    title={selectedTradesListModal?.title ?? ''}
    isOpen={selectedTradesListModal !== null && streakParentModalTitle === null && selectedEquityModal === null}
    parentModalTitle={isAnnualDistributionModalOpen ? 'Annual Distribution' : (selectedStreakModal !== null && streakParentModalTitle === null ? 'Streak Analysis' : (isProfitFactorModalOpen ? 'Profit Factor Diagnostics' : undefined))}
    onClose={() => {
      selectedTradesListModal = null;
      streakParentModalTitle = null;
    }}
    onSelectTrade={(trade) => selectedTrade = trade}
    onOpenEquityModal={(tab, trades, title) => selectedEquityModal = { tab, trades, title }}
    onOpenStreakModal={(type, trades, title) => {
      streakParentModalTitle = selectedTradesListModal?.title ? `Transactions (${selectedTradesListModal.title})` : 'Transactions Detail';
      selectedStreakModal = { type, trades, title, mode: 'TRADES' };
    }}
  />

  <!-- Trade Detail Modal -->
  <TradeDetailModal 
    trade={selectedTrade} 
    onClose={() => selectedTrade = null} 
  />

  <!-- Streak Frequency & Detailed Distribution Modal -->
  <StreakDetailModal 
    trades={selectedStreakModal ? selectedStreakModal.trades : filteredTrades} 
    initialType={selectedStreakModal ? selectedStreakModal.type : null} 
    initialMode={selectedStreakModal?.mode ?? 'TRADES'}
    scopeTitle={selectedStreakModal?.title ?? activeScopeLabel}
    isOpen={selectedStreakModal !== null && (selectedTradesListModal === null || streakParentModalTitle !== null) && selectedEquityModal === null}
    parentModalTitle={streakParentModalTitle ?? undefined}
    onClose={() => {
      selectedStreakModal = null;
      streakParentModalTitle = null;
    }} 
    onOpenTradesModal={(trades, title) => {
      streakParentModalTitle = null;
      selectedTradesListModal = { trades, title };
    }}
  />

  <!-- Cumulative Equity Growth & Underwater Drawdown Modal -->
  <EquityModal 
    trades={selectedEquityModal ? selectedEquityModal.trades : filteredTrades} 
    initialTab={selectedEquityModal ? selectedEquityModal.tab : null} 
    initialDeposit={summary.initialDeposit}
    scopeTitle={selectedEquityModal?.title ?? activeScopeLabel}
    onClose={() => selectedEquityModal = null} 
  />

  <!-- Annual Net Profit Distribution Modal (Triggered by Win Rate KPI card) -->
  <AnnualDistributionModal 
    trades={filteredTrades}
    isOpen={isAnnualDistributionModalOpen && selectedTradesListModal === null && selectedEquityModal === null && selectedStreakModal === null && !isProfitFactorModalOpen}
    initialDeposit={summary.initialDeposit}
    onClose={() => isAnnualDistributionModalOpen = false}
    onOpenTradesModal={(trades, title) => {
      streakParentModalTitle = null;
      selectedTradesListModal = { trades, title };
    }}
    onOpenEquityModal={(tab, trades, title) => selectedEquityModal = { tab, trades, title }}
  />

  <!-- System Edge & Profit Factor Diagnostics Modal (Triggered by Profit Factor KPI card) -->
  <ProfitFactorModal 
    trades={filteredTrades}
    isOpen={isProfitFactorModalOpen && selectedTradesListModal === null && selectedEquityModal === null && selectedStreakModal === null && !isAnnualDistributionModalOpen}
    scopeTitle={selectedYear !== 'ALL' ? `Year ${selectedYear} (${activeScopeLabel})` : activeScopeLabel}
    onClose={() => isProfitFactorModalOpen = false}
    onOpenTradesModal={(trades, title) => {
      streakParentModalTitle = null;
      selectedTradesListModal = { trades, title };
    }}
  />

  <!-- Strategy Parameter Inspector Modal -->
  <StrategyDetailModal 
    strategy={activeStrategyProfile}
    isOpen={isStrategyDetailModalOpen}
    isActiveInDashboard={true}
    onClose={() => isStrategyDetailModalOpen = false}
    onActivateStrategy={handleSelectStrategy}
  />

  <!-- Cross-Timeframe Multi-Strategy Synergy Combiner Modal -->
  <SynergyCombinerModal 
    isOpen={isSynergyLabModalOpen}
    onClose={() => isSynergyLabModalOpen = false}
    onActivateSynergyPortfolio={handleActivateSynergyPortfolio}
  />

  <!-- Interactive Import Strategy Modal with Timeframe & Rank configuration -->
  <ImportStrategyModal 
    isOpen={isImportModalOpen}
    currentTimeframe={selectedTimeframe}
    onClose={() => isImportModalOpen = false}
    onApplyStrategy={handleApplyImportedStrategy}
    onSaveToSystem={handleSaveImportedStrategyToFile}
  />
</main>
