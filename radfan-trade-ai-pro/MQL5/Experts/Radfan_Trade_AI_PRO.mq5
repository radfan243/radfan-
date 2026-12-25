//+------------------------------------------------------------------+
//| RADFAN TRADE AI PRO - signal engine (safe / no execution)         |
//| Stage 0.30: closed-bar EMA/ADX pullback signals + ATR reference.   |
//| IMPORTANT: this build NEVER sends, modifies, or closes orders.    |
//+------------------------------------------------------------------+
#property strict
#property version   "0.30"
#property description "Radfan Trade AI PRO - objective signal engine; no order execution"

enum LOT_MODE
{
   LOT_FIXED = 0,
   LOT_AUTOMATIC = 1
};

input bool     InpEnableTrading       = false; // Reserved; execution is NOT implemented
input LOT_MODE InpLotMode             = LOT_AUTOMATIC; // Reserved for future risk engine
input double   InpRiskPercent         = 1.0;
input double   InpFixedLot            = 0.01;
input double   InpDailyLossLimitPct   = 2.0;
input int      InpMaxOpenPositions    = 3;
input bool     InpRequireStopLoss     = true;
input bool     InpAllowMartingale     = false; // Must remain false
input string   InpSymbolsCSV          = "XAUUSDS,BTCUSDS,EURUSDs";
input int      InpADXMinimum          = 20; // Initial research threshold; must be tested
input double   InpATRStopBuffer       = 0.20; // ATR fraction beyond signal candle extreme

struct SymbolEngine
{
   string   symbol;
   int      emaFastH1;
   int      emaSlowH1;
   int      adxH1;
   int      emaPullbackM15;
   int      atrM15;
   datetime lastProcessedBar;
};

SymbolEngine g_engines[];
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
   return StringFormat("RF_D_EQ_%I64d_%04d%02d%02d",login,d.year,d.mon,d.day);
}

// The first EA initialization on a broker-server day establishes the baseline.
// It survives EA/terminal restarts through terminal Global Variables.
// If first attached mid-day, the baseline begins then, not at midnight.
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
         ". Baseline begins at first EA attach of the server day.");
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
   if(!RefreshDailyBaseline()) return true;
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
   if(InpADXMinimum<1 || InpADXMinimum>60) return false;
   if(InpATRStopBuffer<0.0 || InpATRStopBuffer>2.0) return false;
   return true;
}

void ReleaseEngineHandles(const int index)
{
   if(g_engines[index].emaFastH1!=INVALID_HANDLE) IndicatorRelease(g_engines[index].emaFastH1);
   if(g_engines[index].emaSlowH1!=INVALID_HANDLE) IndicatorRelease(g_engines[index].emaSlowH1);
   if(g_engines[index].adxH1!=INVALID_HANDLE) IndicatorRelease(g_engines[index].adxH1);
   if(g_engines[index].emaPullbackM15!=INVALID_HANDLE) IndicatorRelease(g_engines[index].emaPullbackM15);
   if(g_engines[index].atrM15!=INVALID_HANDLE) IndicatorRelease(g_engines[index].atrM15);
}

bool CreateEngine(const int index,const string symbol)
{
   g_engines[index].symbol=symbol;
   g_engines[index].lastProcessedBar=0;
   g_engines[index].emaFastH1=INVALID_HANDLE;
   g_engines[index].emaSlowH1=INVALID_HANDLE;
   g_engines[index].adxH1=INVALID_HANDLE;
   g_engines[index].emaPullbackM15=INVALID_HANDLE;
   g_engines[index].atrM15=INVALID_HANDLE;

   if(!SymbolSelect(symbol,true))
   {
      Print("SYMBOL ERROR: cannot select ",symbol,". Check broker's exact symbol name.");
      return false;
   }

   g_engines[index].emaFastH1=iMA(symbol,PERIOD_H1,50,0,MODE_EMA,PRICE_CLOSE);
   g_engines[index].emaSlowH1=iMA(symbol,PERIOD_H1,200,0,MODE_EMA,PRICE_CLOSE);
   g_engines[index].adxH1=iADX(symbol,PERIOD_H1,14);
   g_engines[index].emaPullbackM15=iMA(symbol,PERIOD_M15,20,0,MODE_EMA,PRICE_CLOSE);
   g_engines[index].atrM15=iATR(symbol,PERIOD_M15,14);

   if(g_engines[index].emaFastH1==INVALID_HANDLE ||
      g_engines[index].emaSlowH1==INVALID_HANDLE ||
      g_engines[index].adxH1==INVALID_HANDLE ||
      g_engines[index].emaPullbackM15==INVALID_HANDLE ||
      g_engines[index].atrM15==INVALID_HANDLE)
   {
      Print("INDICATOR ERROR: handle creation failed for ",symbol,
            ". Error=",GetLastError());
      ReleaseEngineHandles(index);
      return false;
   }

   Print("Signal engine ready for ",symbol,
         ": H1 EMA50/200 + ADX14; M15 EMA20 + ATR14.");
   return true;
}

bool ReadOneValue(const int handle,const int buffer,const int shift,double &value)
{
   double data[1];
   if(handle==INVALID_HANDLE) return false;
   if(BarsCalculated(handle)<=shift) return false;
   if(CopyBuffer(handle,buffer,shift,1,data)!=1) return false;
   value=data[0];
   return (MathIsValidNumber(value) && value!=EMPTY_VALUE);
}

