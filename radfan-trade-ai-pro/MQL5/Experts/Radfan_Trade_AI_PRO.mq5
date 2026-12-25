//+------------------------------------------------------------------+
//| RADFAN TRADE AI PRO - signal engine (safe / no execution)         |
//| Stage 0.50: polished panel + timer-driven multi-symbol scanning.  |
//| IMPORTANT: this build NEVER sends, modifies, or closes orders.    |
//+------------------------------------------------------------------+
#property strict
#property version   "0.50"
#property description "Radfan Trade AI PRO - objective signal engine; no order execution"

enum UI_LANGUAGE { UI_ARABIC=0, UI_ENGLISH=1 };

input UI_LANGUAGE InpLanguage = UI_ARABIC; // Arabic or English chart panel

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
int g_visualIndicatorHandle=INVALID_HANDLE;
bool g_uiArabic=true;
string UI_PREFIX="RFPRO_";
string g_lastSetupText="No setup yet";
int g_readySymbols=0;
int g_requestedSymbols=0;
datetime g_lastSetupTime=0;
datetime g_dayStart = 0;
double   g_dayStartEquity = 0.0;
string   g_dailyEquityKey = "";



string UiText(const string ar,const string en)
{
   return (g_uiArabic ? ar : en);
}

void SetLabel(const string name,const string value,const int x,const int y,
              const int size,const color clr,const ENUM_ANCHOR_POINT anchor=ANCHOR_LEFT_UPPER)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_ANCHOR,anchor);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,size);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clr);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,value);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}

void SetButton(const string name,const string value,const int x,const int y,const int w,const int h)
{
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_BUTTON,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,name,OBJPROP_FONTSIZE,9);
   ObjectSetString(0,name,OBJPROP_FONT,"Arial");
   ObjectSetString(0,name,OBJPROP_TEXT,value);
   ObjectSetInteger(0,name,OBJPROP_COLOR,clrWhite);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,C'35,48,66');
   ObjectSetInteger(0,name,OBJPROP_BORDER_COLOR,clrSlateGray);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}

void SetPanelBackground()
{
   string name=UI_PREFIX+"PANEL_BG";
   if(ObjectFind(0,name)<0) ObjectCreate(0,name,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,name,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,10);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,10);
   ObjectSetInteger(0,name,OBJPROP_XSIZE,555);
   ObjectSetInteger(0,name,OBJPROP_YSIZE,220);
   ObjectSetInteger(0,name,OBJPROP_BGCOLOR,C'13,20,32');
   ObjectSetInteger(0,name,OBJPROP_COLOR,C'48,68,92');
   ObjectSetInteger(0,name,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,name,OBJPROP_BACK,false);
   ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
}

void UpdatePanel()
{
   SetPanelBackground();
   string title="RADFAN TRADE AI PRO";
   string mode=UiText("وضع آمن: تحليل فقط | التداول الآلي غير مفعّل",
                      "SAFE MODE: ANALYSIS ONLY | AUTO-TRADING DISABLED");
   string body=UiText("الاستراتيجية: اتجاه H1 (EMA50/200 + ADX14) ثم تصحيح M15 (EMA20)",
                      "Strategy: H1 trend (EMA50/200 + ADX14), then M15 pullback (EMA20)");
   string status=UiText("آخر إشارة: ","Last signal: ")+g_lastSetupText;
   string lotMode=InpLotMode==LOT_AUTOMATIC ? UiText("تلقائي","Automatic") : UiText("ثابت","Fixed");
   string riskLine=UiText("الحجم: ","Volume: ")+lotMode+
      UiText(" | سقف المخاطرة: "," | risk cap: ")+DoubleToString(InpRiskPercent,1)+"%"+
      UiText(" | اللوت الثابت: "," | fixed lot: ")+DoubleToString(InpFixedLot,2);
   string limitsLine=UiText("حد الخسارة اليومي: ","Daily loss limit: ")+DoubleToString(InpDailyLossLimitPct,1)+"%"+
      UiText(" | أقصى صفقات الحساب: "," | max account positions: ")+IntegerToString(InpMaxOpenPositions);
   string markets=UiText("الرموز المهيأة: ","Ready symbols: ")+IntegerToString(g_readySymbols)+
      " / "+IntegerToString(g_requestedSymbols)+"   |   "+InpSymbolsCSV;
   string note=UiText("الدخول/الوقف/الأهداف خطوط مرجعية؛ لا يتم إرسال أي أمر.",
                      "Entry/SL/targets are reference levels; no order is sent.");
   SetLabel(UI_PREFIX+"TITLE",title,25,20,12,clrWhite);
   SetLabel(UI_PREFIX+"MODE",mode,25,44,9,clrOrange);
   SetLabel(UI_PREFIX+"BODY",body,25,65,8,clrLightSteelBlue);
   SetLabel(UI_PREFIX+"STATUS",status,25,87,8,clrWhite);
   SetLabel(UI_PREFIX+"RISK",riskLine,25,109,8,clrAqua);
   SetLabel(UI_PREFIX+"LIMITS",limitsLine,25,128,8,clrAqua);
   SetLabel(UI_PREFIX+"MARKETS",markets,25,147,8,clrLightSteelBlue);
   SetLabel(UI_PREFIX+"NOTE",note,25,166,8,clrSilver);
   SetButton(UI_PREFIX+"LANG",g_uiArabic ? "English" : "العربية",25,190,88,24);
   SetButton(UI_PREFIX+"IND",UiText("إظهار مؤشر التحليل","SHOW ANALYSIS INDICATOR"),120,190,190,24);
   ChartRedraw(0);
}

