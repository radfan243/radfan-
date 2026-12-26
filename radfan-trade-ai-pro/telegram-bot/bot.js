'use strict';
const TelegramBot = require('node-telegram-bot-api');
const { analyze, levels } = require('../analysis-engine');
const fs = require('node:fs');
const path = require('node:path');
const TOKEN = process.env.TELEGRAM_BOT_TOKEN;
if (!TOKEN) { console.error('Missing TELEGRAM_BOT_TOKEN environment variable.'); process.exit(1); }
const bot = new TelegramBot(TOKEN, { polling: true });
const SYMBOLS = { XAUUSD:{label:'الذهب XAUUSD',yahoo:'XAUUSD=X',digits:2}, EURUSD:{label:'اليورو EURUSD',yahoo:'EURUSD=X',digits:5}, BTCUSD:{label:'البيتكوين BTCUSD',yahoo:'BTC-USD',digits:2} };
const STORE = process.env.SUBSCRIBERS_FILE || path.join(__dirname,'subscribers.json');
const subscribers = new Set();
try { if (fs.existsSync(STORE)) { const saved=JSON.parse(fs.readFileSync(STORE,'utf8')); if(Array.isArray(saved)) saved.forEach(id=>subscribers.add(String(id))); } } catch(e) { console.warn('Could not read subscribers:',e.message); }
function saveSubscribers(){ try { fs.writeFileSync(STORE,JSON.stringify([...subscribers]),{mode:0o600}); } catch(e){ console.warn('Could not persist subscriptions:',e.message); } }
const fmt=(n,d)=>Number(n).toFixed(d);
const mainKeyboard={inline_keyboard:[[{text:'🥇 الذهب XAUUSD',callback_data:'asset:XAUUSD'}],[{text:'💶 اليورو EURUSD',callback_data:'asset:EURUSD'}],[{text:'₿ البيتكوين BTCUSD',callback_data:'asset:BTCUSD'}],[{text:'🔔 تفعيل التنبيهات',callback_data:'alerts:on'},{text:'🔕 إيقاف التنبيهات',callback_data:'alerts:off'}]]};
async function getCandles(symbol,interval){
 const url=new URL('https://query1.finance.yahoo.com/v8/finance/chart/'+encodeURIComponent(symbol));
 url.searchParams.set('range',interval==='1h'?'1mo':'5d'); url.searchParams.set('interval',interval);
 const response=await fetch(url,{headers:{'User-Agent':'Mozilla/5.0 RadfanTradeAI/1.0'},signal:AbortSignal.timeout(15000)});
 if(!response.ok) throw new Error('مصدر الأسعار لم يستجب ('+response.status+').');
 const payload=await response.json(), result=payload?.chart?.result?.[0];
 if(!result) throw new Error(payload?.chart?.error?.description||'لم تصل بيانات السوق.');
 const q=result.indicators?.quote?.[0]; if(!q) throw new Error('بيانات الشموع غير مكتملة.');
 const rows=[]; for(let i=0;i<(result.timestamp||[]).length;i++){const o=q.open?.[i],h=q.high?.[i],l=q.low?.[i],c=q.close?.[i]; if([o,h,l,c].every(Number.isFinite)) rows.push({time:result.timestamp[i],open:o,high:h,low:l,close:c,volume:q.volume?.[i]||0});}
 if(rows.length) rows.pop(); if(rows.length<80) throw new Error('البيانات المتاحة غير كافية للتحليل على '+interval+'.'); return rows;
}
async function getAnalysis(asset){
 const market=SYMBOLS[asset];
 const frames=await Promise.all(['5m','15m','1h'].map(async tf=>({tf,result:analyze(await getCandles(market.yahoo,tf))})));
 const dirs=frames.map(x=>x.result.direction); const direction=dirs.every(x=>x==='BUY')?'BUY':dirs.every(x=>x==='SELL')?'SELL':'WAIT';
 const base=frames.find(x=>x.tf==='1h').result; const computed=direction==='WAIT'?null:levels({...base,direction});
 return {market,frames,direction,base,computed};
}
function formatAnalysis(result){
 const d=result.market.digits,names={BUY:'🟢 شراء BUY',SELL:'🔴 بيع SELL',WAIT:'🟡 انتظار WAIT'};
 let out='📊 *Radfan Trade AI PRO*\n'+result.market.label+'\n\n*الإشارة الحالية: '+names[result.direction]+'*\n\n*توافق الأطر الزمنية:*\n'+result.frames.map(x=>x.tf+': '+x.result.direction).join('\n')+'\n';
 if(result.computed){const l=result.computed;out+='\n*مستويات مرجعية من إطار H1:*\nالدخول: `'+fmt(l.entry,d)+'`\nوقف الخسارة SL: `'+fmt(l.stop,d)+'`\nالهدف TP1: `'+fmt(l.tp1,d)+'`\nالهدف TP2: `'+fmt(l.tp2,d)+'`\nالهدف TP3: `'+fmt(l.tp3,d)+'`\n';} else out+='\nلا توجد إشارة متوافقة الآن؛ انتظر.\n';
 const reasons=result.base.reasons||[]; if(reasons.length) out+='\n*ملاحظات H1:*\n'+reasons.slice(0,5).map(x=>'• '+x).join('\n')+'\n';
 return out+'\n⏱ المصدر: Yahoo Finance العام، وليس سعر OneRoyal/MT5 المباشر وقد يتأخر أو يختلف.\n⚠️ مستويات مرجعية تجريبية وليست ضمان ربح. تحقق من السعر والسبريد في منصتك.';
}
async function sendAnalysis(chatId,asset){const m=await bot.sendMessage(chatId,'⏳ جارٍ جلب الشموع وتحليل M5 وM15 وH1...');try{const r=await getAnalysis(asset);await bot.editMessageText(formatAnalysis(r),{chat_id:chatId,message_id:m.message_id,parse_mode:'Markdown'});}catch(e){await bot.editMessageText('تعذر التحليل حالياً: '+e.message+'\nجرّب بعد قليل.',{chat_id:chatId,message_id:m.message_id});}}
bot.onText(/^\/start(?:@\w+)?$/,msg=>bot.sendMessage(msg.chat.id,'أهلاً بك في Radfan Trade AI PRO 🤖\nاختر السوق ثم اطلب التحليل. إشارات فقط دون تنفيذ صفقات.',{reply_markup:mainKeyboard}));
bot.onText(/^\/help(?:@\w+)?$/,msg=>bot.sendMessage(msg.chat.id,'/start القائمة\n/analyze XAUUSD أو EURUSD أو BTCUSD\n/alerts_on تفعيل التنبيهات\n/alerts_off إيقافها')));
bot.onText(/^\/analyze(?:@\w+)?(?:\s+([A-Za-z0-9]+))?$/, (msg,match)=>{const a=(match[1]||'XAUUSD').toUpperCase();if(!SYMBOLS[a])return bot.sendMessage(msg.chat.id,'اختر XAUUSD أو EURUSD أو BTCUSD.');return sendAnalysis(msg.chat.id,a);});
bot.onText(/^\/alerts_on(?:@\w+)?$/,msg=>{subscribers.add(String(msg.chat.id));saveSubscribers();bot.sendMessage(msg.chat.id,'🔔 تم تفعيل التنبيهات.');});
bot.onText(/^\/alerts_off(?:@\w+)?$/,msg=>{subscribers.delete(String(msg.chat.id));saveSubscribers();bot.sendMessage(msg.chat.id,'🔕 تم إيقاف التنبيهات.');});
bot.on('callback_query',async q=>{const [a,v]=String(q.data||'').split(':');await bot.answerCallbackQuery(q.id);if(a==='asset'&&SYMBOLS[v])return bot.sendMessage(q.message.chat.id,'اختر تحليل الآن:',{reply_markup:{inline_keyboard:[[{text:'🔍 تحليل الآن',callback_data:'analyze:'+v}],[{text:'⬅️ القائمة',callback_data:'menu'}]]}});if(a==='analyze'&&SYMBOLS[v])return sendAnalysis(q.message.chat.id,v);if(a==='menu')return bot.sendMessage(q.message.chat.id,'اختر السوق:',{reply_markup:mainKeyboard});if(a==='alerts'){if(v==='on')subscribers.add(String(q.message.chat.id));else subscribers.delete(String(q.message.chat.id));saveSubscribers();return bot.sendMessage(q.message.chat.id,v==='on'?'🔔 تم تفعيل التنبيهات.':'🔕 تم إيقاف التنبيهات.');}});
const lastSignal=new Map();
async function checkAlerts(){for(const asset of Object.keys(SYMBOLS)){try{const r=await getAnalysis(asset);if(r.direction==='WAIT')continue;const key=asset+':'+r.direction+':'+r.base.time;if(lastSignal.get(asset)===key)continue;lastSignal.set(asset,key);for(const id of subscribers){try{await bot.sendMessage(id,'🚨 *تنبيه إشارة جديدة*\n'+formatAnalysis(r),{parse_mode:'Markdown'});}catch(e){console.warn('Alert delivery failed:',e.message);}}}catch(e){console.warn('Alert check failed:',asset,e.message);}}}
setInterval(checkAlerts,5*60*1000);
bot.on('polling_error',e=>console.error('Telegram polling error:',e.message)); bot.on('error',e=>console.error('Telegram error:',e.message));
console.log('Radfan Trade AI PRO Telegram bot started — signal-only.');
