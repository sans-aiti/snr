<script lang="ts">
  import { 
    Activity, 
    Upload, 
    Download, 
    Layers, 
    ShieldCheck,
    Coins,
    Clock,
    ChevronDown,
    Check,
    SlidersHorizontal,
    Sparkles,
    RotateCcw,
    X,
    Trophy,
    CandlestickChart
  } from 'lucide-svelte';
  import type { BacktestSummary, TradeRecord, StrategyProfile } from '../types/trade';
  import { 
    TIMEFRAMES, 
    DEFAULT_INSTRUMENT, 
    PRESET_TIMEFRAME_MIXES,
    type TimeframeMixPreset 
  } from '../data/sampleBacktest';

  interface Props {
    summary: BacktestSummary;
    selectedTimeframe: string;
    timeframeMode?: 'single' | 'combined';
    selectedTimeframes?: string[];
    activeStrategy?: StrategyProfile | null;
    onTimeframeChange: (tf: string) => void;
    onToggleTimeframeMode?: (mode: 'single' | 'combined') => void;
    onMultiTimeframeChange?: (tfs: string[]) => void;
    onOpenStrategyDetails?: () => void;
    onOpenLeaderboard?: () => void;
    onOpenSynergyLab?: () => void;
    onOpenMarketChart?: () => void;
    onExportCsv: () => void;
    onImportData?: (trades: TradeRecord[]) => void;
    onOpenImportModal?: () => void;
  }

  let { 
    summary, 
    selectedTimeframe, 
    timeframeMode = 'single',
    selectedTimeframes = ['m15', 'h1'],
    activeStrategy = null,
    onTimeframeChange, 
    onToggleTimeframeMode,
    onMultiTimeframeChange,
    onOpenStrategyDetails,
    onOpenLeaderboard,
    onOpenSynergyLab,
    onOpenMarketChart,
    onExportCsv, 
    onImportData,
    onOpenImportModal 
  }: Props = $props();

  let fileInput: HTMLInputElement;
  let isMultiTfPopoverOpen = $state(false);

  async function handleFileUpload(event: Event) {
    const target = event.target as HTMLInputElement;
    const file = target.files?.[0];
    if (!file) return;

    try {
      if (!file.name.endsWith('.json')) {
        alert('Supported format: .json (backtest record array).');
        return;
      }
      const parsed = JSON.parse(await file.text());
      onImportData(Array.isArray(parsed) ? parsed : parsed.trades ?? []);
    } catch (err) {
      alert('Failed to read backtest file: ' + err);
    } finally {
      target.value = '';
    }
  }

  // Quick preset timeframes for quick access in single mode
  const quickTimeframes = ['m1', 'm5', 'm15', 'm30', 'h1', 'h4', 'd1'];

  // Categorized timeframes for Multi-TF selection
  const minuteTfs = TIMEFRAMES.filter((t) => t.name.startsWith('m'));
  const hourTfs = TIMEFRAMES.filter((t) => t.name.startsWith('h'));
  const dailyTfs = TIMEFRAMES.filter((t) => t.name.startsWith('d'));

  function toggleTimeframe(tf: string) {
    if (selectedTimeframes.includes(tf)) {
      if (selectedTimeframes.length > 1) {
        onMultiTimeframeChange?.(selectedTimeframes.filter((t) => t !== tf));
      }
    } else {
      onMultiTimeframeChange?.([...selectedTimeframes, tf]);
    }
  }

  function applyPreset(preset: TimeframeMixPreset) {
    onMultiTimeframeChange?.([...preset.timeframes]);
  }

  function selectAllTimeframes() {
    onMultiTimeframeChange?.(TIMEFRAMES.map((t) => t.name));
  }

  function resetToDefaultMix() {
    onMultiTimeframeChange?.(['m15', 'h1']);
  }

  function isPresetActive(preset: TimeframeMixPreset): boolean {
    if (preset.timeframes.length !== selectedTimeframes.length) return false;
    return preset.timeframes.every((t) => selectedTimeframes.includes(t));
  }
</script>

