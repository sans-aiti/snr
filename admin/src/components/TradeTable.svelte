<script lang="ts">
  import { 
    ArrowUpRight, 
    ArrowDownRight, 
    ArrowUpDown, 
    ArrowUp, 
    ArrowDown, 
    Info, 
    ChevronUp,
    ChevronDown,
    Calendar,
    FolderKanban,
    Download,
    TrendingUp,
    AlertTriangle,
    Zap,
    ShieldAlert,
    Layers,
    Maximize2,
    ChevronLeft,
    ChevronRight,
    ChevronsLeft,
    ChevronsRight
  } from 'lucide-svelte';
  import type { TradeRecord } from '../types/trade';
  import { formatCurrency, exportTradesToCsv, DEFAULT_INSTRUMENT, calculateStreaks } from '../data/sampleBacktest';

  interface Props {
    trades: TradeRecord[];
    sortBy: string;
    sortDesc: boolean;
    onSortChange: (column: string) => void;
    onSelectTrade: (trade: TradeRecord) => void;
    selectedType?: string;
    selectedOrderMode?: string;
    selectedStatus?: string;
    selectedYear?: string;
    startDate?: string;
    endDate?: string;
    onOpenStreakModal?: (type: 'WIN' | 'LOSS', trades?: TradeRecord[], title?: string) => void;
    onOpenEquityModal?: (tab: 'EQUITY' | 'UNDERWATER', trades?: TradeRecord[], title?: string) => void;
    onOpenTradesModal?: (trades: TradeRecord[], title: string) => void;
  }

  let { 
    trades, 
    sortBy, 
    sortDesc, 
    onSortChange, 
    onSelectTrade,
    selectedType = 'ALL',
    selectedOrderMode = 'ALL',
    selectedStatus = 'ALL',
    selectedYear = 'ALL',
    startDate = '',
    endDate = '',
    onOpenStreakModal,
    onOpenEquityModal,
    onOpenTradesModal
  }: Props = $props();

  let tableContainer: HTMLDivElement | null = $state(null);
  let collapsedYears = $state<Record<string, boolean>>({});
  let collapsedMonths = $state<Record<string, boolean>>({});

  interface YearFilterState {
    type: string;
    orderMode: string;
    status: string;
  }

  let yearFilters = $state<Record<string, YearFilterState>>({});

  function getYearFilter(yearKey: string): YearFilterState {
    return yearFilters[yearKey] ?? {
      type: 'ALL',
      orderMode: 'ALL',
      status: 'ALL',
    };
  }

  function setYearFilter(yearKey: string, field: keyof YearFilterState, value: string) {
    const current = getYearFilter(yearKey);
    yearFilters[yearKey] = {
      ...current,
      [field]: value
    };
  }

  function resetYearFilter(yearKey: string) {
    if (yearFilters[yearKey]) {
      const copy = { ...yearFilters };
      delete copy[yearKey];
      yearFilters = copy;
    }
  }

  function isYearFilterActive(yearKey: string): boolean {
    const f = yearFilters[yearKey];
    if (!f) return false;
    return f.type !== 'ALL' || f.orderMode !== 'ALL' || f.status !== 'ALL';
  }

  function getYearFilterSummary(yearKey: string): string {
    const f = yearFilters[yearKey];
    if (!f) return '';
    const parts: string[] = [];
    if (f.type !== 'ALL') parts.push(f.type);
    if (f.orderMode !== 'ALL') parts.push(f.orderMode);
    if (f.status !== 'ALL') parts.push(f.status);
    return parts.join(' • ');
  }

  interface MonthFilterState {
    type: string;
    orderMode: string;
    status: string;
  }

  let monthFilters = $state<Record<string, MonthFilterState>>({});

  function getMonthFilter(monthKey: string): MonthFilterState {
    return monthFilters[monthKey] ?? {
      type: 'ALL',
      orderMode: 'ALL',
      status: 'ALL',
    };
  }

  function setMonthFilter(monthKey: string, field: keyof MonthFilterState, value: string) {
    const current = getMonthFilter(monthKey);
    monthFilters[monthKey] = {
      ...current,
      [field]: value
    };
    monthPages[monthKey] = 1;
  }

  function resetMonthFilter(monthKey: string) {
    if (monthFilters[monthKey]) {
      const copy = { ...monthFilters };
      delete copy[monthKey];
      monthFilters = copy;
      monthPages[monthKey] = 1;
    }
  }

  // Month-level pagination state
  let monthPages = $state<Record<string, number>>({});
  let monthPageSizes = $state<Record<string, number>>({});

  function getMonthPage(monthKey: string): number {
    return monthPages[monthKey] ?? 1;
  }

  function setMonthPage(monthKey: string, page: number) {
    monthPages[monthKey] = page;
  }

  function getMonthPageSize(monthKey: string): number {
    return monthPageSizes[monthKey] ?? 25;
  }

  function setMonthPageSize(monthKey: string, size: number) {
    monthPageSizes[monthKey] = size;
    monthPages[monthKey] = 1;
  }

  function getFilteredMonthTrades(monthKey: string, items: TradeRecord[]): TradeRecord[] {
    const filter = monthFilters[monthKey];
    if (!filter) return items;

    return items.filter((t) => {
      if (filter.type !== 'ALL' && t.type !== filter.type) return false;
      if (filter.orderMode !== 'ALL' && t.orderMode !== filter.orderMode) return false;
      if (filter.status !== 'ALL' && t.status !== filter.status) return false;
      return true;
    });
  }

  function handleExportYear(yGroup: YearGroup) {
    const tradesToExport: TradeRecord[] = [];
    for (const m of yGroup.months) {
      for (const t of m.items) {
        tradesToExport.push(t);
      }
    }
    tradesToExport.sort((a, b) => (a.openTime || '').localeCompare(b.openTime || ''));

    const yFilter = getYearFilter(yGroup.year);
    const filterParts: string[] = [];
    if (yFilter.type !== 'ALL') filterParts.push(yFilter.type);
    if (yFilter.orderMode !== 'ALL') filterParts.push(yFilter.orderMode.replace(/\s+/g, '_'));
    if (yFilter.status !== 'ALL') filterParts.push(yFilter.status);

    const filterSuffix = filterParts.length > 0 ? `_${filterParts.join('_')}` : '';
    const dateStr = new Date().toISOString().slice(0, 10);
    const filename = `backtest_${DEFAULT_INSTRUMENT}_Year_${yGroup.year}${filterSuffix}_${dateStr}.csv`;

    exportTradesToCsv(tradesToExport, filename);
  }

  function handleExportMonth(mGroup: MonthGroup) {
    const tradesToExport = getFilteredMonthTrades(mGroup.key, mGroup.items);
    const mFilter = getMonthFilter(mGroup.key);
    const filterParts: string[] = [];
    if (mFilter.type !== 'ALL') filterParts.push(mFilter.type);
    if (mFilter.orderMode !== 'ALL') filterParts.push(mFilter.orderMode.replace(/\s+/g, '_'));
    if (mFilter.status !== 'ALL') filterParts.push(mFilter.status);

    const filterSuffix = filterParts.length > 0 ? `_${filterParts.join('_')}` : '';
    const dateStr = new Date().toISOString().slice(0, 10);
    const filename = `backtest_${DEFAULT_INSTRUMENT}_${mGroup.key}${filterSuffix}_${dateStr}.csv`;

    exportTradesToCsv(tradesToExport, filename);
  }

  function isYearCollapsed(yearKey: string, yearIndex: number): boolean {
    if (collapsedYears[yearKey] !== undefined) {
      return collapsedYears[yearKey];
    }
    // Default: index 0 (newest year) is open (false), all older years are collapsed (true)
    return yearIndex !== 0;
  }

  function toggleYear(yearKey: string, yearIndex: number) {
    const current = isYearCollapsed(yearKey, yearIndex);
    collapsedYears[yearKey] = !current;
  }

  function isMonthCollapsed(monthKey: string, monthIndex: number, yearIndex: number): boolean {
    if (collapsedMonths[monthKey] !== undefined) {
      return collapsedMonths[monthKey];
    }
    // Default: in the newest year (yearIndex === 0), only the newest month (monthIndex === 0) is open (false)
    return !(yearIndex === 0 && monthIndex === 0);
  }

  function toggleMonth(monthKey: string, monthIndex: number, yearIndex: number) {
    const current = isMonthCollapsed(monthKey, monthIndex, yearIndex);
    collapsedMonths[monthKey] = !current;
  }

  function toggleAll(collapse: boolean) {
    const nextYears: Record<string, boolean> = {};
    const nextMonths: Record<string, boolean> = {};
    for (const y of groupedYears) {
      nextYears[y.year] = collapse;
      for (const m of y.months) {
        nextMonths[m.key] = collapse;
      }
    }
    collapsedYears = nextYears;
    collapsedMonths = nextMonths;
  }

  interface MonthGroup {
    key: string;
    label: string;
    items: TradeRecord[];
    totalTrades: number;
    wins: number;
    losses: number;
    winRate: number;
    avgRR: number;
    grossProfit: number;
    grossLoss: number;
    commission: number;
    swap: number;
    netProfit: number;
    profitFactor: number;
    maxDrawdown: number;
    bestTrade: number;
    worstTrade: number;
    maxConsecutiveWins: number;
    maxConsecutiveWinProfit: number;
    maxConsecutiveLosses: number;
    maxConsecutiveLossDrawdown: number;
  }

  interface YearGroup {
    year: string;
    label: string;
    months: MonthGroup[];
    trades: TradeRecord[];
    rawTotalTrades: number;
    totalTrades: number;
    wins: number;
    losses: number;
    winRate: number;
    avgRR: number;
    grossProfit: number;
    grossLoss: number;
    commission: number;
    swap: number;
    netProfit: number;
    profitFactor: number;
    maxDrawdown: number;
    isFiltered: boolean;
    activeFilterSummary: string;
    maxConsecutiveWins: number;
    maxConsecutiveWinProfit: number;
    maxConsecutiveLosses: number;
    maxConsecutiveLossDrawdown: number;
  }

  // Group trades by Year -> Month with exact financial & execution analytics
  const groupedYears = $derived.by<YearGroup[]>(() => {
    const yearMap = new Map<string, {
      year: string;
      label: string;
      monthMap: Map<string, {
        key: string;
        label: string;
        items: TradeRecord[];
      }>;
    }>();

    for (const t of trades) {
      const yearKey = t.openTime ? t.openTime.replace(/\./g, '-').slice(0, 4) : 'Other';
      const monthKey = t.openTime ? t.openTime.replace(/\./g, '-').slice(0, 7) : 'Other';

      let yGroup = yearMap.get(yearKey);
      if (!yGroup) {
        yGroup = {
          year: yearKey,
          label: yearKey === 'Other' ? 'Other' : `Year ${yearKey}`,
          monthMap: new Map()
        };
        yearMap.set(yearKey, yGroup);
      }

      let mGroup = yGroup.monthMap.get(monthKey);
      if (!mGroup) {
        let label = monthKey;
        const parts = monthKey.split('-');
        if (parts.length === 2) {
          const d = new Date(Number(parts[0]), Number(parts[1]) - 1);
          if (!isNaN(d.getTime())) {
            label = d.toLocaleDateString('en-US', { month: 'long', year: 'numeric' });
          }
        }
        mGroup = { key: monthKey, label, items: [] };
        yGroup.monthMap.set(monthKey, mGroup);
      }

      mGroup.items.push(t);
    }

    const years: YearGroup[] = [];

    for (const y of yearMap.values()) {
      const yFilter = yearFilters[y.year];
      const hasYearFilter = isYearFilterActive(y.year);
      let rawYearTrades = 0;
      for (const m of y.monthMap.values()) {
        rawYearTrades += m.items.length;
      }

      const months: MonthGroup[] = [];
      let yGrossProfit = 0;
      let yGrossLoss = 0;
      let yCommission = 0;
      let ySwap = 0;
      let yNetProfit = 0;
      let yWins = 0;
      let yLosses = 0;
      let yTotalTrades = 0;

      for (const m of y.monthMap.values()) {
        let items = m.items;
        if (hasYearFilter && yFilter) {
          items = items.filter((t) => {
            if (yFilter.type !== 'ALL' && t.type !== yFilter.type) return false;
            if (yFilter.orderMode !== 'ALL' && t.orderMode !== yFilter.orderMode) return false;
            if (yFilter.status !== 'ALL' && t.status !== yFilter.status) return false;
            return true;
          });
        }
        if (hasYearFilter && items.length === 0) {
          continue;
        }

        let mGrossProfit = 0;
        let mGrossLoss = 0;
        let mCommission = 0;
        let mSwap = 0;
        let mNetProfit = 0;
        let mWins = 0;
        let mLosses = 0;
        let mSumRR = 0;
        let bestTrade = -Infinity;
        let worstTrade = Infinity;

        // Calculate chronological peak-to-trough drawdown for the month
        let mPeak = 0;
        let mCumProfit = 0;
        let mMaxDD = 0;

        for (let i = items.length - 1; i >= 0; i--) {
          const t = items[i];
          if (t.profit > 0) mGrossProfit += t.profit;
          else if (t.profit < 0) mGrossLoss += t.profit;

          mCommission += t.commission;
          mSwap += t.swap;
          mNetProfit += t.netProfit;

          mCumProfit += t.netProfit;
          if (mCumProfit > mPeak) mPeak = mCumProfit;
          const dd = mPeak - mCumProfit;
          if (dd > mMaxDD) mMaxDD = dd;

          mSumRR += (t.rr || 2.0);

          if (t.status === 'WIN') mWins++;
          else mLosses++;

          if (t.netProfit > bestTrade) bestTrade = t.netProfit;
          if (t.netProfit < worstTrade) worstTrade = t.netProfit;
        }

        const totalTrades = items.length;
        const winRate = totalTrades > 0 ? (mWins / totalTrades) * 100 : 0;
        const avgRR = totalTrades > 0 ? mSumRR / totalTrades : 0;
        const absGrossLoss = Math.abs(mGrossLoss);
        const profitFactor = absGrossLoss > 0 ? mGrossProfit / absGrossLoss : (mGrossProfit > 0 ? 99.99 : 0);

        const mStreaks = calculateStreaks(items);

        months.push({
          key: m.key,
          label: m.label,
          items: items,
          totalTrades,
          wins: mWins,
          losses: mLosses,
          winRate,
          avgRR,
          grossProfit: mGrossProfit,
          grossLoss: mGrossLoss,
          commission: mCommission,
          swap: mSwap,
          netProfit: mNetProfit,
          profitFactor,
          maxDrawdown: mMaxDD,
          bestTrade: totalTrades > 0 ? bestTrade : 0,
          worstTrade: totalTrades > 0 ? worstTrade : 0,
          maxConsecutiveWins: mStreaks.maxConsecutiveWins,
          maxConsecutiveWinProfit: mStreaks.maxConsecutiveWinProfit,
          maxConsecutiveLosses: mStreaks.maxConsecutiveLosses,
          maxConsecutiveLossDrawdown: mStreaks.maxConsecutiveLossDrawdown
        });

        yGrossProfit += mGrossProfit;
        yGrossLoss += mGrossLoss;
        yCommission += mCommission;
        ySwap += mSwap;
        yNetProfit += mNetProfit;
        yWins += mWins;
        yLosses += mLosses;
        yTotalTrades += totalTrades;
      }

      if (sortBy === 'openTime') {
        months.sort((a, b) => sortDesc ? b.key.localeCompare(a.key) : a.key.localeCompare(b.key));
      } else {
        months.sort((a, b) => b.key.localeCompare(a.key));
      }

      // Collect all trades of the year in chronological order for accurate Yearly Max Drawdown
      const yAllTrades: TradeRecord[] = [];
      let ySumRR = 0;
      for (const m of months) {
        for (const t of m.items) {
          yAllTrades.push(t);
          ySumRR += (t.rr || 2.0);
        }
      }
      yAllTrades.sort((a, b) => (a.openTime || '').localeCompare(b.openTime || ''));

      let yPeak = 0;
      let yCumProfit = 0;
      let yMaxDD = 0;
      for (const t of yAllTrades) {
        yCumProfit += t.netProfit;
        if (yCumProfit > yPeak) yPeak = yCumProfit;
        const dd = yPeak - yCumProfit;
        if (dd > yMaxDD) yMaxDD = dd;
      }

      const yWinRate = yTotalTrades > 0 ? (yWins / yTotalTrades) * 100 : 0;
      const yAvgRR = yTotalTrades > 0 ? ySumRR / yTotalTrades : 0;
      const yAbsGrossLoss = Math.abs(yGrossLoss);
      const yProfitFactor = yAbsGrossLoss > 0 ? yGrossProfit / yAbsGrossLoss : (yGrossProfit > 0 ? 99.99 : 0);

      const yStreaks = calculateStreaks(yAllTrades);

      years.push({
        year: y.year,
        label: y.label,
        months,
        trades: yAllTrades,
        rawTotalTrades: rawYearTrades,
        totalTrades: yTotalTrades,
        wins: yWins,
        losses: yLosses,
        winRate: yWinRate,
        avgRR: yAvgRR,
        grossProfit: yGrossProfit,
        grossLoss: yGrossLoss,
        commission: yCommission,
        swap: ySwap,
        netProfit: yNetProfit,
        profitFactor: yProfitFactor,
        maxDrawdown: yMaxDD,
        isFiltered: hasYearFilter,
        activeFilterSummary: getYearFilterSummary(y.year),
        maxConsecutiveWins: yStreaks.maxConsecutiveWins,
        maxConsecutiveWinProfit: yStreaks.maxConsecutiveWinProfit,
        maxConsecutiveLosses: yStreaks.maxConsecutiveLosses,
        maxConsecutiveLossDrawdown: yStreaks.maxConsecutiveLossDrawdown
      });
    }

    if (sortBy === 'openTime') {
      years.sort((a, b) => sortDesc ? b.year.localeCompare(a.year) : a.year.localeCompare(b.year));
    } else {
      years.sort((a, b) => b.year.localeCompare(a.year));
    }

    return years;
  });

  // Summary calculations based on exact fields
  const totalGrossProfit = $derived(trades.reduce((acc, t) => acc + t.profit, 0));
  const totalCommission = $derived(trades.reduce((acc, t) => acc + t.commission, 0));
  const totalSwap = $derived(trades.reduce((acc, t) => acc + t.swap, 0));
  const totalNetProfit = $derived(trades.reduce((acc, t) => acc + t.netProfit, 0));

  function scrollToTop() {
    if (tableContainer) {
      tableContainer.scrollTo({ top: 0, behavior: 'smooth' });
    }
  }

  interface TableColumn {
    key: string;
    label: string;
    align: 'left' | 'center' | 'right';
    px?: string;
    width?: string;
  }

  // 1. Columns for Yearly Table (Level 1)
  const YEAR_COLUMNS: TableColumn[] = [
    { key: 'expand', label: '', align: 'center', width: 'w-10', px: 'px-2' },
    { key: 'year', label: 'Year', align: 'left', px: 'px-3.5' },
    { key: 'months', label: 'Active Months', align: 'center', px: 'px-3' },
    { key: 'trades', label: 'Trades', align: 'center', px: 'px-3' },
    { key: 'winLoss', label: 'W / L', align: 'center', px: 'px-3' },
    { key: 'winRate', label: 'Win Rate', align: 'center', px: 'px-3' },
    { key: 'avgRR', label: 'Avg Risk-Reward', align: 'center', px: 'px-3' },
    { key: 'grossProfit', label: 'Gross Profit', align: 'right', px: 'px-3.5' },
    { key: 'grossLoss', label: 'Gross Loss', align: 'right', px: 'px-3.5' },
    { key: 'commission', label: 'Commission', align: 'right', px: 'px-3.5' },
    { key: 'swap', label: 'Swap', align: 'right', px: 'px-3.5' },
    { key: 'netProfit', label: 'Net Profit', align: 'right', px: 'px-4' },
    { key: 'profitFactor', label: 'Profit Factor', align: 'center', px: 'px-3' },
    { key: 'maxDD', label: 'Max Drawdown', align: 'right', px: 'px-3.5' },
    { key: 'winStreak', label: 'Win Streak', align: 'center', px: 'px-3' },
    { key: 'lossStreak', label: 'Loss Streak', align: 'center', px: 'px-3' },
    { key: 'action', label: 'Action', align: 'center', px: 'px-3' },
  ];

  // 2. Columns for Monthly Table (Level 2)
  const MONTH_COLUMNS: TableColumn[] = [
    { key: 'expand', label: '', align: 'center', width: 'w-10', px: 'px-2' },
    { key: 'month', label: 'Month', align: 'left', px: 'px-3.5' },
    { key: 'trades', label: 'Trades', align: 'center', px: 'px-3' },
    { key: 'winLoss', label: 'W / L', align: 'center', px: 'px-3' },
    { key: 'winRate', label: 'Win Rate', align: 'center', px: 'px-3' },
    { key: 'avgRR', label: 'Avg Risk-Reward', align: 'center', px: 'px-3' },
    { key: 'grossProfit', label: 'Gross Profit', align: 'right', px: 'px-3.5' },
    { key: 'grossLoss', label: 'Gross Loss', align: 'right', px: 'px-3.5' },
    { key: 'commission', label: 'Commission', align: 'right', px: 'px-3.5' },
    { key: 'swap', label: 'Swap', align: 'right', px: 'px-3.5' },
    { key: 'netProfit', label: 'Net Profit', align: 'right', px: 'px-4' },
    { key: 'profitFactor', label: 'Profit Factor', align: 'center', px: 'px-3' },
    { key: 'maxDD', label: 'Max Drawdown', align: 'right', px: 'px-3.5' },
    { key: 'winStreak', label: 'Win Streak', align: 'center', px: 'px-3' },
    { key: 'lossStreak', label: 'Loss Streak', align: 'center', px: 'px-3' },
    { key: 'bestTrade', label: 'Best Trade', align: 'right', px: 'px-3.5' },
    { key: 'worstTrade', label: 'Worst Trade', align: 'right', px: 'px-3.5' },
    { key: 'action', label: 'Action', align: 'center', px: 'px-3' },
  ];

  // 3. Columns for Transaction Table (Level 3)
  const TRADE_COLUMNS = [
    { key: 'ticket', label: 'Ticket', align: 'left', px: 'px-3.5' },
    { key: 'symbol', label: 'Symbol', align: 'left', px: 'px-3' },
    { key: 'type', label: 'Type', align: 'center', px: 'px-3' },
    { key: 'orderMode', label: 'Order Mode', align: 'left', px: 'px-3' },
    { key: 'openTime', label: 'Open Time', align: 'left', px: 'px-3' },
    { key: 'closeTime', label: 'Close Time', align: 'left', px: 'px-3' },
    { key: 'duration', label: 'Duration', align: 'left', px: 'px-3' },
    { key: 'openPrice', label: 'Open Price', align: 'right', px: 'px-3' },
    { key: 'closePrice', label: 'Close Price', align: 'right', px: 'px-3' },
    { key: 'sl', label: 'SL', align: 'center', px: 'px-3' },
    { key: 'tp', label: 'TP', align: 'center', px: 'px-3' },
    { key: 'mae', label: 'MAE', align: 'right', px: 'px-3' },
    { key: 'mfe', label: 'MFE', align: 'right', px: 'px-3' },
    { key: 'rr', label: 'Risk-Reward Ratio', align: 'center', px: 'px-3' },
    { key: 'commission', label: 'Commission', align: 'right', px: 'px-3' },
    { key: 'swap', label: 'Swap', align: 'right', px: 'px-3' },
    { key: 'profit', label: 'Profit', align: 'right', px: 'px-4' },
    { key: 'status', label: 'Status', align: 'center', px: 'px-3' },
    { key: 'exitReason', label: 'Exit Reason', align: 'left', px: 'px-3' },
    { key: 'notes', label: 'Notes', align: 'left', px: 'px-3' },
  ] as const;
