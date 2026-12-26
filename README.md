# CryptoDits

Real-time dark-themed crypto market dashboard built with **Flutter (`/app`)** and **FastAPI (`/backend`)**. All Binance data flows strictly through the backend—the Flutter app never calls Binance directly.

## Features
- **Live Markets:** Top 30 USDT pairs with real-time prices, 24h volume, % change, and 400ms green/red price-change flash (`AnimatedContainer`).
- **Heatmap:** Volume-weighted squarified treemap colored by 24h % change.
- **Candlesticks:** `1m`, `15m`, `1h`, and `1d` charts with live WebSocket updates to the rightmost candle (no reload).
- **Whale Tracker:** Live single trades `> $100,000` on BTC, ETH, and SOL (newest first, deduplicated by `tradeId`).
- **Secret / Compare Coins:** Unlocks `/secret` brief and compares two coins on one normalized `%` chart (`/api/compare`).
- **Resilience:** Loading (shimmer/spinner), Error (with `Retry`), and Empty states on every data screen, plus exponential-backoff WebSocket auto-reconnect.

## Setup

**1. Backend (`/backend`)**
```bash
cd backend
python -m venv .venv
.\.venv\Scripts\Activate.ps1   # macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt
Copy-Item .env.example .env    # macOS/Linux: cp .env.example .env
uvicorn app.main:app --host 0.0.0.0 --port 8000 --reload
```
Docs: `http://127.0.0.1:8000/docs`

**2. Flutter App (`/app`)**
```bash
cd app
flutter pub get
flutter run   # Web / Windows / iOS Simulator (127.0.0.1:8000)
```
For Android Emulator or a real phone on the same Wi-Fi, override the host:
```bash
flutter run --dart-define=BACKEND_HTTP_BASE_URL=http://10.0.2.2:8000 --dart-define=BACKEND_WS_BASE_URL=ws://10.0.2.2:8000
flutter run --dart-define=BACKEND_HTTP_BASE_URL=http://<YOUR_PC_IP>:8000 --dart-define=BACKEND_WS_BASE_URL=ws://<YOUR_PC_IP>:8000
```
*(Android defaults to `10.71.14.228:8000` in `api_config.dart` for local Wi-Fi testing.)*

**3. Checks**
```bash
cd app
flutter analyze && flutter test
```

## API Overview
`GET /` · `GET /api/tickers` · `GET /api/candles/{symbol}?interval=1m&limit=100` · `GET /api/compare?symbol1=BTCUSDT&symbol2=ETHUSDT&interval=1h&limit=168` · `GET /secret` · `WS /ws` (`ticker_snapshot`, `ticker_update`, `whale_trade`)

## Packages Used & Why
- **Flutter:** `provider` (lightweight state sharing), `http` (simple REST + `MockClient` tests), `web_socket_channel` (cross-platform WS with `channel.ready` handshake), `fl_chart` (native Candlestick + Line charts in one package), `flutter_lints` (static checks). Shimmer & treemap were built in pure Dart.
- **Backend:** `fastapi` (async REST + WS + docs), `uvicorn` (ASGI server), `httpx` (async Binance REST), `websockets` (live Binance stream), `python-dotenv` (`.env` config).

## What I'd Improve With More Time
- Pinch-to-zoom, pan, crosshair, and volume bars on candlestick charts.
- WebSocket heartbeat ping/pong and retry jitter on exponential backoff.
- In-app backend URL setting, search/favorites, and offline caching.
- Remove unused early placeholder screens (`markets_screen.dart`, `heatmap_screen.dart`, `whales_screen.dart`, `more_screen.dart`).
- CI workflow (GitHub Actions), Redis caching, Docker, and HTTPS/WSS for production.
