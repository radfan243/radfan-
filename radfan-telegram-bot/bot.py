"""Radfan Trade AI PRO Telegram signal bot. Read-only; never places trades."""
import json
import logging
import os
import urllib.request
from pathlib import Path

from telegram import InlineKeyboardButton, InlineKeyboardMarkup, Update
from telegram.ext import Application, CallbackQueryHandler, CommandHandler, ContextTypes

logging.basicConfig(level=logging.INFO)
log = logging.getLogger("radfan-bot")

TOKEN = os.environ["TELEGRAM_BOT_TOKEN"].strip()
SIGNALS_URL = os.getenv("RADFAN_SIGNALS_URL", "").strip().rstrip("/")
DATA_DIR = Path(os.getenv("RADFAN_DATA_DIR", "./data"))
DATA_DIR.mkdir(parents=True, exist_ok=True)
SUBSCRIBERS_FILE = DATA_DIR / "subscribers.json"
LAST_SIGNAL_FILE = DATA_DIR / "last_signal.json"
SYMBOLS = {"XAUUSD": "الذهب XAUUSD", "EURUSD": "اليورو EURUSD", "BTCUSD": "البيتكوين BTCUSD"}


def load_json(path, default):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def save_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2), encoding="utf-8")


def get_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": "RadfanTradeAIPro/1.0"})
    with urllib.request.urlopen(req, timeout=12) as response:
        return json.loads(response.read().decode("utf-8"))


def keyboard():
    rows = [[InlineKeyboardButton(label, callback_data=f"symbol:{symbol}")]
            for symbol, label in SYMBOLS.items()]
    rows += [[InlineKeyboardButton("🔔 تفعيل التنبيهات", callback_data="subscribe"),
              InlineKeyboardButton("🔕 إيقاف التنبيهات", callback_data="unsubscribe")]]
    rows += [[InlineKeyboardButton("📡 آخر الإشارات", callback_data="latest")]]
    return InlineKeyboardMarkup(rows)


def format_signal(item):
    symbol = item.get("symbol", "—")
    direction = item.get("direction", "—")
    side = "شراء BUY" if direction == "BUY" else "بيع SELL" if direction == "SELL" else direction
    return (
        f"📊 Radfan Trade AI PRO\n"
        f"الأداة: {symbol}\n"
        f"الإطار: {item.get('timeframe', '—')}\n"
        f"الإشارة: {side}\n\n"
        f"Entry: {item.get('entry', '—')}\n"
        f"Stop Loss: {item.get('stop_loss', '—')}\n"
        f"TP1: {item.get('take_profit_1', '—')}\n"
        f"TP2: {item.get('take_profit_2', '—')}\n"
        f"TP3: {item.get('take_profit_3', '—')}\n\n"
        f"المصدر: TradingView alert\n"
        f"وقت الشمعة: {item.get('bar_time', '—')}\n"
        f"⚠️ إشارة معلوماتية وليست ضماناً للربح. تحقق من السعر والسبريد في MT5 قبل أي قرار."
    )


async def start(update: Update, context: ContextTypes.DEFAULT_TYPE):
    await update.message.reply_text(
        "أهلاً بك في Radfan Trade AI PRO 🤖\n"
        "بوت إشارات فقط؛ لا ينفذ صفقات ولا يطلب بيانات حساب التداول.\n"
        "اختر الأداة لعرض آخر إشارة وصلت من TradingView:",
        reply_markup=keyboard(),
    )


async def help_command(update: Update, context: ContextTypes.DEFAULT_TYPE):
    await update.message.reply_text(
        "/start — القائمة الرئيسية\n"
        "/latest — آخر الإشارات المستلمة\n"
        "/subscribe — تشغيل التنبيهات التلقائية\n"
        "/unsubscribe — إيقاف التنبيهات\n"
        "/status — حالة اتصال مصدر الإشارات"
    )


async def status(update: Update, context: ContextTypes.DEFAULT_TYPE):
    if not SIGNALS_URL:
        await update.message.reply_text("مصدر الإشارات غير مضبوط بعد. أضف RADFAN_SIGNALS_URL في إعدادات الاستضافة.")
        return
    try:
        data = await __import__("asyncio").to_thread(get_json, SIGNALS_URL + "/health")
        await update.message.reply_text("🟢 اتصال مصدر الإشارات يعمل.\nالإشارات المخزنة: " + str(data.get("signals_stored", 0)))
    except Exception as exc:
        log.warning("Health check failed: %s", exc)
        await update.message.reply_text("🔴 مصدر الإشارات غير متاح حالياً. تحقق من تشغيل الجسر.")


