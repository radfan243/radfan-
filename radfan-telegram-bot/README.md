# Radfan Trade AI PRO — Telegram bot

A Telegram polling bot that delivers read-only signals received by `radfan-signal-bridge`. It does not connect to MT5, request broker credentials, or place/modify/close trades.

## Features
- `/start` Arabic menu with XAUUSD, EURUSD and BTCUSD selectors.
- `/latest` and symbol buttons show the newest received TradingView alert.
- `/subscribe` and `/unsubscribe` manage automatic notifications.
- `/status` checks the signal bridge.
- Polls the bridge every 15 seconds for newly received alerts.

## Important data-flow limitation
The bot does not independently calculate a fresh market analysis yet. It displays and forwards alerts only after TradingView sends them to the deployed `radfan-signal-bridge`. If no TradingView alert has arrived, the bot correctly reports that there is no signal. The signal receiver currently accepts TradingView alerts; TheFreeChart integration is not verified.

## Deploy as a persistent worker
1. Deploy `radfan-signal-bridge` first and configure its `RADFAN_WEBHOOK_SECRET`.
2. Create a Telegram bot with the official `@BotFather` and copy its token privately.
3. Deploy this folder as a worker/container using this Dockerfile.
4. Set `TELEGRAM_BOT_TOKEN` to the BotFather token in the host's private environment/secrets settings.
5. Set `RADFAN_SIGNALS_URL` to the bridge base URL (no trailing slash).
6. Set `RADFAN_DATA_DIR` to a persistent disk path if available, so subscriber IDs and last-seen signal survive restarts.
7. Start the worker, open the bot in Telegram, press Start, then choose Subscribe.

Do not paste the bot token into chat, GitHub files, screenshots, or public logs. If the token is exposed, revoke it through BotFather and generate a new one.

## Runtime notes
- This is a long-polling worker; the hosting provider must allow a continuously running process. A sleeping/free web-only host will not deliver alerts reliably.
- The bot checks the bridge every 15 seconds. The bridge and Telegram bot both need to be online.
- The first poll records the newest signal without replaying old signals to subscribers.
- Data quality, price freshness and alert rules depend on TradingView and the configured chart. Compare all levels with your broker's live MT5 quote before making a manual decision.
- No win rate or guaranteed profit is claimed.
