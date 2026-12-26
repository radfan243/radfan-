(() => {
'use strict';
const $=id=>document.getElementById(id);
let chart=null,candleSeries=null,lastRows=[];
const fmt=n=>Number.isFinite(n)?n.toFixed(2):'—';
function initChart(){
 const host=$('chart');if(!window.LightweightCharts){host.textContent='تعذر تحميل مكتبة الرسم. تحقق من الإنترنت.';return;}
 chart=LightweightCharts.createChart(host,{width:host.clientWidth,height:host.clientHeight,layout:{background:{color:'#0b121b'},textColor:'#b7c5d6',fontFamily:'Cairo,Arial'},grid:{vertLines:{color:'#1b2a39'},horzLines:{color:'#1b2a39'}},rightPriceScale:{borderColor:'#334456'},timeScale:{borderColor:'#334456',timeVisible:true},crosshair:{mode:0}});
 candleSeries=chart.addCandlestickSeries({upColor:'#25d6a0',downColor:'#ff7185',borderUpColor:'#25d6a0',borderDownColor:'#ff7185',wickUpColor:'#25d6a0',wickDownColor:'#ff7185'});
 new ResizeObserver(()=>chart.applyOptions({width:host.clientWidth,height:host.clientHeight})).observe(host);
}
const ema=(a,p)=>{if(a.length<p)return null;let v=a.slice(0,p).reduce((x,y)=>x+y,0)/p,k=2/(p+1);for(let i=p;i<a.length;i++)v=a[i]*k+v*(1-k);return v;};
function rsi(a,p=14){if(a.length<=p)return null;let g=0,l=0;for(let i=1;i<=p;i++){let d=a[i]-a[i-1];g+=Math.max(0,d);l+=Math.max(0,-d);}g/=p;l/=p;for(let i=p+1;i<a.length;i++){let d=a[i]-a[i-1];g=(g*(p-1)+Math.max(0,d))/p;l=(l*(p-1)+Math.max(0,-d))/p;}return l===0?100:100-100/(1+g/l);}
function atr(rows,p=14){if(rows.length<=p)return null;let tr=[];for(let i=1;i<rows.length;i++){let c=rows[i],q=rows[i-1];tr.push(Math.max(c.high-c.low,Math.abs(c.high-q.close),Math.abs(c.low-q.close)));}let v=tr.slice(0,p).reduce((x,y)=>x+y,0)/p;for(let i=p;i<tr.length;i++)v=(v*(p-1)+tr[i])/p;return v;}
async function load(tf){
 const range=tf==='60m'?'2y':'60d',url='https://query1.finance.yahoo.com/v8/finance/chart/XAUUSD%3DX?range='+range+'&interval='+tf;
 const res=await fetch(url,{cache:'no-store'});if(!res.ok)throw Error('مصدر الأسعار غير متاح (HTTP '+res.status+')');
 const j=await res.json(),r=j.chart?.result?.[0];if(!r)throw Error(j.chart?.error?.description||'لا توجد بيانات');
 const q=r.indicators.quote[0],ts=r.timestamp||[],rows=ts.map((time,i)=>({time,open:+q.open[i],high:+q.high[i],low:+q.low[i],close:+q.close[i]})).filter(c=>[c.time,c.open,c.high,c.low,c.close].every(Number.isFinite));
 if(rows.length<80)throw Error('البيانات المتاحة غير كافية للتحليل');return rows;
}
function calc(rows){
 const closed=rows.slice(0,-1),cl=closed.map(x=>x.close),last=closed.at(-1),e20=ema(cl,20),e50=ema(cl,50),r=rsi(cl),a=atr(closed),prev=closed.slice(-21,-1),hi=Math.max(...prev.map(x=>x.high)),lo=Math.min(...prev.map(x=>x.low));
 const up=e20>e50&&last.close>e20&&r>=52&&r<=75&&last.close>hi,down=e20<e50&&last.close<e20&&r<=48&&r>=25&&last.close<lo;
 return {direction:up?'BUY':down?'SELL':'WAIT',entry:last.close,rsi:r,atr:a,e20,e50,last,hi,lo,rows:closed};
}
function setFrameUI(results){
 $('frames').innerHTML=['5m','15m','60m'].map((tf)=>{let x=results[tf],d=x?.direction||'غير متاح';return '<div class="tf"><span>'+({5m:'M5',15m:'M15','60m':'H1'}[tf])+'</span><b class="'+(d==='BUY'?'green':d==='SELL'?'red':'')+'">'+d+'</b></div>';}).join('');
}
function display(x,frames,tf){
 const alignedBuy=frames['60m']?.direction==='BUY'&&frames['15m']?.direction==='BUY'&&frames['5m']?.direction==='BUY';
 const alignedSell=frames['60m']?.direction==='SELL'&&frames['15m']?.direction==='SELL'&&frames['5m']?.direction==='SELL';
 const dir=alignedBuy?'BUY':alignedSell?'SELL':'WAIT',risk=x.atr*1.5,entry=x.entry,stop=dir==='BUY'?entry-risk:dir==='SELL'?entry+risk:null,targets=dir==='BUY'?[entry+risk,entry+2*risk,entry+3*risk]:dir==='SELL'?[entry-risk,entry-2*risk,entry-3*risk]:[];
 $('signal').className='signal '+(dir==='BUY'?'buy':dir==='SELL'?'sell':'wait');$('direction').textContent=dir==='WAIT'?'انتظار':dir;$('score').textContent=dir==='WAIT'?'لا يوجد توافق':'توافق 3/3';$('reason').textContent=dir==='WAIT'?'لا توجد إشارة إلا عند توافق M5 وM15 وH1 مع شروط الاختراق وإغلاق الشمعة.':'توافق الاتجاه والاختراق على الأطر الثلاثة بعد إغلاق الشموع.';
 $('entry').textContent=fmt(dir==='WAIT'?null:entry);$('stop').textContent=fmt(stop);['tp1','tp2','tp3'].forEach((id,i)=>$(id).textContent=fmt(targets[i]));$('frame').textContent=({5m:'M5',15m:'M15','60m':'H1'}[tf]);$('price').textContent=fmt(entry);$('rsi').textContent=fmt(x.rsi);$('atr').textContent=fmt(x.atr);
 if(candleSeries)candleSeries.setData(x.rows.map(c=>({time:c.time,open:c.open,high:c.high,low:c.low,close:c.close})));
}
async function refresh(){
 $('status').textContent='جارٍ تحميل بيانات الذهب وتحليل M5 وM15 وH1…';$('refresh').disabled=true;
 try{
  const frames={};for(const tf of ['5m','15m','60m']){const rows=await load(tf);frames[tf]=calc(rows);}
  const selected=$('tf').value;display(frames[selected],frames,selected);setFrameUI(frames);
  const t=frames[selected].last.time;$('status').textContent='تم التحديث · آخر شمعة مكتملة: '+new Date(t*1000).toLocaleString('ar'); 
 }catch(e){$('status').textContent='تعذر التحديث: '+e.message+' — قد يمنع المتصفح الوصول للمصدر العام.';}
 finally{$('refresh').disabled=false;}
}
initChart();$('refresh').addEventListener('click',refresh);$('tf').addEventListener('change',refresh);
})();
