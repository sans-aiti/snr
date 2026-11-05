<script lang="ts">
  import { 
    Trophy, 
    ArrowUpDown, 
    Check, 
    Info, 
    Search, 
    SlidersHorizontal, 
    Sliders,
    Sparkles, 
    Layers 
  } from 'lucide-svelte';
  import type { StrategyProfile } from '../types/trade';
  import { 
    STRATEGY_CATALOG, 
    getStrategiesForTimeframe, 
    getAllChampionStrategies, 
    getAllStrategies 
  } from '../data/strategyCatalog';
  import { formatCurrency } from '../data/sampleBacktest';
  import StrategyDetailModal from './StrategyDetailModal.svelte';

  interface Props {
    activeStrategyId: string;
    currentTimeframe?: string;
    onSelectStrategy: (strategy: StrategyProfile) => void;
    onOpenSynergyLab?: () => void;
  }

  let { 
    activeStrategyId, 
    currentTimeframe = 'm15', 
    onSelectStrategy,
    onOpenSynergyLab 
  }: Props = $props();

  // Filter state
  let selectedTfFilter = $state<string>('m15');
  let searchQuery = $state('');
  let sortBy = $state<'netProfit' | 'profitFactor' | 'winRate' | 'calmar' | 'sharpe' | 'drawdown'>('netProfit');

  // Modal inspection state
  let inspectedStrategy = $state<StrategyProfile | null>(null);
  let isDetailModalOpen = $state(false);

  // Sync selectedTfFilter with currentTimeframe when prop updates
  $effect(() => {
    if (currentTimeframe && selectedTfFilter !== 'ALL' && selectedTfFilter !== 'CHAMPIONS') {
      selectedTfFilter = currentTimeframe;
    }
  });

  const rawList = $derived.by<StrategyProfile[]>(() => {
    if (selectedTfFilter === 'CHAMPIONS') {
      return getAllChampionStrategies();
    }
    if (selectedTfFilter === 'ALL') {
      return getAllStrategies();
    }
    return getStrategiesForTimeframe(selectedTfFilter);
  });

  const filteredAndSortedList = $derived.by<StrategyProfile[]>(() => {
    let list = rawList;

    if (searchQuery.trim()) {
      const q = searchQuery.toLowerCase().trim();
      list = list.filter((s) => 
        s.name.toLowerCase().includes(q) || 
        s.id.toLowerCase().includes(q) || 
        s.timeframe.toLowerCase().includes(q) ||
        s.params.entryFilter.toLowerCase().includes(q)
      );
    }

    return [...list].sort((a, b) => {
      if (sortBy === 'netProfit') return b.metrics.netProfit - a.metrics.netProfit;
      if (sortBy === 'profitFactor') return b.metrics.profitFactor - a.metrics.profitFactor;
      if (sortBy === 'winRate') return b.metrics.winRate - a.metrics.winRate;
      if (sortBy === 'calmar') return b.metrics.calmarRatio - a.metrics.calmarRatio;
      if (sortBy === 'sharpe') return b.metrics.sharpeRatio - a.metrics.sharpeRatio;
      if (sortBy === 'drawdown') return a.metrics.maxDrawdown - b.metrics.maxDrawdown; // lowest DD first
      return 0;
    });
  });

  function openDetails(strat: StrategyProfile) {
    inspectedStrategy = strat;
    isDetailModalOpen = true;
  }
</script>

