<script lang="ts">
  import { 
    X, 
    Upload, 
    FileJson, 
    CheckCircle2, 
    AlertCircle, 
    Sparkles, 
    Save, 
    Download,
    Layers,
    Trophy,
    Calendar,
    ArrowRight
  } from 'lucide-svelte';
  import { TIMEFRAMES, computeSummary, normalizeTrade, formatCurrency } from '../data/sampleBacktest';
  import type { StrategyBacktestFile, RawBacktestTrade, BacktestSummary } from '../types/trade';

  interface Props {
    isOpen: boolean;
    currentTimeframe: string;
    onClose: () => void;
    onApplyStrategy: (strategyFile: StrategyBacktestFile) => void;
    onSaveToSystem?: (strategyFile: StrategyBacktestFile) => Promise<{ success: boolean; relativePath?: string; error?: string }>;
  }

  let {
    isOpen,
    currentTimeframe,
    onClose,
    onApplyStrategy,
    onSaveToSystem
  }: Props = $props();

  // Form State
  let selectedTf = $state('m15');
  let selectedRank = $state(1);
  let strategyName = $state('');
  let badgeLabel = $state('');
  let description = $state('');
  
  // File & Parsing State
  let fileInput = $state<HTMLInputElement>();
  let fileName = $state('');
  let fileSizeBytes = $state(0);
  let isDragging = $state(false);
  let rawTrades = $state<RawBacktestTrade[]>([]);
  let parsedParams = $state<Record<string, any>>({});
  let autoDetectedNote = $state<string | null>(null);
  let errorMessage = $state<string | null>(null);
  let successMessage = $state<string | null>(null);
  let isSaving = $state(false);

  // Sync initial timeframe when modal opens
  $effect(() => {
    if (isOpen) {
      if (!fileName) {
        selectedTf = currentTimeframe || 'm15';
        selectedRank = 1;
        updateDefaultName(selectedTf, selectedRank);
      }
      errorMessage = null;
      successMessage = null;
    }
  });

  function updateDefaultName(tf: string, rk: number) {
    if (!strategyName || strategyName.startsWith('Custom ') || strategyName.includes('Strategy Rank #')) {
      const tfObj = TIMEFRAMES.find((t) => t.name === tf);
      const tfLabel = tfObj ? tfObj.label : tf.toUpperCase();
      strategyName = `${tfLabel} Strategy Rank #${rk}`;
      badgeLabel = rk === 1 ? 'Optuna Champion #1' : `Rank #${rk}`;
    }
  }

  function handleTfChange(tf: string) {
    selectedTf = tf;
    updateDefaultName(tf, selectedRank);
  }

  function handleRankChange(rk: number) {
    selectedRank = Math.max(1, Math.floor(rk));
    updateDefaultName(selectedTf, selectedRank);
  }

  // File Handling
  async function processFile(file: File) {
    errorMessage = null;
    successMessage = null;
    autoDetectedNote = null;

    if (!file.name.toLowerCase().endsWith('.json')) {
      errorMessage = 'Hanya berkas format .json yang didukung.';
      return;
    }

    try {
      fileName = file.name;
      fileSizeBytes = file.size;
      const text = await file.text();
      const data = JSON.parse(text);

      let tradesList: RawBacktestTrade[] = [];
      let detectedTf = '';
      let detectedRank = 0;
      let detectedName = '';

      if (Array.isArray(data)) {
        // Raw array of trades
        tradesList = data;
      } else if (data && typeof data === 'object') {
        // Full strategy object
        if (Array.isArray(data.trades)) {
          tradesList = data.trades;
        }

        if (data.timeframe && typeof data.timeframe === 'string') {
          detectedTf = data.timeframe.toLowerCase();
        }
        if (data.rank && typeof data.rank === 'number') {
          detectedRank = data.rank;
        }
        if (data.name && typeof data.name === 'string') {
          detectedName = data.name;
        }
        if (data.badgeLabel && typeof data.badgeLabel === 'string') {
          badgeLabel = data.badgeLabel;
        }
        if (data.description && typeof data.description === 'string') {
          description = data.description;
        }
        if (data.params && typeof data.params === 'object') {
          parsedParams = data.params;
        }
      }

      if (tradesList.length === 0) {
        errorMessage = 'Tidak ada transaksi yang ditemukan dalam berkas JSON tersebut.';
        rawTrades = [];
        return;
      }

      rawTrades = tradesList;

      // Apply detected values if available
      const detectedInfo: string[] = [];
      if (detectedTf && TIMEFRAMES.some((t) => t.name === detectedTf)) {
        selectedTf = detectedTf;
        detectedInfo.push(`Timeframe: ${detectedTf.toUpperCase()}`);
      }
      if (detectedRank > 0) {
        selectedRank = detectedRank;
        detectedInfo.push(`Rank: #${detectedRank}`);
      }
      if (detectedName) {
        strategyName = detectedName;
        detectedInfo.push(`Nama: "${detectedName}"`);
      } else {
        updateDefaultName(selectedTf, selectedRank);
      }

      if (detectedInfo.length > 0) {
        autoDetectedNote = `⚡ Metadata terdeteksi otomatis: ${detectedInfo.join(' • ')}`;
      }
    } catch (err: any) {
      errorMessage = 'Gagal memproses file JSON: ' + (err?.message || err);
      rawTrades = [];
    }
  }

  function handleFileInputChange(e: Event) {
    const target = e.target as HTMLInputElement;
    const file = target.files?.[0];
    if (file) processFile(file);
    target.value = '';
  }

  function handleDrop(e: DragEvent) {
    e.preventDefault();
    isDragging = false;
    const file = e.dataTransfer?.files?.[0];
    if (file) processFile(file);
  }

  // Preview computation
  const previewSummary = $derived.by<BacktestSummary | null>(() => {
    if (!rawTrades || rawTrades.length === 0) return null;
    const normalized = rawTrades.map((t, idx) => normalizeTrade(t, selectedTf, idx));
    return computeSummary(normalized);
  });

  const previewDateRange = $derived.by(() => {
    if (!rawTrades || rawTrades.length === 0) return null;
    let first = rawTrades[0]?.openTime || '';
    let last = rawTrades[rawTrades.length - 1]?.closeTime || rawTrades[rawTrades.length - 1]?.openTime || '';
    return { first: first.slice(0, 10), last: last.slice(0, 10) };
  });

  function buildStrategyFileObject(): StrategyBacktestFile {
    const summary = previewSummary;
    const tfObj = TIMEFRAMES.find((t) => t.name === selectedTf);
    const finalId = `${selectedTf.toLowerCase()}-strat-${String(selectedRank).padStart(2, '0')}`;

    return {
      id: finalId,
      timeframe: selectedTf,
      rank: selectedRank,
      name: strategyName || `${tfObj?.label || selectedTf.toUpperCase()} Strategy Rank #${selectedRank}`,
      badgeLabel: badgeLabel || (selectedRank === 1 ? 'Optuna Champion #1' : `Rank #${selectedRank}`),
      description: description || `Optimized strategy for ${selectedTf.toUpperCase()} backtest`,
      params: {
        targetRR: parsedParams.targetRR ?? 2.0,
        slPips: parsedParams.slPips ?? 20.0,
        tpPips: parsedParams.tpPips ?? 40.0,
        entryFilter: parsedParams.entryFilter ?? 'Order Flow Reversal Filter',
        mitigationLevel: parsedParams.mitigationLevel ?? 'Standard',
        compressionRequired: parsedParams.compressionRequired ?? true,
        minWickShare: parsedParams.minWickShare ?? 0.25,
        sessionFilter: parsedParams.sessionFilter ?? 'London & NY',
        orderMode: parsedParams.orderMode ?? 'Hybrid Pending/Market',
        trailingTriggerRR: parsedParams.trailingTriggerRR ?? 1.5,
        optunaTrial: parsedParams.optunaTrial ?? selectedRank * 10,
        optunaObjectiveScore: parsedParams.optunaObjectiveScore ?? (summary ? Number((summary.sharpeRatio * 1.5).toFixed(2)) : 3.0),
        ...parsedParams
      },
      metrics: {
        netProfit: summary?.netProfit ?? 0,
        winRate: summary?.winRate ?? 0,
        profitFactor: summary?.profitFactor ?? 1,
        maxDrawdown: summary?.maxDrawdown ?? 0,
        maxDrawdownPercent: summary?.maxDrawdownPercent ?? 0,
        totalTrades: summary?.totalTrades ?? rawTrades.length,
        winCount: summary?.winCount ?? 0,
        lossCount: summary?.lossCount ?? 0,
        sharpeRatio: summary?.sharpeRatio ?? 0,
        calmarRatio: summary ? Number((summary.netProfit / Math.max(1, summary.maxDrawdown)).toFixed(2)) : 0,
        avgRR: summary?.avgRR ?? 0,
        expectancy: summary?.expectancy ?? 0
      },
      trades: rawTrades
    };
  }

  function handleApply() {
    if (!rawTrades || rawTrades.length === 0) {
      errorMessage = 'Silakan pilih berkas JSON transaksi terlebih dahulu.';
      return;
    }
    const fileObj = buildStrategyFileObject();
    onApplyStrategy(fileObj);
    onClose();
  }

  async function handleSaveToSystem() {
    if (!rawTrades || rawTrades.length === 0) {
      errorMessage = 'Silakan pilih berkas JSON transaksi terlebih dahulu.';
      return;
    }
    if (!onSaveToSystem) {
      handleDownloadJson();
      return;
    }

    isSaving = true;
    errorMessage = null;
    successMessage = null;

    try {
      const fileObj = buildStrategyFileObject();
      const res = await onSaveToSystem(fileObj);
      if (res.success) {
        successMessage = `Berhasil disimpan ke ${res.relativePath}! Data langsung aktif di sistem.`;
        setTimeout(() => {
          onApplyStrategy(fileObj);
          onClose();
        }, 800);
      } else {
        errorMessage = res.error || 'Gagal menyimpan berkas ke sistem.';
      }
    } catch (err: any) {
      errorMessage = 'Error saving: ' + (err?.message || err);
    } finally {
      isSaving = false;
    }
  }

  function handleDownloadJson() {
    if (!rawTrades || rawTrades.length === 0) return;
    const fileObj = buildStrategyFileObject();
    const blob = new Blob([JSON.stringify(fileObj, null, 2)], { type: 'application/json' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${selectedRank}.json`;
    a.click();
    URL.revokeObjectURL(url);
  }

  function handleKeydown(e: KeyboardEvent) {
    if (!isOpen) return;
    if (e.key === 'Escape') onClose();
  }
</script>

<svelte:window onkeydown={handleKeydown} />

{#if isOpen}
  <!-- svelte-ignore a11y_click_events_have_key_events -->
  <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
  <div 
    class="fixed inset-0 z-50 flex items-center justify-center p-3 sm:p-5 bg-slate-900/60 backdrop-blur-xs animate-in fade-in duration-200"
    role="presentation"
    onclick={(e) => { if (e.target === e.currentTarget) onClose(); }}
  >
    <!-- svelte-ignore a11y_click_events_have_key_events -->
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div 
      class="bg-white rounded-2xl shadow-2xl border border-sky-100 flex flex-col w-full max-w-2xl max-h-[92vh] overflow-hidden animate-in zoom-in-95 duration-200"
      onclick={(e) => e.stopPropagation()}
      role="dialog"
      aria-modal="true"
      tabindex="-1"
    >
      <!-- MODAL HEADER -->
      <div class="px-5 py-4 bg-gradient-to-r from-sky-500 via-sky-600 to-blue-600 text-white flex items-center justify-between shrink-0 shadow-xs">
        <div class="flex items-center gap-3">
          <div class="w-10 h-10 rounded-xl bg-white/15 flex items-center justify-center backdrop-blur-xs border border-white/20 shadow-inner">
            <Upload class="w-5 h-5 text-white" />
          </div>
          <div>
            <div class="flex items-center gap-2">
              <h2 class="text-base font-extrabold tracking-tight">Import Backtest Strategy</h2>
              <span class="px-2 py-0.5 rounded-full text-[10px] font-bold bg-white/20 uppercase tracking-wider text-sky-100">
                Custom Upload
              </span>
            </div>
            <p class="text-xs text-sky-100/90 font-medium mt-0.5">
              Tentukan target Timeframe & Rank untuk memetakan data backtest ke sistem.
            </p>
          </div>
        </div>
        <button
          onclick={onClose}
          class="w-8 h-8 rounded-lg bg-white/10 hover:bg-white/20 flex items-center justify-center text-white transition-all cursor-pointer"
          title="Tutup (Esc)"
        >
          <X class="w-4 h-4" />
        </button>
      </div>

      <!-- MODAL BODY (SCROLLABLE) -->
      <div class="p-5 overflow-y-auto space-y-4 flex-1 text-slate-700 text-xs">
        
        <!-- TARGET TIMEFRAME & RANK FORM -->
        <div class="bg-sky-50/70 border border-sky-200/80 rounded-xl p-4 space-y-3.5 shadow-2xs">
          <div class="flex items-center gap-1.5 text-sky-900 font-bold text-[13px]">
            <Layers class="w-4 h-4 text-sky-600" />
            <span>Target Penempatan Strategi</span>
          </div>

          <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5">
            <!-- Timeframe Dropdown -->
            <div>
              <label for="import-tf-select" class="block text-[11px] font-bold text-slate-700 uppercase tracking-wider mb-1">
                Target Timeframe *
              </label>
              <select
                id="import-tf-select"
                value={selectedTf}
                onchange={(e) => handleTfChange(e.currentTarget.value)}
                class="w-full bg-white border border-sky-200 rounded-lg px-3 py-2 text-xs font-semibold text-slate-800 focus:outline-none focus:ring-2 focus:ring-sky-500 shadow-2xs cursor-pointer"
              >
                {#each TIMEFRAMES as tf}
                  <option value={tf.name}>
                    {tf.name.toUpperCase()} — {tf.label}
                  </option>
                {/each}
              </select>
            </div>

            <!-- Rank Selector -->
            <div>
              <label for="import-rank-input" class="block text-[11px] font-bold text-slate-700 uppercase tracking-wider mb-1">
                Target Rank (Urutan Strategi) *
              </label>
              <div class="flex items-center gap-1.5">
                <input
                  id="import-rank-input"
                  type="number"
                  min="1"
                  max="99"
                  value={selectedRank}
                  oninput={(e) => handleRankChange(Number(e.currentTarget.value))}
                  class="w-20 bg-white border border-sky-200 rounded-lg px-3 py-2 text-xs font-extrabold text-slate-800 focus:outline-none focus:ring-2 focus:ring-sky-500 shadow-2xs text-center"
                />
                <!-- Quick Rank Buttons -->
                <div class="flex items-center gap-1 flex-1">
                  {#each [1, 2, 3, 4, 5] as rk}
                    <button
                      type="button"
                      onclick={() => handleRankChange(rk)}
                      class="flex-1 py-2 rounded-lg text-[11px] font-bold border transition-all cursor-pointer {selectedRank === rk ? 'bg-sky-600 text-white border-sky-600 shadow-xs' : 'bg-white text-slate-600 border-sky-200 hover:bg-sky-50'}"
                    >
                      #{rk}
                    </button>
                  {/each}
                </div>
              </div>
            </div>
          </div>

          <!-- Strategy Name & Badge -->
          <div class="grid grid-cols-1 sm:grid-cols-2 gap-3.5 pt-1 border-t border-sky-200/50">
            <div>
              <label for="import-strat-name" class="block text-[11px] font-bold text-slate-700 uppercase tracking-wider mb-1">
                Nama Strategi
              </label>
              <input
                id="import-strat-name"
                type="text"
                bind:value={strategyName}
                placeholder="Contoh: M15 Order Flow Reversal Champion"
                class="w-full bg-white border border-sky-200 rounded-lg px-3 py-2 text-xs font-semibold text-slate-800 focus:outline-none focus:ring-2 focus:ring-sky-500 shadow-2xs"
              />
            </div>

            <div>
              <label for="import-badge-label" class="block text-[11px] font-bold text-slate-700 uppercase tracking-wider mb-1">
                Badge Label
              </label>
              <input
                id="import-badge-label"
                type="text"
                bind:value={badgeLabel}
                placeholder="Contoh: Optuna Champion #1"
                class="w-full bg-white border border-sky-200 rounded-lg px-3 py-2 text-xs font-semibold text-slate-800 focus:outline-none focus:ring-2 focus:ring-sky-500 shadow-2xs"
              />
            </div>
          </div>

          <!-- System Path Indicator -->
          <div class="flex items-center gap-2 text-[11px] text-sky-800 bg-sky-100/60 border border-sky-200 px-3 py-1.5 rounded-lg font-mono">
            <span class="font-bold uppercase tracking-wider text-sky-700">Target File:</span>
            <span class="font-bold text-sky-950">src/data/backtests/{selectedTf}/{selectedRank}.json</span>
          </div>
        </div>

        <!-- DROPZONE AREA -->
        <div>
          <label for="import-strategy-file" class="block text-[11px] font-bold text-slate-700 uppercase tracking-wider mb-1.5">
            Pilih Berkas JSON Backtest *
          </label>

          <input
            id="import-strategy-file"
            type="file"
            accept=".json"
            bind:this={fileInput}
            onchange={handleFileInputChange}
            class="hidden"
          />

          <div
            role="button"
            tabindex="0"
            onclick={() => fileInput.click()}
            onkeydown={(e) => { if (e.key === 'Enter' || e.key === ' ') fileInput.click(); }}
            ondragover={(e) => { e.preventDefault(); isDragging = true; }}
            ondragleave={() => { isDragging = false; }}
            ondrop={handleDrop}
            class="border-2 border-dashed rounded-xl p-5 text-center transition-all cursor-pointer flex flex-col items-center justify-center gap-2 {isDragging ? 'border-sky-500 bg-sky-50 scale-[1.01]' : fileName ? 'border-emerald-300 bg-emerald-50/40' : 'border-sky-300/80 bg-white hover:bg-sky-50/40 hover:border-sky-400'}"
          >
            {#if fileName}
              <div class="w-10 h-10 rounded-full bg-emerald-100 text-emerald-600 flex items-center justify-center">
                <FileJson class="w-5 h-5" />
              </div>
              <div>
                <div class="font-bold text-slate-800 text-xs flex items-center justify-center gap-1.5">
                  <span>{fileName}</span>
                  <span class="text-[10.5px] text-slate-500 font-mono">({(fileSizeBytes / 1024).toFixed(1)} KB)</span>
                </div>
                <div class="text-[11px] text-emerald-700 font-semibold mt-0.5">
                  ✓ Berhasil diurai: {rawTrades.length.toLocaleString()} transaksi ditemukan
                </div>
              </div>
              <span class="text-[10px] text-sky-700 underline font-medium mt-1">
                Klik atau seret untuk mengganti file
              </span>
            {:else}
              <div class="w-10 h-10 rounded-full bg-sky-100 text-sky-600 flex items-center justify-center">
                <Upload class="w-5 h-5" />
              </div>
              <div>
                <p class="font-bold text-slate-700 text-xs">
                  Klik untuk memilih file atau seret file ke sini
                </p>
                <p class="text-[11px] text-slate-500 mt-0.5">
                  Mendukung berkas <span class="font-mono font-bold text-sky-700">.json</span> (berupa objek strategi sistem maupun array trade)
                </p>
              </div>
            {/if}
          </div>
        </div>

        <!-- AUTO-DETECTED NOTIFICATION -->
        {#if autoDetectedNote}
          <div class="flex items-center gap-2 px-3 py-2 bg-amber-50 border border-amber-200 text-amber-800 rounded-lg text-xs animate-in fade-in">
            <Sparkles class="w-4 h-4 text-amber-600 shrink-0" />
            <span class="font-medium">{autoDetectedNote}</span>
          </div>
        {/if}

        <!-- ERROR & SUCCESS MESSAGES -->
        {#if errorMessage}
          <div class="flex items-center gap-2 px-3 py-2 bg-rose-50 border border-rose-200 text-rose-700 rounded-lg text-xs animate-in fade-in">
            <AlertCircle class="w-4 h-4 shrink-0 text-rose-600" />
            <span>{errorMessage}</span>
          </div>
        {/if}

        {#if successMessage}
          <div class="flex items-center gap-2 px-3 py-2 bg-emerald-50 border border-emerald-200 text-emerald-800 rounded-lg text-xs animate-in fade-in">
            <CheckCircle2 class="w-4 h-4 shrink-0 text-emerald-600" />
            <span>{successMessage}</span>
          </div>
        {/if}

        <!-- METRICS PREVIEW SNAPSHOT -->
        {#if previewSummary && rawTrades.length > 0}
          <div class="border border-slate-200 rounded-xl p-3.5 bg-slate-50/60 space-y-2.5">
            <div class="flex items-center justify-between">
              <span class="font-bold text-slate-800 text-xs flex items-center gap-1.5">
                <Trophy class="w-3.5 h-3.5 text-amber-500" />
                <span>Pratinjau Metrik Performa</span>
              </span>
              {#if previewDateRange}
                <span class="text-[10px] text-slate-500 font-mono flex items-center gap-1">
                  <Calendar class="w-3 h-3 text-slate-400" />
                  {previewDateRange.first} s.d. {previewDateRange.last}
                </span>
              {/if}
            </div>

            <div class="grid grid-cols-2 sm:grid-cols-4 gap-2">
              <div class="bg-white border border-slate-200/80 rounded-lg p-2 text-center shadow-2xs">
                <div class="text-[10px] text-slate-500 uppercase font-semibold">Total Trades</div>
                <div class="text-sm font-extrabold text-slate-800 font-mono mt-0.5">
                  {previewSummary.totalTrades.toLocaleString()}
                </div>
              </div>

              <div class="bg-white border border-slate-200/80 rounded-lg p-2 text-center shadow-2xs">
                <div class="text-[10px] text-slate-500 uppercase font-semibold">Net Profit</div>
                <div class="text-sm font-extrabold font-mono mt-0.5 {previewSummary.netProfit >= 0 ? 'text-emerald-600' : 'text-rose-600'}">
                  {formatCurrency(previewSummary.netProfit)}
                </div>
              </div>

              <div class="bg-white border border-slate-200/80 rounded-lg p-2 text-center shadow-2xs">
                <div class="text-[10px] text-slate-500 uppercase font-semibold">Win Rate</div>
                <div class="text-sm font-extrabold text-slate-800 font-mono mt-0.5">
                  {previewSummary.winRate.toFixed(1)}%
                </div>
              </div>

              <div class="bg-white border border-slate-200/80 rounded-lg p-2 text-center shadow-2xs">
                <div class="text-[10px] text-slate-500 uppercase font-semibold">Profit Factor</div>
                <div class="text-sm font-extrabold text-slate-800 font-mono mt-0.5">
                  {previewSummary.profitFactor.toFixed(2)}
                </div>
              </div>
            </div>
          </div>
        {/if}

      </div>

      <!-- MODAL FOOTER -->
      <div class="px-5 py-3.5 bg-slate-50 border-t border-slate-200 flex flex-wrap items-center justify-between gap-2 shrink-0">
        <div class="flex items-center gap-1.5">
          <button
            type="button"
            onclick={handleDownloadJson}
            disabled={rawTrades.length === 0}
            class="px-2.5 py-1.5 rounded-lg text-xs font-semibold text-slate-700 bg-white hover:bg-slate-100 border border-slate-300 disabled:opacity-40 disabled:cursor-not-allowed transition-all flex items-center gap-1 cursor-pointer shadow-2xs"
            title="Unduh berkas format standar {selectedRank}.json"
          >
            <Download class="w-3.5 h-3.5 text-slate-500" />
            <span class="hidden sm:inline">Download JSON Standar</span>
          </button>
        </div>

        <div class="flex items-center gap-2 ml-auto">
          <button
            type="button"
            onclick={onClose}
            class="px-3.5 py-1.5 rounded-lg text-xs font-semibold text-slate-600 hover:bg-slate-200/70 border border-transparent transition-all cursor-pointer"
          >
            Batal
          </button>

          <!-- Action 1: Load to Dashboard In-Memory -->
          <button
            type="button"
            onclick={handleApply}
            disabled={rawTrades.length === 0}
            class="px-3.5 py-1.5 rounded-lg text-xs font-bold text-sky-800 bg-sky-100 hover:bg-sky-200 border border-sky-300 disabled:opacity-40 disabled:cursor-not-allowed transition-all flex items-center gap-1.5 shadow-2xs cursor-pointer active:scale-95"
            title="Analisis langsung di dashboard tanpa menyimpan ke disk"
          >
            <span>Preview di Dashboard</span>
            <ArrowRight class="w-3.5 h-3.5" />
          </button>

          <!-- Action 2: Save to Project File -->
          <button
            type="button"
            onclick={handleSaveToSystem}
            disabled={rawTrades.length === 0 || isSaving}
            class="px-4 py-1.5 rounded-lg text-xs font-bold text-white bg-gradient-to-r from-emerald-600 to-teal-600 hover:from-emerald-500 hover:to-teal-500 disabled:opacity-40 disabled:cursor-not-allowed transition-all flex items-center gap-1.5 shadow-sm cursor-pointer active:scale-95"
            title="Simpan permanen ke folder proyek src/data/backtests/{selectedTf}/{selectedRank}.json"
          >
            <Save class="w-3.5 h-3.5 text-white" />
            <span>{isSaving ? 'Menyimpan...' : 'Simpan ke Proyek & Buka'}</span>
          </button>
        </div>
      </div>
    </div>
  </div>
{/if}
