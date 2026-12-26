# Crypto Market Backend

Small FastAPI backend that sits between the Flutter app and Binance's public Spot API. The app never talks to Binance directly — all prices, candles, whale trades, and comparison data come from here.

## Structure

```text
backend/
├── .env.example
├── .gitignore
├── requirements.txt
└── app/
    ├── main.py                  # app setup, CORS, startup/shutdown
    ├── services/
    │   └── binance_service.py   # Binance REST cache + single WebSocket loop
    └── routes/
        ├── market.py            # /, /api/tickers, /api/candles, /api/compare
        ├── secret.py            # /secret
        └── ws.py                # /ws
```

## Setup

```bash
cd backend
python -m venv .venv
```

Activate the venv:
- **Windows (PowerShell):** `.\.venv\Scripts\Activate.ps1`
- **Mac / Linux:** `source .venv/bin/activate`

Install packages and create `.env`:

```bash
pip install -r requirements.txt
cp .env.example .env
```
*(On Windows PowerShell use `Copy-Item .env.example .env`.)*

Add `ENCODED_TEXT` and `SECRET_KEY` in `.env` if you want to hit `/secret`. Binance market data doesn't need any API key.

Run the server:

```bash
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```

- Docs: `http://127.0.0.1:8000/docs`
- Android emulator URL: `http://10.0.2.2:8000` (WS: `ws://10.0.2.2:8000/ws`)
- Web / Windows / iOS simulator: `http://127.0.0.1:8000` (WS: `ws://127.0.0.1:8000/ws`)

## Endpoints

- `GET /` — health status (`cachedPairs`, `wsConnected`, `connectedClients`)
- `GET /api/tickers` — top 30 USDT pairs by 24h quote volume (cached 5 min)
- `GET /api/candles/{symbol}?interval=1m&limit=100` — supports `1m`, `15m`, `1h`, `1d` (cached 30 sec)
- `GET /api/compare?symbol1=BTCUSDT&symbol2=ETHUSDT` — 7-day (`1h`, 168 candles) percent change from start for both coins
- `GET /secret` — Base64 decodes `ENCODED_TEXT` and XORs it with `SECRET_KEY`
- `WS /ws` — sends a `ticker_snapshot` on connect, then pushes `ticker_update` and `whale_trade` (`> $100k` on BTC/ETH/SOL)

## Packages used

- **fastapi** — easy to build async REST routes and WebSockets together, plus auto-generated `/docs` for testing.
- **uvicorn** — runs FastAPI locally with auto-reload while developing.
- **httpx** — async HTTP client so calling Binance REST APIs doesn't block other requests.
- **websockets** — keeps one background WebSocket connection open to Binance and reconnects if it drops.
- **python-dotenv** — loads URLs and the secret key from `.env` so nothing sensitive goes into the repo.

## What I'd improve with more time

- Use Redis instead of in-memory dicts so the cache survives restarts and works across multiple workers.
- Keep the last 20-50 whale trades in memory/Redis and add a `GET /api/whales` endpoint so new users don't start with an empty list.
- Add pytest tests for the caching TTL, `/api/compare` percent math, `/secret` error cases, and WebSocket broadcasts.
- Match candle timestamps properly in `/api/compare` in case one coin has fewer than 168 hours of history.
- Add basic rate limiting and Dockerize the backend for easy deployment.
