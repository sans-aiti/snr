<script lang="ts">
  import { 
    X, 
    Sparkles, 
    Layers, 
    TrendingUp, 
    ShieldCheck, 
    Plus, 
    Trash2, 
    ArrowRight, 
    Check, 
    BarChart3, 
    Sliders 
  } from 'lucide-svelte';
  import type { StrategyProfile, StrategyLegSelection, SynergyAnalysisReport } from '../types/trade';
  import { 
    STRATEGY_CATALOG, 
    getStrategiesForTimeframe, 
    getStrategyById, 
    getDefaultStrategyForTimeframe 
  } from '../data/strategyCatalog';
  import { formatCurrency, calculateStrategySynergy } from '../data/sampleBacktest';

  interface Props {
    isOpen: boolean;
    onClose: () => void;
    onActivateSynergyPortfolio: (strategyIds: string[], customTitle: string) => void;
  }

  let { 
    isOpen, 
    onClose, 
    onActivateSynergyPortfolio 
  }: Props = $props();

  // User-selected strategy legs: default to user's example (M5 #2 + H1 #5)
  let legs = $state<StrategyLegSelection[]>([
    { timeframe: 'm5', strategyId: 'm5-strat-02' },
    { timeframe: 'h1', strategyId: 'h1-strat-05' }
  ]);

  const TIMEFRAME_OPTIONS = [
    'm1', 'm2', 'm3', 'm4', 'm5', 'm6', 'm10', 'm12', 'm15', 'm20', 'm30',
    'h1', 'h2', 'h3', 'h4', 'h6', 'h8', 'h12', 'd1'
  ];

  function handleKeydown(event: KeyboardEvent) {
    if (!isOpen) return;
    if (event.key === 'Escape') {
      onClose();
    }
  }

  function handleTimeframeChange(index: number, newTf: string) {
    const stratList = getStrategiesForTimeframe(newTf);
    legs[index].timeframe = newTf;
    legs[index].strategyId = stratList[0]?.id || '';
  }

  function addLeg() {
    if (legs.length >= 5) return;
    legs.push({ timeframe: 'm15', strategyId: 'm15-strat-01' });
  }

  function removeLeg(index: number) {
    if (legs.length <= 2) return;
    legs.splice(index, 1);
  }

  function applyPreset(presetLegs: StrategyLegSelection[]) {
    legs = [...presetLegs];
  }

  // Reactive calculation of cross-timeframe synergy
  const report = $derived.by<SynergyAnalysisReport>(() => {
    return calculateStrategySynergy(legs);
  });

  const sumSoloProfit = $derived.by(() => {
    return report.legs.reduce((acc, leg) => acc + leg.netProfit, 0);
  });

  const sumSoloDD = $derived.by(() => {
    return report.legs.reduce((acc, leg) => acc + leg.maxDrawdown, 0);
  });
</script>

<svelte:window onkeydown={handleKeydown} />

