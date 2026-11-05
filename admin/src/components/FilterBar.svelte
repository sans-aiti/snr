<script lang="ts">
  import { Search, X, Filter, Calendar } from 'lucide-svelte';

  interface Props {
    searchQuery: string;
    selectedType: string;
    selectedOrderMode: string;
    selectedStatus: string;
    selectedYear?: string;
    availableYears?: string[];
    startDate?: string;
    endDate?: string;
    minDate?: string;
    maxDate?: string;
    totalCount: number;
    filteredCount: number;
    onResetFilters: () => void;
  }

  let {
    searchQuery = $bindable(),
    selectedType = $bindable(),
    selectedOrderMode = $bindable(),
    selectedStatus = $bindable(),
    selectedYear = $bindable('ALL'),
    startDate = $bindable(''),
    endDate = $bindable(''),
    minDate = '',
    maxDate = '',
    availableYears = [],
    totalCount,
    filteredCount,
    onResetFilters
  }: Props = $props();

  const hasActiveFilters = $derived(
    Boolean(searchQuery) || 
    selectedType !== 'ALL' || 
    selectedOrderMode !== 'ALL' || 
    selectedStatus !== 'ALL' ||
    selectedYear !== 'ALL' ||
    Boolean(startDate) ||
    Boolean(endDate)
  );
</script>

