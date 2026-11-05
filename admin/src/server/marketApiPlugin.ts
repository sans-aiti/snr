import type { Plugin } from 'vite';
import type { IncomingMessage, ServerResponse } from 'node:http';

const CLICKHOUSE_HOST = process.env.CLICKHOUSE_HOST || 'clickhouse.sanjari.my.id';
const CLICKHOUSE_PORT = process.env.CLICKHOUSE_PORT || '443';
const CLICKHOUSE_USER = process.env.CLICKHOUSE_USER || 'geonera_admin';
const CLICKHOUSE_PASSWORD = process.env.CLICKHOUSE_PASSWORD || 'fbc9667ce32cc2e588a72ac93e7277fdff254da8c942c56a';
const CLICKHOUSE_DATABASE = process.env.CLICKHOUSE_DATABASE || 'geonera';

const AVAILABLE_INSTRUMENTS = [
  'XAUUSD'
];

const VALID_TIMEFRAMES = [
  'm1', 'm2', 'm3', 'm4', 'm5', 'm6', 'm10', 'm12', 'm15', 'm20', 'm30',
  'h1', 'h2', 'h3', 'h4', 'h6', 'h8', 'h12', 'd1'
];

async function queryClickHouse(sql: string): Promise<any> {
  const url = `https://${CLICKHOUSE_HOST}:${CLICKHOUSE_PORT}/?database=${CLICKHOUSE_DATABASE}`;
  const authHeader = 'Basic ' + Buffer.from(`${CLICKHOUSE_USER}:${CLICKHOUSE_PASSWORD}`).toString('base64');

  const response = await fetch(url, {
    method: 'POST',
    headers: {
      'Authorization': authHeader,
      'Content-Type': 'text/plain'
    },
    body: sql
  });

  if (!response.ok) {
    const errorText = await response.text();
    throw new Error(`ClickHouse error (${response.status}): ${errorText}`);
  }

  return response.json();
}

function sendJson(res: ServerResponse, statusCode: number, data: unknown) {
  res.statusCode = statusCode;
  res.setHeader('Content-Type', 'application/json');
  res.setHeader('Access-Control-Allow-Origin', '*');
  res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
  res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
  res.end(JSON.stringify(data));
}