<header class="flex-none bg-white/90 border-b border-sky-200 px-6 py-3 backdrop-blur-md shadow-xs z-30">
  <div class="flex flex-wrap items-center justify-between gap-4">
    <!-- Left: Brand, Instrument & Strategy Info -->
    <div class="flex items-center gap-4">
      <div class="flex items-center justify-center w-10 h-10 rounded-xl bg-gradient-to-br from-sky-400 via-sky-500 to-sky-600 shadow-md shadow-sky-400/30 text-white">
        <Activity class="w-6 h-6 stroke-[2.5]" />
      </div>
      <div>
        <div class="flex items-center gap-2.5">
          <h1 class="text-lg font-extrabold tracking-tight text-sky-950 flex items-center gap-2">
            <span>Geonera</span>
            <!-- Fixed Instrument Badge: XAUUSD -->
            <span class="px-2.5 py-0.5 text-xs font-black tracking-wide rounded-full bg-amber-100 text-amber-900 border border-amber-300 flex items-center gap-1 shadow-2xs">
              <Coins class="w-3.5 h-3.5 text-amber-600" />
              {DEFAULT_INSTRUMENT}
            </span>
          </h1>
        </div>
        <div class="flex flex-wrap items-center gap-2 text-xs text-slate-500 mt-1">
          {#if activeStrategy}
            <button
              type="button"
              onclick={onOpenStrategyDetails}
              class="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full font-bold text-[11px] border transition-all cursor-pointer shadow-2xs hover:scale-101 {activeStrategy.rank === 1 ? 'bg-amber-50 text-amber-950 border-amber-300 hover:bg-amber-100' : 'bg-sky-50 text-sky-950 border-sky-300 hover:bg-sky-100'}"
              title="Click to inspect Optuna Hyperparameters"
            >
              <span class="w-2 h-2 rounded-full {activeStrategy.rank === 1 ? 'bg-amber-500' : 'bg-sky-500'} animate-pulse"></span>
              <span>{activeStrategy.badgeLabel || `#${activeStrategy.rank}`} {activeStrategy.name}</span>
              <span class="text-slate-500 font-mono text-[10px]">({activeStrategy.params.targetRR}R • PF {activeStrategy.metrics.profitFactor.toFixed(2)})</span>
              <span class="text-[10px] text-sky-700 font-semibold underline ml-0.5">Params ⚙️</span>
            </button>
          {:else}
            <span class="flex items-center gap-1 text-sky-700 font-semibold">
              <Layers class="w-3.5 h-3.5 text-sky-500" />
              {summary.strategyName}
            </span>
          {/if}
          <span class="text-sky-300 hidden sm:inline">•</span>
          <span>Period: <strong class="text-slate-700 font-medium">{summary.period}</strong></span>
          <span class="text-sky-300 hidden sm:inline">•</span>
          <span class="flex items-center gap-1 text-emerald-700 font-semibold">
            <ShieldCheck class="w-3.5 h-3.5 text-emerald-600" />
            Deposit: <strong>${summary.initialDeposit.toLocaleString()}</strong>
          </span>
        </div>
      </div>
    </div>

    <!-- Center/Right: Timeframe Selector (Single vs Combined Multi-TF) & Actions -->
    <div class="flex items-center gap-3">
      
      <!-- Mode Toggle: Single TF vs Multi-TF Combined -->
      <div class="flex items-center bg-sky-100/70 p-0.5 rounded-xl border border-sky-200 text-xs shadow-2xs">
        <button
          type="button"
          onclick={() => onToggleTimeframeMode?.('single')}
          class="flex items-center gap-1 px-2.5 py-1 rounded-lg font-bold transition-all cursor-pointer {timeframeMode === 'single' ? 'bg-sky-600 text-white shadow-xs' : 'text-slate-600 hover:text-sky-950 hover:bg-white/50'}"
          title="Analyze an individual timeframe"
        >
          <Clock class="w-3.5 h-3.5" />
          <span>Single TF</span>
        </button>

        <button
          type="button"
          onclick={() => {
            onToggleTimeframeMode?.('combined');
            if (timeframeMode !== 'combined') isMultiTfPopoverOpen = true;
          }}
          class="flex items-center gap-1 px-2.5 py-1 rounded-lg font-bold transition-all cursor-pointer {timeframeMode === 'combined' ? 'bg-indigo-600 text-white shadow-xs' : 'text-slate-600 hover:text-indigo-950 hover:bg-white/50'}"
          title="Blend multiple timeframes into a unified portfolio"
        >
          <Layers class="w-3.5 h-3.5" />
          <span>Combined Multi-TF</span>
          <span class="px-1.5 py-0.2 rounded-full text-[10px] font-mono font-black {timeframeMode === 'combined' ? 'bg-indigo-500/80 text-white' : 'bg-sky-200/80 text-sky-800'}">
            {selectedTimeframes.length}
          </span>
        </button>
      </div>

      <!-- Mode 1: Single Timeframe Selector Bar -->
      {#if timeframeMode === 'single'}
        <div class="flex items-center bg-sky-50 border border-sky-200 rounded-xl p-1 shadow-2xs">
          <!-- Quick Timeframe Pills -->
          <div class="flex items-center gap-0.5">
            {#each quickTimeframes as tf}
              <button
                type="button"
                onclick={() => onTimeframeChange(tf)}
                class="px-2 py-1 rounded-lg text-xs font-bold transition-all uppercase cursor-pointer {selectedTimeframe === tf ? 'bg-sky-500 text-white shadow-xs scale-105' : 'text-slate-600 hover:text-sky-900 hover:bg-sky-100'}"
              >
                {tf}
              </button>
            {/each}
          </div>

          <!-- Full 19 Timeframes Dropdown from ClickHouse -->
          <div class="ml-1 pl-1 border-l border-sky-200">
            <select
              value={selectedTimeframe}
              onchange={(e) => onTimeframeChange((e.target as HTMLSelectElement).value)}
              class="bg-white border border-sky-200 rounded-lg px-2 py-1 text-xs text-sky-950 font-bold focus:outline-none focus:border-sky-500 cursor-pointer shadow-2xs"
              title="Select one of 19 ClickHouse timeframes"
            >
              {#each TIMEFRAMES as tf}
                <option value={tf.name}>
                  {tf.name.toUpperCase()} ({tf.label})
                </option>
              {/each}
            </select>
          </div>
        </div>
      {:else}
        <!-- Mode 2: Multi-Timeframe Blend Control with Popover -->
        <div class="relative">
          <button
            type="button"
            onclick={() => isMultiTfPopoverOpen = !isMultiTfPopoverOpen}
            class="flex items-center gap-2 bg-gradient-to-r from-indigo-50 via-white to-sky-50 hover:from-indigo-100/70 border border-indigo-300 rounded-xl px-3 py-1.5 shadow-2xs text-xs font-bold text-indigo-950 transition-all cursor-pointer"
            title="Configure combined timeframe portfolio mix"
          >
            <span class="w-2 h-2 rounded-full bg-indigo-500 shadow-2xs"></span>
            <span>Mix ({selectedTimeframes.length} TFs):</span>
            <div class="flex items-center gap-1">
              {#each selectedTimeframes.slice(0, 4) as tf}
                <span class="px-1.5 py-0.2 rounded bg-indigo-100 text-indigo-800 text-[10.5px] font-mono font-extrabold uppercase border border-indigo-200">
                  {tf}
                </span>
              {/each}
              {#if selectedTimeframes.length > 4}
                <span class="text-[10px] text-indigo-600 font-extrabold">
                  +{selectedTimeframes.length - 4} more
                </span>
              {/if}
            </div>
            <ChevronDown class="w-3.5 h-3.5 text-indigo-600 transition-transform {isMultiTfPopoverOpen ? 'rotate-180' : ''}" />
          </button>

          <!-- Multi-Timeframe Config Popover Dropdown -->
          {#if isMultiTfPopoverOpen}
            <!-- Backdrop click listener -->
            <!-- svelte-ignore a11y_click_events_have_key_events -->
            <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
            <div 
              class="fixed inset-0 z-40" 
              onclick={() => isMultiTfPopoverOpen = false}
              role="presentation"
            ></div>

            <!-- Popover Card -->
            <div class="absolute right-0 top-full mt-2 w-[520px] max-w-[94vw] bg-white border border-indigo-200 rounded-2xl shadow-2xl shadow-indigo-950/20 p-4 z-50 flex flex-col gap-3.5 text-slate-800">
              <!-- Popover Header -->
              <div class="flex items-center justify-between border-b border-indigo-100 pb-2.5">
                <div class="flex items-center gap-2">
                  <div class="p-1.5 rounded-lg bg-indigo-100 text-indigo-700">
                    <Layers class="w-4 h-4" />
                  </div>
                  <div>
                    <h3 class="text-xs sm:text-sm font-extrabold text-indigo-950 flex items-center gap-2">
                      <span>Multi-Timeframe Portfolio Blending</span>
                      <span class="px-2 py-0.5 rounded-full text-[10.5px] bg-indigo-100 text-indigo-800 font-mono font-bold">
                        {selectedTimeframes.length} of 19 Active
                      </span>
                    </h3>
                    <p class="text-[10.5px] text-slate-500 font-medium">
                      Combine trade streams into a single unified account to test cross-timeframe return & drawdown smoothing
                    </p>
                  </div>
                </div>
                <button
                  type="button"
                  onclick={() => isMultiTfPopoverOpen = false}
                  class="p-1 rounded-lg text-slate-400 hover:text-slate-700 hover:bg-slate-100 transition-colors cursor-pointer"
                >
                  <X class="w-4 h-4" />
                </button>
              </div>

              <!-- Strategic Presets Row -->
              <div>
                <span class="text-[10px] font-bold text-slate-400 uppercase tracking-wider block mb-1.5 flex items-center gap-1">
                  <Sparkles class="w-3 h-3 text-amber-500" />
                  <span>Strategic Presets:</span>
                </span>
                <div class="flex flex-wrap items-center gap-1.5">
                  {#each PRESET_TIMEFRAME_MIXES as preset}
                    <button
                      type="button"
                      onclick={() => applyPreset(preset)}
                      class="px-2.5 py-1 rounded-lg text-xs font-bold transition-all cursor-pointer border {isPresetActive(preset) ? 'bg-indigo-600 text-white border-indigo-600 shadow-xs' : 'bg-indigo-50/70 hover:bg-indigo-100/70 text-indigo-900 border-indigo-200'}"
                      title={preset.description}
                    >
                      {preset.name}
                    </button>
                  {/each}
                  <button
                    type="button"
                    onclick={selectAllTimeframes}
                    class="px-2.5 py-1 rounded-lg text-xs font-bold bg-white hover:bg-slate-50 text-slate-700 border border-slate-300 transition-all cursor-pointer"
                  >
                    Select All
                  </button>
                  <button
                    type="button"
                    onclick={resetToDefaultMix}
                    class="px-2.5 py-1 rounded-lg text-xs font-bold bg-white hover:bg-slate-50 text-slate-700 border border-slate-300 transition-all cursor-pointer flex items-center gap-1"
                  >
                    <RotateCcw class="w-3 h-3 text-slate-500" />
                    <span>Reset</span>
                  </button>
                </div>
              </div>

              <!-- Grouped Timeframe Chips -->
              <div class="space-y-2.5 bg-slate-50/70 p-3 rounded-xl border border-slate-200/80 max-h-56 overflow-y-auto">
                <!-- Group 1: Minutes (11) -->
                <div>
                  <span class="text-[10px] font-bold text-slate-500 uppercase tracking-wider block mb-1">
                    Minutes ({minuteTfs.length})
                  </span>
                  <div class="flex flex-wrap gap-1">
                    {#each minuteTfs as tf}
                      <button
                        type="button"
                        onclick={() => toggleTimeframe(tf.name)}
                        class="px-2 py-1 rounded-md text-[11px] font-mono font-bold transition-all cursor-pointer border flex items-center gap-1 {selectedTimeframes.includes(tf.name) ? 'bg-indigo-600 text-white border-indigo-600 shadow-2xs scale-102' : 'bg-white hover:bg-indigo-50 text-slate-700 border-slate-200'}"
                      >
                        {#if selectedTimeframes.includes(tf.name)}
                          <Check class="w-3 h-3 stroke-[3]" />
                        {/if}
                        <span>{tf.name.toUpperCase()}</span>
                      </button>
                    {/each}
                  </div>
                </div>

                <!-- Group 2: Hours (7) -->
                <div>
                  <span class="text-[10px] font-bold text-slate-500 uppercase tracking-wider block mb-1">
                    Hours ({hourTfs.length})
                  </span>
                  <div class="flex flex-wrap gap-1">
                    {#each hourTfs as tf}
                      <button
                        type="button"
                        onclick={() => toggleTimeframe(tf.name)}
                        class="px-2 py-1 rounded-md text-[11px] font-mono font-bold transition-all cursor-pointer border flex items-center gap-1 {selectedTimeframes.includes(tf.name) ? 'bg-indigo-600 text-white border-indigo-600 shadow-2xs scale-102' : 'bg-white hover:bg-indigo-50 text-slate-700 border-slate-200'}"
                      >
                        {#if selectedTimeframes.includes(tf.name)}
                          <Check class="w-3 h-3 stroke-[3]" />
                        {/if}
                        <span>{tf.name.toUpperCase()}</span>
                      </button>
                    {/each}
                  </div>
                </div>

                <!-- Group 3: Daily (1) -->
                <div>
                  <span class="text-[10px] font-bold text-slate-500 uppercase tracking-wider block mb-1">
                    Daily ({dailyTfs.length})
                  </span>
                  <div class="flex flex-wrap gap-1">
                    {#each dailyTfs as tf}
                      <button
                        type="button"
                        onclick={() => toggleTimeframe(tf.name)}
                        class="px-2 py-1 rounded-md text-[11px] font-mono font-bold transition-all cursor-pointer border flex items-center gap-1 {selectedTimeframes.includes(tf.name) ? 'bg-indigo-600 text-white border-indigo-600 shadow-2xs scale-102' : 'bg-white hover:bg-indigo-50 text-slate-700 border-slate-200'}"
                      >
                        {#if selectedTimeframes.includes(tf.name)}
                          <Check class="w-3 h-3 stroke-[3]" />
                        {/if}
                        <span>{tf.name.toUpperCase()} ({tf.label})</span>
                      </button>
                    {/each}
                  </div>
                </div>
              </div>

              <!-- Popover Footer -->
              <div class="flex items-center justify-between pt-1 text-xs">
                <span class="text-[11px] text-indigo-900 font-semibold">
                  Active: <strong class="font-bold text-indigo-700">{selectedTimeframes.length} timeframes</strong> blended
                </span>
                <button
                  type="button"
                  onclick={() => isMultiTfPopoverOpen = false}
                  class="px-4 py-1.5 rounded-lg bg-indigo-600 hover:bg-indigo-700 text-white font-bold transition-all cursor-pointer shadow-xs"
                >
                  Apply & Close
                </button>
              </div>
            </div>
          {/if}
        </div>
      {/if}

      <!-- Leaderboard & Synergy Lab Triggers -->
      {#if onOpenLeaderboard}
        <button
          type="button"
          onclick={onOpenLeaderboard}
          class="px-2.5 py-1.5 rounded-lg text-xs font-bold text-amber-900 bg-amber-50 hover:bg-amber-100 border border-amber-300 transition-all flex items-center gap-1.5 shadow-2xs cursor-pointer hover:scale-102"
          title="View Strategy Leaderboard"
        >
          <Trophy class="w-3.5 h-3.5 text-amber-600" />
          <span class="hidden sm:inline">Leaderboard</span>
        </button>
      {/if}

      {#if onOpenSynergyLab}
        <button
          type="button"
          onclick={onOpenSynergyLab}
          class="px-2.5 py-1.5 rounded-lg text-xs font-bold text-emerald-900 bg-emerald-50 hover:bg-emerald-100 border border-emerald-300 transition-all flex items-center gap-1.5 shadow-2xs cursor-pointer hover:scale-102"
          title="Multi-Strategy Cross-Timeframe Synergy Lab"
        >
          <Sparkles class="w-3.5 h-3.5 text-emerald-600" />
          <span class="hidden sm:inline">Synergy Lab 🧬</span>
        </button>
      {/if}

      {#if onOpenMarketChart}
        <button
          type="button"
          onclick={onOpenMarketChart}
          class="px-2.5 py-1.5 rounded-lg text-xs font-bold text-sky-900 bg-gradient-to-r from-sky-50 to-blue-50 hover:from-sky-100 hover:to-blue-100 border border-sky-300 transition-all flex items-center gap-1.5 shadow-2xs cursor-pointer hover:scale-102"
          title="Open Interactive TradingView Chart (ClickHouse Candles & Ticks)"
        >
          <CandlestickChart class="w-3.5 h-3.5 text-sky-600" />
          <span class="hidden sm:inline">Market Chart 📈</span>
        </button>
      {/if}

      <div class="h-4 w-px bg-sky-200 mx-0.5"></div>

      <!-- Action Buttons: Import & Export CSV -->
      <input 
        type="file" 
        accept=".json" 
        bind:this={fileInput} 
        onchange={handleFileUpload} 
        class="hidden" 
      />

      <button
        onclick={() => {
          if (onOpenImportModal) {
            onOpenImportModal();
          } else if (fileInput) {
            fileInput.click();
          }
        }}
        class="px-3 py-1.5 rounded-lg text-xs font-semibold text-sky-800 bg-white hover:bg-sky-50 border border-sky-200 transition-all flex items-center gap-1.5 shadow-2xs hover:border-sky-300 active:scale-95 cursor-pointer"
        title="Import backtest strategy (.json) with Timeframe & Rank configuration"
      >
        <Upload class="w-3.5 h-3.5 text-sky-600" />
        <span>Import</span>
      </button>

      <button
        onclick={onExportCsv}
        class="px-3 py-1.5 rounded-lg text-xs font-semibold text-sky-800 bg-white hover:bg-sky-50 border border-sky-200 transition-all flex items-center gap-1.5 shadow-2xs hover:border-sky-300 active:scale-95 cursor-pointer"
        title="Export current trade data to CSV"
      >
        <Download class="w-3.5 h-3.5 text-sky-600" />
        <span>Export CSV</span>
      </button>
    </div>
  </div>
</header>
