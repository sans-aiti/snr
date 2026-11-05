//+------------------------------------------------------------------+
//|                                                      snr.mq5     |
//|                                  Copyright 2026, Geonera Engine  |
//|                        https://github.com/geonera/quantitative   |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, Geonera Quantitative Engine"
#property link        "https://github.com/geonera/quantitative"
#property version     "1.10"
#property description "Layering S/R Breakout Strategy (Buy/Sell Stop)"
#property strict

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>
#include <Trade\HistoryOrderInfo.mqh>

//+------------------------------------------------------------------+
//| Enums                                                            |
//+------------------------------------------------------------------+
enum ENUM_TRADE_DIRECTION
{
   TRADE_DIR_BOTH   = 0, // Both (Long & Short)
   TRADE_DIR_LONG   = 1, // Long Only
   TRADE_DIR_SHORT  = 2  // Short Only
};

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//| ponytail: exactly 5 essential inputs, zero parameter bloat       |
//+------------------------------------------------------------------+
input double               InpMinGapAtr   = 0.75;           // Gap ATR [0.25..2.50, step 0.25]
input double               InpBufferPct   = 0.50;           // Entry Buffer % [0.20..10.00, step 0.20]
input double               InpSlBufferPct = 50.0;           // SL Buffer % [1..100, step 1]
input ENUM_TRADE_DIRECTION InpTradeDir    = TRADE_DIR_BOTH; // Trade Direction
input double               InpLot         = 0.01;           // Lot Size [0.01..10.00, step 0.01]
input int                  InpMaxPositions= 5;              // Max Position [1..10, step 1]
input bool                 InpShowLines   = true;           // Show SNR Lines on Chart
input ulong                InpMagicNumber = 882026;         // Magic Number

//+------------------------------------------------------------------+
//| Constants & Global State                                         |
//+------------------------------------------------------------------+
#define OBJ_PREFIX            "Geonera_SNR_"
#define ATR_PERIOD            14
#define MAX_LAYERS            50
#define LOOKBACK_BARS         1000
#define SLIPPAGE_POINTS       10
#define ORDER_COMMENT         "SNR Stop"

#define COLOR_LAYER           C'217,119,6'    // #D97706 Warm Amber
#define COLOR_PRICE_LINE      C'41,182,246'   // #29B6F6 Sky Blue
#define COLOR_CEIL_BG         C'38,166,154'   // #26A69A Mint Green
#define COLOR_FLOOR_BG        C'239,83,80'    // #EF5350 Soft Red
#define COLOR_DASH_BG         C'30,34,45'     // #1E222D Dark Navy
#define COLOR_DASH_BORDER     C'60,66,80'     // Slate Gray Border
#define COLOR_PROFIT          C'8,153,129'    // #089981 Forest Green
#define COLOR_LOSS            C'242,54,69'    // #F23645 Crimson Red

struct SRLayer
{
   double   price;
   datetime origin_time;
   int      touches;
   int      sl_count;
   string   line_name;
};

struct PosTracker
{
   ulong  ticket;
   double layer_price;
};

CTrade         m_trade;
CPositionInfo  m_position;
COrderInfo     m_order;
datetime       m_last_bar_time   = 0;
datetime       m_last_order_try  = 0;
bool           m_orders_synced   = false;
int            m_prev_pos_total  = 0;
double         m_r1 = 0.0, m_r2 = 0.0, m_s1 = 0.0, m_s2 = 0.0;
double         m_channel_range   = 0.0;
double         m_buffer_val      = 0.0;
double         m_sl_buffer_val   = 0.0;
SRLayer        m_active_layers[];
PosTracker     m_pos_tracker[];

//+------------------------------------------------------------------+
//| Helper: Check if running in non-visual tester                    |
//+------------------------------------------------------------------+
bool IsSilentTester()
{
   return (MQLInfoInteger(MQL_TESTER) && !MQLInfoInteger(MQL_VISUAL_MODE));
}

//+------------------------------------------------------------------+
//| Helper: Auto-detect pip size                                     |
//+------------------------------------------------------------------+
double GetPipSize()
{
   string sym = _Symbol;
   StringToUpper(sym);
   if(StringFind(sym, "XAU") >= 0 || StringFind(sym, "GOLD") >= 0) return 0.10;
   if(StringFind(sym, "JPY") >= 0) return 0.01;
   return (_Digits == 5 || _Digits == 3) ? 10.0 * _Point : _Point;
}

//+------------------------------------------------------------------+
//| Helper: Synchronous True Range / ATR from rates                  |
//+------------------------------------------------------------------+
double CalculateATR(const MqlRates &rates[], int current_idx, int period = 14)
{
   if(current_idx < 1) return (rates[0].high - rates[0].low);
   int start = MathMax(1, current_idx - period + 1);
   double sum_tr = 0.0;
   int count = 0;
   for(int i = start; i <= current_idx; i++)
   {
      double tr = MathMax(rates[i].high - rates[i].low,
                  MathMax(MathAbs(rates[i].high - rates[i - 1].close),
                          MathAbs(rates[i].low  - rates[i - 1].close)));
      sum_tr += tr;
      count++;
   }
   return (count > 0) ? (sum_tr / count) : (rates[current_idx].high - rates[current_idx].low);
}

//+------------------------------------------------------------------+
//| Helper: Normalize lot size to broker specifications              |
//+------------------------------------------------------------------+
double GetNormalizedLot()
{
   double lot_min  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double lot_max  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lot_step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   double lot = MathFloor(InpLot / lot_step) * lot_step;
   if(lot < lot_min) lot = lot_min;
   if(lot > lot_max) lot = lot_max;
   return NormalizeDouble(lot, 2);
}

