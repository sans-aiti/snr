<script lang="ts">
  import { X, Clock, Hash } from 'lucide-svelte';
  import type { TradeRecord } from '../types/trade';
  import { formatCurrency } from '../data/sampleBacktest';

  interface Props {
    trade: TradeRecord | null;
    onClose: () => void;
  }

  let { trade, onClose }: Props = $props();

  function handleKeydown(event: KeyboardEvent) {
    if (!trade) return;
    if (event.key === 'Escape') {
      onClose();
    }
  }
</script>

<svelte:window onkeydown={handleKeydown} />

{#if trade}
  <!-- Modal Backdrop -->
  <div 
    class="fixed inset-0 z-[70] bg-slate-900/40 backdrop-blur-xs flex items-center justify-center p-4 transition-all"
    onclick={onClose}
    role="presentation"
  >
    <!-- Modal Window -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="w-full max-w-lg bg-white border border-sky-300 rounded-2xl shadow-2xl shadow-sky-900/20 overflow-hidden flex flex-col max-h-[90vh]"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- Modal Header -->
      <div class="px-6 py-4 bg-sky-50 border-b border-sky-200 flex items-center justify-between">
        <div class="flex items-center gap-3">
          <div class="p-2 rounded-lg bg-sky-100 text-sky-600 border border-sky-300">
            <Hash class="w-5 h-5" />
          </div>
          <div>
            <h3 class="text-base font-extrabold text-sky-950 flex items-center gap-2">
              <span>Order Details {trade.ticket}</span>
              <span class="text-xs px-2 py-0.5 rounded-full font-extrabold {trade.status === 'WIN' ? 'bg-emerald-100 text-emerald-800 border border-emerald-300' : 'bg-rose-100 text-rose-800 border border-rose-300'}">
                {trade.status}
              </span>
            </h3>
            <span class="text-xs text-sky-700 font-semibold">{trade.symbol} • {trade.timeframe?.toUpperCase()}</span>
          </div>
        </div>

        <button 
          onclick={onClose}
          class="p-1.5 rounded-lg text-slate-400 hover:text-slate-700 hover:bg-sky-100 transition-colors"
        >
          <X class="w-5 h-5" />
        </button>
      </div>

      <!-- Modal Body -->
      <div class="p-6 overflow-y-auto space-y-5 text-xs text-slate-700">
        <!-- Profit Highlight Banner -->
        <div class="p-4 rounded-xl border {trade.profit > 0 ? 'bg-emerald-50 border-emerald-200' : 'bg-rose-50 border-rose-200'} flex items-center justify-between">
          <div>
            <span class="text-slate-500 font-medium">Gross Profit</span>
            <div class="text-2xl font-mono font-bold {trade.profit > 0 ? 'text-emerald-700' : 'text-rose-700'}">
              {formatCurrency(trade.profit)}
            </div>
            <div class="text-xs text-slate-600 font-sans mt-0.5 font-medium">
              Net Profit: <strong class="{trade.netProfit > 0 ? 'text-emerald-700' : 'text-rose-700'}">{formatCurrency(trade.netProfit)}</strong>
            </div>
          </div>
          
          <div class="text-right">
            <span class="text-slate-500 font-medium">Pips Movement</span>
            <div class="text-lg font-mono font-bold {trade.pips > 0 ? 'text-emerald-700' : 'text-rose-700'}">
              {trade.pips} pips
            </div>
            <div class="text-[11px] text-slate-500 mt-0.5">
              Duration: <strong class="text-sky-800">{trade.duration}</strong>
            </div>
          </div>
        </div>

        <!-- 2-column details -->
        <div class="grid grid-cols-2 gap-3.5">
          <div class="bg-sky-50/50 p-3.5 rounded-xl border border-sky-200 space-y-2.5">
            <div class="text-[11px] font-bold text-sky-900 uppercase tracking-wider">Execution Parameters</div>
            <div class="flex justify-between">
              <span class="text-slate-500">Instrument Symbol:</span>
              <strong class="text-slate-900 font-bold">{trade.symbol}</strong>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Timeframe:</span>
              <span class="px-1.5 py-0.5 rounded text-[10px] font-black bg-sky-100 text-sky-800 border border-sky-300 uppercase font-mono">{trade.timeframe || 'm15'}</span>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Position Type:</span>
              <strong class="{trade.type === 'BUY' ? 'text-sky-700' : 'text-indigo-700'} font-bold">{trade.type}</strong>
            </div>
            <div class="flex justify-between items-center">
              <span class="text-slate-500">Order Mode:</span>
              <span class="px-2 py-0.5 rounded text-[11px] font-bold border {trade.orderMode.includes('Limit') ? 'bg-emerald-50 text-emerald-800 border-emerald-200' : 'bg-purple-50 text-purple-800 border-purple-200'}">
                {trade.orderMode}
              </span>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Commission:</span>
              <span class="font-mono text-slate-700 font-medium">{formatCurrency(trade.commission)}</span>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Swap:</span>
              <span class="font-mono text-slate-700 font-medium">{formatCurrency(trade.swap)}</span>
            </div>
          </div>

          <div class="bg-sky-50/50 p-3.5 rounded-xl border border-sky-200 space-y-2.5">
            <div class="text-[11px] font-bold text-sky-900 uppercase tracking-wider">Price Levels</div>
            <div class="flex justify-between">
              <span class="text-slate-500">Open Price:</span>
              <strong class="font-mono text-slate-900">{trade.openPrice.toLocaleString(undefined, { minimumFractionDigits: 2 })}</strong>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Close Price:</span>
              <strong class="font-mono text-slate-900">{trade.closePrice.toLocaleString(undefined, { minimumFractionDigits: 2 })}</strong>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Stop Loss (SL):</span>
              <span class="font-mono text-rose-600 font-bold">{trade.sl > 0 ? trade.sl.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}</span>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Take Profit (TP):</span>
              <span class="font-mono text-emerald-700 font-bold">{trade.tp > 0 ? trade.tp.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}</span>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Max Adverse (MAE):</span>
              <span class="font-mono text-rose-600 font-bold">{trade.mae > 0 ? trade.mae.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}</span>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Max Favorable (MFE):</span>
              <span class="font-mono text-emerald-700 font-bold">{trade.mfe > 0 ? trade.mfe.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}</span>
            </div>
            <div class="flex justify-between items-center">
              <span class="text-slate-500">Risk-Reward Ratio:</span>
              <span class="px-2 py-0.5 rounded text-[11px] font-bold font-mono bg-amber-50 text-amber-900 border border-amber-200">{trade.rrRatio}</span>
            </div>
            <div class="flex justify-between">
              <span class="text-slate-500">Duration:</span>
              <span class="text-sky-800 font-bold">{trade.duration}</span>
            </div>
          </div>
        </div>

        <!-- Timestamps -->
        <div class="bg-sky-50/50 p-3.5 rounded-xl border border-sky-200 space-y-2">
          <div class="text-[11px] font-bold text-sky-900 uppercase tracking-wider">Execution Timestamps</div>
          <div class="flex items-center justify-between">
            <span class="text-slate-500 flex items-center gap-1.5 font-medium">
              <Clock class="w-3.5 h-3.5 text-sky-600" />
              Open Time:
            </span>
            <span class="font-mono text-slate-800 font-semibold">{trade.openTime}</span>
          </div>
          <div class="flex items-center justify-between">
            <span class="text-slate-500 flex items-center gap-1.5 font-medium">
              <Clock class="w-3.5 h-3.5 text-sky-600" />
              Close Time:
            </span>
            <span class="font-mono text-slate-800 font-semibold">{trade.closeTime}</span>
          </div>
        </div>

        {#if trade.notes}
          <div class="p-3 bg-sky-50 border border-sky-200 rounded-xl text-slate-700 text-xs leading-relaxed">
            <strong class="text-sky-800 font-bold">Notes: </strong>
            {trade.notes}
          </div>
        {/if}
      </div>

      <!-- Modal Footer -->
      <div class="px-6 py-3 bg-sky-50 border-t border-sky-200 flex justify-end">
        <button
          onclick={onClose}
          class="px-4 py-1.5 rounded-lg bg-sky-500 hover:bg-sky-600 text-white font-bold text-xs transition-colors shadow-xs"
        >
          Close
        </button>
      </div>
    </div>
  </div>
{/if}
