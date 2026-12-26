const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const context = { window: {} };
vm.runInNewContext(fs.readFileSync('radfan-trade-ai-pro/analysis-engine.js','utf8'), context);
const engine = context.window.RadfanEngine;
function sampleCandles(n=180) {
  const rows=[]; let price=2300;
  for(let i=0;i<n;i++){const open=price;price=2300+i*0.02+5*Math.sin(i/5);rows.push({time:1700000000+i*3600,open,close:price,high:Math.max(open,price)+0.8+(i%3)*0.07,low:Math.min(open,price)-0.8-((i*7)%3)*0.07});}
  return rows;
}
test('analysis returns documented structure on valid candles',()=>{
  const result=engine.analyze(sampleCandles());
  assert.ok(['BUY','SELL','WAIT'].includes(result.direction));
  assert.ok(Number.isFinite(result.price));
  assert.ok(Number.isFinite(result.atr)&&result.atr>0);
  assert.ok(result.fib&&result.fib.levels['0.618']>0);
  assert.ok(Array.isArray(result.reasons));
  assert.ok(typeof result.equalLevels==='string');
  assert.ok(typeof result.displacement==='string');
  assert.ok(typeof result.ifvg==='string');
  assert.ok(typeof result.premiumDiscount==='string');
});
test('insufficient candles are rejected clearly',()=>assert.throws(()=>engine.analyze(sampleCandles(40)),/80/));
test('risk levels are ordered correctly for BUY and SELL',()=>{
  const base=engine.analyze(sampleCandles());
  const buy=engine.levels({...base,direction:'BUY'}),sell=engine.levels({...base,direction:'SELL'});
  assert.ok(buy.stop<buy.entry&&buy.entry<buy.tp1&&buy.tp1<buy.tp2&&buy.tp2<buy.tp3);
  assert.ok(sell.tp3<sell.tp2&&sell.tp2<sell.tp1&&sell.tp1<sell.entry&&sell.entry<sell.stop);
});
test('MT5 signal expert has no trade execution functions',()=>{
  const source=fs.readFileSync('radfan-trade-ai-pro/MQL5/Experts/Radfan_Trade_AI_PRO.mq5','utf8');
  assert.doesNotMatch(source,/\b(OrderSend|CTrade|PositionClose|OrderModify)\b|\.Buy\s*\(|\.Sell\s*\(/);
  assert.match(source,/SIGNAL-ONLY SAFE MODE/);
});
