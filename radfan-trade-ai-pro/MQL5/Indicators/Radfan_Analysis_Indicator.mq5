//+------------------------------------------------------------------+
//| Radfan Analysis Indicator - companion visual signal indicator     |
//| Uses the same closed-bar H1/M15 EMA + ADX + ATR rules as the EA.  |
//| No orders are sent.                                               |
//+------------------------------------------------------------------+
#property strict
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 2
#property indicator_plots   2

#property indicator_label1  "Radfan BUY"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrLimeGreen
#property indicator_width1  2
#property indicator_label2  "Radfan SELL"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrTomato
#property indicator_width2  2

input int    InpADXMinimum       = 20;
input double InpATRStopBuffer    = 0.20; // Kept consistent with EA setup reference
input bool   InpArabicName       = true;

double BuyBuffer[];
double SellBuffer[];
int hEma50=INVALID_HANDLE;
int hEma200=INVALID_HANDLE;
int hAdx=INVALID_HANDLE;
int hEma20=INVALID_HANDLE;
int hAtr=INVALID_HANDLE;

bool ReadValue(const int handle,const int buffer,const int shift,double &value)
{
   double v[1];
   if(handle==INVALID_HANDLE || BarsCalculated(handle)<=shift) return false;
   if(CopyBuffer(handle,buffer,shift,1,v)!=1) return false;
   value=v[0];
   return (MathIsValidNumber(value) && value!=EMPTY_VALUE);
}

int OnInit()
{
   SetIndexBuffer(0,BuyBuffer,INDICATOR_DATA);
   SetIndexBuffer(1,SellBuffer,INDICATOR_DATA);
   ArraySetAsSeries(BuyBuffer,true);
   ArraySetAsSeries(SellBuffer,true);
   PlotIndexSetInteger(0,PLOT_ARROW,233);
   PlotIndexSetInteger(1,PLOT_ARROW,234);
   PlotIndexSetDouble(0,PLOT_EMPTY_VALUE,EMPTY_VALUE);
   PlotIndexSetDouble(1,PLOT_EMPTY_VALUE,EMPTY_VALUE);

   hEma50=iMA(_Symbol,PERIOD_H1,50,0,MODE_EMA,PRICE_CLOSE);
   hEma200=iMA(_Symbol,PERIOD_H1,200,0,MODE_EMA,PRICE_CLOSE);
   hAdx=iADX(_Symbol,PERIOD_H1,14);
   hEma20=iMA(_Symbol,PERIOD_M15,20,0,MODE_EMA,PRICE_CLOSE);
   hAtr=iATR(_Symbol,PERIOD_M15,14);

   if(hEma50==INVALID_HANDLE || hEma200==INVALID_HANDLE ||
      hAdx==INVALID_HANDLE || hEma20==INVALID_HANDLE || hAtr==INVALID_HANDLE)
   {
      Print("Radfan Analysis Indicator: failed to create indicator handles. Error=",GetLastError());
      return INIT_FAILED;
   }

   IndicatorSetString(INDICATOR_SHORTNAME,
      InpArabicName ? "Radfan تحليل الاتجاه والتصحيح" : "Radfan Trend & Pullback");
   return INIT_SUCCEEDED;
}

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total<2) return 0;
   ArraySetAsSeries(time,true);
   ArraySetAsSeries(high,true);
   ArraySetAsSeries(low,true);

   for(int i=0;i<rates_total;i++)
   {
      BuyBuffer[i]=EMPTY_VALUE;
      SellBuffer[i]=EMPTY_VALUE;
   }

   MqlRates h1[1],m15[1];
   if(CopyRates(_Symbol,PERIOD_H1,1,1,h1)!=1) return rates_total;
   if(CopyRates(_Symbol,PERIOD_M15,1,1,m15)!=1) return rates_total;

   double ema50,ema200,adx,plusDI,minusDI,ema20,atr;
   if(!ReadValue(hEma50,0,1,ema50) || !ReadValue(hEma200,0,1,ema200) ||
      !ReadValue(hAdx,0,1,adx) || !ReadValue(hAdx,1,1,plusDI) ||
      !ReadValue(hAdx,2,1,minusDI) || !ReadValue(hEma20,0,1,ema20) ||
      !ReadValue(hAtr,0,1,atr) || atr<=0.0)
      return rates_total;

   bool up=(ema50>ema200 && h1[0].close>ema50 &&
            adx>=InpADXMinimum && plusDI>minusDI);
   bool down=(ema50<ema200 && h1[0].close<ema50 &&
              adx>=InpADXMinimum && minusDI>plusDI);
   bool buy=(up && m15[0].low<=ema20 && m15[0].close>ema20 &&
             m15[0].close>m15[0].open);
   bool sell=(down && m15[0].high>=ema20 && m15[0].close<ema20 &&
              m15[0].close<m15[0].open);

   int barIndex=iBarShift(_Symbol,_Period,m15[0].time,false);
   if(barIndex>=0 && barIndex<rates_total)
   {
      double offset=MathMax(atr*0.15,SymbolInfoDouble(_Symbol,SYMBOL_POINT)*10.0);
      if(buy) BuyBuffer[barIndex]=m15[0].low-offset;
      if(sell) SellBuffer[barIndex]=m15[0].high+offset;
   }
   return rates_total;
}

void OnDeinit(const int reason)
{
   if(hEma50!=INVALID_HANDLE) IndicatorRelease(hEma50);
   if(hEma200!=INVALID_HANDLE) IndicatorRelease(hEma200);
   if(hAdx!=INVALID_HANDLE) IndicatorRelease(hAdx);
   if(hEma20!=INVALID_HANDLE) IndicatorRelease(hEma20);
   if(hAtr!=INVALID_HANDLE) IndicatorRelease(hAtr);
}
