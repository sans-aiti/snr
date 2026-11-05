export type TradeType = 'BUY' | 'SELL';
export type OrderMode = 'Buy Limit' | 'Buy Stop' | 'Sell Limit' | 'Sell Stop';
export type TradeStatus = 'WIN' | 'LOSS';

export type Timeframe = 
  | 'm1' | 'm2' | 'm3' | 'm4' | 'm5' | 'm6' | 'm10' | 'm12' | 'm15' | 'm20' | 'm30'
  | 'h1' | 'h2' | 'h3' | 'h4' | 'h6' | 'h8' | 'h12'
  | 'd1';

export interface TimeframeInfo {
  name: Timeframe;
  minutes: number;
  label: string;
}

// Backtest JSON schema (standardized snake_case format for ClickHouse):
// ticket, symbol, type, order_mode, open_time, close_time, duration, open_price, close_price, sl, tp, rr, commission, swap, profit, exit_reason, notes
export interface RawBacktestTrade {
  ticket: string | number;
  symbol: string;
  type: string;
  order_mode?: string;
  open_time?: string;
  close_time?: string;
  duration?: string;
  open_price?: number;
  close_price?: number;
  sl?: number;
  tp?: number;
  mae?: number;
  mfe?: number;
  rr?: number;
  commission: number;
  swap: number;
  profit: number;
  exit_reason?: string;
  notes?: string;
  timeframe?: string;
  [key: string]: unknown;
}

export interface TradeRecord {
  id: string;
  ticket: string;
  symbol: string;
  type: TradeType;
  orderMode: OrderMode;
  openTime: string;
  closeTime: string;
  openPrice: number;
  closePrice: number;
  sl: number;
  tp: number;
  mae: number;
  mfe: number;
  rr: number;
  rrRatio: string;
  commission: number;
  swap: number;
  profit: number;
  netProfit: number;
  exitReason: string;
  notes: string;
  status: TradeStatus;
  pips: number;
  duration: string;
  timeframe: string;
}

export interface StreakStats {
  maxConsecutiveWins: number;
  maxConsecutiveWinProfit: number;
  maxConsecutiveLosses: number;
  maxConsecutiveLossDrawdown: number;
}

export interface BacktestSummary {
  strategyName: string;
  instrument: string;
  timeframe: string;
  period: string;
  initialDeposit: number;
  netProfit: number;
  grossProfit: number;
  grossLoss: number;
  roiPercent: number;
  totalTrades: number;
  winCount: number;
  lossCount: number;
  winRate: number;
  profitFactor: number;
  maxDrawdown: number;
  maxDrawdownPercent: number;
  sharpeRatio: number;
  avgWin: number;
  avgLoss: number;
  avgRR: number;
  expectancy: number;
  maxConsecutiveWins: number;
  maxConsecutiveWinProfit: number;
  maxConsecutiveLosses: number;
  maxConsecutiveLossDrawdown: number;
}

export interface StreakRun {
  id: string;
  type: 'WIN' | 'LOSS';
  length: number;
  totalPnL: number;
  netProfit: number;
  startDate: string;
  endDate: string;
  trades: TradeRecord[];
  bestTrade: number;
  worstTrade: number;
}

export interface StreakDistributionItem {
  length: number;
  occurrences: number;
  percentage: number;
  totalPnL: number;
  avgPnL: number;
  runs: StreakRun[];
}

export interface StreakAnalysisReport {
  type: 'WIN' | 'LOSS';
  totalRuns: number;
  maxStreak: number;
  maxStreakPnL: number;
  avgStreakLength: number;
  mostFrequentLength: number;
  mostFrequentCount: number;
  totalPnL: number;
  distribution: StreakDistributionItem[];
  runs: StreakRun[];
}