//+------------------------------------------------------------------+
//| Prune layer furthest from current price                          |
//+------------------------------------------------------------------+
void PruneFurthestLayer(double current_price)
{
   int count = ArraySize(m_active_layers);
   if(count <= MAX_LAYERS) return;

   int furthest_idx = 0;
   double max_dist = MathAbs(m_active_layers[0].price - current_price);

   for(int j = 1; j < count; j++)
   {
      double d = MathAbs(m_active_layers[j].price - current_price);
      if(d > max_dist)
      {
         max_dist = d;
         furthest_idx = j;
      }
   }

   if(!IsSilentTester())
      ObjectDelete(0, m_active_layers[furthest_idx].line_name);

   for(int k = furthest_idx; k < count - 1; k++)
      m_active_layers[k] = m_active_layers[k + 1];

   ArrayResize(m_active_layers, count - 1);
}

//+------------------------------------------------------------------+
//| Process candidate pivot and cluster into layers                  |
//| Returns true if a brand new layer was formed                     |
//+------------------------------------------------------------------+
bool ProcessCandidate(double cand_price, datetime cand_time, double min_gap, double current_price)
{
   int count = ArraySize(m_active_layers);
   int match_idx = -1;

   for(int i = 0; i < count; i++)
   {
      if(MathAbs(m_active_layers[i].price - cand_price) <= min_gap)
      {
         match_idx = i;
         break;
      }
   }

   if(match_idx >= 0)
   {
      m_active_layers[match_idx].touches++;
      if(!IsSilentTester() && InpShowLines)
      {
         ObjectSetString(0, m_active_layers[match_idx].line_name, OBJPROP_TOOLTIP,
            StringFormat("S/R Layer: %.*f | Touches: %d | SL: %d", _Digits, m_active_layers[match_idx].price, m_active_layers[match_idx].touches, m_active_layers[match_idx].sl_count));
      }
      return false;
   }
   else
   {
      SRLayer new_layer;
      new_layer.price       = NormalizeDouble(cand_price, _Digits);
      new_layer.origin_time = cand_time;
      new_layer.touches     = 1;
      new_layer.sl_count    = 0;
      new_layer.line_name   = StringFormat("%sSR_%I64d_%d", OBJ_PREFIX, (long)cand_time, (int)(cand_price / _Point));

      int new_size = count + 1;
      ArrayResize(m_active_layers, new_size);
      m_active_layers[count] = new_layer;

      if(!IsSilentTester() && InpShowLines)
      {
         ObjectCreate(0, new_layer.line_name, OBJ_HLINE, 0, 0, new_layer.price);
         ObjectSetInteger(0, new_layer.line_name, OBJPROP_COLOR, COLOR_LAYER);
         ObjectSetInteger(0, new_layer.line_name, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, new_layer.line_name, OBJPROP_STYLE, STYLE_SOLID);
         ObjectSetInteger(0, new_layer.line_name, OBJPROP_BACK, true);
         ObjectSetInteger(0, new_layer.line_name, OBJPROP_SELECTABLE, false);
         ObjectSetString(0, new_layer.line_name, OBJPROP_TOOLTIP,
            StringFormat("S/R Layer: %.*f | Touches: 1 | SL: 0", _Digits, new_layer.price));
      }

      if(new_size > MAX_LAYERS)
         PruneFurthestLayer(current_price);

      return true;
   }
}

//+------------------------------------------------------------------+
//| Build initial S/R layers from history                            |
//+------------------------------------------------------------------+
void BuildHistoricalLayers()
{
   if(!IsSilentTester())
      ObjectsDeleteAll(0, OBJ_PREFIX);

   ArrayResize(m_active_layers, 0);

   int total_bars = iBars(_Symbol, _Period);
   if(total_bars < 10) return;

   int bars_to_copy = MathMin(total_bars, LOOKBACK_BARS);
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(_Symbol, _Period, 0, bars_to_copy, rates);
   if(copied < 10) return;

   for(int k = 6; k < copied - 1; k++)
   {
      double atr_val = CalculateATR(rates, k, ATR_PERIOD);
      if(atr_val <= 0.0) atr_val = 10.0 * _Point;
      double min_gap = atr_val * InpMinGapAtr;
      double close_price = rates[k].close;

      // Pivot High / Low (3, 3) at c = k - 3
      int c3 = k - 3;
      bool is_ph3 = (rates[c3].high >= rates[c3 - 1].high && rates[c3].high >= rates[c3 - 2].high && rates[c3].high >= rates[c3 - 3].high &&
                     rates[c3].high >  rates[c3 + 1].high && rates[c3].high >  rates[c3 + 2].high && rates[c3].high >  rates[c3 + 3].high);
      bool is_pl3 = (rates[c3].low  <= rates[c3 - 1].low  && rates[c3].low  <= rates[c3 - 2].low  && rates[c3].low  <= rates[c3 - 3].low &&
                     rates[c3].low  <  rates[c3 + 1].low  && rates[c3].low  <  rates[c3 + 2].low  && rates[c3].low  <  rates[c3 + 3].low);

      if(is_ph3) ProcessCandidate(rates[c3].high, rates[c3].time, min_gap, close_price);
      if(is_pl3) ProcessCandidate(rates[c3].low,  rates[c3].time, min_gap, close_price);

      // Pivot High / Low (2, 2) fallback at c = k - 2
      int c2 = k - 2;
      bool is_ph2 = (rates[c2].high >= rates[c2 - 1].high && rates[c2].high >= rates[c2 - 2].high &&
                     rates[c2].high >  rates[c2 + 1].high && rates[c2].high >  rates[c2 + 2].high);
      bool is_pl2 = (rates[c2].low  <= rates[c2 - 1].low  && rates[c2].low  <= rates[c2 - 2].low  &&
                     rates[c2].low  <  rates[c2 + 1].low  && rates[c2].low  <  rates[c2 + 2].low);

      if(is_ph2 && !is_ph3) ProcessCandidate(rates[c2].high, rates[c2].time, min_gap, close_price);
      if(is_pl2 && !is_pl3) ProcessCandidate(rates[c2].low,  rates[c2].time, min_gap, close_price);
   }
}

