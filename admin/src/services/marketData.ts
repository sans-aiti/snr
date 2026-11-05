export interface CandleRecord {
  time: number; // Unix timestamp in seconds
  open: number;
  high: number;
  low: number;
  close: number;
  volume: number;
  vwap?: number;
  avg_spread?: number;
}

export interface TickRecord {
  time_ms: number; // Unix timestamp in milliseconds
  time_str: string;
  bid: number;
  ask: number;
  spread: number;
  bid_volume: number;
  ask_volume: number;
}

export interface MarketStats {
  table_type: string;
  min_time: string;
  max_time: string;
  total_count: number;
}

export interface CandlesApiResponse {
  success: boolean;
  instrument: string;
  timeframe: string;
  candles: CandleRecord[];
  count: number;
  elapsedMs: number;
  error?: string;
}

export interface TicksApiResponse {
  success: boolean;
  instrument: string;
  ticks: TickRecord[];
  count: number;
  elapsedMs: number;
  error?: string;
}

export interface InstrumentsApiResponse {
  success: boolean;
  instruments: string[];
  timeframes: string[];
  defaultInstrument: string;
  defaultTimeframe: string;
}

export const DEFAULT_INSTRUMENT = 'XAUUSD';

export const AVAILABLE_INSTRUMENTS = [
  'XAUUSD'
];

export async function fetchCandles(options: {
  instrument?: string;
  timeframe?: string;
  limit?: number;
  from?: number;
  to?: number;
}): Promise<CandlesApiResponse> {
  const params = new URLSearchParams();
  if (options.instrument) params.set('instrument', options.instrument);
  if (options.timeframe) params.set('timeframe', options.timeframe);
  if (options.limit) params.set('limit', String(options.limit));
  if (options.from) params.set('from', String(options.from));
  if (options.to) params.set('to', String(options.to));

  const res = await fetch(`/api/market/candles?${params.toString()}`);
  if (!res.ok) {
    const errorJson = await res.json().catch(() => ({}));
    throw new Error(errorJson.error || `HTTP ${res.status}: Failed to fetch candles`);
  }
  return res.json();
}

export async function fetchTicks(options: {
  instrument?: string;
  limit?: number;
  from?: number;
  to?: number;
}): Promise<TicksApiResponse> {
  const params = new URLSearchParams();
  if (options.instrument) params.set('instrument', options.instrument);
  if (options.limit) params.set('limit', String(options.limit));
  if (options.from) params.set('from', String(options.from));
  if (options.to) params.set('to', String(options.to));

  const res = await fetch(`/api/market/ticks?${params.toString()}`);
  if (!res.ok) {
    const errorJson = await res.json().catch(() => ({}));
    throw new Error(errorJson.error || `HTTP ${res.status}: Failed to fetch ticks`);
  }
  return res.json();
}

export async function fetchMarketStats(instrument: string = 'XAUUSD'): Promise<MarketStats | null> {
  try {
    const res = await fetch(`/api/market/stats?instrument=${encodeURIComponent(instrument)}`);
    if (!res.ok) return null;
    const json = await res.json();
    return json.stats || null;
  } catch {
    return null;
  }
}