export interface MonthPerformance {
  year: string;
  month: string;
  monthIndex: number;
  monthKey: string;
  label: string;
  trades: TradeRecord[];
  totalTrades: number;
  wins: number;
  losses: number;
  winRate: number;
  netProfit: number;
  grossProfit: number;
  grossLoss: number;
  status: 'WIN' | 'LOSS';
}

export interface MonthlyStreakRun {
  id: string;
  type: 'WIN' | 'LOSS';
  length: number;
  totalPnL: number;
  startMonth: string;
  endMonth: string;
  startLabel: string;
  endLabel: string;
  periodLabel: string;
  months: MonthPerformance[];
  totalTrades: number;
  trades: TradeRecord[];
  bestMonthProfit: number;
  worstMonthProfit: number;
}

export interface MonthlyStreakDistributionItem {
  length: number;
  occurrences: number;
  percentage: number;
  totalPnL: number;
  avgPnL: number;
  runs: MonthlyStreakRun[];
}

export interface MonthlyStreakAnalysisReport {
  type: 'WIN' | 'LOSS';
  totalRuns: number;
  maxStreak: number;
  maxStreakPnL: number;
  avgStreakLength: number;
  mostFrequentLength: number;
  mostFrequentCount: number;
  totalPnL: number;
  totalMonthsAnalyzed: number;
  winningMonthsCount: number;
  losingMonthsCount: number;
  consistencyRate: number;
  distribution: MonthlyStreakDistributionItem[];
  runs: MonthlyStreakRun[];
}

export interface MonthlyStreakStats {
  maxConsecutiveWinMonths: number;
  maxConsecutiveWinMonthsProfit: number;
  maxConsecutiveLossMonths: number;
  maxConsecutiveLossMonthsDrawdown: number;
  totalActiveMonths: number;
  winningMonthsCount: number;
  losingMonthsCount: number;
  consistencyRate: number;
}

export interface EquityPoint {
  index: number;
  ticket: string;
  symbol: string;
  type: TradeType;
  openTime: string;
  closeTime: string;
  netProfit: number;
  profit: number;
  openPrice: number;
  closePrice: number;
  sl: number;
  tp: number;
  mae: number;
  mfe: number;
  maeDollar: number;
  mfeDollar: number;
  balance: number;
  equityHigh: number;
  equityLow: number;
  peakBalance: number;
  drawdownClosed: number;
  drawdownClosedPercent: number;
  drawdownIntra: number;
  drawdownIntraPercent: number;
  exitReason: string;
}

export interface EquityAnalysisReport {
  initialCapital: number;
  endingBalance: number;
  netProfit: number;
  totalRoiPercent: number;
  peakEquity: number;
  peakMfeEquity: number;
  maxDrawdownClosed: number;
  maxDrawdownClosedPercent: number;
  maxDrawdownIntra: number;
  maxDrawdownIntraPercent: number;
  longestDrawdownDays: number;
  longestDrawdownTrades: number;
  mfeRealizationEfficiency: number;
  maeAverageHeat: number;
  points: EquityPoint[];
}

export interface ProfitFactorPoint {
  index: number;
  ticket: string;
  type: TradeType;
  openTime: string;
  closeTime: string;
  netProfit: number;
  profit: number;
  cumGrossProfit: number;
  cumGrossLoss: number;
  cumNetProfit: number;
  cumProfitFactor: number;
}

export interface RollingProfitFactorPoint {
  index: number;
  ticket: string;
  openTime: string;
  windowGrossProfit: number;
  windowGrossLoss: number;
  rollingProfitFactor: number;
  windowNetProfit: number;
  windowWinRate: number;
}

export interface ProfitFactorSegmentItem {
  id: string;
  label: string;
  category: 'DIRECTION' | 'ORDER_MODE' | 'DAY_OF_WEEK' | 'YEAR';
  trades: TradeRecord[];
  totalTrades: number;
  wins: number;
  losses: number;
  winRate: number;
  grossProfit: number;
  grossLoss: number;
  netProfit: number;
  profitFactor: number;
  avgWin: number;
  avgLoss: number;
  payoffRatio: number;
  expectancy: number;
  avgRR: number;
}