//+------------------------------------------------------------------+
//| Update S/R on confirmed new bar                                  |
//| Returns true if any new SNR line was formed                      |
//+------------------------------------------------------------------+
bool UpdateOnNewBar()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(_Symbol, _Period, 0, 15, rates);
   if(copied < 10) return false;

   int last_confirmed = copied - 2;
   double atr_val = CalculateATR(rates, last_confirmed, ATR_PERIOD);
   if(atr_val <= 0.0) atr_val = 10.0 * _Point;
   double min_gap = atr_val * InpMinGapAtr;
   double close_price = rates[last_confirmed].close;

   bool new_line_appeared = false;

   int c3 = last_confirmed - 3;
   if(c3 >= 3)
   {
      bool is_ph3 = (rates[c3].high >= rates[c3 - 1].high && rates[c3].high >= rates[c3 - 2].high && rates[c3].high >= rates[c3 - 3].high &&
                     rates[c3].high >  rates[c3 + 1].high && rates[c3].high >  rates[c3 + 2].high && rates[c3].high >  rates[c3 + 3].high);
      bool is_pl3 = (rates[c3].low  <= rates[c3 - 1].low  && rates[c3].low  <= rates[c3 - 2].low  && rates[c3].low  <= rates[c3 - 3].low &&
                     rates[c3].low  <  rates[c3 + 1].low  && rates[c3].low  <  rates[c3 + 2].low  && rates[c3].low  <  rates[c3 + 3].low);

      if(is_ph3) if(ProcessCandidate(rates[c3].high, rates[c3].time, min_gap, close_price)) new_line_appeared = true;
      if(is_pl3) if(ProcessCandidate(rates[c3].low,  rates[c3].time, min_gap, close_price)) new_line_appeared = true;

      int c2 = last_confirmed - 2;
      bool is_ph2 = (rates[c2].high >= rates[c2 - 1].high && rates[c2].high >= rates[c2 - 2].high &&
                     rates[c2].high >  rates[c2 + 1].high && rates[c2].high >  rates[c2 + 2].high);
      bool is_pl2 = (rates[c2].low  <= rates[c2 - 1].low  && rates[c2].low  <= rates[c2 - 2].low  &&
                     rates[c2].low  <  rates[c2 + 1].low  && rates[c2].low  <  rates[c2 + 2].low);

      if(is_ph2 && !is_ph3) if(ProcessCandidate(rates[c2].high, rates[c2].time, min_gap, close_price)) new_line_appeared = true;
      if(is_pl2 && !is_pl3) if(ProcessCandidate(rates[c2].low,  rates[c2].time, min_gap, close_price)) new_line_appeared = true;
   }

   return new_line_appeared;
}

//+------------------------------------------------------------------+
//| Find R1, R2, S1, S2 relative to current price                    |
//| ATH/ATL projection: uses gap of last known S/R layers            |
//+------------------------------------------------------------------+
void FindSRLevels(double current_price, double current_atr, double &r1, double &r2, double &s1, double &s2)
{
   r1 = r2 = s1 = s2 = 0.0;
   int count = ArraySize(m_active_layers);

   double gap_fallback = (current_atr > 0.0) ? (current_atr * 3.0) : (100.0 * _Point);

   if(count == 0)
   {
      r1 = NormalizeDouble(current_price + gap_fallback, _Digits);
      r2 = NormalizeDouble(r1 + gap_fallback, _Digits);
      s1 = NormalizeDouble(current_price - gap_fallback, _Digits);
      s2 = NormalizeDouble(s1 - gap_fallback, _Digits);
      return;
   }

   double sorted[];
   ArrayResize(sorted, count);
   for(int i = 0; i < count; i++) sorted[i] = m_active_layers[i].price;
   ArraySort(sorted);

   // 1. Find historical levels relative to current price
   for(int i = 0; i < count; i++)
   {
      if(sorted[i] > current_price)
      {
         if(r1 == 0.0) r1 = sorted[i];
         else if(r2 == 0.0) { r2 = sorted[i]; break; }
      }
   }

   for(int i = count - 1; i >= 0; i--)
   {
      if(sorted[i] < current_price)
      {
         if(s1 == 0.0) s1 = sorted[i];
         else if(s2 == 0.0) { s2 = sorted[i]; break; }
      }
   }

   // 2. Measure last known SNR layer gaps
   double top_gap = (count >= 2) ? (sorted[count - 1] - sorted[count - 2]) : gap_fallback;
   if(top_gap <= 0.0) top_gap = gap_fallback;

   double bot_gap = (count >= 2) ? (sorted[1] - sorted[0]) : gap_fallback;
   if(bot_gap <= 0.0) bot_gap = gap_fallback;

   // 3. ATH Handling: project R1, R2 upwards using last known SNR layer gap
   if(r1 == 0.0)
   {
      if(s1 == 0.0) s1 = current_price - top_gap;
      if(s2 == 0.0) s2 = s1 - top_gap;

      double proj_s = s1;
      double proj_r = s1 + top_gap;
      while(proj_r <= current_price)
      {
         s2 = proj_s;
         proj_s = proj_r;
         proj_r += top_gap;
      }
      s1 = proj_s;
      r1 = proj_r;
      r2 = r1 + top_gap;
   }
   else if(r2 == 0.0)
   {
      r2 = r1 + (s1 > 0.0 ? (r1 - s1) : top_gap);
   }

   // 4. ATL Handling: project S1, S2 downwards using last known SNR layer gap
   if(s1 == 0.0)
   {
      if(r1 == 0.0) r1 = current_price + bot_gap;
      if(r2 == 0.0) r2 = r1 + bot_gap;

      double proj_r = r1;
      double proj_s = r1 - bot_gap;
      while(proj_s >= current_price)
      {
         r2 = proj_r;
         proj_r = proj_s;
         proj_s -= bot_gap;
      }
      r1 = proj_r;
      s1 = proj_s;
      s2 = s1 - bot_gap;
   }
   else if(s2 == 0.0)
   {
      s2 = s1 - (r1 > 0.0 ? (r1 - s1) : bot_gap);
   }

   r1 = NormalizeDouble(r1, _Digits);
   r2 = NormalizeDouble(r2, _Digits);
   s1 = NormalizeDouble(s1, _Digits);
   s2 = NormalizeDouble(s2, _Digits);
}

