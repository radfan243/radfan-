/* Radfan Trade AI PRO — deterministic technical analysis only. No order execution. */
(() => {
  'use strict';
  const finite = Number.isFinite;
  const ema = (a,p) => {
    if(a.length<p) return null;
    let v=a.slice(0,p).reduce((s,x)=>s+x,0)/p, k=2/(p+1);
    for(let i=p;i<a.length;i++) v=a[i]*k+v*(1-k);
    return v;
  };
  const rsi = (a,p=14) => {
    if(a.length<=p) return null;
    let g=0,l=0;
    for(let i=1;i<=p;i++){const d=a[i]-a[i-1];g+=Math.max(0,d);l+=Math.max(0,-d);}
    g/=p;l/=p;
    for(let i=p+1;i<a.length;i++){const d=a[i]-a[i-1];g=(g*(p-1)+Math.max(0,d))/p;l=(l*(p-1)+Math.max(0,-d))/p;}
    return l===0?100:100-100/(1+g/l);
  };
  const atr = (rows,p=14) => {
    if(rows.length<=p) return null;
    const tr=[];
    for(let i=1;i<rows.length;i++){const c=rows[i],q=rows[i-1];tr.push(Math.max(c.high-c.low,Math.abs(c.high-q.close),Math.abs(c.low-q.close)));}
    let v=tr.slice(0,p).reduce((s,x)=>s+x,0)/p;
    for(let i=p;i<tr.length;i++)v=(v*(p-1)+tr[i])/p;
    return v;
  };
  function pivots(rows,left=3,right=3){
    const highs=[],lows=[];
    for(let i=left;i<rows.length-right;i++){
      let hi=true,lo=true;
      for(let j=i-left;j<=i+right;j++){if(j===i)continue;if(rows[j].high>=rows[i].high)hi=false;if(rows[j].low<=rows[i].low)lo=false;}
      if(hi)highs.push({i,price:rows[i].high,time:rows[i].time});
      if(lo)lows.push({i,price:rows[i].low,time:rows[i].time});
    }
    return {highs,lows};
  }
  function candlePattern(rows){
    if(rows.length<3)return 'غير كافٍ';
    const c=rows.at(-1),p=rows.at(-2),q=rows.at(-3);
    const body=Math.abs(c.close-c.open),range=Math.max(c.high-c.low,1e-12),upper=c.high-Math.max(c.open,c.close),lower=Math.min(c.open,c.close)-c.low;
    if(body/range<0.08)return 'Doji';
    if(lower>=body*2.2 && upper<=body*0.8 && c.close>c.open)return 'Hammer';
    if(upper>=body*2.2 && lower<=body*0.8 && c.close<c.open)return 'Shooting Star';
    if(c.close>c.open&&p.close<p.open&&c.close>=p.open&&c.open<=p.close)return 'Bullish Engulfing';
    if(c.close<p.open&&p.close>p.open&&c.open>=p.close&&c.close<=p.open)return 'Bearish Engulfing';
    if(q.close<q.open&&Math.abs(p.close-p.open)<Math.abs(q.close-q.open)*0.45&&c.close>c.open&&c.close>(q.open+q.close)/2)return 'Morning Star';
    if(q.close>q.open&&Math.abs(p.close-p.open)<Math.abs(q.close-q.open)*0.45&&c.close<p.open&&c.close<(q.open+q.close)/2)return 'Evening Star';
    return 'لا يوجد نموذج واضح';
  }
  function analyze(input){
    const rows=input.filter(x=>[x.time,x.open,x.high,x.low,x.close].every(finite));
    if(rows.length<80)throw new Error('يلزم 80 شمعة مكتملة على الأقل.');
    const closes=rows.map(x=>x.close),last=rows.at(-1),prev=rows.slice(-21,-1);
    const e20=ema(closes,20),e50=ema(closes,50),rv=rsi(closes),av=atr(rows),sw=pivots(rows);
    const ph=sw.highs.at(-1),ph2=sw.highs.at(-2),pl=sw.lows.at(-1),pl2=sw.lows.at(-2);
    const priorHigh=Math.max(...prev.map(x=>x.high)),priorLow=Math.min(...prev.map(x=>x.low));
    const sweepHigh=last.high>priorHigh&&last.close<priorHigh;
    const sweepLow=last.low<priorLow&&last.close>priorLow;
    const a=rows.at(-3),b=rows.at(-2),c=last;
    const bullFvg=c.low>a.high, bearFvg=c.high<a.low;
    let ifvg='—';
    for(let i=rows.length-4;i>=Math.max(2,rows.length-14);i--){
      const older=rows[i-2],formed=rows[i];
      if(formed.low>older.high && last.close<older.high){ifvg='IFVG هابط';break;}
      if(formed.high<older.low && last.close>older.low){ifvg='IFVG صاعد';break;}
    }
    const eqTolerance=Math.max((av||0)*0.15,Math.abs(last.close)*0.00015);
    const equalHighs=!!(ph&&ph2&&Math.abs(ph.price-ph2.price)<=eqTolerance);
    const equalLows=!!(pl&&pl2&&Math.abs(pl.price-pl2.price)<=eqTolerance);
    const body=Math.abs(last.close-last.open);
    const displacementUp=!!(av&&body>=av*0.8&&last.close>last.open&&(last.high-last.close)<=body*0.35);
    const displacementDown=!!(av&&body>=av*0.8&&last.close<last.open&&(last.close-last.low)<=body*0.35);
    const swingTop=ph&&pl?Math.max(ph.price,pl.price):null;
    const swingBottom=ph&&pl?Math.min(ph.price,pl.price):null;
    const premiumDiscount=swingTop!==null&&swingBottom!==null?(last.close>=(swingTop+swingBottom)/2?'Premium':'Discount'):'—';
    let bullOB=null,bearOB=null;
    if(ph&&last.close>ph.price){for(let i=rows.length-2;i>=Math.max(0,rows.length-12);i--){if(rows[i].close<rows[i].open){bullOB={low:rows[i].low,high:rows[i].high};break;}}}
    if(pl&&last.close<pl.price){for(let i=rows.length-2;i>=Math.max(0,rows.length-12);i--){if(rows[i].close>rows[i].open){bearOB={low:rows[i].low,high:rows[i].high};break;}}}
    const up=e20>e50&&last.close>e20,down=e20<e50&&last.close<e20;
    const bosUp=!!ph&&last.close>ph.price,bosDown=!!pl&&last.close<pl.price;
    const trendBefore=ph&&pl&&ph2&&pl2?(ph.price>ph2.price&&pl.price>pl2.price?'UP':ph.price<ph2.price&&pl.price<pl2.price?'DOWN':'RANGE'):'UNKNOWN';
    const chochUp=trendBefore==='DOWN'&&bosUp,chochDown=trendBefore==='UP'&&bosDown;
    const pattern=candlePattern(rows);
    const buyReasons=[],sellReasons=[];
    if(up){buyReasons.push('EMA20 أعلى EMA50 والسعر فوقهما');}
    if(down){sellReasons.push('EMA20 أسفل EMA50 والسعر تحتهما');}
    if(rv!==null&&rv>=50&&rv<=72)buyReasons.push('زخم RSI إيجابي');
    if(rv!==null&&rv<=50&&rv>=28)sellReasons.push('زخم RSI سلبي');
    if(bosUp||chochUp)buyReasons.push(chochUp?'CHoCH صاعد':'BOS صاعد');
    if(bosDown||chochDown)sellReasons.push(chochDown?'CHoCH هابط':'BOS هابط');
    if(sweepLow)buyReasons.push('سحب سيولة أسفل قاع سابق ثم إغلاق فوقه');
    if(sweepHigh)sellReasons.push('سحب سيولة أعلى قمة سابقة ثم إغلاق تحتها');
    if(bullFvg)buyReasons.push('FVG صاعد حديث');
    if(displacementUp)buyReasons.push('شمعة اندفاع صاعدة Displacement');
    if(ifvg==='IFVG صاعد')buyReasons.push('انعكاس فجوة IFVG صاعد');
    if(bearFvg)sellReasons.push('FVG هابط حديث');
    if(displacementDown)sellReasons.push('شمعة اندفاع هابطة Displacement');
    if(ifvg==='IFVG هابط')sellReasons.push('انعكاس فجوة IFVG هابط');
    if(bullOB)buyReasons.push('منطقة Order Block صاعدة مرصودة');
    if(bearOB)sellReasons.push('منطقة Order Block هابطة مرصودة');
    if(['Hammer','Bullish Engulfing','Morning Star'].includes(pattern))buyReasons.push('نموذج شموع انعكاسي صاعد: '+pattern);
    if(['Shooting Star','Bearish Engulfing','Evening Star'].includes(pattern))sellReasons.push('نموذج شموع انعكاسي هابط: '+pattern);
    const buyScore=buyReasons.length,sellScore=sellReasons.length;
    const direction=buyScore>=4&&buyScore>sellScore?'BUY':sellScore>=4&&sellScore>buyScore?'SELL':'WAIT';
    let fib=null;
    if(ph&&pl){const high=ph.price,low=pl.price,span=high-low;fib={low,high,levels:{'0.236':high-span*.236,'0.382':high-span*.382,'0.5':high-span*.5,'0.618':high-span*.618,'0.786':high-span*.786}};}
    return {direction,buyScore,sellScore,entry:last.close,price:last.close,rsi:rv,atr:av,ema20:e20,ema50:e50,pattern,bos:bosUp?'BOS صاعد':bosDown?'BOS هابط':'—',choch:chochUp?'CHoCH صاعد':chochDown?'CHoCH هابط':'—',sweep:sweepLow?'سحب سيولة من القيعان':sweepHigh?'سحب سيولة من القمم':'—',equalLevels:equalHighs?'قمم متساوية EQH':equalLows?'قيعان متساوية EQL':'—',displacement:displacementUp?'اندفاع صاعد':displacementDown?'اندفاع هابط':'—',ifvg,premiumDiscount,fvg:bullFvg?'FVG صاعد':bearFvg?'FVG هابط':'—',orderBlock:bullOB||bearOB,fib,high:ph?.price??null,low:pl?.price??null,priorHigh,priorLow,reasons:direction==='BUY'?buyReasons:direction==='SELL'?sellReasons:[...buyReasons,...sellReasons].slice(0,4),time:last.time,rows};
  }
  function levels(x){
    if(!x||x.direction==='WAIT'||!x.atr)return null;
    const buy=x.direction==='BUY',entry=x.entry,stop=buy?Math.min(x.low??entry-x.atr*1.5,entry-x.atr*1.2):Math.max(x.high??entry+x.atr*1.5,entry+x.atr*1.2);
    const risk=Math.abs(entry-stop);
    return {entry,stop,tp1:entry+(buy?1:-1)*risk,tp2:entry+(buy?2:-2)*risk,tp3:entry+(buy?3:-3)*risk,risk};
  }
  const api={analyze,levels,ema,rsi,atr};
  if (typeof module !== 'undefined' && module.exports) module.exports=api;
  if (typeof window !== 'undefined') window.RadfanEngine=api;
})();