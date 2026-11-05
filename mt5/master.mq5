//+------------------------------------------------------------------+
//|                                                   Master.mq5     |
//|                                  Copyright 2026, Geonera Engine  |
//|                        https://github.com/geonera/quantitative   |
//+------------------------------------------------------------------+
#property copyright   "Copyright 2026, Geonera Quantitative Engine"
#property link        "https://github.com/geonera/quantitative"
#property version     "1.50"
#property description "Expert Advisor: Pure Market Structure Engine (HH, LH, HL, LL & BOS)"
#property strict

//+------------------------------------------------------------------+
//| Structures                                                       |
//+------------------------------------------------------------------+
struct SZigZagNode
{
   datetime time;        // Pivot timestamp
   double   price;       // Pivot extreme price (High or Low)
   int      bar_index;   // Bar index in series
   bool     is_high;     // true = Pivot High, false = Pivot Low
   string   label;       // "HH", "LH", "HL", "LL"
   bool     bos_broken;  // true if already broken by a validated BOS
   int      sub_pivots;  // Count of valid candidate pivots swallowed by this leg
   int      failed_bars[100]; // Stores the bar_index of overwritten pivots
};

//+------------------------------------------------------------------+
//| Input Parameters: Dynamic 4-Metric Structure Settings            |
//| ponytail: exactly 4 essential inputs, zero parameter bloat       |
//+------------------------------------------------------------------+
input group "=== Dynamic Market Structure Settings ==="
input int InpHighCandlesBefore = 2; // Pivot High: Required Candles BEFORE (0 = Inactive, 1 - 5)
input int InpHighCandlesAfter  = 2; // Pivot High: Required Candles AFTER  (0 = Inactive, 1 - 5)
input int InpLowCandlesBefore  = 2; // Pivot Low : Required Candles BEFORE (0 = Inactive, 1 - 5)
input int InpLowCandlesAfter   = 2; // Pivot Low : Required Candles AFTER  (0 = Inactive, 1 - 5)

//+------------------------------------------------------------------+
//| Constants & Global State                                         |
//+------------------------------------------------------------------+
#define OBJ_PREFIX         "MasterMS_"
#define COLOR_ZIGZAG       clrDodgerBlue
#define COLOR_LABEL        clrDodgerBlue
#define COLOR_BOS          clrDodgerBlue

datetime m_last_bar_time   = 0;
int      m_high_before     = 0;
int      m_high_after      = 2;
int      m_low_before      = 0;
int      m_low_after       = 2;

//+------------------------------------------------------------------+
//| Helper: Adaptive vertical chart offset for labels                |
//+------------------------------------------------------------------+
double GetChartOffset()
{
   double spread = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   if(spread <= 0.0) spread = 10.0 * _Point;
   return MathMax(spread * 1.5, 10.0 * _Point);
}

//+------------------------------------------------------------------+
//| Helpers: Validate candle qualification                           |
//| Rule: Open & Close strictly outside candidate pivot candle       |
//| - Pivot High BEFORE: BULL candle (Close > Open) below Low        |
//| - Pivot High AFTER : BEAR candle (Close < Open) below Low        |
//| - Pivot Low  BEFORE: BEAR candle (Close < Open) above High       |
//| - Pivot Low  AFTER : BULL candle (Close > Open) above High       |
//+------------------------------------------------------------------+
bool IsPHQualifyingBefore(const MqlRates &cand, const MqlRates &pivot)
{
   return (cand.close > cand.open && cand.open < pivot.low && cand.close < pivot.low);
}

bool IsPHQualifyingAfter(const MqlRates &cand, const MqlRates &pivot)
{
   return (cand.close < cand.open && cand.open < pivot.low && cand.close < pivot.low);
}

bool IsPLQualifyingBefore(const MqlRates &cand, const MqlRates &pivot)
{
   return (cand.close < cand.open && cand.open > pivot.high && cand.close > pivot.high);
}

bool IsPLQualifyingAfter(const MqlRates &cand, const MqlRates &pivot)
{
   return (cand.close > cand.open && cand.open > pivot.high && cand.close > pivot.high);
}