//+------------------------------------------------------------------+
//| Dashboard UI Helpers                                             |
//+------------------------------------------------------------------+
void SetRectLabel(string name, int x, int y, int w, int h, color bg, color border)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_LOWER);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
}

void SetLabel(string name, int x, int y, string text, color clr, ENUM_ANCHOR_POINT anchor = ANCHOR_LEFT_UPPER, int size = 8, bool bold = false)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_LOWER);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
   }
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, bold ? "Segoe UI Bold" : "Segoe UI");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, size);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
}

//+------------------------------------------------------------------+
//| Update Dashboard Panel (Bottom-Left Corner)                      |
//+------------------------------------------------------------------+
void UpdateDashboard(double r1, double r2, double s1, double s2, double channel_range, double buffer_val)
{
   if(IsSilentTester()) return;

   double close_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(close_price <= 0.0) close_price = iClose(_Symbol, _Period, 0);
   double pip_size = GetPipSize();

   int dash_w = 340, dash_h = 168;
   int x = 20, y = 20;
   SetRectLabel(OBJ_PREFIX + "DASH_BG", x, y, dash_w, dash_h, COLOR_DASH_BG, COLOR_DASH_BORDER);

   int xl = x + 14;
   int xr = x + dash_w - 14;
   int y_top = y + dash_h;

   // Row 0
   SetLabel(OBJ_PREFIX + "DASH_L0", xl, y_top - 15, "Layering S/R Strategy", clrWhite, ANCHOR_LEFT_UPPER, 9, true);
   SetLabel(OBJ_PREFIX + "DASH_R0", xr, y_top - 15, StringFormat("%d Layers", ArraySize(m_active_layers)), COLOR_LAYER, ANCHOR_RIGHT_UPPER, 9, true);

   // Row 1: R1
   string ceil_desc = (r1 > 0.0) ? StringFormat("%.*f (+%.1f p)%s", _Digits, r1, (r1 - close_price)/pip_size, (r2 > 0.0 ? StringFormat(" [Next:%.*f]", _Digits, r2) : "")) : "N/A";
   SetLabel(OBJ_PREFIX + "DASH_L1", xl, y_top - 40, "Ceiling R1 (Buy Stop)", clrLightGray, ANCHOR_LEFT_UPPER);
   SetLabel(OBJ_PREFIX + "DASH_R1", xr, y_top - 40, ceil_desc, COLOR_CEIL_BG, ANCHOR_RIGHT_UPPER, 8, true);

   // Row 2: Price
   SetLabel(OBJ_PREFIX + "DASH_L2", xl, y_top - 65, "Current Price", clrLightGray, ANCHOR_LEFT_UPPER);
   SetLabel(OBJ_PREFIX + "DASH_R2", xr, y_top - 65, StringFormat("%.*f", _Digits, close_price), COLOR_PRICE_LINE, ANCHOR_RIGHT_UPPER, 9, true);

   // Row 3: S1
   string flr_desc = (s1 > 0.0) ? StringFormat("%.*f (-%.1f p)%s", _Digits, s1, (close_price - s1)/pip_size, (s2 > 0.0 ? StringFormat(" [Next:%.*f]", _Digits, s2) : "")) : "N/A";
   SetLabel(OBJ_PREFIX + "DASH_L3", xl, y_top - 90, "Floor S1 (Sell Stop)", clrLightGray, ANCHOR_LEFT_UPPER);
   SetLabel(OBJ_PREFIX + "DASH_R3", xr, y_top - 90, flr_desc, COLOR_FLOOR_BG, ANCHOR_RIGHT_UPPER, 8, true);

   // Row 4: Channel
   string range_text = StringFormat("%.1f p (Buf %.1f%%: %.1f p)", channel_range/pip_size, InpBufferPct, buffer_val/pip_size);
   SetLabel(OBJ_PREFIX + "DASH_L4", xl, y_top - 115, "Channel Range", clrLightGray, ANCHOR_LEFT_UPPER);
   SetLabel(OBJ_PREFIX + "DASH_R4", xr, y_top - 115, range_text, clrGold, ANCHOR_RIGHT_UPPER);

   // Row 5: Position / Orders Actual Status
   string pos_text = "NO ACTIVE ORDERS";
   color  pos_clr  = clrGray;

   int buy_count = 0, sell_count = 0;
   double total_pnl = 0.0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(m_position.SelectByIndex(i) && m_position.Symbol() == _Symbol && m_position.Magic() == InpMagicNumber)
      {
         double pnl = (m_position.PositionType() == POSITION_TYPE_BUY) ? (close_price - m_position.PriceOpen()) : (m_position.PriceOpen() - close_price);
         total_pnl += pnl / pip_size;
         if(m_position.PositionType() == POSITION_TYPE_BUY) buy_count++;
         else sell_count++;
      }
   }

   if(buy_count > 0 || sell_count > 0)
   {
      string dir_str = (buy_count > 0 ? "LONG" : "SHORT");
      int cnt = (buy_count > 0 ? buy_count : sell_count);
      pos_text = StringFormat("%s [%d/%d Pos] (%s%.1f p)", dir_str, cnt, InpMaxPositions, (total_pnl >= 0.0 ? "+" : ""), total_pnl);
      pos_clr = (total_pnl >= 0.0) ? COLOR_PROFIT : COLOR_LOSS;
   }
   else
   {
      bool has_buy = false, has_sell = false;
      for(int i = OrdersTotal() - 1; i >= 0; i--)
      {
         if(m_order.SelectByIndex(i) && m_order.Symbol() == _Symbol && m_order.Magic() == InpMagicNumber)
         {
            if(m_order.OrderType() == ORDER_TYPE_BUY_STOP) has_buy = true;
            else if(m_order.OrderType() == ORDER_TYPE_SELL_STOP) has_sell = true;
         }
      }

      if(has_buy && has_sell)      { pos_text = "BUY & SELL STOP ACTIVE"; pos_clr = clrDarkOrange; }
      else if(has_buy)             { pos_text = "BUY STOP ACTIVE";        pos_clr = COLOR_CEIL_BG; }
      else if(has_sell)            { pos_text = "SELL STOP ACTIVE";       pos_clr = COLOR_FLOOR_BG; }
      else                         { pos_text = "NO PENDING ORDERS";      pos_clr = clrSlateGray; }
   }

   SetLabel(OBJ_PREFIX + "DASH_L5", xl, y_top - 140, "Order / Position", clrLightGray, ANCHOR_LEFT_UPPER);
   SetLabel(OBJ_PREFIX + "DASH_R5", xr, y_top - 140, pos_text, pos_clr, ANCHOR_RIGHT_UPPER, 8, true);
}

