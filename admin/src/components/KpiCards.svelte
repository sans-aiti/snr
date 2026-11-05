<script lang="ts">
  import { 
    DollarSign, 
    Percent, 
    TrendingUp, 
    TrendingDown, 
    Scale, 
    AlertTriangle,
    Zap,
    ShieldAlert
  } from 'lucide-svelte';
  import type { BacktestSummary, TradeRecord } from '../types/trade';
  import { formatCurrency, calculateMonthlyStreakSummary } from '../data/sampleBacktest';

  interface Props {
    summary: BacktestSummary;
    trades?: TradeRecord[];
    onOpenStreakModal?: (type: 'WIN' | 'LOSS', mode?: 'TRADES' | 'MONTHLY') => void;
    onOpenEquityModal?: (tab: 'EQUITY' | 'UNDERWATER') => void;
    onOpenAnnualDistributionModal?: () => void;
    onOpenProfitFactorModal?: () => void;
  }

  let { 
    summary, 
    trades, 
    onOpenStreakModal, 
    onOpenEquityModal, 
    onOpenAnnualDistributionModal,
    onOpenProfitFactorModal 
  }: Props = $props();

  const isProfitable = $derived(summary.netProfit >= 0);
  const monthlyStats = $derived(trades && trades.length > 0 ? calculateMonthlyStreakSummary(trades) : null);
</script>

