(() => {
'use strict';
const $=id=>document.getElementById(id);
const SYMBOLS={XAUUSD:{ticker:'XAUUSD=X',label:'الذهب XAUUSD',tv:'OANDA:XAUUSD'},EURUSD:{ticker:'EURUSD=X',label:'اليورو/دولار EURUSD',tv:'OANDA:EURUSD'},BTCUSD:{ticker:'BTC-USD',label:'بيتكوين BTCUSD',tv:'COINBASE:BTCUSD'}};
let chart=null,series=null,resizeObserver=null,lines=[],lastSignalKey='',lastData=null;
const fmt=n=>Number.isFinite(n)?n.toFixed(2):'—';
const tfName={'5m':'M5','15m':'M15','60m':'H1'};\nfunction updateTradingView(){const frame=$('tvChart');if(!frame)return;const symbol=SYMBOLS[$('symbol').value]?.tv||'OANDA:XAUUSD';const interval=({'5m':'5','15m':'15','60m':'60'})[$('tf').value]||'60';const q=new URLSearchParams({symbol,interval,theme:'dark',style:'1',locale:'ar',toolbarbg:'#090e16',hide_top_toolbar:'false',hide_side_toolbar:'false',allow_symbol_change:'true',save_image:'true',withdateranges:'true',details:'true',hotlist:'false',calendar:'false'});frame.src='https://www.tradingview.com/widgetembed/?'+q.toString();}
function initChart(){
 const host=$('chart');
 if(!window.LightweightCharts){host.textContent='تعذر تحميل مكتبة الرسم. تحقق من اتصال الإنترنت.';return;}
 chart=LightweightCharts.createChart(host,{width:host.clientWidth,height:host.clientHeight,layout:{background:{color:'#0b121b'},textColor:'#b7c5d6',fontFamily:'Cairo,Arial'},grid:{vertLines:{color:'#1b2a39'},horzLines:{color:'#1b2a39'}},rightPriceScale:{borderColor:'#334456'},timeScale:{borderColor:'#334456',timeVisible:true},crosshair:{mode:0}});
 series=chart.addCandlestickSeries({upColor:'#25d6a0',downColor:'#ff7185',borderUpColor:'#25d6a0',borderDownColor:'#ff7185',wickUpColor:'#25d6a0',wickDownColor:'#ff7185'});
 resizeObserver=new ResizeObserver(()=>chart.applyOptions({width:host.clientWidth,height:host.clientHeight}));resizeObserver.observe(host);
}
async function load(symbol,tf){
 const ticker=SYMBOLS[symbol].ticker,range=tf==='60m'?'2y':'60d';
 const url='https://query1.finance.yahoo.com/v8/finance/chart/'+encodeURIComponent(ticker)+'?range='+range+'&interval='+tf;
 const res=await fetch(url,{cache:'no-store'});if(!res.ok)throw Error('مصدر البيانات رفض الطلب (HTTP '+res.status+').');
 const j=await res.json(),r=j.chart?.result?.[0];if(!r)throw Error(j.chart?.error?.description||'لم تصل بيانات من المصدر.');
 const q=r.indicators?.quote?.[0],ts=r.timestamp||[];
 if(!q)throw Error('استجابة مصدر البيانات غير مكتملة.');
 const rows=ts.map((time,i)=>({time,open:q.open?.[i],high:q.high?.[i],low:q.low?.[i],close:q.close?.[i]}))
  .filter(c=>[c.time,c.open,c.high,c.low,c.close].every(v=>v!==null&&v!==undefined&&Number.isFinite(Number(v))))
  .map(c=>({...c,open:Number(c.open),high:Number(c.high),low:Number(c.low),close:Number(c.close)}))
  .filter(c=>c.high>=c.low&&c.open>0&&c.close>0);
 const unique=[...new Map(rows.map(c=>[c.time,c])).values()].sort((a,b)=>a.time-b.time);
 if(unique.length<100)throw Error('عدد الشموع غير كافٍ. وصل '+unique.length+' فقط.');
 // Exclude the current candle so the analysis does not use a still-forming bar.
 return unique.slice(0,-1);
}
function clearLines(){if(series)lines.forEach(l=>series.removePriceLine(l));lines=[];}
function saveHistory(signal,symbol,tf,lv,time){
 if(!signal||signal.direction==='WAIT')return;
 const key=[symbol,tf,time,signal.direction].join('|');if(key===lastSignalKey)return;lastSignalKey=key;
 const row={key,symbol,tf,direction:signal.direction,entry:lv.entry,stop:lv.stop,tp1:lv.tp1,tp2:lv.tp2,tp3:lv.tp3,at:new Date(time*1000).toISOString()};
 let history=[];try{history=JSON.parse(localStorage.getItem('radfan_signal_history')||'[]');}catch(_){}
 if(!history.some(x=>x.key===key)){history.unshift(row);history=history.slice(0,50);localStorage.setItem('radfan_signal_history',JSON.stringify(history));}
 renderHistory();
 if(('Notification'in window)&&Notification.permission==='granted')new Notification('Radfan Trade AI PRO — '+signal.direction,{body:SYMBOLS[symbol].label+' | Entry '+fmt(lv.entry)+' | SL '+fmt(lv.stop)+' | TP1 '+fmt(lv.tp1)});
}
function renderHistory(){
 let history=[];try{history=JSON.parse(localStorage.getItem('radfan_signal_history')||'[]');}catch(_){}
 $('history').innerHTML=history.length?history.slice(0,12).map(x=>'<div class="tf"><span>'+x.symbol+' · '+tfName[x.tf]+' · '+new Date(x.at).toLocaleString('ar')+'</span><b class="'+(x.direction==='BUY'?'green':'red')+'">'+x.direction+' @ '+fmt(x.entry)+'</b></div>').join(''):'<p class="muted">لا توجد إشارات محفوظة بعد.</p>';
}
function drawLevels(lv){
 clearLines();if(!lv||!series)return;
 const specs=[['الدخول',lv.entry,'#55a8ff'],['وقف الخسارة',lv.stop,'#ff7185'],['TP1',lv.tp1,'#25d6a0'],['TP2',lv.tp2,'#25d6a0'],['TP3',lv.tp3,'#25d6a0']];
 specs.forEach(([title,price,color])=>lines.push(series.createPriceLine({price,color,lineWidth:2,lineStyle:2,axisLabelVisible:true,title})));
}
function showAnalysis(x,frames,symbol,tf){
 const alignedBuy=['5m','15m','60m'].every(t=>frames[t]?.direction==='BUY');
 const alignedSell=['5m','15m','60m'].every(t=>frames[t]?.direction==='SELL');
 const direction=alignedBuy&&x.direction==='BUY'?'BUY':alignedSell&&x.direction==='SELL'?'SELL':'WAIT';
 const signal={...x,direction},lv=window.RadfanEngine.levels(signal);
 $('signal').className='signal '+(direction==='BUY'?'buy':direction==='SELL'?'sell':'wait');
 $('direction').textContent=direction==='WAIT'?'انتظار':direction;
 $('score').textContent=direction==='WAIT'?'لا يوجد توافق':('شروط متوافقة: '+(direction==='BUY'?x.buyScore:x.sellScore));
 $('reason').textContent=direction==='WAIT'?'لا تظهر إشارة إلا عند توافق M5 وM15 وH1 واجتياز شروط التحليل.':(x.reasons.join(' • ')||'توافق فني متعدد الشروط.');
 $('entry').textContent=fmt(lv?.entry);$('stop').textContent=fmt(lv?.stop);
 ['tp1','tp2','tp3'].forEach((id,i)=>$(id).textContent=fmt(lv?.['tp'+(i+1)]));
 $('price').textContent=fmt(x.price);$('rsi').textContent=fmt(x.rsi);$('atr').textContent=fmt(x.atr);$('frame').textContent=tfName[tf];
 $('structure').textContent=x.bos+' / '+x.choch;$('liquidity').textContent=x.sweep;
 $('fvg').textContent=x.fvg;$('ifvg').textContent=x.ifvg;$('equalLevels').textContent=x.equalLevels;$('displacement').textContent=x.displacement;$('zone').textContent=x.premiumDiscount;$('ob').textContent=x.orderBlock?fmt(x.orderBlock.low)+' — '+fmt(x.orderBlock.high):'—';
 $('candle').textContent=x.pattern;$('fib').textContent=x.fib?Object.entries(x.fib.levels).map(([k,v])=>k+': '+fmt(v)).join(' | '):'—';
 $('frames').innerHTML=['5m','15m','60m'].map(t=>{const d=frames[t]?.direction||'غير متاح';return '<div class="tf"><span>'+tfName[t]+'</span><b class="'+(d==='BUY'?'green':d==='SELL'?'red':'')+'">'+d+'</b></div>';}).join('');
 if(series){series.setData(x.rows.map(c=>({time:c.time,open:c.open,high:c.high,low:c.low,close:c.close})));series.setMarkers(direction==='WAIT'?[]:[{time:x.time,position:direction==='SELL'?'aboveBar':'belowBar',color:direction==='BUY'?'#25d6a0':'#ff7185',shape:direction==='SELL'?'arrowDown':'arrowUp',text:'إشارة '+direction}]);chart.timeScale().fitContent();}
 drawLevels(lv);saveHistory(signal,symbol,tf,lv,x.time);
 $('status').textContent='تم التحليل · '+SYMBOLS[symbol].label+' · آخر شمعة مكتملة '+new Date(x.time*1000).toLocaleString('ar');
}
async function refresh(){
 const symbol=$('symbol').value,tf=$('tf').value,btn=$('refresh');btn.disabled=true;
 $('status').textContent='جارٍ جلب الشموع المكتملة وتحليل الأطر M5 وM15 وH1…';
 try{
  const frames={};for(const t of ['5m','15m','60m']){const rows=await load(symbol,t);frames[t]=window.RadfanEngine.analyze(rows);}
  const selected=frames[tf];showAnalysis(selected,frames,symbol,tf);lastData={symbol,tf,frames};
 }catch(e){$('status').textContent='تعذر التحديث: '+e.message+' — لا تستخدم سعراً غير متحقق منه لاتخاذ قرار.';}
 finally{btn.disabled=false;}
}
$('refresh').addEventListener('click',refresh);
$('tf').addEventListener('change',()=>{updateTradingView();refresh();});$('symbol').addEventListener('change',()=>{updateTradingView();refresh();});
$('notify').addEventListener('click',async()=>{if(!('Notification'in window)){alert('المتصفح لا يدعم إشعارات الويب.');return;}const p=await Notification.requestPermission();$('notify').textContent=p==='granted'?'التنبيهات مفعّلة':'تفعيل التنبيهات';});
$('clearHistory').addEventListener('click',()=>{localStorage.removeItem('radfan_signal_history');renderHistory();});
initChart();updateTradingView();renderHistory();$('notify').textContent=('Notification'in window&&Notification.permission==='granted')?'التنبيهات مفعّلة':'تفعيل التنبيهات';
refresh();setInterval(refresh,60000);
})();