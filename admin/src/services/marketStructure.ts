import type { CandleRecord } from './marketData';

export interface MarketStructureConfig {
  highBefore?: number; // default 2
  highAfter?: number;  // default 2
  lowBefore?: number;  // default 2
  lowAfter?: number;   // default 2
}

export interface ZigZagNode {
  time: number;
  price: number;
  barIndex: number;
  isHigh: boolean;
  label: 'HH' | 'LH' | 'HL' | 'LL';
  subPivots: number;
}

export interface BOSLine {
  id: string;
  fromTime: number;
  toTime: number;
  price: number;
  isBull: boolean;
  text: string;
}

export interface StructureMarker {
  time: number;
  position: 'aboveBar' | 'belowBar';
  color: string;
  shape: 'circle' | 'arrowDown' | 'arrowUp';
  text: string;
}

export interface MarketStructureResult {
  nodes: ZigZagNode[];
  zigzagPoints: { time: number; value: number }[];
  bosLines: BOSLine[];
  markers: StructureMarker[];
}

interface RateBar {
  time: number;
  open: number;
  high: number;
  low: number;
  close: number;
}

// Port of Master.mq5 validation rules
function isPHQualifyingBefore(cand: RateBar, pivot: RateBar): boolean {
  return cand.close > cand.open && cand.open < pivot.low && cand.close < pivot.low;
}

function isPHQualifyingAfter(cand: RateBar, pivot: RateBar): boolean {
  return cand.close < cand.open && cand.open < pivot.low && cand.close < pivot.low;
}

function isPLQualifyingBefore(cand: RateBar, pivot: RateBar): boolean {
  return cand.close < cand.open && cand.open > pivot.high && cand.close > pivot.high;
}

function isPLQualifyingAfter(cand: RateBar, pivot: RateBar): boolean {
  return cand.close > cand.open && cand.open > pivot.high && cand.close > pivot.high;
}

