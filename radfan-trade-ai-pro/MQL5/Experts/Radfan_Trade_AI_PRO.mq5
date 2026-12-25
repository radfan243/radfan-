//+------------------------------------------------------------------+
//| RADFAN TRADE AI PRO - Safe starter                               |
//| Stage 0: inputs and diagnostics only; NO order execution.         |
//| Must be compiled and tested in MetaEditor before any deployment.  |
//+------------------------------------------------------------------+
#property strict
#property version   "0.10"
#property description "Radfan Trade AI PRO - safe foundation; trading disabled"

enum LOT_MODE
{
   LOT_FIXED = 0,
   LOT_AUTOMATIC = 1
};

input bool     InpEnableTrading       = false; // Keep false until validated
input LOT_MODE InpLotMode             = LOT_AUTOMATIC;
input double   InpRiskPercent         = 1.0;
input double   InpFixedLot            = 0.01;
input double   InpDailyLossLimitPct   = 2.0;
input int      InpMaxOpenPositions    = 3;
input bool     InpRequireStopLoss     = true;
input bool     InpAllowMartingale     = false; // Must remain false
input string   InpSymbolsCSV          = "XAUUSDS,BTCUSDS,EURUSDs";
input ENUM_TIMEFRAMES InpSignalTF     = PERIOD_M5;

datetime g_dayStart = 0;
double   g_dayStartEquity = 0.0;

datetime DayStart(datetime t)
{
   MqlDateTime d;
   TimeToStruct(t,d);
   d.hour=0; d.min=0; d.sec=0;
   return StructToTime(d);
}

void RefreshDailyBaseline()
{
   datetime now = TimeCurrent();
   datetime today = DayStart(now);
   if(g_dayStart != today)
   {
      g_dayStart = today;
      g_dayStartEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      Print("Daily equity baseline reset: ", DoubleToString(g_dayStartEquity,2));
   }
}

int CountOpenPositions()
{
   int count=0;
   for(int i=PositionsTotal()-1; i>=0; --i)
   {
      ulong ticket=PositionGetTicket(i);
      if(ticket>0) count++;
   }
   return count;
}

bool DailyLossLimitReached()
{
   RefreshDailyBaseline();
   if(g_dayStartEquity<=0.0) return true;
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   double lossPct=(g_dayStartEquity-equity)/g_dayStartEquity*100.0;
   return (lossPct >= InpDailyLossLimitPct);
}

bool RiskSettingsValid()
{
   if(InpRiskPercent<=0.0 || InpRiskPercent>1.0) return false;
   if(InpFixedLot<=0.0) return false;
   if(InpDailyLossLimitPct<=0.0 || InpDailyLossLimitPct>2.0) return false;
   if(InpMaxOpenPositions<1 || InpMaxOpenPositions>3) return false;
   if(InpAllowMartingale) return false;
   return true;
}

int OnInit()
{
   RefreshDailyBaseline();
   if(!RiskSettingsValid())
   {
      Print("INIT FAILED: risk settings violate project safety limits.");
      return INIT_PARAMETERS_INCORRECT;
   }
   Print("RADFAN TRADE AI PRO initialized in SAFE MODE. Trading enabled = ",
         (InpEnableTrading ? "true" : "false"));
   Print("Symbols configured: ", InpSymbolsCSV);
   Print("No orders are sent by this starter build.");
   return INIT_SUCCEEDED;
}

void OnTick()
{
   RefreshDailyBaseline();

   if(DailyLossLimitReached())
   {
      Comment("RADFAN TRADE AI PRO: DAILY LOSS LIMIT REACHED - entries blocked");
      return;
   }

   if(CountOpenPositions() >= InpMaxOpenPositions)
   {
      Comment("RADFAN TRADE AI PRO: maximum open positions reached");
      return;
   }

   // Strategy modules are intentionally not connected yet.
   // This starter build never calls CTrade or OrderSend.
   Comment("RADFAN TRADE AI PRO - SAFE FOUNDATION\n",
           "Trading: DISABLED / no order execution\n",
           "Daily loss guard: active for this EA session\n",
           "Next: symbol specs, signal modules, persistent daily baseline, tests");
}
