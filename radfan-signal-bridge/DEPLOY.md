# Radfan Trade AI PRO — read-only signal receiver

This service receives chart alerts and exposes them to the Radfan Trade AI PRO display.
It is deliberately separate from GOLDAN AI and the existing GOLDAN bridge.

## Safety boundary
- No MT5 connection, broker credentials, order endpoint, order placement, modification, or closing.
- The only write endpoint is `POST /webhook/tradingview`.
- The app reads signals from `GET /api/signals`.
- Signals are informational chart setups; the user decides whether to place a trade manually.
- Signals are held in process memory and are cleared when the service restarts. Add persistent storage only as a separate reviewed change.

## Deploy
1. Deploy this folder as a Python web service or Docker service.
2. Set `RADFAN_WEBHOOK_SECRET` to a long random private value (at least 24 characters).
3. Do not commit the real secret to GitHub or paste it into public chats.
4. Confirm `/health` returns `ok: true`.
5. In TradingView, add the separate Radfan indicator and create an alert using **Any alert() function call**.
6. Set the alert webhook URL to `https://YOUR-SERVICE-DOMAIN/webhook/tradingview`.
7. Set the same private secret in the indicator's Webhook secret input and in the server environment variable.
8. Read received signals from `https://YOUR-SERVICE-DOMAIN/api/signals`.

## Current limits
- This receiver is for TradingView alerts only. TheFreeChart is not connected because its alert/webhook capability has not yet been verified.
- This code has not been deployed or tested against a live TradingView alert. Verify it in paper/demo conditions first.
- The receiver stores up to 100 recent signals in memory; restart clears them.
- No profit, accuracy, or win-rate claim is made.