<section class="flex-none px-6 pt-3.5 pb-2">
  <div class="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-6 gap-2.5">
    <!-- Card 1: Net Profit & ROI -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      onclick={() => onOpenEquityModal?.('EQUITY')}
      role="button"
      tabindex="0"
      class="relative overflow-hidden rounded-xl bg-white/95 border border-sky-200 p-3 shadow-sm shadow-sky-100 hover:shadow-md hover:border-emerald-400 hover:ring-2 hover:ring-emerald-400/30 transition-all cursor-pointer group select-none text-left flex flex-col justify-between"
      title="Click to view full cumulative equity growth curve & excursion envelopes"
    >
      <div class="absolute -right-3 -bottom-3 w-16 h-16 bg-sky-100/50 rounded-full blur-lg pointer-events-none"></div>
      <div>
        <div class="flex items-center justify-between">
          <span class="text-[11px] font-bold text-sky-800 uppercase tracking-wider group-hover:text-emerald-900 transition-colors">Net Profit</span>
          <span class="p-1 rounded-lg bg-sky-100 text-sky-600 border border-sky-200 group-hover:bg-emerald-100 group-hover:text-emerald-700 group-hover:scale-105 transition-all">
            <DollarSign class="w-3.5 h-3.5" />
          </span>
        </div>
        <div class="mt-1.5 flex items-baseline justify-between gap-1.5">
          <span class="text-lg font-bold font-mono tracking-tight {isProfitable ? 'text-emerald-600' : 'text-rose-600'}">
            {formatCurrency(summary.netProfit)}
          </span>
          <span class="inline-flex items-center gap-0.5 text-[11px] font-bold font-mono {summary.roiPercent >= 0 ? 'text-emerald-600' : 'text-rose-600'}">
            {#if summary.roiPercent >= 0}
              <TrendingUp class="w-3 h-3" />
            {:else}
              <TrendingDown class="w-3 h-3" />
            {/if}
            {summary.roiPercent}%
          </span>
        </div>
        <div class="mt-1 text-[10px] text-slate-500 font-sans">
          Return on ${summary.initialDeposit.toLocaleString()} deposit
        </div>
      </div>
      <div class="mt-1.5 pt-1 border-t border-sky-100/80 flex items-center justify-between text-[11px] font-mono">
        <div>
          <span class="text-slate-500 font-sans text-[10px]">Gross:</span>
          <span class="text-emerald-700 font-bold ml-0.5">{formatCurrency(summary.grossProfit)}</span>
        </div>
        <span class="text-[9.5px] font-bold font-sans text-emerald-800 bg-emerald-100/80 px-1.5 py-0.2 rounded border border-emerald-300 group-hover:bg-emerald-200 transition-colors">
          Growth ↗
        </span>
      </div>
    </div>

    <!-- Card 2: Win Rate & Payoff (Merged Win Rate + Avg Win/Loss) -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      onclick={() => onOpenAnnualDistributionModal?.()}
      role="button"
      tabindex="0"
      class="relative overflow-hidden rounded-xl bg-white/95 border border-sky-200 p-3 shadow-sm shadow-sky-100 hover:shadow-md hover:border-sky-400 hover:ring-2 hover:ring-sky-400/30 transition-all cursor-pointer group select-none text-left flex flex-col justify-between"
      title="Click to view Annual Net Profit Distribution chart & historical breakdown"
    >
      <div class="absolute -right-3 -bottom-3 w-16 h-16 bg-sky-100/50 rounded-full blur-lg pointer-events-none"></div>
      <div>
        <div class="flex items-center justify-between">
          <span class="text-[11px] font-bold text-sky-800 uppercase tracking-wider group-hover:text-sky-950 transition-colors">
            Win Rate & Payoff
          </span>
          <span class="p-1 rounded-lg bg-sky-100 text-sky-600 border border-sky-200 group-hover:bg-sky-200 group-hover:text-sky-800 group-hover:scale-105 transition-all">
            <Percent class="w-3.5 h-3.5" />
          </span>
        </div>

        <div class="mt-1.5 flex items-baseline justify-between gap-1">
          <span class="text-lg font-bold font-mono text-sky-950">
            {summary.winRate}%
          </span>
          <span class="text-[10px] text-slate-500 font-mono">
            ({summary.winCount}W / {summary.lossCount}L)
          </span>
        </div>

        <!-- Win/Loss Ratio Progress Bar -->
        <div class="mt-1 w-full h-1.5 bg-slate-100 rounded-full overflow-hidden flex border border-sky-100">
          <div class="bg-sky-500 h-full transition-all" style="width: {summary.winRate}%"></div>
          <div class="bg-rose-400 h-full transition-all" style="width: {100 - summary.winRate}%"></div>
        </div>

        <!-- Avg Win & Avg Loss Row -->
        <div class="mt-1.5 flex items-baseline justify-between font-mono text-[10.5px]">
          <div>
            <span class="text-slate-500 font-sans text-[10px]">Avg W:</span>
            <span class="text-emerald-700 font-bold ml-0.5">{formatCurrency(summary.avgWin)}</span>
          </div>
          <div>
            <span class="text-slate-500 font-sans text-[10px]">Avg L:</span>
            <span class="text-rose-600 font-bold ml-0.5">{formatCurrency(-summary.avgLoss)}</span>
          </div>
        </div>
      </div>

      <!-- Card Footer: Total Trades, Avg RR, and Annual ↗ Badge -->
      <div class="mt-1.5 pt-1 border-t border-sky-100/80 flex items-center justify-between text-[11px]">
        <div class="flex items-center gap-1.5">
          <span class="font-mono font-bold text-amber-800 bg-amber-50 px-1 py-0.2 rounded border border-amber-200 text-[9.5px]">
            1:{summary.avgRR.toFixed(1)} RR
          </span>
          <span class="text-[9.5px] text-slate-500 font-sans">
            ({summary.totalTrades.toLocaleString()} T)
          </span>
        </div>
        <span class="text-[9.5px] font-bold font-sans text-sky-800 bg-sky-100/80 px-1.5 py-0.2 rounded border border-sky-300 group-hover:bg-sky-200 transition-colors">
          Annual ↗
        </span>
      </div>
    </div>

    <!-- Card 3: Profit Factor & System Edge -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      onclick={() => onOpenProfitFactorModal?.()}
      role="button"
      tabindex="0"
      class="relative overflow-hidden rounded-xl bg-white/95 border border-sky-200 p-3 shadow-sm shadow-sky-100 hover:shadow-md hover:border-sky-400 hover:ring-2 hover:ring-sky-400/30 transition-all cursor-pointer group select-none text-left flex flex-col justify-between"
      title="Click to view System Edge & Profit Factor Diagnostics (Scissors curve, rolling stability, attribution segments)"
    >
      <div class="absolute -right-3 -bottom-3 w-16 h-16 bg-sky-100/50 rounded-full blur-lg pointer-events-none"></div>
      <div>
        <div class="flex items-center justify-between">
          <span class="text-[11px] font-bold text-sky-800 uppercase tracking-wider group-hover:text-sky-950 transition-colors">Profit Factor</span>
          <span class="p-1 rounded-lg bg-sky-100 text-sky-600 border border-sky-200 group-hover:bg-sky-200 group-hover:text-sky-800 group-hover:scale-105 transition-all">
            <Scale class="w-3.5 h-3.5" />
          </span>
        </div>
        <div class="mt-1.5 flex items-baseline gap-1.5">
          <span class="text-lg font-bold font-mono text-slate-900">
            {summary.profitFactor}
          </span>
          <span class="text-[10px] font-semibold px-1.5 py-0.5 rounded {summary.profitFactor >= 1.5 ? 'bg-emerald-50 text-emerald-700' : 'bg-amber-50 text-amber-700'}">
            {summary.profitFactor >= 1.7 ? 'Excellent' : summary.profitFactor >= 1.2 ? 'Stable' : 'Tuning'}
          </span>
        </div>
        <div class="mt-1 text-[10px] text-slate-500 font-sans">
          Gross profit / Gross loss ratio
        </div>
      </div>
      <div class="mt-1.5 pt-1 border-t border-sky-100/80 flex items-center justify-between text-[11px] text-slate-500">
        <div class="flex items-center gap-1.5">
          <span>Sharpe: <strong class="text-sky-700 font-mono">{summary.sharpeRatio}</strong></span>
          <span>•</span>
          <span>Exp: <strong class="text-slate-700 font-mono">{formatCurrency(summary.expectancy)}</strong></span>
        </div>
        <span class="text-[9.5px] font-bold font-sans text-sky-800 bg-sky-100/80 px-1.5 py-0.2 rounded border border-sky-300 group-hover:bg-sky-200 transition-colors">
          Diagnostics ↗
        </span>
      </div>
    </div>

    <!-- Card 4: Max Drawdown -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      onclick={() => onOpenEquityModal?.('UNDERWATER')}
      role="button"
      tabindex="0"
      class="relative overflow-hidden rounded-xl bg-white/95 border border-sky-200 p-3 shadow-sm shadow-sky-100 hover:shadow-md hover:border-rose-400 hover:ring-2 hover:ring-rose-400/30 transition-all cursor-pointer group select-none text-left flex flex-col justify-between"
      title="Click to view underwater drawdown profile & intra-trade MAE analysis"
    >
      <div>
        <div class="flex items-center justify-between">
          <span class="text-[11px] font-bold text-rose-800 uppercase tracking-wider group-hover:text-rose-950 transition-colors">Max Drawdown</span>
          <span class="p-1 rounded-lg bg-rose-50 text-rose-600 border border-rose-200 group-hover:bg-rose-100 group-hover:scale-105 transition-all">
            <AlertTriangle class="w-3.5 h-3.5" />
          </span>
        </div>
        <div class="mt-1.5 flex items-baseline gap-1.5">
          <span class="text-lg font-bold font-mono text-rose-600">
            -{summary.maxDrawdownPercent}%
          </span>
          <span class="text-[11px] text-slate-500 font-mono">
            (-${summary.maxDrawdown.toLocaleString(undefined, { minimumFractionDigits: 2 })})
          </span>
        </div>
        <div class="mt-1 text-[10px] text-slate-500 font-sans">
          Peak-to-trough closed equity drop
        </div>
      </div>
      <div class="mt-1.5 pt-1 border-t border-sky-100/80 flex items-center justify-between text-[11px]">
        <span class="text-[10px] text-slate-500 truncate">Closed & Intra Risk</span>
        <span class="text-[9.5px] font-bold font-sans text-rose-800 bg-rose-100/80 px-1.5 py-0.2 rounded border border-rose-300 group-hover:bg-rose-200 transition-colors">
          Profile ↗
        </span>
      </div>
    </div>

    <!-- Card 5: Consecutive Win Streak (Consecutive Profit) -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      onclick={() => onOpenStreakModal?.('WIN', 'TRADES')}
      role="button"
      tabindex="0"
      class="relative overflow-hidden rounded-xl bg-white/95 border border-emerald-200 p-3 shadow-sm shadow-emerald-100/50 hover:shadow-md hover:border-emerald-400 hover:ring-2 hover:ring-emerald-400/30 transition-all cursor-pointer group select-none text-left flex flex-col justify-between"
      title="Click to view full winning streak frequency & distribution breakdown"
    >
      <div>
        <div class="flex items-center justify-between">
          <span class="text-[11px] font-bold text-emerald-800 uppercase tracking-wider group-hover:text-emerald-950 transition-colors">Win Streak</span>
          <span class="p-1 rounded-lg bg-emerald-50 text-emerald-600 border border-emerald-200 group-hover:bg-emerald-100 group-hover:scale-105 transition-all">
            <Zap class="w-3.5 h-3.5" />
          </span>
        </div>
        <div class="mt-1.5 flex items-baseline justify-between gap-1">
          <span class="text-lg font-bold font-mono text-emerald-700">
            {summary.maxConsecutiveWins} <span class="text-xs font-sans text-slate-500 font-normal">wins</span>
          </span>
          <span class="text-xs font-bold font-mono text-emerald-700">
            {formatCurrency(summary.maxConsecutiveWinProfit)}
          </span>
        </div>
        <div class="mt-1 text-[10px] text-slate-500 font-sans">
          Consecutive profit run
        </div>
      </div>
      <div class="mt-1.5 pt-1 border-t border-emerald-100/80 flex items-center justify-between text-[11px] text-slate-500">
        {#if monthlyStats}
          <button 
            type="button"
            onclick={(e) => {
              e.stopPropagation();
              onOpenStreakModal?.('WIN', 'MONTHLY');
            }}
            class="text-[10px] font-semibold text-emerald-800 hover:underline hover:text-emerald-950 flex items-center gap-1 cursor-pointer"
            title="Click to view monthly winning streaks"
          >
            <span>Monthly:</span>
            <strong class="font-mono">{monthlyStats.maxConsecutiveWinMonths} mos</strong>
          </button>
        {:else}
          <span class="text-[10.5px]">Consecutive profit</span>
        {/if}
        <span class="text-[9.5px] font-bold font-sans text-emerald-800 bg-emerald-100/80 px-1.5 py-0.2 rounded border border-emerald-300 group-hover:bg-emerald-200 transition-colors">
          Breakdown ↗
        </span>
      </div>
    </div>

    <!-- Card 6: Consecutive Loss Streak (Consecutive Drawdown) -->
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      onclick={() => onOpenStreakModal?.('LOSS', 'TRADES')}
      role="button"
      tabindex="0"
      class="relative overflow-hidden rounded-xl bg-white/95 border border-rose-200 p-3 shadow-sm shadow-rose-100/50 hover:shadow-md hover:border-rose-400 hover:ring-2 hover:ring-rose-400/30 transition-all cursor-pointer group select-none text-left flex flex-col justify-between"
      title="Click to view full losing streak frequency & drawdown breakdown"
    >
      <div>
        <div class="flex items-center justify-between">
          <span class="text-[11px] font-bold text-rose-800 uppercase tracking-wider group-hover:text-rose-950 transition-colors">Loss Streak</span>
          <span class="p-1 rounded-lg bg-rose-50 text-rose-600 border border-rose-200 group-hover:bg-rose-100 group-hover:scale-105 transition-all">
            <ShieldAlert class="w-3.5 h-3.5" />
          </span>
        </div>
        <div class="mt-1.5 flex items-baseline justify-between gap-1">
          <span class="text-lg font-bold font-mono text-rose-600">
            {summary.maxConsecutiveLosses} <span class="text-xs font-sans text-slate-500 font-normal">losses</span>
          </span>
          <span class="text-xs font-bold font-mono text-rose-600">
            {formatCurrency(summary.maxConsecutiveLossDrawdown)}
          </span>
        </div>
        <div class="mt-1 text-[10px] text-slate-500 font-sans">
          Consecutive drawdown run
        </div>
      </div>
      <div class="mt-1.5 pt-1 border-t border-rose-100/80 flex items-center justify-between text-[11px] text-slate-500">
        {#if monthlyStats}
          <button 
            type="button"
            onclick={(e) => {
              e.stopPropagation();
              onOpenStreakModal?.('LOSS', 'MONTHLY');
            }}
            class="text-[10px] font-semibold text-rose-800 hover:underline hover:text-rose-950 flex items-center gap-1 cursor-pointer"
            title="Click to view monthly losing streaks"
          >
            <span>Monthly:</span>
            <strong class="font-mono">{monthlyStats.maxConsecutiveLossMonths} mos</strong>
          </button>
        {:else}
          <span class="text-[10.5px]">Consecutive drawdown</span>
        {/if}
        <span class="text-[9.5px] font-bold font-sans text-rose-800 bg-rose-100/80 px-1.5 py-0.2 rounded border border-rose-300 group-hover:bg-rose-200 transition-colors">
          Breakdown ↗
        </span>
      </div>
    </div>
  </div>
</section>
