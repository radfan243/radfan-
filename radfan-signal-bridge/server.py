import os
import time
from threading import RLock
from typing import Literal

from fastapi import FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field, model_validator

WEBHOOK_SECRET = os.getenv("RADFAN_WEBHOOK_SECRET", "").strip()
if len(WEBHOOK_SECRET) < 24:
    raise RuntimeError("Set RADFAN_WEBHOOK_SECRET to a random value of at least 24 characters")

app = FastAPI(
    title="Radfan Trade AI PRO - Signal Receiver",
    version="1.0.0",
    description="Read-only chart alert receiver. It never connects to a broker or places trades.",
)

origins = [x.strip() for x in os.getenv("RADFAN_ALLOWED_ORIGINS", "*").split(",") if x.strip()]
app.add_middleware(
    CORSMiddleware,
    allow_origins=origins,
    allow_credentials=False,
    allow_methods=["GET", "POST", "OPTIONS"],
    allow_headers=["Content-Type", "X-Radfan-Token"],
)

lock = RLock()
signals: list[dict] = []
MAX_SIGNALS = 100


class ChartSignal(BaseModel):
    secret: str = Field(min_length=24, max_length=256)
    source: Literal["TRADINGVIEW"] = "TRADINGVIEW"
    symbol: str = Field(min_length=1, max_length=32)
    timeframe: str = Field(min_length=1, max_length=12)
    direction: Literal["BUY", "SELL"]
    entry: float = Field(gt=0)
    stop_loss: float = Field(gt=0)
    take_profit_1: float = Field(gt=0)
    take_profit_2: float = Field(gt=0)
    take_profit_3: float = Field(gt=0)
    bar_time: int = Field(gt=0)

    @model_validator(mode="after")
    def validate_levels(self):
        if self.direction == "BUY":
            if not (self.stop_loss < self.entry < self.take_profit_1 <= self.take_profit_2 <= self.take_profit_3):
                raise ValueError("BUY levels must satisfy SL < entry < TP1 <= TP2 <= TP3")
        else:
            if not (self.stop_loss > self.entry > self.take_profit_1 >= self.take_profit_2 >= self.take_profit_3):
                raise ValueError("SELL levels must satisfy SL > entry > TP1 >= TP2 >= TP3")
        return self


@app.get("/health")
def health():
    with lock:
        return {"ok": True, "service": "Radfan read-only signal receiver", "signals_stored": len(signals)}


@app.post("/webhook/tradingview")
def receive_tradingview_signal(payload: ChartSignal):
    if payload.secret != WEBHOOK_SECRET:
        raise HTTPException(status_code=401, detail="Invalid webhook secret")

    item = payload.model_dump(exclude={"secret"})
    item["received_at"] = int(time.time())
    item["id"] = f'{item["symbol"]}:{item["timeframe"]}:{item["bar_time"]}:{item["direction"]}'

    with lock:
        # Idempotency: ignore repeated delivery of the same closed-bar signal.
        if any(existing["id"] == item["id"] for existing in signals):
            return {"ok": True, "duplicate": True, "id": item["id"]}
        signals.insert(0, item)
        del signals[MAX_SIGNALS:]

    return {"ok": True, "received": True, "id": item["id"]}


@app.get("/api/signals")
def get_signals(limit: int = 20):
    if limit < 1 or limit > 100:
        raise HTTPException(status_code=400, detail="limit must be between 1 and 100")
    with lock:
        return {"signals": signals[:limit], "count": len(signals)}


@app.get("/")
def root():
    return {
        "service": "Radfan Trade AI PRO - read-only signals",
        "health": "/health",
        "signals": "/api/signals",
        "webhook": "POST /webhook/tradingview",
        "trading_execution": False,
    }