async def subscribe_chat(chat_id):
    ids = set(load_json(SUBSCRIBERS_FILE, []))
    ids.add(int(chat_id))
    save_json(SUBSCRIBERS_FILE, sorted(ids))


async def unsubscribe_chat(chat_id):
    ids = set(load_json(SUBSCRIBERS_FILE, []))
    ids.discard(int(chat_id))
    save_json(SUBSCRIBERS_FILE, sorted(ids))


async def subscribe(update: Update, context: ContextTypes.DEFAULT_TYPE):
    await subscribe_chat(update.effective_chat.id)
    await update.message.reply_text("🔔 تم تفعيل التنبيهات لهذا الحساب. ستصلك الإشارات الجديدة عند وصولها من TradingView.")


async def unsubscribe(update: Update, context: ContextTypes.DEFAULT_TYPE):
    await unsubscribe_chat(update.effective_chat.id)
    await update.message.reply_text("🔕 تم إيقاف التنبيهات لهذا الحساب.")


async def latest_for_symbol(chat_id, symbol=None, reply=None):
    if not SIGNALS_URL:
        await reply("مصدر الإشارات غير مضبوط بعد.")
        return
    try:
        data = await __import__("asyncio").to_thread(get_json, SIGNALS_URL + "/api/signals?limit=100")
        items = data.get("signals", [])
        if symbol:
            items = [x for x in items if x.get("symbol", "").upper().replace("/", "") == symbol]
        if not items:
            await reply(f"لا توجد إشارة مستلمة لـ {symbol or 'الأدوات'} حتى الآن. انتظر تنبيه TradingView.")
            return
        await reply(format_signal(items[0]))
    except Exception as exc:
        log.warning("Read signals failed: %s", exc)
        await reply("تعذر جلب الإشارات الآن. تأكد من تشغيل الجسر.")


async def latest(update: Update, context: ContextTypes.DEFAULT_TYPE):
    await latest_for_symbol(update.effective_chat.id, reply=update.message.reply_text)


async def buttons(update: Update, context: ContextTypes.DEFAULT_TYPE):
    query = update.callback_query
    await query.answer()
    if query.data.startswith("symbol:"):
        symbol = query.data.split(":", 1)[1]
        await latest_for_symbol(query.message.chat_id, symbol, query.message.reply_text)
    elif query.data == "subscribe":
        await subscribe_chat(query.message.chat_id)
        await query.message.reply_text("🔔 التنبيهات التلقائية مفعّلة.")
    elif query.data == "unsubscribe":
        await unsubscribe_chat(query.message.chat_id)
        await query.message.reply_text("🔕 التنبيهات التلقائية متوقفة.")
    elif query.data == "latest":
        await latest_for_symbol(query.message.chat_id, reply=query.message.reply_text)


async def poll_new_signals(context: ContextTypes.DEFAULT_TYPE):
    if not SIGNALS_URL:
        return
    try:
        data = await __import__("asyncio").to_thread(get_json, SIGNALS_URL + "/api/signals?limit=30")
        items = data.get("signals", [])
        last_seen = load_json(LAST_SIGNAL_FILE, {"id": ""}).get("id", "")
        if not items:
            return
        newest_first = list(reversed(items))
        new_items = []
        found = not last_seen
        for item in newest_first:
            if item.get("id") == last_seen:
                found = True
                continue
            if found:
                new_items.append(item)
        if not last_seen:
            # Do not broadcast historical alerts on the first run.
            new_items = []
        subscribers = load_json(SUBSCRIBERS_FILE, [])
        for item in new_items:
            message = format_signal(item)
            for chat_id in subscribers:
                try:
                    await context.bot.send_message(chat_id=int(chat_id), text=message)
                except Exception as exc:
                    log.warning("Could not notify chat %s: %s", chat_id, exc)
        save_json(LAST_SIGNAL_FILE, {"id": items[0].get("id", "")})
    except Exception as exc:
        log.warning("Signal polling failed: %s", exc)


async def post_init(application: Application):
    application.job_queue.run_repeating(poll_new_signals, interval=15, first=15)


def main():
    if not SIGNALS_URL:
        log.warning("RADFAN_SIGNALS_URL is empty; bot menu works but live signals are unavailable.")
    app = Application.builder().token(TOKEN).post_init(post_init).build()
    app.add_handler(CommandHandler("start", start))
    app.add_handler(CommandHandler("help", help_command))
    app.add_handler(CommandHandler("status", status))
    app.add_handler(CommandHandler("latest", latest))
    app.add_handler(CommandHandler("subscribe", subscribe))
    app.add_handler(CommandHandler("unsubscribe", unsubscribe))
    app.add_handler(CallbackQueryHandler(buttons))
    app.run_polling(drop_pending_updates=True)


if __name__ == "__main__":
    main()