//+------------------------------------------------------------------+
//| Manage Current Price Line                                        |
//+------------------------------------------------------------------+
void UpdateCurrentPriceLine()
{
   if(IsSilentTester()) return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid <= 0.0) bid = iClose(_Symbol, _Period, 0);

   string line_name = OBJ_PREFIX + "CUR_LINE";
   if(ObjectFind(0, line_name) < 0)
   {
      ObjectCreate(0, line_name, OBJ_HLINE, 0, 0, bid);
      ObjectSetInteger(0, line_name, OBJPROP_COLOR, COLOR_PRICE_LINE);
      ObjectSetInteger(0, line_name, OBJPROP_STYLE, STYLE_DASH);
      ObjectSetInteger(0, line_name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, line_name, OBJPROP_BACK, true);
   }
   else ObjectSetDouble(0, line_name, OBJPROP_PRICE, bid);
}

//+------------------------------------------------------------------+
//| Trailing Stop & Basket TP across all positions                   |
//| ponytail: all orders/positions target max SNR range from start   |
//+------------------------------------------------------------------+
void TrailSL(double s1, double s2, double r1, double r2, double channel_range, double buffer_val, double sl_buffer)
{
   double min_dist = MathMax((double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point,
                             (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point);
   if(min_dist <= 0.0) min_dist = 10.0 * _Point;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   int buy_cnt = 0, sell_cnt = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(m_position.SelectByIndex(i) && m_position.Symbol() == _Symbol && m_position.Magic() == InpMagicNumber)
      {
         if(m_position.PositionType() == POSITION_TYPE_BUY) buy_cnt++;
         else if(m_position.PositionType() == POSITION_TYPE_SELL) sell_cnt++;
      }
   }

   int buy_rem  = MathMax(0, InpMaxPositions - buy_cnt);
   int sell_rem = MathMax(0, InpMaxPositions - sell_cnt);
   double buy_tp  = (r1 > 0.0 && channel_range > 0.0) ? NormalizeDouble(r1 + (buy_rem * channel_range) - buffer_val, _Digits) : 0.0;
   double sell_tp = (s1 > 0.0 && channel_range > 0.0) ? NormalizeDouble(s1 - (sell_rem * channel_range) + buffer_val, _Digits) : 0.0;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(m_position.SelectByIndex(i) && m_position.Symbol() == _Symbol && m_position.Magic() == InpMagicNumber)
      {
         double cur_sl = m_position.StopLoss();
         double cur_tp = m_position.TakeProfit();
         double new_sl = cur_sl;
         double new_tp = cur_tp;

         if(m_position.PositionType() == POSITION_TYPE_BUY)
         {
            if(s2 > 0.0)
            {
               double target_sl = NormalizeDouble(s2 + sl_buffer, _Digits);
               if(target_sl > cur_sl + _Point && target_sl < (bid - min_dist))
                  new_sl = target_sl;
            }
            if(buy_tp > 0.0 && buy_tp > (ask + min_dist) && MathAbs(cur_tp - buy_tp) > _Point)
               new_tp = buy_tp;
         }
         else if(m_position.PositionType() == POSITION_TYPE_SELL)
         {
            if(r2 > 0.0)
            {
               double target_sl = NormalizeDouble(r2 - sl_buffer, _Digits);
               if((cur_sl <= 0.0 || target_sl < cur_sl - _Point) && target_sl > (ask + min_dist))
                  new_sl = target_sl;
            }
            if(sell_tp > 0.0 && sell_tp < (bid - min_dist) && MathAbs(cur_tp - sell_tp) > _Point)
               new_tp = sell_tp;
         }

         if(new_sl != cur_sl || new_tp != cur_tp)
            m_trade.PositionModify(m_position.Ticket(), new_sl, new_tp);
      }
   }
}

