# Radfan Trade AI PRO — Manual Signal Dashboard

A standalone, read-only XAUUSD signal dashboard. It is intentionally independent from GOLDAN AI.

## Included
- `index.html`: Arabic RTL responsive dashboard.
- `app.js`: public Yahoo Finance XAUUSD data adapter, EMA20/EMA50, RSI14, ATR14, closed-candle breakout logic.
- Multi-timeframe confirmation: M5 + M15 + H1 must align before BUY/SELL is shown.
- Reference entry, stop loss and three risk-multiple targets.
- Candlestick chart via Lightweight Charts CDN.

## Run
Open `index.html` in a modern browser with internet access, or publish this folder as a GitHub Pages site. If browser CORS or Yahoo Finance blocks the request, the dashboard will show an error; this implementation does not claim a live feed until data is visibly loaded.

## Important limitations
- Yahoo Finance XAUUSD=X is a public market-data source; it may be delayed, unavailable, or differ from OneRoyal's XAUUSD quote and spread.
- The last still-forming candle is excluded from calculations.
- BUY/SELL rules are experimental technical conditions, not validated profitability.
- This app has no broker connection, no API keys, no MT5 order functions, and no trade execution.
- The separate TradingView webhook receiver is not required by this free path and is not used here.
