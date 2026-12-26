# Radfan Trade AI PRO — Manual Signal Dashboard

A standalone, read-only market-analysis project. It is separate from GOLDAN AI. It does not connect to a broker and does not place, modify, or close orders.

## Dashboard features
- Arabic RTL responsive interface.
- Markets: XAUUSD, EURUSD and BTCUSD.
- M5, M15 and H1 analysis; BUY/SELL is shown only when all three timeframes agree.
- Candlestick chart with reference entry, stop loss and TP1/TP2/TP3 lines.
- EMA20/EMA50, RSI14 and ATR14.
- Experimental price-action/SMC observations: BOS/CHoCH, liquidity sweeps, equal highs/lows, FVG/IFVG, displacement, premium/discount, a simple last-opposite-candle order-block approximation, candle patterns and Fibonacci retracement levels.
- Browser-local signal history and optional browser notifications.
- Closed candles only; a forming candle is excluded.

## Data and limitations
- A TradingView embedded chart is displayed separately for visual market context. Its selected symbol/timeframe follows the dashboard controls, but it is not the analysis engine's data feed.\n- Public Yahoo Finance chart data is used: XAUUSD=X, EURUSD=X and BTC-USD. This is not a OneRoyal/MT5 quote feed; it may be delayed, unavailable, blocked by browser CORS, or differ from the broker's price and spread.
- No API key is required by this public-data path, but Yahoo may rate-limit or change access.
- The SMC labels are rule-based approximations, not a complete discretionary SMC interpretation.
- The strategy has not been proven profitable. No win rate or guaranteed accuracy is claimed. Test on demo and compare each level with the live quote in MT5 before considering a trade.
- Browser history stays in that browser's local storage and is not synced to MT5 or another device.
- The MQL5 Expert Advisor is also signal-only. It has no order execution calls. The risk values shown in its panel are manual reference settings, not enforced account controls.

## Run
Open index.html in a modern browser with internet access, or publish this folder using GitHub Pages. If the data source or chart library is blocked, the dashboard will show an error.

## Validation
The repository workflow checks JavaScript syntax, tests the analysis engine and checks that the MQL5 Expert Advisor contains no trade-execution functions. MQL5 compilation still requires MetaEditor/MetaTrader 5 on Windows.


## Telegram bot (new)
A separate read-only Telegram bot has been added in `radfan-telegram-bot/`. It provides Arabic menu buttons for XAUUSD, EURUSD and BTCUSD, shows the latest TradingView alert, and forwards new alerts to subscribed chats. It does not calculate a new market signal by itself yet: the deployed `radfan-signal-bridge` must first receive an alert from TradingView. See `radfan-telegram-bot/README.md` for deployment and secret setup. Never commit the BotFather token.