export interface ProfitFactorReport {
  profitFactor: number;
  grossProfit: number;
  grossLoss: number;
  netProfit: number;
  expectancy: number;
  payoffRatio: number;
  winRate: number;
  lossRate: number;
  totalTrades: number;
  winCount: number;
  lossCount: number;
  sharpeRatio: number;
  sortinoRatio: number;
  kellyPercent: number;
  halfKellyPercent: number;
  scissorsPoints: ProfitFactorPoint[];
  rollingWindow: number;
  rollingPoints: RollingProfitFactorPoint[];
  rollingAboveOnePercent: number;
  rollingMinPf: number;
  rollingMaxPf: number;
  rollingAvgPf: number;
  segments: {
    direction: ProfitFactorSegmentItem[];
    orderMode: ProfitFactorSegmentItem[];
    dayOfWeek: ProfitFactorSegmentItem[];
    annual: ProfitFactorSegmentItem[];
  };
}

export interface StrategyParamConfig {
  targetRR: number;
  slPips: number;
  tpPips: number;
  entryFilter: string;
  mitigationLevel: string;
  compressionRequired: boolean;
  minWickShare: number;
  sessionFilter: string;
  orderMode: string;
  trailingTriggerRR: number;
  optunaTrial: number;
  optunaObjectiveScore: number;
  optimizerAlgorithm?: string;
  allowedHoursUtc?: string;
  targetMonthlyTrades?: number;
}

export interface StrategyMetrics {
  netProfit: number;
  winRate: number;
  profitFactor: number;
  maxDrawdown: number;
  maxDrawdownPercent: number;
  totalTrades: number;
  winCount: number;
  lossCount: number;
  sharpeRatio: number;
  calmarRatio: number;
  sortinoRatio?: number;
  avgRR: number;
  expectancy: number;
}

export interface StrategyProfile {
  id: string;
  timeframe: string;
  rank: number;
  name: string;
  badgeLabel?: string;
  params: StrategyParamConfig;
  metrics: StrategyMetrics;
  tradeFile?: string;
  description?: string;
}

export interface StrategyLegSelection {
  timeframe: string;
  strategyId: string;
  weight?: number;
}

export interface SynergyLegStats {
  strategy: StrategyProfile;
  trades: TradeRecord[];
  netProfit: number;
  maxDrawdown: number;
  profitFactor: number;
  winRate: number;
  sharpeRatio: number;
  calmarRatio: number;
  totalTrades: number;
}

export interface SynergyAnalysisReport {
  legs: SynergyLegStats[];
  blendedTrades: TradeRecord[];
  blendedSummary: BacktestSummary;
  diversificationBenefitPercent: number;
  drawdownSavedAmount: number;
  combinedSharpe: number;
  combinedCalmar: number;
  combinedProfitFactor: number;
  combinedNetProfit: number;
  combinedMaxDrawdown: number;
  synergyVerdict: 'HIGH_SYNERGY' | 'MODERATE_SYNERGY' | 'LOW_SYNERGY';
  verdictDescription: string;
}

export interface StrategyBacktestFile {
  timeframe: string;
  rank: number;
  id: string;
  name: string;
  badgeLabel?: string;
  description?: string;
  params: StrategyParamConfig;
  metrics: StrategyMetrics;
  trades: RawBacktestTrade[];
}

export interface StrategyManifestItem {
  id: string;
  timeframe: string;
  rank: number;
  name: string;
  badgeLabel?: string;
  description?: string;
  params: StrategyParamConfig;
  metrics: StrategyMetrics;
  filePath: string;
}

export interface StrategyManifest {
  version: string;
  generatedAt: string;
  instrument: string;
  totalTimeframes: number;
  totalStrategies: number;
  strategies: StrategyManifestItem[];
}