//+------------------------------------------------------------------+
//| Cancel all pending orders for this EA                            |
//+------------------------------------------------------------------+
void CancelAllPendingOrders()
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(m_order.SelectByIndex(i) && m_order.Symbol() == _Symbol && m_order.Magic() == InpMagicNumber)
         m_trade.OrderDelete(m_order.Ticket());
   }
}

//+------------------------------------------------------------------+
//| Manage Bracket & Pyramiding Orders (Always Paired, Max 7 Pos)    |
//+------------------------------------------------------------------+
bool ManageOrders(double r1, double r2, double s1, double s2, double channel_range, double buffer_val)
{
   int buy_pos_count = 0, sell_pos_count = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if(m_position.SelectByIndex(i) && m_position.Symbol() == _Symbol && m_position.Magic() == InpMagicNumber)
      {
         if(m_position.PositionType() == POSITION_TYPE_BUY) buy_pos_count++;
         else if(m_position.PositionType() == POSITION_TYPE_SELL) sell_pos_count++;
      }
   }
   int total_pos = buy_pos_count + sell_pos_count;

   // 1. Broker stops verification
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(ask <= 0.0 || bid <= 0.0) return false;

   double min_dist = MathMax((double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point,
                             (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point);
   if(min_dist <= 0.0) min_dist = 10.0 * _Point;

   ulong buy_ticket = 0, sell_ticket = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if(m_order.SelectByIndex(i) && m_order.Symbol() == _Symbol && m_order.Magic() == InpMagicNumber)
      {
         if(m_order.OrderType() == ORDER_TYPE_BUY_STOP) buy_ticket = m_order.Ticket();
         else if(m_order.OrderType() == ORDER_TYPE_SELL_STOP) sell_ticket = m_order.Ticket();
      }
   }

   double lot = GetNormalizedLot();
   bool buy_ok = (buy_ticket > 0);
   bool sell_ok = (sell_ticket > 0);

   // 2. BUY STOP: Always active as a pair with Sell Stop
   bool allow_buy = (InpTradeDir == TRADE_DIR_BOTH || InpTradeDir == TRADE_DIR_LONG) &&
                    (total_pos < InpMaxPositions) && (r1 > 0.0);

   if(allow_buy)
   {
      double buy_p  = NormalizeDouble(r1 + buffer_val, _Digits);
      double buy_sl = NormalizeDouble(r1 - MathMax(buffer_val, _Point), _Digits);
      // ponytail: set TP targeting max SNR range from order 1
      int buy_rem   = MathMax(0, InpMaxPositions - (buy_pos_count + 1));
      double buy_tp = (r2 > 0.0 && channel_range > 0.0) ? NormalizeDouble(r2 + (buy_rem * channel_range) - buffer_val, _Digits) : 0.0;

      if(buy_sl > buy_p - min_dist) buy_sl = NormalizeDouble(buy_p - min_dist, _Digits);

      if(buy_p >= (ask + min_dist))
      {
         if(buy_ticket > 0)
         {
            if(m_order.Select(buy_ticket) && (MathAbs(m_order.PriceOpen() - buy_p) > 10 * _Point ||
               MathAbs(m_order.StopLoss() - buy_sl) > 10 * _Point || MathAbs(m_order.TakeProfit() - buy_tp) > 10 * _Point))
            {
               // Cancel old pending order and place new one with new SNR
               m_trade.OrderDelete(buy_ticket);
               buy_ok = m_trade.BuyStop(lot, buy_p, _Symbol, buy_sl, buy_tp, ORDER_TIME_GTC, 0, ORDER_COMMENT);
            }
         }
         else
         {
            buy_ok = m_trade.BuyStop(lot, buy_p, _Symbol, buy_sl, buy_tp, ORDER_TIME_GTC, 0, ORDER_COMMENT);
         }
      }
      else if(buy_ticket > 0 && buy_p < ask) m_trade.OrderDelete(buy_ticket);
   }
   else if(buy_ticket > 0) m_trade.OrderDelete(buy_ticket);

   // 3. SELL STOP: Always active as a pair with Buy Stop
   bool allow_sell = (InpTradeDir == TRADE_DIR_BOTH || InpTradeDir == TRADE_DIR_SHORT) &&
                     (total_pos < InpMaxPositions) && (s1 > 0.0);

   if(allow_sell)
   {
      double sell_p  = NormalizeDouble(s1 - buffer_val, _Digits);
      double sell_sl = NormalizeDouble(s1 + MathMax(buffer_val, _Point), _Digits);
      // ponytail: set TP targeting max SNR range from order 1
      int sell_rem   = MathMax(0, InpMaxPositions - (sell_pos_count + 1));
      double sell_tp = (s2 > 0.0 && channel_range > 0.0) ? NormalizeDouble(s2 - (sell_rem * channel_range) + buffer_val, _Digits) : 0.0;

      if(sell_sl < sell_p + min_dist) sell_sl = NormalizeDouble(sell_p + min_dist, _Digits);

      if(sell_p <= (bid - min_dist))
      {
         if(sell_ticket > 0)
         {
            if(m_order.Select(sell_ticket) && (MathAbs(m_order.PriceOpen() - sell_p) > 10 * _Point ||
               MathAbs(m_order.StopLoss() - sell_sl) > 10 * _Point || MathAbs(m_order.TakeProfit() - sell_tp) > 10 * _Point))
            {
               // Cancel old pending order and place new one with new SNR
               m_trade.OrderDelete(sell_ticket);
               sell_ok = m_trade.SellStop(lot, sell_p, _Symbol, sell_sl, sell_tp, ORDER_TIME_GTC, 0, ORDER_COMMENT);
            }
         }
         else
         {
            sell_ok = m_trade.SellStop(lot, sell_p, _Symbol, sell_sl, sell_tp, ORDER_TIME_GTC, 0, ORDER_COMMENT);
         }
      }
      else if(sell_ticket > 0 && sell_p > bid) m_trade.OrderDelete(sell_ticket);
   }
   else if(sell_ticket > 0) m_trade.OrderDelete(sell_ticket);

   return (allow_buy ? buy_ok : true) && (allow_sell ? sell_ok : true);
}