//+------------------------------------------------------------------+
//| Validate candidate bar BEFORE direction only                     |
//+------------------------------------------------------------------+
bool ValidatePivotHighBefore(const MqlRates &rates[], int i, int limit_bar)
{
   int count = 0;
   bool has_limit = (limit_bar < ArraySize(rates));
   double limit_price = has_limit ? rates[limit_bar].high : 0.0;
   
   for(int j = i + 1; j < limit_bar && count < m_high_before; j++)
   {
      if(rates[j].high > rates[i].high) return false;
      if(has_limit && rates[j].close <= limit_price) continue;
      if(IsPHQualifyingBefore(rates[j], rates[i])) count++;
   }
   return count >= m_high_before;
}

bool ValidatePivotLowBefore(const MqlRates &rates[], int i, int limit_bar)
{
   int count = 0;
   bool has_limit = (limit_bar < ArraySize(rates));
   double limit_price = has_limit ? rates[limit_bar].low : DBL_MAX;
   
   for(int j = i + 1; j < limit_bar && count < m_low_before; j++)
   {
      if(rates[j].low < rates[i].low) return false;
      if(has_limit && rates[j].close >= limit_price) continue;
      if(IsPLQualifyingBefore(rates[j], rates[i])) count++;
   }
   return count >= m_low_before;
}

//+------------------------------------------------------------------+
//| Validate candidate bar as Pivot High (both BEFORE and AFTER)     |
//| ponytail: unbounded dynamic search, invalidates on break         |
//+------------------------------------------------------------------+
bool ValidatePivotHigh(const MqlRates &rates[], int i, int limit_bar)
{
   if(!ValidatePivotHighBefore(rates, i, limit_bar)) return false;
   int count = 0;
   for(int j = i - 1; j >= 1 && count < m_high_after; j--)
   {
      if(rates[j].high > rates[i].high) return false;
      if(IsPHQualifyingAfter(rates[j], rates[i])) count++;
   }
   return count >= m_high_after;
}

//+------------------------------------------------------------------+
//| Validate candidate bar as Pivot Low (both BEFORE and AFTER)      |
//| ponytail: unbounded dynamic search, invalidates on break         |
//+------------------------------------------------------------------+
bool ValidatePivotLow(const MqlRates &rates[], int i, int limit_bar)
{
   if(!ValidatePivotLowBefore(rates, i, limit_bar)) return false;
   int count = 0;
   for(int j = i - 1; j >= 1 && count < m_low_after; j--)
   {
      if(rates[j].low < rates[i].low) return false;
      if(IsPLQualifyingAfter(rates[j], rates[i])) count++;
   }
   return count >= m_low_after;
}

//+------------------------------------------------------------------+
//| Drawing: Draw ZigZag Line between two pivot points               |
//+------------------------------------------------------------------+
void DrawZigZagLine(const string name, datetime t1, double p1, datetime t2, double p2)
{
   ObjectCreate(0, name, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, COLOR_ZIGZAG);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Drawing: Draw Structure Label (HH, LH, HL, LL)                   |
//+------------------------------------------------------------------+
void DrawStructureLabel(const string name, datetime t, double price, const string label, bool is_high)
{
   double offset = GetChartOffset();
   double anchor_price = is_high ? (price + offset) : (price - offset);

   ObjectCreate(0, name, OBJ_TEXT, 0, t, anchor_price);
   ObjectSetString(0, name, OBJPROP_TEXT, label);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_COLOR, COLOR_LABEL);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, is_high ? ANCHOR_LOWER : ANCHOR_UPPER);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}