void DeleteTradeDrawing()
{
   string names[]={"ENTRY","STOP","TP1","TP2","ARROW","ENTRY_TXT","STOP_TXT","TP1_TXT","TP2_TXT"};
   for(int i=0;i<ArraySize(names);i++)
   {
      ObjectDelete(0,UI_PREFIX+names[i]);
   }
}

void DrawLevel(const string key,const string label,const double price,const color clr,
               const datetime when)
{
   string line=UI_PREFIX+key;
   if(ObjectFind(0,line)<0) ObjectCreate(0,line,OBJ_HLINE,0,0,price);
   ObjectSetDouble(0,line,OBJPROP_PRICE,price);
   ObjectSetInteger(0,line,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,line,OBJPROP_STYLE,STYLE_DASH);
   ObjectSetInteger(0,line,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,line,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,line,OBJPROP_HIDDEN,true);

   string textName=UI_PREFIX+key+"_TXT";
   if(ObjectFind(0,textName)<0) ObjectCreate(0,textName,OBJ_TEXT,0,when,price);
   ObjectMove(0,textName,0,when,price);
   ObjectSetString(0,textName,OBJPROP_TEXT,label+"  "+DoubleToString(price,_Digits));
   ObjectSetInteger(0,textName,OBJPROP_COLOR,clr);
   ObjectSetInteger(0,textName,OBJPROP_FONTSIZE,8);
   ObjectSetString(0,textName,OBJPROP_FONT,"Arial");
   ObjectSetInteger(0,textName,OBJPROP_HIDDEN,true);
}

void DrawTradeProposal(const bool isBuy,const MqlRates &bar,const double stop,
                       const double tp1,const double tp2,const string reason)
{
   double entry=bar.close;
   double risk=MathAbs(entry-stop);
   if(risk<=0.0) return;
   DeleteTradeDrawing();
   string buyLabel=UiText("شراء مقترح","PROPOSED BUY");
   string sellLabel=UiText("بيع مقترح","PROPOSED SELL");
   string entryLabel=UiText("دخول مرجعي","ENTRY REF");
   string stopLabel=UiText("وقف خسارة","STOP");
   string target1Label=UiText("هدف 1 (1R)","TARGET 1 (1R)");
   string target2Label=UiText("هدف 2 (2R)","TARGET 2 (2R)");
   DrawLevel("ENTRY",entryLabel,entry,clrDodgerBlue,bar.time);
   DrawLevel("STOP",stopLabel,stop,clrTomato,bar.time);
   DrawLevel("TP1",target1Label,tp1,clrLimeGreen,bar.time);
   DrawLevel("TP2",target2Label,tp2,clrGreen,bar.time);
   string arrowName=UI_PREFIX+"ARROW";
   ObjectCreate(0,arrowName,OBJ_ARROW,0,bar.time,entry);
   ObjectSetInteger(0,arrowName,OBJPROP_ARROWCODE,isBuy ? 233 : 234);
   ObjectSetInteger(0,arrowName,OBJPROP_COLOR,isBuy ? clrLimeGreen : clrTomato);
   ObjectSetInteger(0,arrowName,OBJPROP_WIDTH,2);
   ObjectSetInteger(0,arrowName,OBJPROP_HIDDEN,true);
   g_lastSetupText=(isBuy ? buyLabel : sellLabel)+" | "+reason;
   g_lastSetupTime=bar.time;
   UpdatePanel();
   Print("TRADE IDEA ONLY | ",(isBuy ? "BUY" : "SELL")," | ",_Symbol,
         " | Entry ref=",DoubleToString(entry,_Digits),
         " | SL=",DoubleToString(stop,_Digits),
         " | TP1=",DoubleToString(tp1,_Digits),
         " | TP2=",DoubleToString(tp2,_Digits),
         " | Reason=",reason," | NO ORDER SENT");
}