<div class="space-y-4">
  <!-- Top Banner & Navigation Header -->
  <div class="bg-gradient-to-r from-sky-900 via-sky-800 to-indigo-950 rounded-2xl p-5 text-white shadow-md border border-sky-700/60 flex flex-wrap items-center justify-between gap-4">
    <div class="flex items-center gap-3.5">
      <div class="p-3 bg-amber-400/20 text-amber-300 rounded-xl border border-amber-400/30">
        <Trophy class="w-6 h-6" />
      </div>
      <div>
        <div class="flex items-center gap-2">
          <h2 class="text-lg font-black tracking-tight text-white">
            Quantitative Strategy Leaderboard
          </h2>
          <span class="px-2 py-0.5 rounded-full text-[11px] font-bold bg-sky-500/30 text-sky-200 border border-sky-400/40">
            {filteredAndSortedList.length} Tested Profiles
          </span>
        </div>
        <p class="text-xs text-sky-200 mt-0.5 max-w-xl">
          Ranked trade-ledger strategies derived from Optuna Bayesian hyperparameter optimization. Select any champion to monitor its complete transaction ledger, equity curve, and streak profile.
        </p>
      </div>
    </div>

    {#if onOpenSynergyLab}
      <button
        type="button"
        onclick={onOpenSynergyLab}
        class="inline-flex items-center gap-2 px-3.5 py-2 rounded-xl bg-gradient-to-r from-emerald-500 to-teal-600 hover:from-emerald-600 hover:to-teal-700 text-white font-bold text-xs shadow-md border border-emerald-400/40 transition-all cursor-pointer hover:scale-102"
      >
        <Sparkles class="w-4 h-4 text-amber-300" />
        <span>Multi-Strategy Synergy Lab 🧬</span>
      </button>
    {/if}
  </div>

  <!-- Filter & Controls Toolbar -->
  <div class="bg-white rounded-xl border border-sky-200 p-3.5 shadow-2xs flex flex-wrap items-center justify-between gap-3 text-xs">
    <div class="flex flex-wrap items-center gap-2.5">
      <!-- Timeframe Scope Dropdown -->
      <div class="flex items-center gap-1.5">
        <span class="font-bold text-slate-500 text-[11px]">Timeframe:</span>
        <select
          bind:value={selectedTfFilter}
          class="px-2.5 py-1.5 rounded-lg border border-sky-300 bg-sky-50/70 font-bold text-sky-950 text-xs focus:outline-none focus:ring-1 focus:ring-sky-500 cursor-pointer shadow-2xs"
        >
          <option value="CHAMPIONS">🏆 All Timeframes (Champions Only)</option>
          <option value="ALL">🌐 All Strategies (Complete Catalog)</option>
          <option disabled>──────────</option>
          <option value="m1">M1 (1 Minute)</option>
          <option value="m2">M2 (2 Minutes)</option>
          <option value="m3">M3 (3 Minutes)</option>
          <option value="m4">M4 (4 Minutes)</option>
          <option value="m5">M5 (5 Minutes)</option>
          <option value="m6">M6 (6 Minutes)</option>
          <option value="m10">M10 (10 Minutes)</option>
          <option value="m12">M12 (12 Minutes)</option>
          <option value="m15">M15 (15 Minutes)</option>
          <option value="m20">M20 (20 Minutes)</option>
          <option value="m30">M30 (30 Minutes)</option>
          <option value="h1">H1 (1 Hour)</option>
          <option value="h2">H2 (2 Hours)</option>
          <option value="h3">H3 (3 Hours)</option>
          <option value="h4">H4 (4 Hours)</option>
          <option value="h6">H6 (6 Hours)</option>
          <option value="h8">H8 (8 Hours)</option>
          <option value="h12">H12 (12 Hours)</option>
          <option value="d1">D1 (1 Day / Daily)</option>
        </select>
      </div>

      <!-- Search Input -->
      <div class="relative">
        <Search class="w-3.5 h-3.5 absolute left-2.5 top-1/2 -translate-y-1/2 text-slate-400" />
        <input
          type="text"
          bind:value={searchQuery}
          placeholder="Filter strategy or filter..."
          class="pl-8 pr-3 py-1.5 rounded-lg border border-slate-300 bg-white text-slate-700 text-xs focus:outline-none focus:ring-1 focus:ring-sky-500 w-48 shadow-2xs"
        />
      </div>
    </div>

    <!-- Sort Dropdown -->
    <div class="flex items-center gap-1.5">
      <span class="font-bold text-slate-500 text-[11px]">Sort By:</span>
      <select
        bind:value={sortBy}
        class="px-2.5 py-1.5 rounded-lg border border-slate-300 bg-white font-bold text-slate-700 text-xs focus:outline-none focus:ring-1 focus:ring-sky-500 cursor-pointer shadow-2xs"
      >
        <option value="netProfit">Highest Net PnL ($)</option>
        <option value="profitFactor">Highest Profit Factor</option>
        <option value="winRate">Highest Win Rate (%)</option>
        <option value="calmar">Highest Calmar Ratio</option>
        <option value="sharpe">Highest Sharpe Ratio</option>
        <option value="drawdown">Lowest Max Drawdown</option>
      </select>
    </div>
  </div>

  <!-- Leaderboard Table Card -->
  <div class="rounded-xl border border-sky-200 bg-white overflow-hidden shadow-xs">
    <div class="px-4 py-2 bg-sky-50/60 border-b border-sky-100 flex items-center justify-between text-[11px] text-slate-500">
      <div class="flex items-center gap-1.5">
        <span class="inline-block w-1.5 h-1.5 rounded-full bg-sky-500"></span>
        <span class="font-medium text-sky-900">Click any strategy row to inspect its Optuna parameters, Bayesian profile, and export options.</span>
      </div>
      <span class="font-mono text-[10.5px] text-slate-400">
        Showing {filteredAndSortedList.length} strategies
      </span>
    </div>
    <div class="overflow-x-auto">
      <table class="w-full text-left border-collapse text-xs">
        <thead class="bg-gradient-to-r from-sky-100/90 via-sky-50 to-white text-sky-950 font-bold text-[11px] border-b border-sky-200">
          <tr>
            <th class="py-3 px-3 text-center w-12">Rank</th>
            <th class="py-3 px-3 text-center w-14">TF</th>
            <th class="py-3 px-3.5">Strategy Profile & Model</th>
            <th class="py-3 px-3.5 text-right">Net PnL</th>
            <th class="py-3 px-3 text-center">Profit Factor</th>
            <th class="py-3 px-3 text-center">Win Rate</th>
            <th class="py-3 px-3 text-center">Total Trades</th>
            <th class="py-3 px-3 text-center">Target R:R</th>
            <th class="py-3 px-3 text-center">Compression</th>
            <th class="py-3 px-3 text-center">Calmar</th>
            <th class="py-3 px-4 text-center w-36">Action</th>
          </tr>
        </thead>
        <tbody class="divide-y divide-sky-100 font-mono text-slate-700">
          {#if filteredAndSortedList.length === 0}
            <tr>
              <td colspan="11" class="py-12 text-center text-slate-500 font-sans">
                No strategies found matching your search criteria.
              </td>
            </tr>
          {:else}
            {#each filteredAndSortedList as strat (strat.id)}
              {@const isActive = strat.id === activeStrategyId}
              <!-- svelte-ignore a11y_click_events_have_key_events -->
              <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
              <tr 
                onclick={() => openDetails(strat)}
                class="hover:bg-sky-100/70 hover:shadow-xs transition-all cursor-pointer group {isActive ? 'bg-sky-100/60 font-medium' : ''}"
                title="Click row to view complete parameters & Optuna details for {strat.name}"
              >
                <!-- Rank Badge -->
                <td class="py-3 px-3 text-center">
                  {#if strat.rank === 1}
                    <span class="inline-flex items-center justify-center w-6 h-6 rounded-full bg-amber-400 text-amber-950 font-black text-[11px] shadow-2xs border border-amber-300 group-hover:scale-105 transition-transform">
                      #1
                    </span>
                  {:else if strat.rank === 2}
                    <span class="inline-flex items-center justify-center w-6 h-6 rounded-full bg-sky-200 text-sky-900 font-bold text-[11px] border border-sky-300 group-hover:scale-105 transition-transform">
                      #2
                    </span>
                  {:else if strat.rank === 3}
                    <span class="inline-flex items-center justify-center w-6 h-6 rounded-full bg-slate-200 text-slate-800 font-bold text-[11px] border border-slate-300 group-hover:scale-105 transition-transform">
                      #3
                    </span>
                  {:else}
                    <span class="text-slate-400 font-bold text-[11px]">
                      #{strat.rank}
                    </span>
                  {/if}
                </td>

                <!-- Timeframe Badge -->
                <td class="py-3 px-3 text-center font-sans font-bold">
                  <span class="px-1.5 py-0.5 rounded text-[10.5px] uppercase font-mono font-bold bg-slate-100 text-slate-700 border border-slate-200 group-hover:bg-white group-hover:border-sky-300 transition-colors">
                    {strat.timeframe}
                  </span>
                </td>

                <!-- Strategy Name & ID -->
                <td class="py-3 px-3.5 font-sans">
                  <div class="font-bold text-sky-950 flex items-center gap-1.5 group-hover:text-sky-700 transition-colors">
                    <span>{strat.name}</span>
                    {#if isActive}
                      <span class="px-1.5 py-0.2 rounded-full text-[9.5px] font-black uppercase tracking-wider bg-emerald-600 text-white shadow-2xs">
                        Active
                      </span>
                    {/if}
                  </div>
                  <div class="text-[10.5px] text-slate-500 flex items-center gap-2 mt-0.5">
                    <span class="font-mono text-slate-600">{strat.id}</span>
                    <span class="text-slate-300">•</span>
                    <span>Optuna Trial #{strat.params.optunaTrial}</span>
                    <span class="text-slate-300">•</span>
                    <span>Tgt: {strat.params.targetMonthlyTrades || 15} trd/mo</span>
                  </div>
                </td>

                <!-- Net PnL -->
                <td class="py-3 px-3.5 text-right font-bold whitespace-nowrap {strat.metrics.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
                  {formatCurrency(strat.metrics.netProfit)}
                  <span class="text-[10px] text-slate-400 font-normal block font-sans">
                    DD: {formatCurrency(-Math.abs(strat.metrics.maxDrawdown))}
                  </span>
                </td>

                <!-- Profit Factor -->
                <td class="py-3 px-3 text-center font-bold">
                  <span class="px-1.5 py-0.5 rounded text-[11px] font-mono {strat.metrics.profitFactor >= 1.30 ? 'bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-slate-100 text-slate-700'}">
                    {strat.metrics.profitFactor.toFixed(2)}
                  </span>
                </td>

                <!-- Win Rate -->
                <td class="py-3 px-3 text-center">
                  <span class="font-bold text-sky-950">{strat.metrics.winRate}%</span>
                </td>

                <!-- Total Trades -->
                <td class="py-3 px-3 text-center font-mono text-slate-600">
                  {strat.metrics.totalTrades.toLocaleString()}
                </td>

                <!-- Target R:R -->
                <td class="py-3 px-3 text-center">
                  <span class="px-1.5 py-0.5 rounded text-[10.5px] font-mono font-bold bg-sky-100 text-sky-800 border border-sky-200">
                    {strat.params.targetRR}R
                  </span>
                </td>

                <!-- Compression Required -->
                <td class="py-3 px-3 text-center font-sans">
                  {#if strat.params.compressionRequired}
                    <span class="px-1.5 py-0.5 rounded text-[10px] font-bold bg-indigo-100 text-indigo-800 border border-indigo-200">
                      TRUE
                    </span>
                  {:else}
                    <span class="px-1.5 py-0.5 rounded text-[10px] font-medium bg-slate-100 text-slate-500">
                      FALSE
                    </span>
                  {/if}
                </td>

                <!-- Calmar Ratio -->
                <td class="py-3 px-3 text-center font-bold text-sky-900 font-mono">
                  {strat.metrics.calmarRatio.toFixed(2)}
                </td>

                <!-- Action Buttons -->
                <td class="py-3 px-4 text-center font-sans">
                  <!-- svelte-ignore a11y_click_events_have_key_events -->
                  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
                  <div 
                    class="inline-flex items-center gap-1.5"
                    onclick={(e) => e.stopPropagation()}
                    role="presentation"
                  >
                    {#if isActive}
                      <span class="px-2.5 py-1 rounded-md text-[11px] font-bold bg-emerald-100 text-emerald-800 border border-emerald-300 shadow-2xs flex items-center gap-1">
                        <Check class="w-3 h-3" />
                        Active
                      </span>
                    {:else}
                      <button
                        type="button"
                        onclick={(e) => {
                          e.stopPropagation();
                          onSelectStrategy(strat);
                        }}
                        class="px-2.5 py-1 rounded-md text-[11px] font-bold bg-sky-600 hover:bg-sky-700 text-white shadow-2xs transition-colors cursor-pointer"
                        title="Activate this strategy in dashboard"
                      >
                        Select
                      </button>
                    {/if}

                    <button
                      type="button"
                      onclick={(e) => {
                        e.stopPropagation();
                        openDetails(strat);
                      }}
                      class="px-2 py-1 rounded-md text-[11px] font-bold bg-white hover:bg-sky-100 text-slate-700 border border-slate-300 shadow-2xs transition-colors cursor-pointer group-hover:border-sky-400 group-hover:text-sky-900"
                      title="Inspect strategy parameters"
                    >
                      Details
                    </button>
                  </div>
                </td>
              </tr>
            {/each}
          {/if}
        </tbody>
      </table>
    </div>
  </div>
</div>

<!-- Strategy Parameter Inspector Modal -->
<StrategyDetailModal
  strategy={inspectedStrategy}
  isOpen={isDetailModalOpen}
  isActiveInDashboard={inspectedStrategy?.id === activeStrategyId}
  onClose={() => isDetailModalOpen = false}
  onActivateStrategy={(s) => {
    onSelectStrategy(s);
  }}
/>