export function marketDataPlugin(): Plugin {
  return {
    name: 'market-data-plugin',
    configureServer(server) {
      server.middlewares.use(async (req: IncomingMessage, res: ServerResponse, next) => {
        const reqUrl = req.url || '';
        if (!reqUrl.startsWith('/api/market/')) {
          return next();
        }

        if (req.method === 'OPTIONS') {
          res.statusCode = 204;
          res.setHeader('Access-Control-Allow-Origin', '*');
          res.setHeader('Access-Control-Allow-Methods', 'GET, POST, OPTIONS');
          res.setHeader('Access-Control-Allow-Headers', 'Content-Type');
          res.end();
          return;
        }

        const urlObj = new URL(reqUrl, 'http://localhost');
        const pathname = urlObj.pathname;

        try {
          // 1. Instruments List
          if (pathname === '/api/market/instruments') {
            return sendJson(res, 200, {
              success: true,
              instruments: AVAILABLE_INSTRUMENTS,
              timeframes: VALID_TIMEFRAMES,
              defaultInstrument: 'XAUUSD',
              defaultTimeframe: 'm15'
            });
          }

          // 2. Candles Endpoint
          if (pathname === '/api/market/candles') {
            const rawInstrument = (urlObj.searchParams.get('instrument') || 'XAUUSD').toUpperCase();
            const rawTf = (urlObj.searchParams.get('timeframe') || 'm15').toLowerCase();
            const limitParam = parseInt(urlObj.searchParams.get('limit') || '1000', 10);
            const fromParam = urlObj.searchParams.get('from');
            const toParam = urlObj.searchParams.get('to');

            const instrument = AVAILABLE_INSTRUMENTS.includes(rawInstrument) ? rawInstrument : 'XAUUSD';
            const timeframe = VALID_TIMEFRAMES.includes(rawTf) ? rawTf : 'm15';
            const limit = Math.min(Math.max(Number.isFinite(limitParam) ? limitParam : 1000, 10), 10000);

            const from = fromParam ? parseInt(fromParam, 10) : null;
            const to = toParam ? parseInt(toParam, 10) : null;

            let sql: string;
            if (from && to) {
              sql = `
                SELECT
                  toUnixTimestamp(timestamp) AS time,
                  toFloat64(open) AS open,
                  toFloat64(high) AS high,
                  toFloat64(low) AS low,
                  toFloat64(close) AS close,
                  toUInt64(total_bid_volume + total_ask_volume) AS volume,
                  toFloat64(vwap) AS vwap,
                  round(toFloat64(avg_spread), 4) AS avg_spread
                FROM geonera.candles
                WHERE instrument = '${instrument}'
                  AND timeframe = '${timeframe}'
                  AND timestamp >= toDateTime(${from})
                  AND timestamp <= toDateTime(${to})
                ORDER BY timestamp ASC
                LIMIT ${limit}
                FORMAT JSON
              `;
            } else if (to) {
              sql = `
                SELECT
                  toUnixTimestamp(timestamp) AS time,
                  toFloat64(open) AS open,
                  toFloat64(high) AS high,
                  toFloat64(low) AS low,
                  toFloat64(close) AS close,
                  toUInt64(total_bid_volume + total_ask_volume) AS volume,
                  toFloat64(vwap) AS vwap,
                  round(toFloat64(avg_spread), 4) AS avg_spread
                FROM (
                  SELECT *
                  FROM geonera.candles
                  WHERE instrument = '${instrument}'
                    AND timeframe = '${timeframe}'
                    AND timestamp <= toDateTime(${to})
                  ORDER BY timestamp DESC
                  LIMIT ${limit}
                )
                ORDER BY timestamp ASC
                FORMAT JSON
              `;
            } else {
              sql = `
                SELECT
                  toUnixTimestamp(timestamp) AS time,
                  toFloat64(open) AS open,
                  toFloat64(high) AS high,
                  toFloat64(low) AS low,
                  toFloat64(close) AS close,
                  toUInt64(total_bid_volume + total_ask_volume) AS volume,
                  toFloat64(vwap) AS vwap,
                  round(toFloat64(avg_spread), 4) AS avg_spread
                FROM (
                  SELECT *
                  FROM geonera.candles
                  WHERE instrument = '${instrument}'
                    AND timeframe = '${timeframe}'
                  ORDER BY timestamp DESC
                  LIMIT ${limit}
                )
                ORDER BY timestamp ASC
                FORMAT JSON
              `;
            }

            const startTime = performance.now();
            const chResult = await queryClickHouse(sql);
            const elapsed = Math.round(performance.now() - startTime);

            return sendJson(res, 200, {
              success: true,
              instrument,
              timeframe,
              candles: chResult.data || [],
              count: chResult.rows || 0,
              elapsedMs: elapsed
            });
          }

          // 3. Ticks Endpoint
          if (pathname === '/api/market/ticks') {
            const rawInstrument = (urlObj.searchParams.get('instrument') || 'XAUUSD').toUpperCase();
            const limitParam = parseInt(urlObj.searchParams.get('limit') || '500', 10);
            const fromParam = urlObj.searchParams.get('from');
            const toParam = urlObj.searchParams.get('to');

            const instrument = AVAILABLE_INSTRUMENTS.includes(rawInstrument) ? rawInstrument : 'XAUUSD';
            const limit = Math.min(Math.max(Number.isFinite(limitParam) ? limitParam : 500, 10), 5000);

            const from = fromParam ? parseInt(fromParam, 10) : null;
            const to = toParam ? parseInt(toParam, 10) : null;

            let filterClause = '';
            if (from && to) {
              filterClause = `AND timestamp >= toDateTime64(${from / 1000}, 6) AND timestamp <= toDateTime64(${to / 1000}, 6)`;
            } else if (to) {
              filterClause = `AND timestamp <= toDateTime64(${to / 1000}, 6)`;
            }

            const sql = `
              SELECT
                toUnixTimestamp64Milli(timestamp) AS time_ms,
                toString(timestamp) AS time_str,
                toFloat64(bid) AS bid,
                toFloat64(ask) AS ask,
                round(toFloat64(ask - bid), 4) AS spread,
                toUInt32(bid_volume) AS bid_volume,
                toUInt32(ask_volume) AS ask_volume
              FROM (
                SELECT *
                FROM geonera.ticks
                WHERE instrument = '${instrument}'
                  ${filterClause}
                ORDER BY timestamp DESC
                LIMIT ${limit}
              )
              ORDER BY timestamp ASC
              FORMAT JSON
            `;

            const startTime = performance.now();
            const chResult = await queryClickHouse(sql);
            const elapsed = Math.round(performance.now() - startTime);

            return sendJson(res, 200, {
              success: true,
              instrument,
              ticks: chResult.data || [],
              count: chResult.rows || 0,
              elapsedMs: elapsed
            });
          }

          // 4. Stats Endpoint
          if (pathname === '/api/market/stats') {
            const rawInstrument = (urlObj.searchParams.get('instrument') || 'XAUUSD').toUpperCase();
            const instrument = AVAILABLE_INSTRUMENTS.includes(rawInstrument) ? rawInstrument : 'XAUUSD';

            const sql = `
              SELECT
                'candles' AS table_type,
                min(timestamp) AS min_time,
                max(timestamp) AS max_time,
                count() AS total_count
              FROM geonera.candles
              WHERE instrument = '${instrument}'
              FORMAT JSON
            `;

            const chResult = await queryClickHouse(sql);
            return sendJson(res, 200, {
              success: true,
              stats: chResult.data?.[0] || null
            });
          }

          next();
        } catch (err: any) {
          console.error('[MarketDataPlugin Error]:', err);
          return sendJson(res, 500, {
            success: false,
            error: err?.message || 'Internal ClickHouse query failed'
          });
        }
      });
    }
  };
}