void TryAttachAnalysisIndicator()
{
   if(g_visualIndicatorHandle==INVALID_HANDLE)
      g_visualIndicatorHandle=iCustom(_Symbol,(ENUM_TIMEFRAMES)_Period,"Radfan_Analysis_Indicator");
   if(g_visualIndicatorHandle==INVALID_HANDLE)
   {
      Print("Indicator not found. Compile Radfan_Analysis_Indicator.mq5 into MQL5/Indicators first.");
      return;
   }
   if(ChartIndicatorAdd(0,0,g_visualIndicatorHandle))
      Print("Radfan analysis indicator attached to this chart.");
   else
      Print("Could not attach indicator. Check chart timeframe and compiled EX5. Error=",GetLastError());
}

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
   if(InpEnableTrading) return false; // No execution module exists in this build; fail closed.
   if(!InpRequireStopLoss) return false; // A stop loss is mandatory for every future order.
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
   if(DailyLossLimitReached()) return;
   if(CountOpenPositions()>=InpMaxOpenPositions) return;

   MqlRates h1[1],m15[1];
   if(CopyRates(symbol,PERIOD_H1,1,1,h1)!=1) return;
   if(CopyRates(symbol,PERIOD_M15,1,1,m15)!=1) return;
   datetime closedBarTime=m15[0].time;
   if(closedBarTime<=0 || closedBarTime==g_engines[index].lastProcessedBar) return;

   double ema50,ema200,adx,plusDI,minusDI,ema20,atr;
   if(!ReadOneValue(g_engines[index].emaFastH1,0,1,ema50)) return;
   if(!ReadOneValue(g_engines[index].emaSlowH1,0,1,ema200)) return;
   if(!ReadOneValue(g_engines[index].adxH1,0,1,adx)) return;
   if(!ReadOneValue(g_engines[index].adxH1,1,1,plusDI)) return;
   if(!ReadOneValue(g_engines[index].adxH1,2,1,minusDI)) return;
   if(!ReadOneValue(g_engines[index].emaPullbackM15,0,1,ema20)) return;
   if(!ReadOneValue(g_engines[index].atrM15,0,1,atr) || atr<=0.0) return;

   g_engines[index].lastProcessedBar=closedBarTime;
   bool bullishTrend=(ema50>ema200 && h1[0].close>ema50 &&
                      adx>=InpADXMinimum && plusDI>minusDI);
   bool bearishTrend=(ema50<ema200 && h1[0].close<ema50 &&
                      adx>=InpADXMinimum && minusDI>plusDI);
   bool bullishPullback=(m15[0].low<=ema20 && m15[0].close>ema20 &&
                         m15[0].close>m15[0].open);
   bool bearishPullback=(m15[0].high>=ema20 && m15[0].close<ema20 &&
                         m15[0].close<m15[0].open);

   if(bullishTrend && bullishPullback)
   {
      double entry=m15[0].close;
      double stop=m15[0].low-(atr*InpATRStopBuffer);
      double risk=entry-stop;
      if(risk<=0.0) return;
      double tp1=entry+risk;
      double tp2=entry+(2.0*risk);
      string why=UiText(StringFormat("اتجاه H1 صاعد؛ ADX %.1f؛ +DI أعلى من -DI؛ شمعة M15 لمست EMA20 وأغلقت صاعدة فوقه",adx),StringFormat("H1 uptrend; ADX %.1f; +DI above -DI; M15 touched EMA20 and closed bullish above it",adx));
      Print("RADFAN SIGNAL | BUY | ",symbol," | Entry ref=",DoubleToString(entry,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | SL=",DoubleToString(stop,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | TP1=",DoubleToString(tp1,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | TP2=",DoubleToString(tp2,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | Reason=",why," | EXECUTION DISABLED");
      if(symbol==_Symbol) DrawTradeProposal(true,m15[0],stop,tp1,tp2,why);
   }
   else if(bearishTrend && bearishPullback)
   {
      double entry=m15[0].close;
      double stop=m15[0].high+(atr*InpATRStopBuffer);
      double risk=stop-entry;
      if(risk<=0.0) return;
      double tp1=entry-risk;
      double tp2=entry-(2.0*risk);
      string why=UiText(StringFormat("اتجاه H1 هابط؛ ADX %.1f؛ -DI أعلى من +DI؛ شمعة M15 لمست EMA20 وأغلقت هابطة تحته",adx),StringFormat("H1 downtrend; ADX %.1f; -DI above +DI; M15 touched EMA20 and closed bearish below it",adx));
      Print("RADFAN SIGNAL | SELL | ",symbol," | Entry ref=",DoubleToString(entry,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | SL=",DoubleToString(stop,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | TP1=",DoubleToString(tp1,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | TP2=",DoubleToString(tp2,(int)SymbolInfoInteger(symbol,SYMBOL_DIGITS)),
            " | Reason=",why," | EXECUTION DISABLED");
      if(symbol==_Symbol) DrawTradeProposal(false,m15[0],stop,tp1,tp2,why);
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
   g_requestedSymbols=count;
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

   // Keep only successfully initialized symbols; never scan blank/failed CSV slots.
   SymbolEngine compact[];
   ArrayResize(compact,ready);
   int compactIndex=0;
   for(int k=0;k<count;k++)
   {
      if(g_engines[k].symbol=="") continue;
      if(g_engines[k].emaFastH1==INVALID_HANDLE ||
         g_engines[k].emaSlowH1==INVALID_HANDLE ||
         g_engines[k].adxH1==INVALID_HANDLE ||
         g_engines[k].emaPullbackM15==INVALID_HANDLE ||
         g_engines[k].atrM15==INVALID_HANDLE) continue;
      compact[compactIndex]=g_engines[k];
      compactIndex++;
   }
   ArrayResize(g_engines,compactIndex);
   for(int k=0;k<compactIndex;k++) g_engines[k]=compact[k];
   g_readySymbols=compactIndex;

   g_uiArabic=(InpLanguage==UI_ARABIC);
   g_lastSetupText=UiText("لا توجد إشارة بعد","No signal yet");
   UpdatePanel();
   g_visualIndicatorHandle=iCustom(_Symbol,(ENUM_TIMEFRAMES)_Period,"Radfan_Analysis_Indicator");
   if(!EventSetTimer(5))
      Print("WARNING: timer could not be started; scanning will rely on chart ticks. Error=",GetLastError());
   Print("RADFAN TRADE AI PRO v0.50 initialized in SIGNAL-ONLY SAFE MODE.");
   Print("Ready symbol engines: ",g_readySymbols," / ",count);
   Print("Timer scan enabled every 5 seconds, plus chart ticks.");
   Print("Trading input requested = ",(InpEnableTrading ? "true" : "false"),
         ". Actual order execution = NOT IMPLEMENTED.");
   Print("Signals use closed H1/M15 candles only. No repainting from live candle.");
   Print("ADX minimum=",InpADXMinimum,
         "; ATR reference buffer=",DoubleToString(InpATRStopBuffer,2));
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   for(int i=0;i<ArraySize(g_engines);i++) ReleaseEngineHandles(i);
   if(g_visualIndicatorHandle!=INVALID_HANDLE) IndicatorRelease(g_visualIndicatorHandle);
   EventKillTimer();
   string uiNames[]={"PANEL_BG","TITLE","MODE","BODY","STATUS","RISK","LIMITS","MARKETS","NOTE","LANG","IND"};
   for(int j=0;j<ArraySize(uiNames);j++) ObjectDelete(0,UI_PREFIX+uiNames[j]);
   Comment("");
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id!=CHARTEVENT_OBJECT_CLICK) return;
   if(sparam==UI_PREFIX+"LANG")
   {
      g_uiArabic=!g_uiArabic;
      UpdatePanel();
      ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
   }
   else if(sparam==UI_PREFIX+"IND")
   {
      ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
      TryAttachAnalysisIndicator();
   }
}

void ScanAllSymbols()
{
   if(!RefreshDailyBaseline())
   {
      g_lastSetupText=UiText("خطأ أمان: تعذر قراءة رصيد بداية اليوم",
                             "SAFETY ERROR: daily baseline unavailable");
      UpdatePanel();
      return;
   }

   if(DailyLossLimitReached())
   {
      g_lastSetupText=UiText("توقف الفحص: تم بلوغ حد الخسارة اليومي",
                             "SCAN BLOCKED: daily loss limit reached");
      UpdatePanel();
      return;
   }

   if(CountOpenPositions()>=InpMaxOpenPositions)
   {
      g_lastSetupText=UiText("بلغ الحساب الحد الأقصى للصفقات المفتوحة",
                             "Account maximum open positions reached");
      UpdatePanel();
      return;
   }

   for(int i=0;i<ArraySize(g_engines);i++)
      EvaluateSymbol(i);

}

void OnTick()
{
   ScanAllSymbols();
}

void OnTimer()
{
   ScanAllSymbols();
}