//+------------------------------------------------------------------+
//| Check new bar formation                                          |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime t = iTime(_Symbol, _Period, 0);
   if(t != m_last_bar_time) { m_last_bar_time = t; return true; }
   return false;
}

//+------------------------------------------------------------------+
//| Recalculate levels for current state                             |
//+------------------------------------------------------------------+
void RefreshLevels()
{
   double close_price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(close_price <= 0.0) close_price = iClose(_Symbol, _Period, 0);

   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int c = CopyRates(_Symbol, _Period, 0, 20, rates);
   double current_atr = (c >= 15) ? CalculateATR(rates, c - 1, ATR_PERIOD) : (10.0 * _Point);

   FindSRLevels(close_price, current_atr, m_r1, m_r2, m_s1, m_s2);

   m_channel_range = (m_r1 > 0.0 && m_s1 > 0.0) ? (m_r1 - m_s1) : (current_atr * 3.0);
   m_buffer_val    = m_channel_range * (InpBufferPct / 100.0);
   m_sl_buffer_val = m_channel_range * (InpSlBufferPct / 100.0);
}

//+------------------------------------------------------------------+
//| Render all UI layers & dashboard                                 |
//+------------------------------------------------------------------+
void RenderAll()
{
   if(IsSilentTester()) return;

   RefreshLevels();
   UpdateCurrentPriceLine();
   UpdateDashboard(m_r1, m_r2, m_s1, m_s2, m_channel_range, m_buffer_val);
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   // Parameter validation guard
   if(InpMinGapAtr <= 0.0 || InpBufferPct < 0.0 || InpBufferPct > 50.0 || InpSlBufferPct < 0.0 || InpSlBufferPct > 100.0 || InpMaxPositions < 1 || InpLot <= 0.0)
   {
      PrintFormat("❌ [SNR] Invalid inputs: MinGapAtr=%.2f (>0), BufferPct=%.2f (0-50%%), SlBufferPct=%.2f (0-100%%), MaxPos=%d (>=1), Lot=%.2f (>0)",
                  InpMinGapAtr, InpBufferPct, InpSlBufferPct, InpMaxPositions, InpLot);
      return(INIT_PARAMETERS_INCORRECT);
   }

   m_trade.SetExpertMagicNumber(InpMagicNumber);
   m_trade.SetDeviationInPoints(SLIPPAGE_POINTS);

   uint filling = (uint)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);
   m_trade.SetTypeFilling(((filling & SYMBOL_FILLING_FOK) != 0) ? ORDER_FILLING_FOK :
                          ((filling & SYMBOL_FILLING_IOC) != 0) ? ORDER_FILLING_IOC : ORDER_FILLING_RETURN);

   m_last_bar_time  = 0;
   m_last_order_try = 0;

   // 1. Build historical layers synchronously
   BuildHistoricalLayers();

   // 2. Initial calculation & rendering
   RenderAll();

   // 3. Set timer for live GUI update
   if(!MQLInfoInteger(MQL_TESTER))
      EventSetTimer(1);

   PrintFormat("🚀 Layering S/R Strategy initialized on %s [%s]. Found %d active layers.",
               _Symbol, EnumToString(_Period), ArraySize(m_active_layers));

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if(!MQLInfoInteger(MQL_TESTER))
      EventKillTimer();

   if(!IsSilentTester())
   {
      ObjectsDeleteAll(0, OBJ_PREFIX);
      ChartRedraw(0);
   }
}

//+------------------------------------------------------------------+
//| Expert timer function (active on live chart)                     |
//+------------------------------------------------------------------+
void OnTimer()
{
   RenderAll();
}

//+------------------------------------------------------------------+
//| Find closest layer in m_active_layers                            |
//+------------------------------------------------------------------+
int FindClosestLayer(double ref_price)
{
   int count = ArraySize(m_active_layers);
   if(count == 0) return -1;
   int best_idx = 0;
   double min_dist = MathAbs(m_active_layers[0].price - ref_price);
   for(int i = 1; i < count; i++)
   {
      double d = MathAbs(m_active_layers[i].price - ref_price);
      if(d < min_dist)
      {
         min_dist = d;
         best_idx = i;
      }
   }
   return best_idx;
}

