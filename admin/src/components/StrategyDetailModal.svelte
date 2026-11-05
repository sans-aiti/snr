<script lang="ts">
  import { 
    X, 
    Check, 
    Copy, 
    Cpu, 
    Sliders, 
    Layers, 
    ShieldAlert, 
    TrendingUp, 
    Target, 
    Compass, 
    Sparkles 
  } from 'lucide-svelte';
  import type { StrategyProfile } from '../types/trade';
  import { formatCurrency } from '../data/sampleBacktest';

  interface Props {
    strategy: StrategyProfile | null;
    isOpen: boolean;
    isActiveInDashboard?: boolean;
    onClose: () => void;
    onActivateStrategy?: (strategy: StrategyProfile) => void;
  }

  let { 
    strategy, 
    isOpen, 
    isActiveInDashboard = false, 
    onClose, 
    onActivateStrategy 
  }: Props = $props();

  let copiedFormat = $state<'JSON' | 'PYTHON' | null>(null);

  function handleKeydown(event: KeyboardEvent) {
    if (!isOpen) return;
    if (event.key === 'Escape') {
      onClose();
    }
  }

  function copyToClipboard(text: string, format: 'JSON' | 'PYTHON') {
    navigator.clipboard.writeText(text);
    copiedFormat = format;
    setTimeout(() => {
      copiedFormat = null;
    }, 2000);
  }

  const pythonDictString = $derived.by(() => {
    if (!strategy) return '';
    const p = strategy.params;
    return `# Optuna Optimal Parameters for ${strategy.name} (Trial #${p.optunaTrial})\n` +
      `params = {\n` +
      `    "timeframe": "${strategy.timeframe}",\n` +
      `    "target_rr": ${p.targetRR},\n` +
      `    "sl_pips": ${p.slPips},\n` +
      `    "tp_pips": ${p.tpPips},\n` +
      `    "entry_filter": "${p.entryFilter}",\n` +
      `    "mitigation_level": "${p.mitigationLevel}",\n` +
      `    "compression_required": ${p.compressionRequired ? 'True' : 'False'},\n` +
      `    "min_wick_share": ${p.minWickShare},\n` +
      `    "session_filter": "${p.sessionFilter}",\n` +
      `    "order_mode": "${p.orderMode}",\n` +
      `    "trailing_trigger_rr": ${p.trailingTriggerRR},\n` +
      `    "target_monthly_trades": ${p.targetMonthlyTrades || 15}\n` +
      `}`;
  });

  const jsonString = $derived.by(() => {
    if (!strategy) return '';
    return JSON.stringify({
      id: strategy.id,
      name: strategy.name,
      timeframe: strategy.timeframe,
      rank: strategy.rank,
      optunaTrial: strategy.params.optunaTrial,
      optunaObjectiveScore: strategy.params.optunaObjectiveScore,
      parameters: strategy.params,
      metrics: strategy.metrics
    }, null, 2);
  });
</script>

<svelte:window onkeydown={handleKeydown} />