export function computeMarketStructure(
  candles: CandleRecord[],
  config: MarketStructureConfig = {}
): MarketStructureResult {
  const highBefore = Math.max(0, Math.min(5, config.highBefore ?? 2));
  const highAfter = Math.max(0, Math.min(5, config.highAfter ?? 2));
  const lowBefore = Math.max(0, Math.min(5, config.lowBefore ?? 2));
  const lowAfter = Math.max(0, Math.min(5, config.lowAfter ?? 2));

  // Guard: Ensure at least one side is active
  const mHighBefore = highBefore;
  const mHighAfter = (highBefore === 0 && highAfter === 0) ? 2 : highAfter;
  const mLowBefore = lowBefore;
  const mLowAfter = (lowBefore === 0 && lowAfter === 0) ? 2 : lowAfter;

  const minBars = Math.max(mHighAfter + mHighBefore, mLowAfter + mLowBefore) + 5;
  if (candles.length < minBars) {
    return { nodes: [], zigzagPoints: [], bosLines: [], markers: [] };
  }

  // Master.mq5 uses series indexing: rates[0] = newest bar, rates[copied - 1] = oldest bar
  const rates: RateBar[] = candles.slice().reverse();
  const copied = rates.length;

  function validatePivotHighBefore(i: number, limitBar: number): boolean {
    let count = 0;
    const hasLimit = limitBar < rates.length;
    const limitPrice = hasLimit ? rates[limitBar].high : 0.0;

    for (let j = i + 1; j < limitBar && count < mHighBefore; j++) {
      if (rates[j].high > rates[i].high) return false;
      if (hasLimit && rates[j].close <= limitPrice) continue;
      if (isPHQualifyingBefore(rates[j], rates[i])) count++;
    }
    return count >= mHighBefore;
  }

  function validatePivotLowBefore(i: number, limitBar: number): boolean {
    let count = 0;
    const hasLimit = limitBar < rates.length;
    const limitPrice = hasLimit ? rates[limitBar].low : Number.MAX_VALUE;

    for (let j = i + 1; j < limitBar && count < mLowBefore; j++) {
      if (rates[j].low < rates[i].low) return false;
      if (hasLimit && rates[j].close >= limitPrice) continue;
      if (isPLQualifyingBefore(rates[j], rates[i])) count++;
    }
    return count >= mLowBefore;
  }

  function validatePivotHigh(i: number, limitBar: number): boolean {
    if (!validatePivotHighBefore(i, limitBar)) return false;
    let count = 0;
    for (let j = i - 1; j >= 1 && count < mHighAfter; j--) {
      if (rates[j].high > rates[i].high) return false;
      if (isPHQualifyingAfter(rates[j], rates[i])) count++;
    }
    return count >= mHighAfter;
  }

  function validatePivotLow(i: number, limitBar: number): boolean {
    if (!validatePivotLowBefore(i, limitBar)) return false;
    let count = 0;
    for (let j = i - 1; j >= 1 && count < mLowAfter; j--) {
      if (rates[j].low < rates[i].low) return false;
      if (isPLQualifyingAfter(rates[j], rates[i])) count++;
    }
    return count >= mLowAfter;
  }

  const nodes: {
    time: number;
    price: number;
    barIndex: number;
    isHigh: boolean;
    label: 'HH' | 'LH' | 'HL' | 'LL';
    bosBroken: boolean;
    subPivots: number;
    failedBars: number[];
  }[] = [];

  let lastPhPrice = 0.0;
  let lastPlPrice = 0.0;

  // 1. Build alternating ZigZag nodes from oldest to newest bar
  for (let i = copied - 2; i >= 1; i--) {
    let lastPlBar = copied;
    let lastPhBar = copied;
    const nCount = nodes.length;

    if (nCount > 0) {
      if (nodes[nCount - 1].isHigh) {
        lastPhBar = nodes[nCount - 1].barIndex;
        if (nCount > 1) lastPlBar = nodes[nCount - 2].barIndex;
      } else {
        lastPlBar = nodes[nCount - 1].barIndex;
        if (nCount > 1) lastPhBar = nodes[nCount - 2].barIndex;
      }
    }

    let isPh = validatePivotHigh(i, lastPlBar);
    let isPl = validatePivotLow(i, lastPhBar);

    // Guard: If both qualify on the same bar, maintain alternating sequence
    if (isPh && isPl) {
      if (nodes.length > 0 && !nodes[nodes.length - 1].isHigh) {
        isPl = false;
      } else {
        isPh = false;
      }
    }

    // Handle Pivot High
    if (isPh) {
      const count = nodes.length;
      if (count === 0) {
        nodes.push({
          time: rates[i].time,
          price: rates[i].high,
          barIndex: i,
          isHigh: true,
          label: 'HH',
          bosBroken: false,
          subPivots: 0,
          failedBars: []
        });
        lastPhPrice = rates[i].high;
      } else if (!nodes[count - 1].isHigh) {
        // Transition from Low -> High (new swing leg)
        const label: 'HH' | 'LH' = lastPhPrice > 0.0 && rates[i].high < lastPhPrice ? 'LH' : 'HH';
        lastPhPrice = rates[i].high;
        nodes.push({
          time: rates[i].time,
          price: rates[i].high,
          barIndex: i,
          isHigh: true,
          label: label,
          bosBroken: false,
          subPivots: 0,
          failedBars: []
        });
      } else {
        // Consecutive Highs
        if (rates[i].high >= nodes[count - 1].price) {
          nodes[count - 1].failedBars.push(nodes[count - 1].barIndex);
          nodes[count - 1].subPivots++;

          nodes[count - 1].time = rates[i].time;
          nodes[count - 1].price = rates[i].high;
          nodes[count - 1].barIndex = i;
          if (count >= 3) {
            nodes[count - 1].label = nodes[count - 1].price < nodes[count - 3].price ? 'LH' : 'HH';
          }
          lastPhPrice = nodes[count - 1].price;
        } else {
          nodes[count - 1].failedBars.push(i);
          nodes[count - 1].subPivots++;
        }
      }
    }

    // Handle Pivot Low
    if (isPl) {
      const count = nodes.length;
      if (count === 0) {
        nodes.push({
          time: rates[i].time,
          price: rates[i].low,
          barIndex: i,
          isHigh: false,
          label: 'LL',
          bosBroken: false,
          subPivots: 0,
          failedBars: []
        });
        lastPlPrice = rates[i].low;
      } else if (nodes[count - 1].isHigh) {
        // Transition from High -> Low (new swing leg)
        const label: 'HL' | 'LL' = lastPlPrice > 0.0 && rates[i].low > lastPlPrice ? 'HL' : 'LL';
        lastPlPrice = rates[i].low;
        nodes.push({
          time: rates[i].time,
          price: rates[i].low,
          barIndex: i,
          isHigh: false,
          label: label,
          bosBroken: false,
          subPivots: 0,
          failedBars: []
        });
      } else {
        // Consecutive Lows
        if (rates[i].low <= nodes[count - 1].price) {
          nodes[count - 1].failedBars.push(nodes[count - 1].barIndex);
          nodes[count - 1].subPivots++;

          nodes[count - 1].time = rates[i].time;
          nodes[count - 1].price = rates[i].low;
          nodes[count - 1].barIndex = i;
          if (count >= 3) {
            nodes[count - 1].label = nodes[count - 1].price > nodes[count - 3].price ? 'HL' : 'LL';
          }
          lastPlPrice = nodes[count - 1].price;
        } else {
          nodes[count - 1].failedBars.push(i);
          nodes[count - 1].subPivots++;
        }
      }
    }
  }

  // 2. Form candidate pivot on the latest developing swing leg (relying on BEFORE validation only)
  const confirmedCount = nodes.length;
  if (confirmedCount > 0) {
    const lastBar = nodes[confirmedCount - 1].barIndex;
    const lastIsHigh = nodes[confirmedCount - 1].isHigh;

    if (lastIsHigh) {
      let bestCand = -1;
      let bestLow = Number.MAX_VALUE;
      for (let b = lastBar - 1; b >= 1; b--) {
        if (rates[b].low < bestLow) {
          if (validatePivotLowBefore(b, lastBar)) {
            bestCand = b;
            bestLow = rates[b].low;
          }
        }
      }
      if (bestCand >= 1) {
        const label: 'HL' | 'LL' = lastPlPrice > 0.0 && bestLow > lastPlPrice ? 'HL' : 'LL';
        nodes.push({
          time: rates[bestCand].time,
          price: bestLow,
          barIndex: bestCand,
          isHigh: false,
          label: label,
          bosBroken: false,
          subPivots: 0,
          failedBars: []
        });
      }
    } else {
      let bestCand = -1;
      let bestHigh = -1.0;
      for (let b = lastBar - 1; b >= 1; b--) {
        if (rates[b].high > bestHigh) {
          if (validatePivotHighBefore(b, lastBar)) {
            bestCand = b;
            bestHigh = rates[b].high;
          }
        }
      }
      if (bestCand >= 1) {
        const label: 'HH' | 'LH' = lastPhPrice > 0.0 && bestHigh < lastPhPrice ? 'LH' : 'HH';
        nodes.push({
          time: rates[bestCand].time,
          price: bestHigh,
          barIndex: bestCand,
          isHigh: true,
          label: label,
          bosBroken: false,
          subPivots: 0,
          failedBars: []
        });
      }
    }
  }

  const totalNodes = nodes.length;

  // 3. Build continuous ZigZag line points (sorted strictly by time ASC)
  // Ensure strict monotonicity of time points
  const zigzagPoints: { time: number; value: number }[] = [];
  const seenTimes = new Set<number>();

  for (let k = 0; k < totalNodes; k++) {
    if (!seenTimes.has(nodes[k].time)) {
      seenTimes.add(nodes[k].time);
      zigzagPoints.push({
        time: nodes[k].time,
        value: Number(nodes[k].price.toFixed(3))
      });
    }
  }
  zigzagPoints.sort((a, b) => a.time - b.time);

  // 4. Build Structure Markers (HH, LH, HL, LL)
  const markers: StructureMarker[] = [];
  for (let k = 0; k < totalNodes; k++) {
    const node = nodes[k];
    let displayLabel: string = node.label;
    if (node.subPivots > 0) {
      displayLabel += ` (${node.subPivots})`;
    }

    markers.push({
      time: node.time,
      position: node.isHigh ? 'aboveBar' : 'belowBar',
      color: node.isHigh ? '#0284c7' : '#0ea5e9', // Sky/DodgerBlue matching Master.mq5
      shape: node.isHigh ? 'arrowDown' : 'arrowUp',
      text: displayLabel
    });
  }
  markers.sort((a, b) => a.time - b.time);

  // 5. Evaluate Break of Structure (BOS)
  const bosLines: BOSLine[] = [];
  for (let s = 1; s < totalNodes - 1; s++) {
    const endBar = s === totalNodes - 2 ? 1 : nodes[s + 1].barIndex;
    const isBull = nodes[s + 1].isHigh;

    for (let i = nodes[s].barIndex - 1; i >= endBar; i--) {
      const broken = isBull
        ? rates[i].close > nodes[s - 1].price
        : rates[i].close < nodes[s - 1].price;

      if (broken) {
        let bosCount = 0;
        for (let f = 0; f < nodes[s + 1].subPivots; f++) {
          if (nodes[s + 1].failedBars[f] > i) bosCount++;
        }

        let bosText = 'BOS';
        if (bosCount > 0) {
          bosText += ` (${bosCount})`;
        }

        bosLines.push({
          id: `bos_${nodes[s - 1].time}_${rates[i].time}`,
          fromTime: nodes[s - 1].time,
          toTime: rates[i].time,
          price: Number(nodes[s - 1].price.toFixed(3)),
          isBull,
          text: bosText
        });
        break; // Exactly 1 BOS per leg
      }
    }
  }

  return {
    nodes: nodes.map((n) => ({
      time: n.time,
      price: n.price,
      barIndex: n.barIndex,
      isHigh: n.isHigh,
      label: n.label,
      subPivots: n.subPivots
    })),
    zigzagPoints,
    bosLines,
    markers
  };
}
