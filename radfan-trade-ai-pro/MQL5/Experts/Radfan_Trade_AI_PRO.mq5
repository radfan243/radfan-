//+------------------------------------------------------------------+
//| RADFAN TRADE AI PRO - Safe foundation                             |
//| Stage 0.20: persistent daily guard + diagnostics only.             |
//| IMPORTANT: this build NEVER sends or modifies trading orders.     |
//+------------------------------------------------------------------+
#property strict
#property version   "0.20"
#property description "Radfan Trade AI PRO - safety foundation; no order execution"

enum LOT_MODE
{
   LOT_FIXED = 0,
   LOT_AUTOMATIC = 1
};

input bool     InpEnableTrading       = false; // Reserved; no execution engine exists yet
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
string   g_dailyEquityKey = "";

datetime DayStart(datetime t)
{
   MqlDateTime d;
   TimeToStruct(t,d);
   d.hour=0; d.min=0; d.sec=0;
   return StructToTime(d);
}

string BuildDailyEquityKey(datetime now)
{
   MqlDateTime d;
   TimeToStruct(now,d);
   long login=(long)AccountInfoInteger(ACCOUNT_LOGIN);
   return StringFormat("RF_D_EQ_%I64d_%04d%02d%02d",
                       login,d.year,d.mon,d.day);
}

// The first EA initialization on a broker-server day establishes the baseline.
// It survives EA/terminal restarts through terminal Global Variables.
// If the EA is first attached mid-day, the guard starts at that time, not midnight.
bool RefreshDailyBaseline()
{
   datetime now=TimeTradeServer();
   if(now<=0) now=TimeCurrent();
   datetime today=DayStart(now);

   if(g_dayStart==today && g_dayStartEquity>0.0)
      return true;

   g_dayStart=today;
   g_dailyEquityKey=BuildDailyEquityKey(now);

   if(GlobalVariableCheck(g_dailyEquityKey))
   {
      g_dayStartEquity=GlobalVariableGet(g_dailyEquityKey);
      if(g_dayStartEquity>0.0)
         return true;
   }

   g_dayStartEquity=AccountInfoDouble(ACCOUNT_EQUITY);
   if(g_dayStartEquity<=0.0)
   {
      Print("SAFETY ERROR: cannot establish a valid daily equity baseline.");
      return false;
   }

   ResetLastError();
   datetime saved=GlobalVariableSet(g_dailyEquityKey,g_dayStartEquity);
   if(saved==0)
   {
      Print("SAFETY ERROR: failed to persist daily baseline. Error=",GetLastError());
      g_dayStartEquity=0.0;
      return false;
   }

   Print("Daily equity baseline established and persisted: ",
         DoubleToString(g_dayStartEquity,2),
         ". Note: baseline begins when EA is first attached that server day.");
   return true;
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
   if(!RefreshDailyBaseline()) return true; // Fail closed
   double equity=AccountInfoDouble(ACCOUNT_EQUITY);
   if(equity<=0.0) return true;

   double lossPct=(g_dayStartEquity-equity)/g_dayStartEquity*100.0;
   return (lossPct>=InpDailyLossLimitPct);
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
   if(!RiskSettingsValid())
   {
      Print("INIT FAILED: risk settings violate project safety limits.");
      return INIT_PARAMETERS_INCORRECT;
   }

   if(!RefreshDailyBaseline())
      return INIT_FAILED;

   Print("RADFAN TRADE AI PRO initialized in SAFE MODE.");
   Print("Trading input requested = ",(InpEnableTrading ? "true" : "false"),
         ". Actual order execution = NOT IMPLEMENTED.");
   Print("Configured symbols: ",InpSymbolsCSV);
   Print("Risk controls are diagnostic guards only; no orders are sent.");
   return INIT_SUCCEEDED;
}

void OnTick()
{
   if(!RefreshDailyBaseline())
   {
      Comment("RADFAN TRADE AI PRO: SAFETY ERROR - entries blocked");
      return;
   }

   if(DailyLossLimitReached())
   {
      Comment("RADFAN TRADE AI PRO: DAILY LOSS LIMIT REACHED - entries blocked");
      return;
   }

   if(CountOpenPositions()>=InpMaxOpenPositions)
   {
      Comment("RADFAN TRADE AI PRO: maximum account open positions reached");
      return;
   }

   Comment("RADFAN TRADE AI PRO - SAFE FOUNDATION\n",
           "Order execution: NOT IMPLEMENTED\n",
           "Daily baseline: persisted for this server day\n",
           "Daily guard baseline starts at first EA attach of the day\n",
           "Next: objective signal module, broker-aware sizing, tests");
}