{#if isOpen && strategy}
  <!-- Backdrop Overlay -->
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
  <div 
    class="fixed inset-0 z-[60] flex items-center justify-center p-4 bg-slate-900/60 backdrop-blur-xs transition-opacity animate-in fade-in duration-200"
    onclick={onClose}
    role="presentation"
  >
    <!-- Modal Dialog Box -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="bg-white border border-sky-300/80 rounded-2xl shadow-2xl w-full max-w-2xl max-h-[92vh] flex flex-col overflow-hidden text-slate-800 animate-in zoom-in-95 duration-200"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header -->
      <div class="px-6 py-4 bg-gradient-to-r from-sky-900 via-sky-800 to-indigo-900 text-white flex items-center justify-between border-b border-sky-700/60 shrink-0">
        <div class="flex items-center gap-3">
          <div class="p-2 bg-white/10 rounded-xl border border-white/20">
            <Cpu class="w-5 h-5 text-sky-200" />
          </div>
          <div>
            <div class="flex items-center gap-2">
              <span class="px-2 py-0.5 rounded-full text-[11px] font-black uppercase tracking-wider {strategy.rank === 1 ? 'bg-amber-400 text-amber-950 shadow-xs' : 'bg-sky-500/80 text-white'}">
                {strategy.badgeLabel || `Rank #${strategy.rank}`}
              </span>
              <span class="text-xs text-sky-200 font-mono font-medium">
                Timeframe: <strong class="text-white uppercase">{strategy.timeframe}</strong>
              </span>
            </div>
            <h3 class="text-base font-black text-white mt-0.5 tracking-tight flex items-center gap-1.5">
              {strategy.name}
            </h3>
          </div>
        </div>

        <button 
          type="button"
          onclick={onClose}
          aria-label="Close modal"
          class="p-1.5 text-sky-200 hover:text-white hover:bg-white/10 rounded-lg transition-colors cursor-pointer"
        >
          <X class="w-5 h-5" />
        </button>
      </div>

      <!-- Modal Body -->
      <div class="p-6 overflow-y-auto space-y-5 text-xs font-sans">
        <!-- Top Metrics Cards -->
        <div class="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
          <div class="p-3 bg-sky-50/80 border border-sky-200/80 rounded-xl">
            <span class="text-[11px] font-semibold text-slate-500 block">Net Profit</span>
            <span class="text-base font-black font-mono {strategy.metrics.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">
              {formatCurrency(strategy.metrics.netProfit)}
            </span>
            <span class="text-[10px] text-slate-400 block mt-0.5">
              {strategy.metrics.totalTrades.toLocaleString()} trades
            </span>
          </div>

          <div class="p-3 bg-sky-50/80 border border-sky-200/80 rounded-xl">
            <span class="text-[11px] font-semibold text-slate-500 block">Profit Factor</span>
            <span class="text-base font-black font-mono text-sky-950">
              {strategy.metrics.profitFactor.toFixed(2)}
            </span>
            <span class="text-[10px] text-slate-400 block mt-0.5">
              Win Rate: {strategy.metrics.winRate}%
            </span>
          </div>

          <div class="p-3 bg-sky-50/80 border border-sky-200/80 rounded-xl">
            <span class="text-[11px] font-semibold text-slate-500 block">Max Drawdown</span>
            <span class="text-base font-black font-mono text-rose-600">
              {formatCurrency(-Math.abs(strategy.metrics.maxDrawdown))}
            </span>
            <span class="text-[10px] text-slate-400 block mt-0.5">
              Peak DD: {strategy.metrics.maxDrawdownPercent}%
            </span>
          </div>

          <div class="p-3 bg-sky-50/80 border border-sky-200/80 rounded-xl">
            <span class="text-[11px] font-semibold text-slate-500 block">Calmar / Sharpe</span>
            <span class="text-base font-black font-mono text-indigo-900">
              {strategy.metrics.calmarRatio.toFixed(2)} <span class="text-[11px] text-slate-400 font-normal">/ {strategy.metrics.sharpeRatio.toFixed(2)}</span>
            </span>
            <span class="text-[10px] text-slate-400 block mt-0.5">
              Optuna Score: {strategy.params.optunaObjectiveScore.toFixed(2)}
            </span>
          </div>
        </div>

        <!-- Optuna Study Banner -->
        <div class="p-3 bg-gradient-to-r from-indigo-50 via-sky-50 to-white rounded-xl border border-indigo-200 flex items-center justify-between gap-3">
          <div class="flex items-center gap-2.5">
            <Sparkles class="w-4 h-4 text-indigo-600 shrink-0" />
            <div>
              <span class="font-bold text-sky-950 text-[11.5px] block">
                Optuna Bayesian Optimization Profile
              </span>
              <span class="text-[10.5px] text-slate-500">
                Algorithm: <strong>{strategy.params.optimizerAlgorithm}</strong> • Evaluated Champion: <strong>Trial #{strategy.params.optunaTrial}</strong>
              </span>
            </div>
          </div>
          <div class="text-right shrink-0">
            <span class="px-2 py-0.5 rounded bg-indigo-100 text-indigo-900 font-mono font-bold text-[11px] border border-indigo-300">
              Objective: {strategy.params.optunaObjectiveScore.toFixed(2)} Calmar
            </span>
          </div>
        </div>

        <!-- Parameter Groups -->
        <div class="space-y-4">
          <!-- Section 1: Execution & Target Risk -->
          <div>
            <h4 class="text-xs font-black uppercase text-sky-950 tracking-wider mb-2 flex items-center gap-1.5">
              <Target class="w-3.5 h-3.5 text-sky-600" />
              1. Execution & Target Risk Parameters
            </h4>
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Target Risk-to-Reward:</span>
                <strong class="text-sky-950 font-mono font-bold text-xs bg-white px-2 py-0.5 rounded border border-slate-200">
                  {strategy.params.targetRR}R
                </strong>
              </div>
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Stop Loss & Take Profit:</span>
                <strong class="text-sky-950 font-mono font-bold text-xs bg-white px-2 py-0.5 rounded border border-slate-200">
                  SL: {strategy.params.slPips}p | TP: {strategy.params.tpPips}p
                </strong>
              </div>
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Target Monthly Frequency:</span>
                <strong class="text-sky-950 font-mono font-bold text-xs bg-white px-2 py-0.5 rounded border border-slate-200">
                  {strategy.params.targetMonthlyTrades || 15} trades / month
                </strong>
              </div>
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Trailing Stop Activation:</span>
                <strong class="text-sky-950 font-mono font-bold text-xs bg-white px-2 py-0.5 rounded border border-slate-200">
                  {strategy.params.trailingTriggerRR}R Trigger
                </strong>
              </div>
            </div>
          </div>

          <!-- Section 2: Order Flow & Zone Filters -->
          <div>
            <h4 class="text-xs font-black uppercase text-sky-950 tracking-wider mb-2 flex items-center gap-1.5">
              <Sliders class="w-3.5 h-3.5 text-indigo-600" />
              2. Supply-Demand & Structural Setup Filters
            </h4>
            <div class="grid grid-cols-1 sm:grid-cols-2 gap-2">
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Zone Mitigation Level:</span>
                <strong class="text-sky-950 font-bold text-xs">
                  {strategy.params.mitigationLevel}
                </strong>
              </div>
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Compression Filter:</span>
                <strong class="{strategy.params.compressionRequired ? 'text-emerald-700' : 'text-slate-500'} font-bold text-xs">
                  {strategy.params.compressionRequired ? 'Required (TRUE)' : 'Disabled (FALSE)'}
                </strong>
              </div>
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Min Rejection Wick Share:</span>
                <strong class="text-sky-950 font-mono font-bold text-xs">
                  &gt;= {(strategy.params.minWickShare * 100).toFixed(0)}%
                </strong>
              </div>
              <div class="p-2.5 bg-slate-50 rounded-lg border border-slate-200 flex items-center justify-between">
                <span class="text-slate-600 font-medium">Session Filter:</span>
                <strong class="text-sky-950 font-bold text-xs">
                  {strategy.params.sessionFilter}
                </strong>
              </div>
            </div>
          </div>
        </div>

        <!-- Export / Code Snippet Bar -->
        <div class="pt-2 border-t border-slate-200 flex flex-wrap items-center justify-between gap-2">
          <span class="text-[11px] text-slate-500 font-medium">
            Export for MetaTrader 5 EA / Python Execution:
          </span>
          <div class="flex items-center gap-1.5">
            <button
              type="button"
              onclick={() => copyToClipboard(pythonDictString, 'PYTHON')}
              class="px-2.5 py-1 rounded-md text-[11px] font-bold border border-sky-300 bg-sky-50 hover:bg-sky-100 text-sky-800 transition-colors flex items-center gap-1 cursor-pointer"
            >
              {#if copiedFormat === 'PYTHON'}
                <Check class="w-3 h-3 text-emerald-600" />
                Copied Python!
              {:else}
                <Copy class="w-3 h-3" />
                Copy Python Dict
              {/if}
            </button>
            <button
              type="button"
              onclick={() => copyToClipboard(jsonString, 'JSON')}
              class="px-2.5 py-1 rounded-md text-[11px] font-bold border border-slate-300 bg-white hover:bg-slate-50 text-slate-700 transition-colors flex items-center gap-1 cursor-pointer"
            >
              {#if copiedFormat === 'JSON'}
                <Check class="w-3 h-3 text-emerald-600" />
                Copied JSON!
              {:else}
                <Copy class="w-3 h-3" />
                Copy JSON
              {/if}
            </button>
          </div>
        </div>
      </div>

      <!-- Modal Footer -->
      <div class="px-6 py-3.5 bg-slate-50 border-t border-slate-200 flex items-center justify-between shrink-0">
        <div>
          {#if isActiveInDashboard}
            <span class="inline-flex items-center gap-1.5 px-3 py-1 rounded-full text-xs font-bold bg-emerald-100 text-emerald-800 border border-emerald-300">
              <Check class="w-3.5 h-3.5" />
              Currently Active in Dashboard
            </span>
          {:else if onActivateStrategy}
            <button
              type="button"
              onclick={() => {
                onActivateStrategy(strategy);
                onClose();
              }}
              class="px-3.5 py-1.5 rounded-lg text-xs font-bold bg-sky-600 hover:bg-sky-700 text-white shadow-xs transition-colors flex items-center gap-1.5 cursor-pointer"
            >
              <Check class="w-3.5 h-3.5" />
              ✓ Activate in Dashboard
            </button>
          {/if}
        </div>

        <button
          type="button"
          onclick={onClose}
          class="px-4 py-1.5 rounded-lg border border-slate-300 bg-white hover:bg-slate-100 text-slate-700 font-bold text-xs transition-colors cursor-pointer"
        >
          Close
        </button>
      </div>
    </div>
  </div>
{/if}