<div class="flex-none px-6 py-2">
  <div class="flex flex-wrap items-center justify-between gap-3 bg-white/95 border border-sky-200 rounded-xl px-4 py-2 backdrop-blur-sm shadow-xs">
    <!-- Left: Filter Controls with Clear Section Labels -->
    <div class="flex flex-wrap items-center gap-3 md:gap-4">
      <!-- Section Label: Filter -->
      <div class="flex items-center gap-1.5 px-2.5 py-1 rounded-lg bg-sky-100/80 border border-sky-200 text-sky-950 text-xs font-black shadow-2xs">
        <Filter class="w-3.5 h-3.5 text-sky-700" />
        <span class="tracking-wide uppercase text-[11px]">Filter:</span>
      </div>

      <!-- 1. Filter: Type Order (ALL / BUY / SELL) -->
      <div class="flex items-center gap-1.5 text-xs">
        <span class="font-bold text-slate-600 text-[11.5px] whitespace-nowrap">Type Order:</span>
        <div class="flex items-center bg-sky-100/70 p-0.5 rounded-lg border border-sky-200">
          <button
            onclick={() => {
              selectedType = 'ALL';
              if (selectedOrderMode !== 'ALL') selectedOrderMode = 'ALL';
            }}
            class="px-2.5 py-0.5 rounded-md transition-all font-medium {selectedType === 'ALL' ? 'bg-sky-500 text-white font-bold shadow-xs' : 'text-slate-600 hover:text-sky-900'}"
          >
            All
          </button>
          <button
            onclick={() => {
              selectedType = 'BUY';
              if (selectedOrderMode.startsWith('Sell')) selectedOrderMode = 'ALL';
            }}
            class="px-2.5 py-0.5 rounded-md transition-all font-medium {selectedType === 'BUY' ? 'bg-sky-600 text-white font-bold shadow-xs' : 'text-slate-600 hover:text-sky-900'}"
          >
            BUY
          </button>
          <button
            onclick={() => {
              selectedType = 'SELL';
              if (selectedOrderMode.startsWith('Buy')) selectedOrderMode = 'ALL';
            }}
            class="px-2.5 py-0.5 rounded-md transition-all font-medium {selectedType === 'SELL' ? 'bg-sky-600 text-white font-bold shadow-xs' : 'text-slate-600 hover:text-sky-900'}"
          >
            SELL
          </button>
        </div>
      </div>

      <!-- 2. Filter: Mode Order (Limit / Stop) -->
      <div class="flex items-center gap-1.5 text-xs">
        <span class="font-bold text-slate-600 text-[11.5px] whitespace-nowrap">Mode Order:</span>
        <div class="relative">
          <select
            bind:value={selectedOrderMode}
            class="bg-sky-50/90 border border-sky-200 rounded-lg px-2.5 py-1 text-xs text-slate-700 font-semibold focus:outline-none focus:border-sky-500 focus:ring-1 focus:ring-sky-400 transition-all cursor-pointer"
          >
            <option value="ALL">All Modes</option>
            {#if selectedType === 'ALL' || selectedType === 'BUY'}
              <option value="Buy Limit">Buy Limit</option>
              <option value="Buy Stop">Buy Stop</option>
            {/if}
            {#if selectedType === 'ALL' || selectedType === 'SELL'}
              <option value="Sell Limit">Sell Limit</option>
              <option value="Sell Stop">Sell Stop</option>
            {/if}
          </select>
        </div>
      </div>

      <!-- 3. Filter: Result (ALL / WIN / LOSS) -->
      <div class="flex items-center gap-1.5 text-xs">
        <span class="font-bold text-slate-600 text-[11.5px] whitespace-nowrap">Result:</span>
        <div class="flex items-center bg-sky-100/70 p-0.5 rounded-lg border border-sky-200">
          <button
            onclick={() => selectedStatus = 'ALL'}
            class="px-2.5 py-0.5 rounded-md transition-all font-medium {selectedStatus === 'ALL' ? 'bg-sky-500 text-white font-bold shadow-xs' : 'text-slate-600 hover:text-sky-900'}"
          >
            All
          </button>
          <button
            onclick={() => selectedStatus = 'WIN'}
            class="px-2.5 py-0.5 rounded-md transition-all font-medium {selectedStatus === 'WIN' ? 'bg-emerald-600 text-white font-bold shadow-xs' : 'text-emerald-700 hover:text-emerald-900'}"
          >
            WIN
          </button>
          <button
            onclick={() => selectedStatus = 'LOSS'}
            class="px-2.5 py-0.5 rounded-md transition-all font-medium {selectedStatus === 'LOSS' ? 'bg-rose-600 text-white font-bold shadow-xs' : 'text-rose-700 hover:text-rose-900'}"
          >
            LOSS
          </button>
        </div>
      </div>

      <!-- 4. Filter: Year (ALL / 2026 / 2025 ...) -->
      {#if availableYears && availableYears.length > 0}
        <div class="flex items-center gap-1.5 text-xs">
          <span class="font-bold text-slate-600 text-[11.5px] whitespace-nowrap">Year:</span>
          <div class="relative">
            <select
              bind:value={selectedYear}
              class="bg-sky-50/90 border border-sky-200 rounded-lg px-2.5 py-1 text-xs text-slate-700 font-semibold focus:outline-none focus:border-sky-500 focus:ring-1 focus:ring-sky-400 transition-all cursor-pointer"
            >
              <option value="ALL">All Years</option>
              {#each availableYears as yr}
                <option value={yr}>{yr}</option>
              {/each}
            </select>
          </div>
        </div>
      {/if}

      <!-- 5. Filter: Date Range (Start Date - End Date) -->
      <div class="flex items-center gap-1.5 text-xs">
        <span class="font-bold text-slate-600 text-[11.5px] whitespace-nowrap flex items-center gap-1">
          <Calendar class="w-3 h-3 text-sky-600" />
          <span>Date:</span>
        </span>
        <div class="flex items-center gap-1 bg-sky-50/90 border border-sky-200 rounded-lg p-0.5">
          <input
            type="date"
            bind:value={startDate}
            min={minDate}
            max={endDate || maxDate}
            class="bg-white/95 border border-sky-200 rounded px-1.5 py-0.5 text-xs text-slate-700 font-semibold focus:outline-none focus:border-sky-500 cursor-pointer"
            title="Start Date (From)"
          />
          <span class="text-slate-400 font-bold text-[11px] px-0.5">to</span>
          <input
            type="date"
            bind:value={endDate}
            min={startDate || minDate}
            max={maxDate}
            class="bg-white/95 border border-sky-200 rounded px-1.5 py-0.5 text-xs text-slate-700 font-semibold focus:outline-none focus:border-sky-500 cursor-pointer"
            title="End Date (To)"
          />
          {#if startDate || endDate}
            <button
              onclick={() => { startDate = ''; endDate = ''; }}
              class="text-slate-400 hover:text-rose-600 px-1 font-black text-xs cursor-pointer"
              title="Reset date filter"
            >
              ✕
            </button>
          {/if}
        </div>
      </div>

      <!-- Search Box -->
      <div class="relative min-w-[160px] md:min-w-[200px]">
        <Search class="absolute left-3 top-1/2 -translate-y-1/2 w-3.5 h-3.5 text-sky-500 pointer-events-none" />
        <input
          type="text"
          bind:value={searchQuery}
          placeholder="Search ticket, notes..."
          class="w-full bg-sky-50/50 border border-sky-200 rounded-lg pl-8.5 pr-3 py-1 text-xs text-slate-800 placeholder-slate-400 focus:outline-none focus:border-sky-500 focus:ring-1 focus:ring-sky-400 transition-all font-sans"
        />
        {#if searchQuery}
          <button 
            onclick={() => searchQuery = ''}
            class="absolute right-2.5 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600"
          >
            <X class="w-3.5 h-3.5" />
          </button>
        {/if}
      </div>

      {#if hasActiveFilters}
        <button
          onclick={onResetFilters}
          class="flex items-center gap-1 text-xs text-rose-600 hover:text-rose-800 hover:underline px-1.5 py-0.5 font-bold"
          title="Reset all active filters"
        >
          <X class="w-3.5 h-3.5" />
          <span>Reset Filters</span>
        </button>
      {/if}
    </div>

    <!-- Right: Visible count -->
    <div class="flex items-center gap-3 text-xs text-slate-500">
      <div class="flex items-center gap-1">
        <span>
          Showing <strong class="text-sky-900 font-mono font-bold">{filteredCount.toLocaleString()}</strong> of <strong class="text-slate-700 font-mono font-bold">{totalCount.toLocaleString()}</strong> trades
        </span>
      </div>
    </div>
  </div>
</div>
