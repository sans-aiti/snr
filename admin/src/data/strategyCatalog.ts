import type { StrategyProfile, StrategyBacktestFile } from '../types/trade';

// ponytail: import.meta.glob automatically watches and hot-reloads all strategy files in real-time!
// Any addition, deletion, or modification of {timeframe}/{rank}.json instantly updates the dashboard.
const strategyModules = import.meta.glob<{ default: StrategyBacktestFile }>('./backtests/*/*.json', { eager: true });

// ── DYNAMIC REAL-TIME STRATEGY CATALOG ─────────────────────────────────────
export const STRATEGY_CATALOG: Record<string, StrategyProfile[]> = {};

for (const filePath in strategyModules) {
  const file = strategyModules[filePath]?.default;
  if (!file || !file.timeframe) continue;

  const tf = file.timeframe.toLowerCase();
  if (!STRATEGY_CATALOG[tf]) {
    STRATEGY_CATALOG[tf] = [];
  }

  STRATEGY_CATALOG[tf].push({
    id: file.id,
    timeframe: file.timeframe,
    rank: file.rank,
    name: file.name,
    badgeLabel: file.badgeLabel || (file.rank === 1 ? 'Optuna Champion #1' : `Rank #${file.rank}`),
    description: file.description,
    params: file.params,
    metrics: file.metrics
  });
}

// Ensure each timeframe's strategies are strictly sorted by rank ascending (1, 2, 3...)
for (const tf in STRATEGY_CATALOG) {
  STRATEGY_CATALOG[tf].sort((a, b) => a.rank - b.rank);
}

// ── CATALOG QUERY HELPERS ───────────────────────────────────────────────────

export function getStrategiesForTimeframe(timeframe: string): StrategyProfile[] {
  const list = STRATEGY_CATALOG[timeframe.toLowerCase()];
  if (list && list.length > 0) return list;
  return STRATEGY_CATALOG['m15'] || [];
}

export function getAllChampionStrategies(): StrategyProfile[] {
  const champions: StrategyProfile[] = [];
  for (const tf of Object.keys(STRATEGY_CATALOG)) {
    const list = STRATEGY_CATALOG[tf];
    if (list && list.length > 0) {
      champions.push(list[0]);
    }
  }
  return champions.sort((a, b) => b.metrics.netProfit - a.metrics.netProfit);
}

export function getAllStrategies(): StrategyProfile[] {
  const all: StrategyProfile[] = [];
  for (const list of Object.values(STRATEGY_CATALOG)) {
    all.push(...list);
  }
  return all;
}

export function getStrategyById(strategyId: string): StrategyProfile | undefined {
  if (!strategyId) return undefined;
  for (const list of Object.values(STRATEGY_CATALOG)) {
    const found = list.find((s) => s.id.toLowerCase() === strategyId.toLowerCase());
    if (found) return found;
  }
  return undefined;
}

export function getDefaultStrategyForTimeframe(timeframe: string): StrategyProfile {
  const list = getStrategiesForTimeframe(timeframe);
  return list[0];
}