</script>

<div class="flex-1 min-h-0 flex flex-col px-6 pb-4 pt-1">
  <!-- Card Container for Table with Fixed Boundary -->
  <div class="flex-1 min-h-0 flex flex-col bg-white/95 border border-sky-200 rounded-xl overflow-hidden shadow-md shadow-sky-100/70 backdrop-blur-sm">
    
    <!-- Table Header Toolbar -->
    <div class="flex-none bg-gradient-to-r from-sky-100/90 via-sky-50 to-white px-4 py-2 border-b border-sky-200 flex flex-wrap items-center justify-between gap-3 text-xs">
      <div class="flex items-center gap-2.5">
        <div class="flex items-center gap-1.5 font-extrabold text-sky-950 text-xs uppercase tracking-wide">
          <Calendar class="w-4 h-4 text-sky-700" />
          <span>Yearly & Monthly Performance Analysis</span>
        </div>
        <span class="text-sky-300">•</span>
        <span class="font-mono text-slate-500 text-[11px]">
          {groupedYears.length} Years ({groupedYears.reduce((acc, y) => acc + y.months.length, 0)} Months • {trades.length.toLocaleString()} Trades)
        </span>
        {#if selectedType !== 'ALL' || selectedOrderMode !== 'ALL' || selectedStatus !== 'ALL' || selectedYear !== 'ALL' || startDate || endDate}
          <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-sky-200/80 text-sky-900 border border-sky-300 shadow-2xs">
            <span>Active Filters:</span>
            <span class="font-mono text-sky-950 font-extrabold">
              {[
                startDate && endDate ? `Date: ${startDate} to ${endDate}` : startDate ? `From: ${startDate}` : endDate ? `To: ${endDate}` : '',
                selectedYear !== 'ALL' ? `Year: ${selectedYear}` : '',
                selectedType !== 'ALL' ? `Type: ${selectedType}` : '',
                selectedOrderMode !== 'ALL' ? `Mode: ${selectedOrderMode}` : '',
                selectedStatus !== 'ALL' ? `Result: ${selectedStatus}` : ''
              ].filter(Boolean).join(' • ')}
            </span>
          </span>
        {/if}
      </div>

      <div class="flex items-center gap-2">
        <button
          onclick={() => toggleAll(false)}
          class="px-2.5 py-1 rounded bg-white hover:bg-sky-100 border border-sky-200 text-sky-800 text-[11px] font-bold transition-colors shadow-2xs cursor-pointer"
          title="Expand all year & month groups"
        >
          Expand All
        </button>
        <button
          onclick={() => toggleAll(true)}
          class="px-2.5 py-1 rounded bg-white hover:bg-sky-100 border border-sky-200 text-sky-800 text-[11px] font-bold transition-colors shadow-2xs cursor-pointer"
          title="Collapse all year & month groups"
        >
          Collapse All
        </button>
      </div>
    </div>

    <!-- Table Scroll Container: strictly handles all vertical & horizontal scrolling -->
    <div bind:this={tableContainer} class="flex-1 min-h-0 overflow-y-auto overflow-x-auto table-scrollbar relative">
      <table class="w-full text-left border-collapse text-xs">
        <!-- Sticky Header (Level 1: Yearly Table Header) -->
        <thead class="sticky top-0 z-20 bg-sky-900 text-white shadow-xs">
          <tr class="font-bold text-[11.5px] border-b border-sky-800">
            {#each YEAR_COLUMNS as col}
              <th class="py-3 {col.px || ''} whitespace-nowrap {col.width || ''} {col.align === 'center' ? 'text-center' : col.align === 'right' ? 'text-right' : ''}">
                <span>{col.label}</span>
              </th>
            {/each}
          </tr>
        </thead>

        <!-- Table Body -->
        <tbody class="divide-y divide-sky-100 font-sans text-slate-700">
          {#if trades.length === 0}
            <tr>
              <td colspan={YEAR_COLUMNS.length} class="py-16 text-center text-slate-500 font-sans">
                <div class="flex flex-col items-center justify-center gap-2">
                  <div class="w-12 h-12 rounded-full bg-sky-100 flex items-center justify-center text-sky-600">
                    <Info class="w-6 h-6" />
                  </div>
                  <span class="text-sm font-bold text-slate-700">No trades match the current filter</span>
                  <span class="text-xs text-slate-500">Try adjusting your search query or reset filters.</span>
                </div>
              </td>
            </tr>
          {:else}
            {#each groupedYears as yGroup, yIdx (yGroup.year)}
              {@const isYearClosed = isYearCollapsed(yGroup.year, yIdx)}
              <!-- Level 1: Year Row -->
              <tr 
                onclick={() => toggleYear(yGroup.year, yIdx)}
                class="cursor-pointer transition-colors border-b border-sky-200/90 select-none group/year {isYearClosed ? 'bg-white hover:bg-sky-50/70' : 'bg-sky-100/50 hover:bg-sky-100/80 font-medium'}"
                title={isYearClosed ? `Click to expand ${yGroup.label}` : `Click to collapse ${yGroup.label}`}
              >
                <!-- Expand Icon -->
                <td class="py-3 px-2 text-center w-10">
                  <ChevronDown class="w-4 h-4 mx-auto text-sky-700 transition-transform duration-200 {isYearClosed ? '-rotate-90 text-sky-400' : ''}" />
                </td>

                <!-- Year Label -->
                <td class="py-3 px-3.5 whitespace-nowrap">
                  <div class="flex items-center gap-2">
                    <Calendar class="w-4 h-4 text-sky-700" />
                    <span class="font-extrabold text-sky-950 text-[13px] tracking-wide group-hover/year:text-sky-700 transition-colors">
                      {yGroup.label}
                    </span>
                    {#if yGroup.isFiltered}
                      <span 
                        class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-sky-600 text-white shadow-2xs"
                        title="Active filters for {yGroup.label}: {yGroup.activeFilterSummary}"
                      >
                        <span>{yGroup.activeFilterSummary}</span>
                        <button
                          onclick={(e) => { e.stopPropagation(); resetYearFilter(yGroup.year); }}
                          class="hover:text-rose-200 ml-0.5 font-black cursor-pointer text-xs"
                          title="Reset filters for this year"
                        >
                          ✕
                        </button>
                      </span>
                    {/if}
                  </div>
                </td>

                <!-- Months Count -->
                <td class="py-3 px-3 text-center whitespace-nowrap">
                  <span class="px-2 py-0.5 rounded-full text-[10.5px] font-bold bg-sky-100 text-sky-800 border border-sky-200">
                    {yGroup.months.length} {yGroup.months.length === 1 ? 'month' : 'months'}
                  </span>
                </td>

                <!-- Total Trades -->
                <td class="py-3 px-3 text-center whitespace-nowrap font-mono font-bold">
                  <button
                    onclick={(e) => {
                      e.stopPropagation();
                      onOpenTradesModal?.(yGroup.trades, yGroup.label);
                    }}
                    class="px-2 py-0.5 rounded-full text-[11px] font-mono font-bold bg-sky-100/70 hover:bg-sky-200/80 text-sky-800 border border-sky-200 hover:border-sky-300 transition-all cursor-pointer shadow-2xs inline-flex items-center gap-1 group/btn"
                    title="Click to view {yGroup.label} transactions in modal ({yGroup.totalTrades} trades)"
                  >
                    <span>{yGroup.totalTrades}</span>
                    <Layers class="w-2.5 h-2.5 opacity-40 group-hover/btn:opacity-100 text-sky-600 transition-opacity" />
                  </button>
                </td>

                <!-- W / L -->
                <td class="py-3 px-3 text-center whitespace-nowrap font-mono text-[11px] text-slate-600">
                  <span class="text-emerald-700 font-bold">{yGroup.wins}W</span> / <span class="text-rose-600 font-bold">{yGroup.losses}L</span>
                </td>

                <!-- Win Rate -->
                <td class="py-3 px-3 text-center whitespace-nowrap font-mono">
                  <span class="px-2 py-0.5 rounded-full text-[11px] font-bold {yGroup.winRate >= 50 ? 'bg-emerald-50 text-emerald-800 border border-emerald-200' : 'bg-rose-50 text-rose-800 border border-rose-200'}">
                    {yGroup.winRate.toFixed(1)}%
                  </span>
                </td>

                <!-- Avg Risk-Reward Ratio -->
                <td class="py-3 px-3 text-center whitespace-nowrap font-mono">
                  <span class="px-2 py-0.5 rounded text-[11px] font-bold bg-amber-50 text-amber-900 border border-amber-200">
                    1:{yGroup.avgRR.toFixed(1)}
                  </span>
                </td>

                <!-- Gross Profit -->
                <td class="py-3 px-3.5 text-right whitespace-nowrap font-mono text-emerald-700 font-medium">
                  {formatCurrency(yGroup.grossProfit)}
                </td>

                <!-- Gross Loss -->
                <td class="py-3 px-3.5 text-right whitespace-nowrap font-mono text-rose-600 font-medium">
                  {formatCurrency(yGroup.grossLoss)}
                </td>

                <!-- Commission -->
                <td class="py-3 px-3.5 text-right whitespace-nowrap font-mono text-slate-600">
                  {formatCurrency(yGroup.commission)}
                </td>

                <!-- Swap -->
                <td class="py-3 px-3.5 text-right whitespace-nowrap font-mono text-slate-600">
                  {formatCurrency(yGroup.swap)}
                </td>

                <!-- Net Profit -->
                <td class="py-3 px-4 text-right whitespace-nowrap font-mono font-extrabold text-[12.5px]">
                  <button
                    onclick={(e) => {
                      e.stopPropagation();
                      onOpenEquityModal?.('EQUITY', yGroup.trades, yGroup.label);
                    }}
                    class="group inline-flex items-center justify-end gap-1 font-mono font-extrabold cursor-pointer hover:underline hover:scale-105 transition-all {yGroup.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}"
                    title="Click to view Cumulative Equity Growth for {yGroup.label}"
                  >
                    <span>{formatCurrency(yGroup.netProfit)}</span>
                    <TrendingUp class="w-3.5 h-3.5 opacity-50 group-hover:opacity-100 transition-opacity" />
                  </button>
                </td>

                <!-- Profit Factor -->
                <td class="py-3 px-3 text-center whitespace-nowrap font-mono">
                  {#if yGroup.profitFactor > 2.0}
                    <span class="px-2 py-0.5 rounded text-[11px] font-bold bg-blue-600 text-white shadow-xs">
                      {yGroup.profitFactor >= 99 ? '∞' : yGroup.profitFactor.toFixed(2)}
                    </span>
                  {:else}
                    <span class="px-2 py-0.5 rounded text-[11px] font-bold {yGroup.profitFactor >= 1.5 ? 'text-emerald-700' : yGroup.profitFactor >= 1.0 ? 'text-slate-700' : 'text-rose-600'}">
                      {yGroup.profitFactor.toFixed(2)}
                    </span>
                  {/if}
                </td>

                <!-- Max Drawdown -->
                <td class="py-3 px-3.5 text-right whitespace-nowrap font-mono font-bold text-[12px]">
                  <button
                    onclick={(e) => {
                      e.stopPropagation();
                      onOpenEquityModal?.('UNDERWATER', yGroup.trades, yGroup.label);
                    }}
                    class="group inline-flex items-center justify-end gap-1 font-mono font-bold text-rose-600 cursor-pointer hover:underline hover:scale-105 transition-all"
                    title="Click to view Underwater Drawdown Profile for {yGroup.label}"
                  >
                    <span>{yGroup.maxDrawdown > 0 ? formatCurrency(-yGroup.maxDrawdown) : '$0.00'}</span>
                    <AlertTriangle class="w-3.5 h-3.5 opacity-50 group-hover:opacity-100 transition-opacity" />
                  </button>
                </td>

                <!-- Win Streak -->
                <td class="py-3 px-3 text-center whitespace-nowrap font-mono">
                  {#if yGroup.maxConsecutiveWins > 0}
                    <button
                      onclick={(e) => {
                        e.stopPropagation();
                        onOpenStreakModal?.('WIN', yGroup.trades, yGroup.label);
                      }}
                      class="inline-flex flex-col items-center cursor-pointer group hover:scale-105 transition-transform"
                      title="Click to view winning streak frequency breakdown for {yGroup.label}"
                    >
                      <span class="px-2 py-0.5 rounded text-[11px] font-bold bg-emerald-50 group-hover:bg-emerald-100 text-emerald-800 border border-emerald-200 shadow-2xs">
                        {yGroup.maxConsecutiveWins}W
                      </span>
                      {#if yGroup.maxConsecutiveWinProfit > 0}
                        <span class="text-[10px] text-emerald-600 font-semibold mt-0.5 group-hover:underline">
                          {formatCurrency(yGroup.maxConsecutiveWinProfit)}
                        </span>
                      {/if}
                    </button>
                  {:else}
                    <span class="text-slate-400 text-[11px]">-</span>
                  {/if}
                </td>

                <!-- Loss Streak -->
                <td class="py-3 px-3 text-center whitespace-nowrap font-mono">
                  {#if yGroup.maxConsecutiveLosses > 0}
                    <button
                      onclick={(e) => {
                        e.stopPropagation();
                        onOpenStreakModal?.('LOSS', yGroup.trades, yGroup.label);
                      }}
                      class="inline-flex flex-col items-center cursor-pointer group hover:scale-105 transition-transform"
                      title="Click to view losing streak frequency breakdown for {yGroup.label}"
                    >
                      <span class="px-2 py-0.5 rounded text-[11px] font-bold bg-rose-50 group-hover:bg-rose-100 text-rose-800 border border-rose-200 shadow-2xs">
                        {yGroup.maxConsecutiveLosses}L
                      </span>
                      {#if yGroup.maxConsecutiveLossDrawdown > 0}
                        <span class="text-[10px] text-rose-600 font-semibold mt-0.5 group-hover:underline">
                          {formatCurrency(yGroup.maxConsecutiveLossDrawdown)}
                        </span>
                      {/if}
                    </button>
                  {:else}
                    <span class="text-slate-400 text-[11px]">-</span>
                  {/if}
                </td>

                <!-- Action (CSV & State) -->
                <td class="py-3 px-3 text-center whitespace-nowrap">
                  <div class="flex items-center justify-center gap-1.5">
                    <button
                      onclick={(e) => { e.stopPropagation(); onOpenTradesModal?.(yGroup.trades, yGroup.label); }}
                      class="px-2 py-0.5 rounded bg-sky-50 hover:bg-sky-100 border border-sky-300 text-sky-800 text-[10px] font-bold transition-all shadow-2xs cursor-pointer inline-flex items-center gap-1"
                      title="View all {yGroup.label} transactions in modal"
                    >
                      <Layers class="w-3 h-3 text-sky-600" />
                      <span>Modal</span>
                    </button>
                    <button
                      onclick={(e) => { e.stopPropagation(); handleExportYear(yGroup); }}
                      class="px-2 py-0.5 rounded bg-white hover:bg-sky-100 border border-sky-300 text-sky-800 text-[10.5px] font-bold transition-all shadow-2xs cursor-pointer inline-flex items-center gap-1"
                      title="Export {yGroup.label} trades to CSV ({yGroup.totalTrades} trades)"
                    >
                      <Download class="w-3 h-3 text-sky-600" />
                      <span>CSV</span>
                    </button>
                    {#if isYearClosed}
                      <span class="px-2 py-0.5 rounded text-[10px] font-bold text-slate-500 bg-slate-100 border border-slate-200">
                        Collapsed
                      </span>
                    {:else}
                      <span class="px-2 py-0.5 rounded text-[10px] font-bold text-sky-800 bg-sky-200/80 border border-sky-300">
                        Expanded
                      </span>
                    {/if}
                  </div>
                </td>
              </tr>

              <!-- Level 2: Nested Monthly Sub-Table -->
              {#if !isYearClosed}
                {@const yFilter = getYearFilter(yGroup.year)}
                <tr class="bg-sky-50/40">
                  <td colspan={YEAR_COLUMNS.length} class="p-3 pl-8 bg-sky-50/50 border-b-2 border-sky-300">
                    <div class="rounded-xl border border-sky-200 bg-white overflow-hidden shadow-xs">
                      <!-- Monthly Table Header Banner with Local Year Filters -->
                      <div class="bg-gradient-to-r from-sky-100/90 via-sky-50 to-blue-50/80 px-4 py-2 border-b border-sky-200 flex flex-wrap items-center justify-between gap-2.5 text-xs">
                        <div class="flex items-center gap-2">
                          <FolderKanban class="w-4 h-4 text-sky-700" />
                          <span class="font-extrabold text-sky-950 text-[12px]">Monthly Breakdown for {yGroup.label}</span>
                          <span class="text-slate-500 font-mono text-[11px]">
                            {#if yGroup.isFiltered}
                              <span class="font-bold text-sky-900">{yGroup.totalTrades}</span> of {yGroup.rawTotalTrades} trades ({yGroup.months.length} months)
                            {:else}
                              ({yGroup.months.length} months, {yGroup.totalTrades} trades)
                            {/if}
                          </span>
                          <button
                            onclick={(e) => { e.stopPropagation(); onOpenTradesModal?.(yGroup.trades, yGroup.label); }}
                            class="inline-flex items-center gap-1 px-2.5 py-0.5 rounded text-[10.5px] font-bold bg-white hover:bg-sky-50 text-sky-800 border border-sky-300 shadow-2xs cursor-pointer transition-colors"
                            title="Open {yGroup.label} transactions in full modal"
                          >
                            <Maximize2 class="w-3 h-3 text-sky-600" />
                            <span>View in Modal</span>
                          </button>
                          <button
                            onclick={(e) => { e.stopPropagation(); onOpenEquityModal?.('EQUITY', yGroup.trades, yGroup.label); }}
                            class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold {yGroup.netProfit >= 0 ? 'bg-emerald-50 hover:bg-emerald-100 text-emerald-800 border border-emerald-200' : 'bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-200'} cursor-pointer transition-colors shadow-2xs"
                            title="Click to view Cumulative Equity Growth for {yGroup.label}"
                          >
                            <TrendingUp class="w-3 h-3 {yGroup.netProfit >= 0 ? 'text-emerald-600' : 'text-rose-600'}" />
                            <span>Net: {formatCurrency(yGroup.netProfit)}</span>
                          </button>
                          <button
                            onclick={(e) => { e.stopPropagation(); onOpenEquityModal?.('UNDERWATER', yGroup.trades, yGroup.label); }}
                            class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-200 cursor-pointer transition-colors shadow-2xs"
                            title="Click to view Underwater Drawdown Profile for {yGroup.label}"
                          >
                            <AlertTriangle class="w-3 h-3 text-rose-600" />
                            <span>Max Drawdown: {yGroup.maxDrawdown > 0 ? formatCurrency(-yGroup.maxDrawdown) : '$0.00'}</span>
                          </button>
                          <span class="text-sky-300">•</span>
                          <button
                            onclick={(e) => { e.stopPropagation(); onOpenStreakModal?.('WIN', yGroup.trades, yGroup.label); }}
                            class="inline-flex items-center gap-1 px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-emerald-50 hover:bg-emerald-100 text-emerald-800 border border-emerald-200 cursor-pointer transition-colors"
                            title="Click to view full winning streak frequency breakdown for {yGroup.label}"
                          >
                            <Zap class="w-3 h-3 text-emerald-600" />
                            <span>Win Streak:</span>
                            <span class="font-mono font-extrabold">{yGroup.maxConsecutiveWins}W</span>
                            {#if yGroup.maxConsecutiveWinProfit > 0}
                              <span class="text-[10px] text-emerald-600 font-mono">({formatCurrency(yGroup.maxConsecutiveWinProfit)})</span>
                            {/if}
                          </button>
                          <button
                            onclick={(e) => { e.stopPropagation(); onOpenStreakModal?.('LOSS', yGroup.trades, yGroup.label); }}
                            class="inline-flex items-center gap-1 px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-200 cursor-pointer transition-colors"
                            title="Click to view full losing streak frequency breakdown for {yGroup.label}"
                          >
                            <ShieldAlert class="w-3 h-3 text-rose-600" />
                            <span>Loss Streak:</span>
                            <span class="font-mono font-extrabold">{yGroup.maxConsecutiveLosses}L</span>
                            {#if yGroup.maxConsecutiveLossDrawdown > 0}
                              <span class="text-[10px] text-rose-600 font-mono">({formatCurrency(yGroup.maxConsecutiveLossDrawdown)})</span>
                            {/if}
                          </button>
                        </div>

                        <!-- Local Filter Controls for This Year Only -->
                        <div class="flex flex-wrap items-center gap-2">
                          <!-- Type Filter -->
                          <div class="flex items-center gap-1 bg-white/95 p-0.5 rounded-md border border-sky-200 text-[10.5px]">
                            <span class="text-[10px] font-bold text-slate-500 pl-1.5 pr-0.5">Type:</span>
                            <button
                              onclick={() => {
                                setYearFilter(yGroup.year, 'type', 'ALL');
                                if (yFilter.orderMode !== 'ALL') setYearFilter(yGroup.year, 'orderMode', 'ALL');
                              }}
                              class="px-1.5 py-0.5 rounded transition-all font-semibold {yFilter.type === 'ALL' ? 'bg-sky-500 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                            >
                              All
                            </button>
                            <button
                              onclick={() => {
                                setYearFilter(yGroup.year, 'type', 'BUY');
                                if (yFilter.orderMode.startsWith('Sell')) setYearFilter(yGroup.year, 'orderMode', 'ALL');
                              }}
                              class="px-1.5 py-0.5 rounded transition-all font-semibold {yFilter.type === 'BUY' ? 'bg-sky-600 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                            >
                              BUY
                            </button>
                            <button
                              onclick={() => {
                                setYearFilter(yGroup.year, 'type', 'SELL');
                                if (yFilter.orderMode.startsWith('Buy')) setYearFilter(yGroup.year, 'orderMode', 'ALL');
                              }}
                              class="px-1.5 py-0.5 rounded transition-all font-semibold {yFilter.type === 'SELL' ? 'bg-sky-600 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                            >
                              SELL
                            </button>
                          </div>

                          <!-- Mode Filter -->
                          <div class="relative">
                            <select
                              value={yFilter.orderMode}
                              onchange={(e) => setYearFilter(yGroup.year, 'orderMode', (e.target as HTMLSelectElement).value)}
                              class="bg-white/95 border border-sky-200 rounded-md px-2 py-0.5 text-[10.5px] text-slate-700 font-semibold focus:outline-none focus:border-sky-500 cursor-pointer"
                            >
                              <option value="ALL">All Modes</option>
                              {#if yFilter.type === 'ALL' || yFilter.type === 'BUY'}
                                <option value="Buy Limit">Buy Limit</option>
                                <option value="Buy Stop">Buy Stop</option>
                              {/if}
                              {#if yFilter.type === 'ALL' || yFilter.type === 'SELL'}
                                <option value="Sell Limit">Sell Limit</option>
                                <option value="Sell Stop">Sell Stop</option>
                              {/if}
                            </select>
                          </div>

                          <!-- Result Filter -->
                          <div class="flex items-center gap-1 bg-white/95 p-0.5 rounded-md border border-sky-200 text-[10.5px]">
                            <span class="text-[10px] font-bold text-slate-500 pl-1.5 pr-0.5">Result:</span>
                            <button
                              onclick={() => setYearFilter(yGroup.year, 'status', 'ALL')}
                              class="px-1.5 py-0.5 rounded transition-all font-semibold {yFilter.status === 'ALL' ? 'bg-sky-500 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                            >
                              All
                            </button>
                            <button
                              onclick={() => setYearFilter(yGroup.year, 'status', 'WIN')}
                              class="px-1.5 py-0.5 rounded transition-all font-semibold {yFilter.status === 'WIN' ? 'bg-emerald-600 text-white font-bold' : 'text-emerald-700 hover:text-emerald-900'}"
                            >
                              WIN
                            </button>
                            <button
                              onclick={() => setYearFilter(yGroup.year, 'status', 'LOSS')}
                              class="px-1.5 py-0.5 rounded transition-all font-semibold {yFilter.status === 'LOSS' ? 'bg-rose-600 text-white font-bold' : 'text-rose-700 hover:text-rose-900'}"
                            >
                              LOSS
                            </button>
                          </div>

                          {#if yGroup.isFiltered}
                            <button
                              onclick={() => resetYearFilter(yGroup.year)}
                              class="text-[10.5px] font-bold text-rose-600 hover:text-rose-800 hover:underline px-1 py-0.5 ml-1 cursor-pointer"
                              title="Reset filters for this year"
                            >
                              Reset
                            </button>
                          {/if}

                          <!-- Export Year CSV Button -->
                          <button
                            onclick={() => handleExportYear(yGroup)}
                            class="flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-white hover:bg-sky-50 border border-sky-300 text-sky-800 text-[10.5px] font-bold shadow-2xs transition-all hover:border-sky-400 cursor-pointer ml-1"
                            title="Export all {yGroup.label} trades to CSV"
                          >
                            <Download class="w-3.5 h-3.5 text-sky-600" />
                            <span>Export Year CSV ({yGroup.totalTrades})</span>
                          </button>
                        </div>
                      </div>

                      <!-- Monthly Sub-Table -->
                      <table class="w-full text-left border-collapse text-xs">
                        <thead class="bg-sky-100/70 text-sky-950 font-bold text-[11px] border-b border-sky-200">
                          <tr>
                            {#each MONTH_COLUMNS as col}
                              <th class="py-2.5 {col.px || ''} whitespace-nowrap {col.width || ''} {col.align === 'center' ? 'text-center' : col.align === 'right' ? 'text-right' : ''}">
                                <span>{col.label}</span>
                              </th>
                            {/each}
                          </tr>
                        </thead>
                        <tbody class="divide-y divide-sky-100 font-sans text-slate-700">
                          {#if yGroup.months.length === 0}
                            <tr>
                              <td colspan={MONTH_COLUMNS.length} class="py-8 text-center text-slate-500 font-sans text-xs">
                                No trades match the filter for this year.
                                <button onclick={() => resetYearFilter(yGroup.year)} class="text-sky-600 hover:underline font-bold ml-1 cursor-pointer">
                                  Reset filter
                                </button>
                              </td>
                            </tr>
                          {:else}
                            {#each yGroup.months as mGroup, mIdx (mGroup.key)}
                            {@const isMonthClosed = isMonthCollapsed(mGroup.key, mIdx, yIdx)}
                            <!-- Month Row -->
                            <tr 
                              onclick={() => toggleMonth(mGroup.key, mIdx, yIdx)}
                              class="cursor-pointer transition-colors border-b border-sky-100 select-none group/month {isMonthClosed ? 'bg-white hover:bg-sky-50/60' : 'bg-sky-50/70 hover:bg-sky-100/60 font-medium'}"
                              title={isMonthClosed ? `Click to expand ${mGroup.label} trades` : `Click to collapse ${mGroup.label} trades`}
                            >
                              <!-- Expand Icon -->
                              <td class="py-2.5 px-2 text-center w-10">
                                <ChevronDown class="w-3.5 h-3.5 mx-auto text-sky-700 transition-transform duration-200 {isMonthClosed ? '-rotate-90 text-sky-400' : ''}" />
                              </td>

                              <!-- Month Label -->
                              <td class="py-2.5 px-3.5 whitespace-nowrap">
                                <div class="flex items-center gap-1.5">
                                  <span class="text-sky-400 font-mono text-xs">└</span>
                                  <span class="font-extrabold text-sky-950 text-[12px] group-hover/month:text-sky-700 transition-colors">
                                    {mGroup.label}
                                  </span>
                                </div>
                              </td>

                              <!-- Trades Count -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono font-bold">
                                <button
                                  onclick={(e) => {
                                    e.stopPropagation();
                                    onOpenTradesModal?.(mGroup.items, mGroup.label);
                                  }}
                                  class="px-2 py-0.5 rounded-full text-[10.5px] font-mono font-bold bg-sky-100/70 hover:bg-sky-200/80 text-sky-800 border border-sky-200 hover:border-sky-300 transition-all cursor-pointer shadow-2xs inline-flex items-center gap-1 group/btn"
                                  title="Click to view {mGroup.label} transactions in modal ({mGroup.totalTrades} trades)"
                                >
                                  <span>{mGroup.totalTrades}</span>
                                  <Layers class="w-2.5 h-2.5 opacity-40 group-hover/btn:opacity-100 text-sky-600 transition-opacity" />
                                </button>
                              </td>

                              <!-- W / L -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono text-[11px]">
                                <span class="text-emerald-700 font-bold">{mGroup.wins}W</span> / <span class="text-rose-600 font-bold">{mGroup.losses}L</span>
                              </td>

                              <!-- Win Rate -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono">
                                <span class="px-1.5 py-0.5 rounded text-[10.5px] font-bold {mGroup.winRate >= 50 ? 'bg-emerald-50 text-emerald-800 border border-emerald-200' : 'bg-rose-50 text-rose-800 border border-rose-200'}">
                                  {mGroup.winRate.toFixed(1)}%
                                </span>
                              </td>

                              <!-- Avg Risk-Reward Ratio -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono">
                                <span class="px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-amber-50 text-amber-900 border border-amber-200">
                                  1:{mGroup.avgRR.toFixed(1)}
                                </span>
                              </td>

                              <!-- Gross Profit -->
                              <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-emerald-700">
                                {formatCurrency(mGroup.grossProfit)}
                              </td>

                              <!-- Gross Loss -->
                              <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-rose-600">
                                {formatCurrency(mGroup.grossLoss)}
                              </td>

                              <!-- Commission -->
                              <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-slate-600">
                                {formatCurrency(mGroup.commission)}
                              </td>

                              <!-- Swap -->
                              <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-slate-600">
                                {formatCurrency(mGroup.swap)}
                              </td>

                              <!-- Net Profit -->
                              <td class="py-2.5 px-4 text-right whitespace-nowrap font-mono font-extrabold text-[12px]">
                                <button
                                  onclick={(e) => {
                                    e.stopPropagation();
                                    onOpenEquityModal?.('EQUITY', mGroup.items, mGroup.label);
                                  }}
                                  class="group inline-flex items-center justify-end gap-1 font-mono font-extrabold cursor-pointer hover:underline hover:scale-105 transition-all {mGroup.netProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}"
                                  title="Click to view Cumulative Equity Growth for {mGroup.label}"
                                >
                                  <span>{formatCurrency(mGroup.netProfit)}</span>
                                  <TrendingUp class="w-3 h-3 opacity-50 group-hover:opacity-100 transition-opacity" />
                                </button>
                              </td>

                              <!-- Profit Factor -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono">
                                {#if mGroup.profitFactor > 2.0}
                                  <span class="px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-blue-600 text-white shadow-xs">
                                    {mGroup.profitFactor >= 99 ? '∞' : mGroup.profitFactor.toFixed(2)}
                                  </span>
                                {:else}
                                  <span class="px-1.5 py-0.5 rounded text-[10.5px] font-bold {mGroup.profitFactor >= 1.5 ? 'text-emerald-700' : mGroup.profitFactor >= 1.0 ? 'text-slate-700' : 'text-rose-600'}">
                                    {mGroup.profitFactor.toFixed(2)}
                                  </span>
                                {/if}
                              </td>

                              <!-- Max Drawdown -->
                              <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono font-bold text-[11.5px]">
                                <button
                                  onclick={(e) => {
                                    e.stopPropagation();
                                    onOpenEquityModal?.('UNDERWATER', mGroup.items, mGroup.label);
                                  }}
                                  class="group inline-flex items-center justify-end gap-1 font-mono font-bold text-rose-600 cursor-pointer hover:underline hover:scale-105 transition-all"
                                  title="Click to view Underwater Drawdown Profile for {mGroup.label}"
                                >
                                  <span>{mGroup.maxDrawdown > 0 ? formatCurrency(-mGroup.maxDrawdown) : '$0.00'}</span>
                                  <AlertTriangle class="w-3 h-3 opacity-50 group-hover:opacity-100 transition-opacity" />
                                </button>
                              </td>

                              <!-- Win Streak -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono">
                                {#if mGroup.maxConsecutiveWins > 0}
                                  <button
                                    onclick={(e) => {
                                      e.stopPropagation();
                                      onOpenStreakModal?.('WIN', mGroup.items, mGroup.label);
                                    }}
                                    class="inline-flex flex-col items-center cursor-pointer group hover:scale-105 transition-transform"
                                    title="Click to view winning streak frequency breakdown for {mGroup.label}"
                                  >
                                    <span class="px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-emerald-50 group-hover:bg-emerald-100 text-emerald-800 border border-emerald-200 shadow-2xs">
                                      {mGroup.maxConsecutiveWins}W
                                    </span>
                                    {#if mGroup.maxConsecutiveWinProfit > 0}
                                      <span class="text-[9.5px] text-emerald-600 font-semibold mt-0.5 group-hover:underline">
                                        {formatCurrency(mGroup.maxConsecutiveWinProfit)}
                                      </span>
                                    {/if}
                                  </button>
                                {:else}
                                  <span class="text-slate-400 text-[10.5px]">-</span>
                                {/if}
                              </td>

                              <!-- Loss Streak -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap font-mono">
                                {#if mGroup.maxConsecutiveLosses > 0}
                                  <button
                                    onclick={(e) => {
                                      e.stopPropagation();
                                      onOpenStreakModal?.('LOSS', mGroup.items, mGroup.label);
                                    }}
                                    class="inline-flex flex-col items-center cursor-pointer group hover:scale-105 transition-transform"
                                    title="Click to view losing streak frequency breakdown for {mGroup.label}"
                                  >
                                    <span class="px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-rose-50 group-hover:bg-rose-100 text-rose-800 border border-rose-200 shadow-2xs">
                                      {mGroup.maxConsecutiveLosses}L
                                    </span>
                                    {#if mGroup.maxConsecutiveLossDrawdown > 0}
                                      <span class="text-[9.5px] text-rose-600 font-semibold mt-0.5 group-hover:underline">
                                        {formatCurrency(mGroup.maxConsecutiveLossDrawdown)}
                                      </span>
                                    {/if}
                                  </button>
                                {:else}
                                  <span class="text-slate-400 text-[10.5px]">-</span>
                                {/if}
                              </td>

                              <!-- Best Trade -->
                              <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-emerald-700 text-[11px]">
                                {formatCurrency(mGroup.bestTrade)}
                              </td>

                              <!-- Worst Trade -->
                              <td class="py-2.5 px-3.5 text-right whitespace-nowrap font-mono text-rose-600 text-[11px]">
                                {formatCurrency(mGroup.worstTrade)}
                              </td>

                              <!-- Action (CSV & State) -->
                              <td class="py-2.5 px-3 text-center whitespace-nowrap">
                                <div class="flex items-center justify-center gap-1.5">
                                  <button
                                    onclick={(e) => { e.stopPropagation(); onOpenTradesModal?.(mGroup.items, mGroup.label); }}
                                    class="px-1.5 py-0.5 rounded bg-sky-50 hover:bg-sky-100 border border-sky-300 text-sky-800 text-[10px] font-bold transition-all shadow-2xs cursor-pointer inline-flex items-center gap-1"
                                    title="View all {mGroup.label} transactions in modal ({mGroup.totalTrades} trades)"
                                  >
                                    <Layers class="w-3 h-3 text-sky-600" />
                                    <span>Modal</span>
                                  </button>
                                  <button
                                    onclick={(e) => { e.stopPropagation(); handleExportMonth(mGroup); }}
                                    class="px-1.5 py-0.5 rounded bg-white hover:bg-sky-100 border border-sky-300 text-sky-800 text-[10px] font-bold transition-all shadow-2xs cursor-pointer inline-flex items-center gap-1"
                                    title="Export {mGroup.label} trades to CSV ({mGroup.totalTrades} trades)"
                                  >
                                    <Download class="w-3 h-3 text-sky-600" />
                                    <span>CSV</span>
                                  </button>
                                  {#if isMonthClosed}
                                    <span class="px-1.5 py-0.5 rounded text-[9.5px] font-bold text-slate-500 bg-slate-100 border border-slate-200">
                                      Collapsed
                                    </span>
                                  {:else}
                                    <span class="px-1.5 py-0.5 rounded text-[9.5px] font-bold text-sky-800 bg-sky-200/80 border border-sky-300">
                                      Expanded
                                    </span>
                                  {/if}
                                </div>
                              </td>
                            </tr>

                            <!-- Level 3: Nested Transaction Sub-Table -->
                            {#if !isMonthClosed}
                              {@const mFilter = getMonthFilter(mGroup.key)}
                              {@const mFilteredTrades = getFilteredMonthTrades(mGroup.key, mGroup.items)}
                              {@const mFilteredPnL = mFilteredTrades.reduce((acc, t) => acc + t.netProfit, 0)}
                              {@const mStreaks = calculateStreaks(mFilteredTrades)}
                              {@const isLocalFilterActive = mFilter.type !== 'ALL' || mFilter.orderMode !== 'ALL' || mFilter.status !== 'ALL'}
                              {@const mPage = getMonthPage(mGroup.key)}
                              {@const mPageSize = getMonthPageSize(mGroup.key)}
                              {@const mTotal = mFilteredTrades.length}
                              {@const mTotalPages = Math.max(1, Math.ceil(mTotal / mPageSize))}
                              {@const mStartIdx = (mPage - 1) * mPageSize}
                              {@const mPaginatedTrades = mFilteredTrades.slice(mStartIdx, mStartIdx + mPageSize)}
                              {@const mDisplayStart = mTotal === 0 ? 0 : mStartIdx + 1}
                              {@const mDisplayEnd = Math.min(mPage * mPageSize, mTotal)}
                              <tr class="bg-slate-50/50">
                                <td colspan={MONTH_COLUMNS.length} class="p-3 pl-8 bg-slate-50/60 border-b border-slate-200">
                                  <div class="rounded-xl border border-sky-300/80 bg-white overflow-hidden shadow-xs">
                                    <!-- Transaction Table Header Banner with Local Month Filters -->
                                    <div class="bg-gradient-to-r from-sky-50 via-sky-100/40 to-blue-50 px-3.5 py-2 border-b border-sky-200 flex flex-wrap items-center justify-between gap-2.5 text-xs">
                                      <div class="flex items-center gap-2">
                                        <span class="font-extrabold text-sky-950 text-[12px]">Transactions for {mGroup.label}</span>
                                        <span class="px-2 py-0.5 rounded-full text-[10px] font-mono font-bold bg-sky-100 text-sky-800 border border-sky-200">
                                          {#if isLocalFilterActive}
                                            {mFilteredTrades.length} of {mGroup.items.length} trades
                                          {:else}
                                            {mGroup.items.length} trades
                                          {/if}
                                        </span>
                                        <button
                                          onclick={(e) => { e.stopPropagation(); onOpenTradesModal?.(mFilteredTrades, mGroup.label); }}
                                          class="inline-flex items-center gap-1 px-2.5 py-0.5 rounded text-[10.5px] font-bold bg-white hover:bg-sky-50 text-sky-800 border border-sky-300 shadow-2xs cursor-pointer transition-colors"
                                          title="Open {mGroup.label} transactions in full modal"
                                        >
                                          <Maximize2 class="w-3 h-3 text-sky-600" />
                                          <span>View in Modal</span>
                                        </button>
                                        <button
                                          onclick={(e) => { e.stopPropagation(); onOpenEquityModal?.('EQUITY', mFilteredTrades, mGroup.label); }}
                                          class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold {mFilteredPnL >= 0 ? 'bg-emerald-50 hover:bg-emerald-100 text-emerald-800 border border-emerald-200' : 'bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-200'} cursor-pointer transition-colors shadow-2xs"
                                          title="Click to view Cumulative Equity Growth for {mGroup.label}"
                                        >
                                          <TrendingUp class="w-3 h-3 {mFilteredPnL >= 0 ? 'text-emerald-600' : 'text-rose-600'}" />
                                          <span>PnL: {formatCurrency(mFilteredPnL)}</span>
                                        </button>
                                        <button
                                          onclick={(e) => { e.stopPropagation(); onOpenEquityModal?.('UNDERWATER', mFilteredTrades, mGroup.label); }}
                                          class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-200 cursor-pointer transition-colors shadow-2xs"
                                          title="Click to view Underwater Drawdown Profile for {mGroup.label}"
                                        >
                                          <AlertTriangle class="w-3 h-3 text-rose-600" />
                                          <span>Max Drawdown: {mGroup.maxDrawdown > 0 ? formatCurrency(-mGroup.maxDrawdown) : '$0.00'}</span>
                                        </button>
                                        <span class="text-sky-300">•</span>
                                        <button
                                          onclick={(e) => { e.stopPropagation(); onOpenStreakModal?.('WIN', mFilteredTrades, mGroup.label); }}
                                          class="inline-flex items-center gap-1 px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-emerald-50 hover:bg-emerald-100 text-emerald-800 border border-emerald-200 cursor-pointer transition-colors"
                                          title="Click to view full winning streak frequency breakdown for {mGroup.label}"
                                        >
                                          <Zap class="w-3 h-3 text-emerald-600" />
                                          <span>Win Streak:</span>
                                          <span class="font-mono font-extrabold">{mStreaks.maxConsecutiveWins}W</span>
                                          {#if mStreaks.maxConsecutiveWinProfit > 0}
                                            <span class="text-[10px] text-emerald-600 font-mono">({formatCurrency(mStreaks.maxConsecutiveWinProfit)})</span>
                                          {/if}
                                        </button>
                                        <button
                                          onclick={(e) => { e.stopPropagation(); onOpenStreakModal?.('LOSS', mFilteredTrades, mGroup.label); }}
                                          class="inline-flex items-center gap-1 px-1.5 py-0.5 rounded text-[10.5px] font-bold bg-rose-50 hover:bg-rose-100 text-rose-800 border border-rose-200 cursor-pointer transition-colors"
                                          title="Click to view full losing streak frequency breakdown for {mGroup.label}"
                                        >
                                          <ShieldAlert class="w-3 h-3 text-rose-600" />
                                          <span>Loss Streak:</span>
                                          <span class="font-mono font-extrabold">{mStreaks.maxConsecutiveLosses}L</span>
                                          {#if mStreaks.maxConsecutiveLossDrawdown > 0}
                                            <span class="text-[10px] text-rose-600 font-mono">({formatCurrency(mStreaks.maxConsecutiveLossDrawdown)})</span>
                                          {/if}
                                        </button>
                                      </div>

                                      <!-- Local Filter Controls for This Month Only -->
                                      <div class="flex flex-wrap items-center gap-2">
                                        <!-- Type Filter -->
                                        <div class="flex items-center gap-1 bg-white/95 p-0.5 rounded-md border border-sky-200 text-[10.5px]">
                                          <span class="text-[10px] font-bold text-slate-500 pl-1.5 pr-0.5">Type:</span>
                                          <button
                                            onclick={() => {
                                              setMonthFilter(mGroup.key, 'type', 'ALL');
                                              if (mFilter.orderMode !== 'ALL') setMonthFilter(mGroup.key, 'orderMode', 'ALL');
                                            }}
                                            class="px-1.5 py-0.5 rounded transition-all font-semibold {mFilter.type === 'ALL' ? 'bg-sky-500 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                                          >
                                            All
                                          </button>
                                          <button
                                            onclick={() => {
                                              setMonthFilter(mGroup.key, 'type', 'BUY');
                                              if (mFilter.orderMode.startsWith('Sell')) setMonthFilter(mGroup.key, 'orderMode', 'ALL');
                                            }}
                                            class="px-1.5 py-0.5 rounded transition-all font-semibold {mFilter.type === 'BUY' ? 'bg-sky-600 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                                          >
                                            BUY
                                          </button>
                                          <button
                                            onclick={() => {
                                              setMonthFilter(mGroup.key, 'type', 'SELL');
                                              if (mFilter.orderMode.startsWith('Buy')) setMonthFilter(mGroup.key, 'orderMode', 'ALL');
                                            }}
                                            class="px-1.5 py-0.5 rounded transition-all font-semibold {mFilter.type === 'SELL' ? 'bg-sky-600 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                                          >
                                            SELL
                                          </button>
                                        </div>

                                        <!-- Mode Filter -->
                                        <div class="relative">
                                          <select
                                            value={mFilter.orderMode}
                                            onchange={(e) => setMonthFilter(mGroup.key, 'orderMode', (e.target as HTMLSelectElement).value)}
                                            class="bg-white/95 border border-sky-200 rounded-md px-2 py-0.5 text-[10.5px] text-slate-700 font-semibold focus:outline-none focus:border-sky-500 cursor-pointer"
                                          >
                                            <option value="ALL">All Modes</option>
                                            {#if mFilter.type === 'ALL' || mFilter.type === 'BUY'}
                                              <option value="Buy Limit">Buy Limit</option>
                                              <option value="Buy Stop">Buy Stop</option>
                                            {/if}
                                            {#if mFilter.type === 'ALL' || mFilter.type === 'SELL'}
                                              <option value="Sell Limit">Sell Limit</option>
                                              <option value="Sell Stop">Sell Stop</option>
                                            {/if}
                                          </select>
                                        </div>

                                        <!-- Result Filter -->
                                        <div class="flex items-center gap-1 bg-white/95 p-0.5 rounded-md border border-sky-200 text-[10.5px]">
                                          <span class="text-[10px] font-bold text-slate-500 pl-1.5 pr-0.5">Result:</span>
                                          <button
                                            onclick={() => setMonthFilter(mGroup.key, 'status', 'ALL')}
                                            class="px-1.5 py-0.5 rounded transition-all font-semibold {mFilter.status === 'ALL' ? 'bg-sky-500 text-white font-bold' : 'text-slate-600 hover:text-sky-900'}"
                                          >
                                            All
                                          </button>
                                          <button
                                            onclick={() => setMonthFilter(mGroup.key, 'status', 'WIN')}
                                            class="px-1.5 py-0.5 rounded transition-all font-semibold {mFilter.status === 'WIN' ? 'bg-emerald-600 text-white font-bold' : 'text-emerald-700 hover:text-emerald-900'}"
                                          >
                                            WIN
                                          </button>
                                          <button
                                            onclick={() => setMonthFilter(mGroup.key, 'status', 'LOSS')}
                                            class="px-1.5 py-0.5 rounded transition-all font-semibold {mFilter.status === 'LOSS' ? 'bg-rose-600 text-white font-bold' : 'text-rose-700 hover:text-rose-900'}"
                                          >
                                            LOSS
                                          </button>
                                        </div>

                                        {#if isLocalFilterActive}
                                          <button
                                            onclick={() => resetMonthFilter(mGroup.key)}
                                            class="text-[10.5px] font-bold text-rose-600 hover:text-rose-800 hover:underline px-1 py-0.5 ml-1 cursor-pointer"
                                            title="Reset filters for this month"
                                          >
                                            Reset
                                          </button>
                                        {/if}

                                        <!-- Export Month CSV Button -->
                                        <button
                                          onclick={() => handleExportMonth(mGroup)}
                                          class="flex items-center gap-1.5 px-2.5 py-1 rounded-md bg-white hover:bg-sky-50 border border-sky-300 text-sky-800 text-[10.5px] font-bold shadow-2xs transition-all hover:border-sky-400 cursor-pointer ml-1"
                                          title="Export {mGroup.label} trades to CSV"
                                        >
                                          <Download class="w-3.5 h-3.5 text-sky-600" />
                                          <span>Export Month CSV ({mFilteredTrades.length})</span>
                                        </button>
                                      </div>
                                    </div>

                                    <!-- Transaction Table Scroll Container -->
                                    <div class="overflow-x-auto table-scrollbar">
                                      <table class="w-full text-left border-collapse text-xs">
                                        <thead class="bg-sky-100/90 text-sky-950 font-bold text-[11px] border-b border-sky-200">
                                          <tr>
                                            {#each TRADE_COLUMNS as col}
                                              <th class="py-2.5 {col.px} whitespace-nowrap {col.align === 'center' ? 'text-center' : col.align === 'right' ? 'text-right' : ''}">
                                                <button 
                                                  onclick={() => onSortChange(col.key)}
                                                  class="inline-flex items-center gap-1 hover:text-sky-700 transition-colors font-bold {col.align === 'center' ? 'justify-center mx-auto' : col.align === 'right' ? 'ml-auto' : ''}"
                                                >
                                                  <span>{col.label}</span>
                                                  {#if sortBy === col.key}
                                                    {#if sortDesc}<ArrowDown class="w-3 h-3 text-sky-600" />{:else}<ArrowUp class="w-3 h-3 text-sky-600" />{/if}
                                                  {:else}
                                                    <ArrowUpDown class="w-3 h-3 text-sky-400/60" />
                                                  {/if}
                                                </button>
                                              </th>
                                            {/each}
                                            <th class="py-2.5 px-3 whitespace-nowrap text-center font-bold text-sky-950">
                                              Action
                                            </th>
                                          </tr>
                                        </thead>
                                        <tbody class="divide-y divide-sky-100 font-mono text-slate-700">
                                          {#if mFilteredTrades.length === 0}
                                            <tr>
                                              <td colspan={TRADE_COLUMNS.length + 1} class="py-8 text-center text-slate-500 font-sans text-xs">
                                                No trades match the filter for this month.
                                                <button onclick={() => resetMonthFilter(mGroup.key)} class="text-sky-600 hover:underline font-bold ml-1 cursor-pointer">
                                                  Reset filter
                                                </button>
                                              </td>
                                            </tr>
                                          {:else}
                                            {#each mPaginatedTrades as trade (trade.id)}
                                              <tr 
                                                onclick={() => onSelectTrade(trade)}
                                                class="hover:bg-sky-50 transition-colors group cursor-pointer border-l-4 bg-white {trade.status === 'WIN' ? 'border-l-emerald-500' : 'border-l-rose-500'}"
                                              >
                                              <!-- Ticket -->
                                              <td class="py-2.5 px-3.5 whitespace-nowrap text-sky-800 font-bold group-hover:text-sky-950">
                                                {trade.ticket}
                                              </td>

                                              <!-- Symbol & Timeframe -->
                                              <td class="py-2.5 px-3 whitespace-nowrap font-sans font-bold text-slate-900 flex items-center gap-1.5">
                                                <span class="w-2 h-2 rounded-full bg-amber-500 shadow-2xs"></span>
                                                <span>{trade.symbol}</span>
                                                <span class="px-1.5 py-0.5 rounded text-[10px] font-extrabold bg-sky-100 text-sky-800 border border-sky-200 uppercase tracking-wider font-mono">
                                                  {trade.timeframe || 'm15'}
                                                </span>
                                              </td>

                                              <!-- Type Badge (BUY / SELL) -->
                                              <td class="py-2.5 px-3 whitespace-nowrap font-sans">
                                                {#if trade.type === 'BUY'}
                                                  <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-sky-100 text-sky-800 border border-sky-300">
                                                    <ArrowUpRight class="w-3.5 h-3.5 text-sky-600" />
                                                    BUY
                                                  </span>
                                                {:else}
                                                  <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-indigo-50 text-indigo-800 border border-indigo-200">
                                                    <ArrowDownRight class="w-3.5 h-3.5 text-indigo-600" />
                                                    SELL
                                                  </span>
                                                {/if}
                                              </td>

                                              <!-- Order Mode -->
                                              <td class="py-2.5 px-3 whitespace-nowrap font-sans">
                                                {#if trade.orderMode === 'Buy Limit'}
                                                  <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-emerald-50 text-emerald-800 border border-emerald-200">
                                                    Buy Limit
                                                  </span>
                                                {:else if trade.orderMode === 'Buy Stop'}
                                                  <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-sky-100 text-sky-800 border border-sky-300">
                                                    Buy Stop
                                                  </span>
                                                {:else if trade.orderMode === 'Sell Limit'}
                                                  <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-amber-50 text-amber-800 border border-amber-200">
                                                    Sell Limit
                                                  </span>
                                                {:else}
                                                  <span class="inline-flex items-center gap-1 px-2 py-0.5 rounded text-[10.5px] font-bold bg-purple-50 text-purple-800 border border-purple-200">
                                                    Sell Stop
                                                  </span>
                                                {/if}
                                              </td>

                                              <!-- Open Time -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-slate-600 text-[11px]">
                                                {trade.openTime}
                                              </td>

                                              <!-- Close Time -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-slate-600 text-[11px]">
                                                {trade.closeTime}
                                              </td>

                                              <!-- Duration -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-slate-600 text-[11px] font-sans">
                                                <span class="px-1.5 py-0.5 rounded bg-sky-50 text-sky-800 border border-sky-200 font-semibold font-mono">
                                                  {trade.duration}
                                                </span>
                                              </td>

                                              <!-- Open Price -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-right text-slate-800 font-medium">
                                                {trade.openPrice.toLocaleString(undefined, { minimumFractionDigits: 2 })}
                                              </td>

                                              <!-- Close Price -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-right font-semibold {trade.status === 'WIN' ? 'text-emerald-700' : 'text-rose-700'}">
                                                {trade.closePrice.toLocaleString(undefined, { minimumFractionDigits: 2 })}
                                              </td>

                                              <!-- S/L -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-center text-rose-600 font-medium">
                                                {trade.sl > 0 ? trade.sl.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                                              </td>

                                              <!-- T/P -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-center text-emerald-700 font-medium">
                                                {trade.tp > 0 ? trade.tp.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                                              </td>

                                               <!-- MAE (Maximum Adverse Excursion Price) -->
                                               <td class="py-2.5 px-3 whitespace-nowrap text-right text-rose-600 font-mono font-medium" title="Maximum Adverse Excursion: {trade.mae.toLocaleString(undefined, { minimumFractionDigits: 2 })}">
                                                 {trade.mae > 0 ? trade.mae.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                                               </td>

                                               <!-- MFE (Maximum Favorable Excursion Price) -->
                                               <td class="py-2.5 px-3 whitespace-nowrap text-right text-emerald-700 font-mono font-medium" title="Maximum Favorable Excursion: {trade.mfe.toLocaleString(undefined, { minimumFractionDigits: 2 })}">
                                                 {trade.mfe > 0 ? trade.mfe.toLocaleString(undefined, { minimumFractionDigits: 2 }) : '-'}
                                               </td>

                                               <!-- Risk-Reward Ratio -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-center font-mono">
                                                <span class="px-1.5 py-0.5 rounded text-[11px] font-bold bg-amber-50 text-amber-900 border border-amber-200">
                                                  {trade.rrRatio}
                                                </span>
                                              </td>

                                              <!-- Commission -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-right text-slate-600">
                                                {formatCurrency(trade.commission)}
                                              </td>

                                              <!-- Swap -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-right text-slate-600">
                                                {formatCurrency(trade.swap)}
                                              </td>

                                              <!-- Profit ($) -->
                                              <td class="py-2.5 px-4 whitespace-nowrap text-right">
                                                <div class="flex flex-col items-end">
                                                  <span class="font-bold text-[12.5px] {trade.profit > 0 ? 'text-emerald-600' : 'text-rose-600'}">
                                                    {formatCurrency(trade.profit)}
                                                  </span>
                                                  <span class="text-[10px] text-slate-400 font-sans">
                                                    Net: {formatCurrency(trade.netProfit)}
                                                  </span>
                                                </div>
                                              </td>

                                              <!-- Status Badge -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-center font-sans">
                                                {#if trade.status === 'WIN'}
                                                  <span class="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-emerald-100 text-emerald-800 border border-emerald-300">
                                                    WIN
                                                  </span>
                                                {:else}
                                                  <span class="px-2 py-0.5 rounded-full text-[10px] font-extrabold bg-rose-100 text-rose-800 border border-rose-300">
                                                    LOSS
                                                  </span>
                                                {/if}
                                              </td>

                                              <!-- Exit Reason -->
                                              <td class="py-2.5 px-3 whitespace-nowrap font-sans">
                                                <span class="px-2 py-0.5 rounded text-[10.5px] font-semibold {trade.exitReason === 'TP Hit' ? 'bg-emerald-50 text-emerald-800 border border-emerald-200' : trade.exitReason === 'SL Hit' ? 'bg-rose-50 text-rose-800 border border-rose-200' : trade.exitReason === 'Trailing Stop' ? 'bg-sky-50 text-sky-800 border border-sky-200' : 'bg-slate-100 text-slate-700 border border-slate-200'}">
                                                  {trade.exitReason || '-'}
                                                </span>
                                              </td>

                                              <!-- Notes -->
                                              <td class="py-2.5 px-3 whitespace-nowrap font-sans text-slate-600 max-w-[200px] truncate" title={trade.notes}>
                                                {trade.notes || '-'}
                                              </td>

                                              <!-- Action / Detail Button -->
                                              <td class="py-2.5 px-3 whitespace-nowrap text-center font-sans">
                                                <button
                                                  onclick={(e) => { e.stopPropagation(); onSelectTrade(trade); }}
                                                  class="px-2.5 py-1 rounded bg-sky-50 hover:bg-sky-100 border border-sky-300 text-sky-800 text-[11px] font-bold transition-all group-hover:border-sky-400 shadow-2xs"
                                                >
                                                  Details
                                                </button>
                                              </td>
                                            </tr>
                                          {/each}
                                          {/if}
                                        </tbody>
                                      </table>
                                    </div>

                                     <!-- Month Trades Pagination Bar -->
                                     {#if mTotal > 0}
                                       <div class="px-4 py-2 bg-gradient-to-r from-sky-50 via-sky-100/40 to-white border-t border-sky-200 flex flex-wrap items-center justify-between gap-2 text-xs">
                                         <div class="flex items-center gap-2 text-slate-600 font-medium">
                                           <span>
                                             Showing <strong class="text-sky-950 font-mono font-bold">{mDisplayStart.toLocaleString()}</strong> – <strong class="text-sky-950 font-mono font-bold">{mDisplayEnd.toLocaleString()}</strong> of <strong class="text-sky-950 font-mono font-bold">{mTotal.toLocaleString()}</strong> trades
                                           </span>
                                           <div class="h-3 w-px bg-sky-200 mx-1"></div>
                                           <div class="flex items-center gap-1">
                                             <span class="text-[10.5px] text-slate-500">Per page:</span>
                                             <select
                                               value={mPageSize}
                                               onchange={(e) => setMonthPageSize(mGroup.key, parseInt((e.target as HTMLSelectElement).value, 10))}
                                               class="px-1.5 py-0.5 rounded border border-sky-300 bg-white text-sky-950 text-[11px] font-mono font-bold focus:outline-none focus:ring-1 focus:ring-sky-500 cursor-pointer shadow-2xs"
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
                                             onclick={() => setMonthPage(mGroup.key, 1)}
                                             disabled={mPage === 1}
                                             title="First Page"
                                             class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                                           >
                                             <ChevronsLeft class="w-3 h-3" />
                                           </button>
                                           <button
                                             type="button"
                                             onclick={() => setMonthPage(mGroup.key, mPage - 1)}
                                             disabled={mPage === 1}
                                             title="Previous Page"
                                             class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                                           >
                                             <ChevronLeft class="w-3 h-3" />
                                           </button>

                                           <div class="px-2 py-0.5 rounded bg-white border border-sky-300 font-mono text-[11px] font-bold text-sky-950 shadow-2xs">
                                             Page <span class="text-sky-700">{mPage}</span> of {mTotalPages}
                                           </div>

                                           <button
                                             type="button"
                                             onclick={() => setMonthPage(mGroup.key, mPage + 1)}
                                             disabled={mPage === mTotalPages}
                                             title="Next Page"
                                             class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                                           >
                                             <ChevronRight class="w-3 h-3" />
                                           </button>
                                           <button
                                             type="button"
                                             onclick={() => setMonthPage(mGroup.key, mTotalPages)}
                                             disabled={mPage === mTotalPages}
                                             title="Last Page"
                                             class="p-1 rounded border border-sky-300 bg-white hover:bg-sky-100 text-sky-800 disabled:opacity-35 disabled:pointer-events-none transition-colors cursor-pointer shadow-2xs"
                                           >
                                             <ChevronsRight class="w-3 h-3" />
                                           </button>
                                         </div>
                                       </div>
                                     {/if}
                                   </div>
                                </td>
                              </tr>
                            {/if}
                          {/each}
                          {/if}
                        </tbody>
                      </table>
                    </div>
                  </td>
                </tr>
              {/if}
            {/each}
          {/if}
        </tbody>
      </table>
    </div>

    <!-- Fixed Table Footer: Summary of the dataset with bright sky styling -->
    <div class="flex-none bg-sky-50/95 border-t border-sky-200 px-5 py-2.5 flex flex-wrap items-center justify-between gap-3 text-xs text-slate-600 font-sans z-10">
      <div class="flex items-center gap-4">
        <span>
          Gross Profit: <strong class="font-mono font-bold {totalGrossProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">{formatCurrency(totalGrossProfit)}</strong>
        </span>
        <span class="text-sky-300">•</span>
        <span>
          Commission: <strong class="font-mono font-semibold text-slate-700">{formatCurrency(totalCommission)}</strong>
        </span>
        <span class="text-sky-300">•</span>
        <span>
          Swap: <strong class="font-mono font-semibold text-slate-700">{formatCurrency(totalSwap)}</strong>
        </span>
        <span class="text-sky-300">•</span>
        <span>
          Net Profit: <strong class="font-mono font-bold text-sm {totalNetProfit >= 0 ? 'text-emerald-700' : 'text-rose-600'}">{formatCurrency(totalNetProfit)}</strong>
        </span>
      </div>

      <div class="flex items-center gap-2">
        <button
          onclick={() => toggleAll(false)}
          class="px-2 py-0.5 rounded bg-white hover:bg-sky-100 border border-sky-200 text-sky-800 text-[11px] font-bold transition-colors shadow-2xs"
          title="Expand all year & month groups"
        >
          Expand All
        </button>
        <button
          onclick={() => toggleAll(true)}
          class="px-2 py-0.5 rounded bg-white hover:bg-sky-100 border border-sky-200 text-sky-800 text-[11px] font-bold transition-colors shadow-2xs"
          title="Collapse all year & month groups"
        >
          Collapse All
        </button>
        <span class="text-sky-300">•</span>
        <button
          onclick={scrollToTop}
          class="p-1 rounded bg-white hover:bg-sky-100 border border-sky-200 text-sky-700 transition-colors shadow-2xs"
          title="Scroll to top of table"
        >
          <ChevronUp class="w-4 h-4" />
        </button>
      </div>
    </div>
  </div>
</div>