{#if isOpen}
  <!-- Backdrop Overlay -->
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
  <div 
    class="fixed inset-0 z-[60] flex items-center justify-center p-3 sm:p-4 bg-slate-900/60 backdrop-blur-xs transition-opacity animate-in fade-in duration-200"
    onclick={onClose}
    role="presentation"
  >
    <!-- Modal Dialog Box -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="bg-white border border-sky-300/80 rounded-2xl shadow-2xl w-full max-w-4xl max-h-[92vh] flex flex-col overflow-hidden text-slate-800 animate-in zoom-in-95 duration-200"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header -->
      <div class="px-6 py-4 bg-gradient-to-r from-emerald-950 via-teal-900 to-sky-950 text-white flex items-center justify-between border-b border-teal-700/60 shrink-0">
        <div class="flex items-center gap-3">
          <div class="p-2 bg-emerald-500/20 rounded-xl border border-emerald-400/30 text-emerald-300">
            <Sparkles class="w-5 h-5" />
          </div>
          <div>
            <div class="flex items-center gap-2">
              <span class="px-2 py-0.5 rounded-full text-[10px] font-black uppercase tracking-wider bg-emerald-500 text-white shadow-2xs">
                Quantitative Portfolio Synthesis
              </span>
              <span class="text-xs text-emerald-200 font-mono">
                {legs.length} Strategy Legs
              </span>
            </div>
            <h3 class="text-base font-black text-white mt-0.5 tracking-tight flex items-center gap-1.5">
              Multi-Strategy Cross-Timeframe Synergy Lab 🧬
            </h3>
          </div>
        </div>

        <button 
          type="button"
          onclick={onClose}
          aria-label="Close modal"
          class="p-1.5 text-emerald-200 hover:text-white hover:bg-white/10 rounded-lg transition-colors cursor-pointer"
        >
          <X class="w-5 h-5" />
        </button>
      </div>

      <!-- Modal Body -->
      <div class="p-6 overflow-y-auto space-y-5 text-xs font-sans">
        <!-- Quick Presets -->
        <div class="flex flex-wrap items-center gap-2 p-2.5 bg-slate-50 border border-slate-200 rounded-xl text-xs">
          <span class="font-bold text-slate-500 text-[11px]">Quick Synergy Presets:</span>
          <button
            type="button"
            onclick={() => applyPreset([
              { timeframe: 'm5', strategyId: 'm5-strat-02' },
              { timeframe: 'h1', strategyId: 'h1-strat-05' }
            ])}
            class="px-2.5 py-1 rounded-md bg-white hover:bg-emerald-50 border border-emerald-300 text-emerald-900 font-bold text-[11px] transition-colors cursor-pointer shadow-2xs"
          >
            🔥 M5 #2 + H1 #5 (User's Synergistic Choice)
          </button>
          <button
            type="button"
            onclick={() => applyPreset([
              { timeframe: 'm15', strategyId: 'm15-strat-01' },
              { timeframe: 'h1', strategyId: 'h1-strat-01' }
            ])}
            class="px-2.5 py-1 rounded-md bg-white hover:bg-sky-50 border border-sky-300 text-sky-900 font-bold text-[11px] transition-colors cursor-pointer shadow-2xs"
          >
            🏆 M15 #1 + H1 #1 (Dual Champions)
          </button>
          <button
            type="button"
            onclick={() => applyPreset([
              { timeframe: 'm1', strategyId: 'm1-strat-01' },
              { timeframe: 'm5', strategyId: 'm5-strat-02' },
              { timeframe: 'h4', strategyId: 'h4-strat-01' }
            ])}
            class="px-2.5 py-1 rounded-md bg-white hover:bg-indigo-50 border border-indigo-300 text-indigo-900 font-bold text-[11px] transition-colors cursor-pointer shadow-2xs"
          >
            ⚡ M1 #1 + M5 #2 + H4 #1 (Multi-Horizon)
          </button>
        </div>

        <!-- Strategy Legs Configuration Slots -->
        <div class="space-y-2.5">
          <div class="flex items-center justify-between">
            <h4 class="font-black text-sky-950 text-xs uppercase tracking-wider flex items-center gap-1.5">
              <Sliders class="w-3.5 h-3.5 text-sky-700" />
              Portfolio Strategy Components (Legs)
            </h4>
            {#if legs.length < 5}
              <button
                type="button"
                onclick={addLeg}
                class="px-2.5 py-1 rounded-lg bg-sky-50 hover:bg-sky-100 border border-sky-300 text-sky-800 font-bold text-[11px] flex items-center gap-1 transition-colors cursor-pointer shadow-2xs"
              >
                <Plus class="w-3 h-3" />
                Add Strategy Leg
              </button>
            {/if}
          </div>

          <div class="grid grid-cols-1 gap-2.5">
            {#each legs as leg, idx}
              {@const currentTfStrats = getStrategiesForTimeframe(leg.timeframe)}
              {@const selectedStrat = getStrategyById(leg.strategyId)}
              <div class="p-3 bg-gradient-to-r from-sky-50/90 via-white to-sky-50/50 rounded-xl border border-sky-200 shadow-2xs flex flex-wrap items-center justify-between gap-3">
                <div class="flex flex-wrap items-center gap-2.5">
                  <span class="w-6 h-6 rounded-full bg-sky-600 text-white font-black text-[11px] flex items-center justify-center shrink-0">
                    {idx + 1}
                  </span>

                  <!-- Timeframe Picker -->
                  <div class="flex items-center gap-1">
                    <span class="text-[10.5px] font-bold text-slate-500">TF:</span>
                    <select
                      value={leg.timeframe}
                      onchange={(e) => handleTimeframeChange(idx, (e.target as HTMLSelectElement).value)}
                      class="px-2 py-1 rounded border border-sky-300 bg-white font-mono font-bold text-sky-950 text-xs focus:outline-none focus:ring-1 focus:ring-sky-500 cursor-pointer shadow-2xs"
                    >
                      {#each TIMEFRAME_OPTIONS as tf}
                        <option value={tf}>{tf.toUpperCase()}</option>
                      {/each}
                    </select>
                  </div>

                  <!-- Strategy Picker within that Timeframe -->
                  <div class="flex items-center gap-1">
                    <span class="text-[10.5px] font-bold text-slate-500">Strategy:</span>
                    <select
                      bind:value={leg.strategyId}
                      class="px-2 py-1 rounded border border-sky-300 bg-white font-bold text-sky-950 text-xs focus:outline-none focus:ring-1 focus:ring-sky-500 cursor-pointer shadow-2xs max-w-xs sm:max-w-md"
                    >
                      {#each currentTfStrats as strat}
                        <option value={strat.id}>
                          #{strat.rank} - {strat.name} (WR: {strat.metrics.winRate}%, PF: {strat.metrics.profitFactor})
                        </option>
                      {/each}
                    </select>
                  </div>
                </div>

                <!-- Leg Solo Quick Metrics -->
                {#if selectedStrat}
                  <div class="flex items-center gap-3 text-right">
                    <div>
                      <span class="text-[10px] text-slate-500 block">Solo Net PnL</span>
                      <strong class="font-mono text-emerald-700 font-bold text-xs">
                        {formatCurrency(selectedStrat.metrics.netProfit)}
                      </strong>
                    </div>
                    <div>
                      <span class="text-[10px] text-slate-500 block">Solo Max DD</span>
                      <strong class="font-mono text-rose-600 font-bold text-xs">
                        {formatCurrency(-Math.abs(selectedStrat.metrics.maxDrawdown))}
                      </strong>
                    </div>

                    {#if legs.length > 2}
                      <button
                        type="button"
                        onclick={() => removeLeg(idx)}
                        title="Remove leg"
                        class="p-1.5 text-slate-400 hover:text-rose-600 hover:bg-rose-50 rounded-lg transition-colors cursor-pointer"
                      >
                        <Trash2 class="w-3.5 h-3.5" />
                      </button>
                    {/if}
                  </div>
                {/if}
              </div>
            {/each}
          </div>
        </div>

        <!-- Synergy Tear Sheet & Verdict -->
        <div class="p-4 bg-gradient-to-r from-emerald-50 via-teal-50 to-sky-50 rounded-2xl border border-emerald-300/80 shadow-xs space-y-3">
          <div class="flex flex-wrap items-center justify-between gap-2 border-b border-emerald-200/80 pb-3">
            <div class="flex items-center gap-2">
              <ShieldCheck class="w-5 h-5 text-emerald-700 shrink-0" />
              <div>
                <span class="font-black text-emerald-950 text-sm block">
                  Cross-Timeframe Synergy & Diversification Score
                </span>
                <span class="text-[11px] text-emerald-800">
                  {report.verdictDescription}
                </span>
              </div>
            </div>

            <span class="px-3 py-1 rounded-full text-xs font-black uppercase tracking-wider {report.synergyVerdict === 'HIGH_SYNERGY' ? 'bg-emerald-600 text-white shadow-xs' : 'bg-teal-600 text-white'}">
              {report.synergyVerdict.replace('_', ' ')}
            </span>
          </div>

          <!-- Comparison Grid: Solo Sum vs Blended Portfolio -->
          <div class="grid grid-cols-2 sm:grid-cols-4 gap-2.5">
            <div class="p-3 bg-white rounded-xl border border-emerald-200/80 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 block">Combined Net Return</span>
              <span class="text-base font-black font-mono text-emerald-700">
                {formatCurrency(report.combinedNetProfit)}
              </span>
              <span class="text-[10px] text-slate-400 block mt-0.5">
                {report.blendedTrades.length.toLocaleString()} total blended trades
              </span>
            </div>

            <div class="p-3 bg-white rounded-xl border border-emerald-200/80 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 block">Blended Max Drawdown</span>
              <span class="text-base font-black font-mono text-rose-600">
                {formatCurrency(-Math.abs(report.combinedMaxDrawdown))}
              </span>
              <span class="text-[10px] text-emerald-700 font-bold block mt-0.5">
                vs Solo Sum: {formatCurrency(-Math.abs(sumSoloDD))}
              </span>
            </div>

            <div class="p-3 bg-white rounded-xl border border-emerald-200/80 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 block">Risk Reduction (DD Saved)</span>
              <span class="text-base font-black font-mono text-emerald-700">
                +{report.diversificationBenefitPercent}%
              </span>
              <span class="text-[10px] text-emerald-800 font-bold block mt-0.5">
                Saved {formatCurrency(report.drawdownSavedAmount)} peak risk
              </span>
            </div>

            <div class="p-3 bg-white rounded-xl border border-emerald-200/80 shadow-2xs">
              <span class="text-[10.5px] font-bold text-slate-500 block">Blended Profit Factor</span>
              <span class="text-base font-black font-mono text-sky-950">
                {report.combinedProfitFactor.toFixed(2)}
              </span>
              <span class="text-[10px] text-slate-500 block mt-0.5">
                Win Rate: {report.blendedSummary.winRate.toFixed(1)}%
              </span>
            </div>
          </div>
        </div>

        <!-- Strategy Legs Breakdown Table -->
        <div class="rounded-xl border border-slate-200 overflow-hidden">
          <table class="w-full text-left border-collapse text-xs">
            <thead class="bg-slate-100 text-slate-700 font-bold text-[11px] border-b border-slate-200">
              <tr>
                <th class="py-2.5 px-3">Leg</th>
                <th class="py-2.5 px-3">Strategy Profile</th>
                <th class="py-2.5 px-3 text-center">Trades</th>
                <th class="py-2.5 px-3 text-center">Win Rate</th>
                <th class="py-2.5 px-3 text-center">Profit Factor</th>
                <th class="py-2.5 px-3.5 text-right">Net PnL</th>
                <th class="py-2.5 px-3.5 text-right">Max Drawdown</th>
              </tr>
            </thead>
            <tbody class="divide-y divide-slate-100 font-mono text-slate-700">
              {#each report.legs as leg, idx}
                <tr class="hover:bg-slate-50">
                  <td class="py-2.5 px-3 font-bold font-sans">
                    Leg #{idx + 1} ({leg.strategy.timeframe.toUpperCase()})
                  </td>
                  <td class="py-2.5 px-3 font-bold text-sky-950 font-sans">
                    {leg.strategy.name}
                  </td>
                  <td class="py-2.5 px-3 text-center">{leg.totalTrades.toLocaleString()}</td>
                  <td class="py-2.5 px-3 text-center">{leg.winRate.toFixed(1)}%</td>
                  <td class="py-2.5 px-3 text-center font-bold">{leg.profitFactor.toFixed(2)}</td>
                  <td class="py-2.5 px-3.5 text-right font-bold text-emerald-700">{formatCurrency(leg.netProfit)}</td>
                  <td class="py-2.5 px-3.5 text-right font-bold text-rose-600">{formatCurrency(-Math.abs(leg.maxDrawdown))}</td>
                </tr>
              {/each}
              <tr class="bg-emerald-50/80 font-bold border-t-2 border-emerald-300 text-emerald-950">
                <td class="py-2.5 px-3 font-sans" colspan="2">
                  ✨ Synthesized Portfolio (Blended)
                </td>
                <td class="py-2.5 px-3 text-center">{report.blendedTrades.length.toLocaleString()}</td>
                <td class="py-2.5 px-3 text-center">{report.blendedSummary.winRate.toFixed(1)}%</td>
                <td class="py-2.5 px-3 text-center font-black">{report.combinedProfitFactor.toFixed(2)}</td>
                <td class="py-2.5 px-3.5 text-right font-black text-emerald-800">{formatCurrency(report.combinedNetProfit)}</td>
                <td class="py-2.5 px-3.5 text-right font-black text-rose-700">{formatCurrency(-Math.abs(report.combinedMaxDrawdown))}</td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <!-- Modal Footer -->
      <div class="px-6 py-4 bg-slate-50 border-t border-slate-200 flex flex-wrap items-center justify-between gap-3 shrink-0">
        <div class="text-xs text-slate-500">
          Activating will synthesize and display this multi-strategy combination across the entire dashboard.
        </div>

        <div class="flex items-center gap-2">
          <button
            type="button"
            onclick={onClose}
            class="px-4 py-2 rounded-xl border border-slate-300 bg-white hover:bg-slate-100 text-slate-700 font-bold text-xs transition-colors cursor-pointer"
          >
            Cancel
          </button>

          <button
            type="button"
            onclick={() => {
              const ids = legs.map(l => l.strategyId);
              const title = `Synergy Portfolio: ${legs.map(l => `${l.timeframe.toUpperCase()} #${getStrategyById(l.strategyId)?.rank || 1}`).join(' + ')}`;
              onActivateSynergyPortfolio(ids, title);
              onClose();
            }}
            class="px-4 py-2 rounded-xl bg-gradient-to-r from-emerald-600 to-teal-600 hover:from-emerald-700 hover:to-teal-700 text-white font-bold text-xs shadow-md transition-all cursor-pointer flex items-center gap-1.5"
          >
            <Check class="w-4 h-4" />
            ✓ Activate This Combination in Dashboard
          </button>
        </div>
      </div>
    </div>
  </div>
{/if}