//+------------------------------------------------------------------+
//| Track open positions & prune layers with >= 3 SLs                |
//+------------------------------------------------------------------+
void CheckPositionLossAndPrune()
{
   int tracked_count = ArraySize(m_pos_tracker);
   for(int i = tracked_count - 1; i >= 0; i--)
   {
      ulong t = m_pos_tracker[i].ticket;
      bool still_open = false;
      for(int p = PositionsTotal() - 1; p >= 0; p--)
      {
         if(m_position.SelectByIndex(p) && m_position.Ticket() == t)
         {
            still_open = true;
            break;
         }
      }

      if(!still_open)
      {
         double layer_p = m_pos_tracker[i].layer_price;
         if(HistorySelectByPosition(t))
         {
            double pos_profit = 0.0;
            int deals = HistoryDealsTotal();
            for(int d = 0; d < deals; d++)
            {
               ulong deal_ticket = HistoryDealGetTicket(d);
               if(deal_ticket > 0 && HistoryDealGetInteger(deal_ticket, DEAL_ENTRY) == DEAL_ENTRY_OUT)
                  pos_profit += HistoryDealGetDouble(deal_ticket, DEAL_PROFIT);
            }

            if(pos_profit < 0.0)
            {
               int layer_idx = FindClosestLayer(layer_p);
               if(layer_idx >= 0 && MathAbs(m_active_layers[layer_idx].price - layer_p) <= (m_channel_range * 0.75))
               {
                  m_active_layers[layer_idx].sl_count++;
                  if(!IsSilentTester() && InpShowLines)
                  {
                     ObjectSetString(0, m_active_layers[layer_idx].line_name, OBJPROP_TOOLTIP,
                        StringFormat("S/R Layer: %.*f | Touches: %d | SL: %d", _Digits, m_active_layers[layer_idx].price, m_active_layers[layer_idx].touches, m_active_layers[layer_idx].sl_count));
                  }

                  // Prune layer if it generated >= 3 SLs
                  if(m_active_layers[layer_idx].sl_count >= 3)
                  {
                     PrintFormat("⚠️ SNR Layer %.*f pruned after 3x SL.", _Digits, m_active_layers[layer_idx].price);
                     if(!IsSilentTester())
                        ObjectDelete(0, m_active_layers[layer_idx].line_name);

                     int total_l = ArraySize(m_active_layers);
                     for(int k = layer_idx; k < total_l - 1; k++)
                        m_active_layers[k] = m_active_layers[k + 1];
                     ArrayResize(m_active_layers, total_l - 1);

                     CancelAllPendingOrders();
                     RefreshLevels();
                     m_orders_synced = ManageOrders(m_r1, m_r2, m_s1, m_s2, m_channel_range, m_buffer_val);
                     RenderAll();
                  }
               }
            }
         }

         int cur_size = ArraySize(m_pos_tracker);
         for(int k = i; k < cur_size - 1; k++)
            m_pos_tracker[k] = m_pos_tracker[k + 1];
         ArrayResize(m_pos_tracker, cur_size - 1);
      }
   }

   // Track newly opened positions
   for(int p = PositionsTotal() - 1; p >= 0; p--)
   {
      if(m_position.SelectByIndex(p) && m_position.Symbol() == _Symbol && m_position.Magic() == InpMagicNumber)
      {
         ulong t = m_position.Ticket();
         bool already_tracked = false;
         for(int j = 0; j < ArraySize(m_pos_tracker); j++)
         {
            if(m_pos_tracker[j].ticket == t) { already_tracked = true; break; }
         }

         if(!already_tracked)
         {
            double ref_p = (m_position.PositionType() == POSITION_TYPE_BUY) ?
                           (m_position.PriceOpen() - m_buffer_val) : (m_position.PriceOpen() + m_buffer_val);
            int idx = FindClosestLayer(ref_p);
            double assigned_layer = (idx >= 0) ? m_active_layers[idx].price : ref_p;

            int n = ArraySize(m_pos_tracker);
            ArrayResize(m_pos_tracker, n + 1);
            m_pos_tracker[n].ticket      = t;
            m_pos_tracker[n].layer_price = assigned_layer;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   CheckPositionLossAndPrune();

   int pos_total = PositionsTotal();
   if(pos_total != m_prev_pos_total)
   {
      m_orders_synced = false;
      RefreshLevels();
      TrailSL(m_s1, m_s2, m_r1, m_r2, m_channel_range, m_buffer_val, m_sl_buffer_val);
   }
   m_prev_pos_total = pos_total;

   // 2. New bar: update S/R layers, cancel old orders if new SNR appears, trail SL, and recalculate levels
   if(IsNewBar())
   {
      bool new_layer = UpdateOnNewBar();
      if(new_layer)
         CancelAllPendingOrders();

      RefreshLevels();
      TrailSL(m_s1, m_s2, m_r1, m_r2, m_channel_range, m_buffer_val, m_sl_buffer_val);
      m_orders_synced = ManageOrders(m_r1, m_r2, m_s1, m_s2, m_channel_range, m_buffer_val);
      RenderAll();
      return;
   }

   // 3. Retry placing bracket / pyramid orders if unsynced
   if(!m_orders_synced)
   {
      datetime t = TimeCurrent();
      if(t - m_last_order_try >= 30)
      {
         m_last_order_try = t;
         RefreshLevels();
         TrailSL(m_s1, m_s2, m_r1, m_r2, m_channel_range, m_buffer_val, m_sl_buffer_val);
         m_orders_synced = ManageOrders(m_r1, m_r2, m_s1, m_s2, m_channel_range, m_buffer_val);
         if(m_orders_synced)
            RenderAll();
      }
   }
}
//+------------------------------------------------------------------+
//| Custom Tester Criterion: Target PF ~2.5 with Min Drawdown        |
//+------------------------------------------------------------------+
double OnTester()
{
   double pf     = TesterStatistics(STAT_PROFIT_FACTOR);
   double max_dd = TesterStatistics(STAT_EQUITY_DDREL_PERCENT);
   int    trades = (int)TesterStatistics(STAT_TRADES);

   // Guard: minimal 30 trade agar tidak overfit pada sampel kecil
   if(trades < 30 || max_dd <= 0.0 || pf <= 1.0) return 0.0;

   // Skor kedekatan: bernilai 1.0 saat PF tepat 2.5, mengecil saat menjauh
   double pf_dist  = MathAbs(pf - 2.5);
   double pf_score = 1.0 / (1.0 + pf_dist);

   // Maksimalkan kedekatan ke PF 2.5 dan minimalkan drawdown
   return (pf_score / max_dd) * 100.0;
}
//+------------------------------------------------------------------+