//+------------------------------------------------------------------+
//| Drawing: Draw BOS Trendline & Label                              |
//| Rule: Teks BOS di tengah garis horizontal, warna biru (COLOR_BOS)|
//+------------------------------------------------------------------+
void DrawBOS(const string id, datetime t1, double p, datetime t2, bool is_bull, const string bos_text)
{
   string line_name = OBJ_PREFIX + "BOS_LINE_" + id;
   string text_name = OBJ_PREFIX + "BOS_TXT_" + id;

   // Horizontal dashed line from broken pivot to the breakout candle
   ObjectCreate(0, line_name, OBJ_TREND, 0, t1, p, t2, p);
   ObjectSetInteger(0, line_name, OBJPROP_COLOR, COLOR_BOS);
   ObjectSetInteger(0, line_name, OBJPROP_WIDTH, 2);
   ObjectSetInteger(0, line_name, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, line_name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, line_name, OBJPROP_SELECTABLE, false);

   // BOS text label at the midpoint of the line to avoid clashing with candles
   datetime t_mid = t1 + (datetime)((t2 - t1) / 2);

   ObjectCreate(0, text_name, OBJ_TEXT, 0, t_mid, p);
   ObjectSetString(0, text_name, OBJPROP_TEXT, bos_text);
   ObjectSetString(0, text_name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, text_name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, text_name, OBJPROP_COLOR, COLOR_BOS);
   ObjectSetInteger(0, text_name, OBJPROP_ANCHOR, is_bull ? ANCHOR_LOWER : ANCHOR_UPPER);
   ObjectSetInteger(0, text_name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Core: Build ZigZag, label HH/LH/HL/LL, and confirm live BOS      |
//| ponytail: single forward pass on all available bars              |
//+------------------------------------------------------------------+
void UpdateMarketStructure()
{
   MqlRates rates[];
   ArraySetAsSeries(rates, true);

   int total_bars = iBars(_Symbol, _Period);
   int min_bars = MathMax(m_high_after + m_high_before, m_low_after + m_low_before) + 5;
   if(total_bars < min_bars) return;

   int copied = CopyRates(_Symbol, _Period, 0, total_bars, rates);
   if(copied < min_bars) return;

   // Clear existing objects before redraw to ensure clean synchronization
   ObjectsDeleteAll(0, OBJ_PREFIX);

   // Dynamic array for alternating ZigZag points
   SZigZagNode nodes[];
   ArrayResize(nodes, 0);

   double last_ph_price = 0.0;
   double last_pl_price = 0.0;

   // 1. Build alternating ZigZag nodes from oldest to newest bar
   for(int i = copied - 2; i >= 1; i--)
   {
      int last_pl_bar = copied;
      int last_ph_bar = copied;
      int n_count = ArraySize(nodes);
      if(n_count > 0) {
         if(nodes[n_count - 1].is_high) {
            last_ph_bar = nodes[n_count - 1].bar_index;
            if(n_count > 1) last_pl_bar = nodes[n_count - 2].bar_index;
         } else {
            last_pl_bar = nodes[n_count - 1].bar_index;
            if(n_count > 1) last_ph_bar = nodes[n_count - 2].bar_index;
         }
      }

      bool is_ph = ValidatePivotHigh(rates, i, last_pl_bar);
      bool is_pl = ValidatePivotLow(rates, i, last_ph_bar);

      // Guard: If both qualify on the same bar, maintain alternating sequence
      if(is_ph && is_pl)
      {
         int count = ArraySize(nodes);
         if(count > 0 && !nodes[count - 1].is_high)
            is_pl = false;
         else
            is_ph = false;
      }

      // Handle Pivot High
      if(is_ph)
      {
         int count = ArraySize(nodes);
         if(count == 0)
         {
            ArrayResize(nodes, 1);
            nodes[0].time       = rates[i].time;
            nodes[0].price      = rates[i].high;
            nodes[0].bar_index  = i;
            nodes[0].is_high    = true;
            nodes[0].label      = "HH";
            nodes[0].bos_broken = false;
            nodes[0].sub_pivots = 0;
            last_ph_price       = rates[i].high;
         }
         else if(!nodes[count - 1].is_high)
         {
            // Transition from Low -> High (new swing leg)
            string label = (last_ph_price > 0.0 && rates[i].high < last_ph_price) ? "LH" : "HH";
            last_ph_price = rates[i].high;

            ArrayResize(nodes, count + 1);
            nodes[count].time       = rates[i].time;
            nodes[count].price      = rates[i].high;
            nodes[count].bar_index  = i;
            nodes[count].is_high    = true;
            nodes[count].label      = label;
            nodes[count].bos_broken = false;
            nodes[count].sub_pivots = 0;
         }
         else
         {
            // Consecutive Highs
            if(rates[i].high >= nodes[count - 1].price)
            {
               // Old candidate failed
               if(nodes[count - 1].sub_pivots < 100)
               {
                  nodes[count - 1].failed_bars[nodes[count - 1].sub_pivots] = nodes[count - 1].bar_index;
                  nodes[count - 1].sub_pivots++;
               }
               // Overwrite with new higher high
               nodes[count - 1].time      = rates[i].time;
               nodes[count - 1].price     = rates[i].high;
               nodes[count - 1].bar_index = i;
               if(count >= 3)
                  nodes[count - 1].label = (nodes[count - 1].price < nodes[count - 3].price) ? "LH" : "HH";
               last_ph_price = nodes[count - 1].price;
            }
            else
            {
               // New candidate failed
               if(nodes[count - 1].sub_pivots < 100)
               {
                  nodes[count - 1].failed_bars[nodes[count - 1].sub_pivots] = i;
                  nodes[count - 1].sub_pivots++;
               }
            }
         }
      }

      // Handle Pivot Low
      if(is_pl)
      {
         int count = ArraySize(nodes);
         if(count == 0)
         {
            ArrayResize(nodes, 1);
            nodes[0].time       = rates[i].time;
            nodes[0].price      = rates[i].low;
            nodes[0].bar_index  = i;
            nodes[0].is_high    = false;
            nodes[0].label      = "LL";
            nodes[0].bos_broken = false;
            nodes[0].sub_pivots = 0;
            last_pl_price       = rates[i].low;
         }
         else if(nodes[count - 1].is_high)
         {
            // Transition from High -> Low (new swing leg)
            string label = (last_pl_price > 0.0 && rates[i].low > last_pl_price) ? "HL" : "LL";
            last_pl_price = rates[i].low;

            ArrayResize(nodes, count + 1);
            nodes[count].time       = rates[i].time;
            nodes[count].price      = rates[i].low;
            nodes[count].bar_index  = i;
            nodes[count].is_high    = false;
            nodes[count].label      = label;
            nodes[count].bos_broken = false;
            nodes[count].sub_pivots = 0;
         }
         else
         {
            // Consecutive Lows
            if(rates[i].low <= nodes[count - 1].price)
            {
               // Old candidate failed
               if(nodes[count - 1].sub_pivots < 100)
               {
                  nodes[count - 1].failed_bars[nodes[count - 1].sub_pivots] = nodes[count - 1].bar_index;
                  nodes[count - 1].sub_pivots++;
               }
               // Overwrite with new lower low
               nodes[count - 1].time      = rates[i].time;
               nodes[count - 1].price     = rates[i].low;
               nodes[count - 1].bar_index = i;
               if(count >= 3)
                  nodes[count - 1].label = (nodes[count - 1].price > nodes[count - 3].price) ? "HL" : "LL";
               last_pl_price = nodes[count - 1].price;
            }
            else
            {
               // New candidate failed
               if(nodes[count - 1].sub_pivots < 100)
               {
                  nodes[count - 1].failed_bars[nodes[count - 1].sub_pivots] = i;
                  nodes[count - 1].sub_pivots++;
               }
            }
         }
      }
   }

   // 2. Form candidate pivot on the latest developing swing leg (relying on BEFORE validation only)
   int confirmed_count = ArraySize(nodes);
   if(confirmed_count > 0)
   {
      int  last_bar = nodes[confirmed_count - 1].bar_index;
      bool last_is_high = nodes[confirmed_count - 1].is_high;

      if(last_is_high)
      {
         // Last confirmed was HIGH -> search for forming candidate LOW
         int    best_cand = -1;
         double best_low  = DBL_MAX;
         for(int b = last_bar - 1; b >= 1; b--)
         {
            if(rates[b].low < best_low)
            {
               if(ValidatePivotLowBefore(rates, b, last_bar))
               {
                  best_cand = b;
                  best_low  = rates[b].low;
               }
            }
         }
         if(best_cand >= 1)
         {
            string label = (last_pl_price > 0.0 && best_low > last_pl_price) ? "HL" : "LL";
            ArrayResize(nodes, confirmed_count + 1);
            nodes[confirmed_count].time       = rates[best_cand].time;
            nodes[confirmed_count].price      = best_low;
            nodes[confirmed_count].bar_index  = best_cand;
            nodes[confirmed_count].is_high    = false;
            nodes[confirmed_count].label      = label;
            nodes[confirmed_count].bos_broken = false;
            nodes[confirmed_count].sub_pivots = 0;
         }
      }
      else
      {
         // Last confirmed was LOW -> search for forming candidate HIGH
         int    best_cand = -1;
         double best_high = -1.0;
         for(int b = last_bar - 1; b >= 1; b--)
         {
            if(rates[b].high > best_high)
            {
               if(ValidatePivotHighBefore(rates, b, last_bar))
               {
                  best_cand = b;
                  best_high = rates[b].high;
               }
            }
         }
         if(best_cand >= 1)
         {
            string label = (last_ph_price > 0.0 && best_high < last_ph_price) ? "LH" : "HH";
            ArrayResize(nodes, confirmed_count + 1);
            nodes[confirmed_count].time       = rates[best_cand].time;
            nodes[confirmed_count].price      = best_high;
            nodes[confirmed_count].bar_index  = best_cand;
            nodes[confirmed_count].is_high    = true;
            nodes[confirmed_count].label      = label;
            nodes[confirmed_count].bos_broken = false;
            nodes[confirmed_count].sub_pivots = 0;
         }
      }
   }

   int total_nodes = ArraySize(nodes);

   // 2. Draw ZigZag segments and Structure Labels
   for(int k = 0; k < total_nodes; k++)
   {
      string node_id = IntegerToString((long)nodes[k].time);
      string display_label = nodes[k].label;
      if(nodes[k].sub_pivots > 0)
         display_label += " (" + IntegerToString(nodes[k].sub_pivots) + ")";
         
      DrawStructureLabel(OBJ_PREFIX + "LBL_" + node_id, nodes[k].time, nodes[k].price, display_label, nodes[k].is_high);

      // Connect with previous node to form continuous ZigZag
      if(k > 0)
      {
         string seg_name = OBJ_PREFIX + "ZZ_" + IntegerToString((long)nodes[k - 1].time) + "_" + node_id;
         DrawZigZagLine(seg_name, nodes[k - 1].time, nodes[k - 1].price, nodes[k].time, nodes[k].price);
      }
   }

   // 3. Evaluate BOS: only 1 immediate previous pivot high/low per swing leg
   for(int s = 1; s < total_nodes - 1; s++)
   {
      int end_bar = (s == total_nodes - 2) ? 1 : nodes[s + 1].bar_index;
      bool is_bull = nodes[s + 1].is_high;

      for(int i = nodes[s].bar_index - 1; i >= end_bar; i--)
      {
         bool broken = is_bull ? (rates[i].close > nodes[s - 1].price)
                               : (rates[i].close < nodes[s - 1].price);
         if(broken)
         {
            int bos_count = 0;
            for(int f = 0; f < nodes[s + 1].sub_pivots; f++)
            {
               // If the failed pivot's bar index is > i, it happened BEFORE the breakout candle
               if(nodes[s + 1].failed_bars[f] > i) bos_count++;
            }
            
            string bos_id = IntegerToString((long)nodes[s - 1].time) + "_" + IntegerToString((long)rates[i].time);
            string bos_text = "BOS";
            if(bos_count > 0)
               bos_text += " (" + IntegerToString(bos_count) + ")";
               
            DrawBOS(bos_id, nodes[s - 1].time, nodes[s - 1].price, rates[i].time, is_bull, bos_text);
            break; // Exactly 1 BOS per leg against 1 immediate previous pivot
         }
      }
   }

   ChartRedraw(0);
}

//+------------------------------------------------------------------+
//| Check if a new candle bar has opened                             |
//+------------------------------------------------------------------+
bool IsNewBar()
{
   datetime current_bar_time = iTime(_Symbol, _Period, 0);
   if(current_bar_time != m_last_bar_time)
   {
      m_last_bar_time = current_bar_time;
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Clamp inputs to valid range [0..5]
   m_high_before = MathMax(0, MathMin(5, InpHighCandlesBefore));
   m_high_after  = MathMax(0, MathMin(5, InpHighCandlesAfter));
   m_low_before  = MathMax(0, MathMin(5, InpLowCandlesBefore));
   m_low_after   = MathMax(0, MathMin(5, InpLowCandlesAfter));

   // Guard: Ensure at least one side is active for High and Low
   if(m_high_before == 0 && m_high_after == 0) m_high_after = 2;
   if(m_low_before == 0 && m_low_after == 0)   m_low_after = 2;

   m_last_bar_time = 0;

   // Render complete market structure on all available chart history
   UpdateMarketStructure();

   PrintFormat("🚀 Master EA initialized on %s [%s]. PH(Before:%d, After:%d) | PL(Before:%d, After:%d)",
               _Symbol, EnumToString(_Period), m_high_before, m_high_after, m_low_before, m_low_after);

   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Clean up all graphical objects created by this EA
   ObjectsDeleteAll(0, OBJ_PREFIX);
   ChartRedraw(0);
   PrintFormat("🛑 Master EA deinitialized. Cleaned objects with prefix '%s'. Reason: %d", OBJ_PREFIX, reason);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Update structure on confirmed candle close (new bar)
   if(IsNewBar())
   {
      UpdateMarketStructure();
   }
}
//+------------------------------------------------------------------+