void EvaluateSymbol(const int index)
{
   string symbol=g_engines[index].symbol;
   if(!DailyLossLimitReached())
   {
      // Continue to signal evaluation only while the daily guard is clear.
   }
   else
      return;

   if(CountOpenPositions()>=InpMaxOpenPositions)
      return;

   // Shift 1 means the most recently CLOSED candle, never the live candle.
   MqlRates h1[1],m15[1];
   if(CopyRates(symbol,PERIOD_H1,1,1,h1)!=1) return;
   if(CopyRates(symbol,PERIOD_M15,1,1,m15)!=1) return;

   datetime closedBarTime=m15[0].time;
   if(closedBarTime<=0 || closedBarTime==g_engines[index].lastProcessedBar)
      return;

   double ema50,ema200,adx,plusDI,minusDI,ema20,atr;
   if(!ReadOneValue(g_engines[index].emaFastH1,0,1,ema50)) return;
   if(!ReadOneValue(g_engines[index].emaSlowH1,0,1,ema200)) return;
   if(!ReadOneValue(g_engines[index].adxH1,0,1,adx)) return;
   if(!ReadOneValue(g_engines[index].adxH1,1,1,plusDI)) return;
   if(!ReadOneValue(g_engines[index].adxH1,2,1,minusDI)) return;
   if(!ReadOneValue(g_engines[index].emaPullbackM15,0,1,ema20)) return;
   if(!ReadOneValue(g_engines[index].atrM15,0,1,atr) || atr<=0.0) return;

   // Mark this closed candle only after all required data is available.
   g_engines[index].lastProcessedBar=closedBarTime;

   bool bullishTrend=(ema50>ema200 && h1[0].close>ema50 &&
                      adx>=InpADXMinimum && plusDI>minusDI);
   bool bearishTrend=(ema50<ema200 && h1[0].close<ema50 &&
                      adx>=InpADXMinimum && minusDI>plusDI);

   bool bullishPullback=(m15[0].low<=ema20 && m15[0].close>ema20 &&
                         m15[0].close>m15[0].open);
   bool bearishPullback=(m15[0].high>=ema20 && m15[0].close<ema20 &&
                         m15[0].close<m15[0].open);

   int digits=(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS);
   if(bullishTrend && bullishPullback)
   {
      double candidateSL=m15[0].low-(atr*InpATRStopBuffer);
      Print("RADFAN SIGNAL | BUY | ",symbol,
            " | closed M15=",TimeToString(closedBarTime,TIME_DATE|TIME_MINUTES),
            " | ADX=",DoubleToString(adx,1),
            " | ATR14=",DoubleToString(atr,digits),
            " | reference SL (NOT sent)=",DoubleToString(candidateSL,digits),
            " | EXECUTION DISABLED");
   }
   else if(bearishTrend && bearishPullback)
   {
      double candidateSL=m15[0].high+(atr*InpATRStopBuffer);
      Print("RADFAN SIGNAL | SELL | ",symbol,
            " | closed M15=",TimeToString(closedBarTime,TIME_DATE|TIME_MINUTES),
            " | ADX=",DoubleToString(adx,1),
            " | ATR14=",DoubleToString(atr,digits),
            " | reference SL (NOT sent)=",DoubleToString(candidateSL,digits),
            " | EXECUTION DISABLED");
   }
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

   string symbols[];
   ushort separator=StringGetCharacter(",",0);
   int count=StringSplit(InpSymbolsCSV,separator,symbols);
   if(count<=0)
   {
      Print("INIT FAILED: no symbols configured.");
      return INIT_PARAMETERS_INCORRECT;
   }

   ArrayResize(g_engines,count);
   int ready=0;
   for(int i=0;i<count;i++)
   {
      StringTrimLeft(symbols[i]);
      StringTrimRight(symbols[i]);
      if(symbols[i]=="") continue;
      if(CreateEngine(i,symbols[i])) ready++;
   }

   if(ready==0)
   {
      Print("INIT FAILED: no symbol engine could be initialized.");
      return INIT_FAILED;
   }

   Print("RADFAN TRADE AI PRO v0.30 initialized in SIGNAL-ONLY SAFE MODE.");
   Print("Ready symbol engines: ",ready," / ",count);
   Print("Trading input requested = ",(InpEnableTrading ? "true" : "false"),
         ". Actual order execution = NOT IMPLEMENTED.");
   Print("Signals use closed H1/M15 candles only. No repainting from live candle.");
   Print("ADX minimum=",InpADXMinimum,
         "; ATR reference buffer=",DoubleToString(InpATRStopBuffer,2));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   for(int i=0;i<ArraySize(g_engines);i++)
      ReleaseEngineHandles(i);
   Comment("");
}

void OnTick()
{
   if(!RefreshDailyBaseline())
   {
      Comment("RADFAN TRADE AI PRO: SAFETY ERROR - signal evaluation blocked");
      return;
   }

   if(DailyLossLimitReached())
   {
      Comment("RADFAN TRADE AI PRO: DAILY LOSS LIMIT REACHED - signal evaluation blocked");
      return;
   }

   if(CountOpenPositions()>=InpMaxOpenPositions)
   {
      Comment("RADFAN TRADE AI PRO: maximum account open positions reached");
      return;
   }

   for(int i=0;i<ArraySize(g_engines);i++)
      EvaluateSymbol(i);

   Comment("RADFAN TRADE AI PRO v0.30 - SIGNAL ONLY\n",
           "Order execution: NOT IMPLEMENTED / DISABLED\n",
           "Closed-bar strategy: H1 EMA50/200 + ADX14; M15 EMA20 pullback\n",
           "ATR14 reference stop printed to Experts log only\n",
           "Daily loss guard: active; baseline starts at first EA attach of server day");
}
