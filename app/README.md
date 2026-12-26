# CryptoDits (`/app`)

A dark-themed Flutter crypto market dashboard backed by the local Python service in `/backend`. Every REST and WebSocket call routes strictly through the backend—the mobile app does not call any exchange API directly.

## Features

- **Splash Screen**: Centered obsidian intro screen with bundled coin artwork (`assets/splash_coins.png`) that transitions straight into the live dashboard.
- **Markets**: Top 30 USDT pairs bootstrapped from `GET /api/tickers` and updated live over `WS /ws`. Each row displays symbol, formatted 24h volume, live price, 24h % change badge, and a 400ms green/red `AnimatedContainer` flash when the price ticks up or down.
- **Heatmap**: Squarified treemap layout where tile area is proportional to 24h quote volume and color reflects 24h percentage change across four contrast-checked tiers (`<= -5%`, `< 0%`, `>= 0%`, `>= +5%`). Tapping a tile opens its chart.
- **Candlesticks**: Interactive `fl_chart` candlestick chart for any selected pair with `1m`, `15m`, `1h`, and `1d` timeframe chips. Historical candles load via REST while incoming WebSocket ticks update the rightmost candle's close, high, and low in real time without reloading the chart.
- **Whales**: Live feed of single trades above `$100,000` on BTC, ETH, and SOL, newest first, with pair name, `BUY`/`SELL` pill badge, USD value, trade size, and local timestamp. Deduplicates events by `tradeId`.
- **Secret (Compare Coins)**: Calls `GET /secret` to unlock and display the feature brief as spaced bullet points, paired with a `Compare Coins` hero card. Selecting any two pairs calls `GET /api/compare` and plots both normalized percentage-change series from `0.0%` on one chart with each coin's `finalPercent` underneath.
- **UI States**: Every data-driven screen explicitly handles **Loading** (shimmer skeletons or spinner), **Error** (with a working `Retry` button), and **Empty** states.

## Folder Structure

```text
app/
├── assets/
│   └── splash_coins.png
├── lib/
│   ├── main.dart
│   ├── models/        # BackendHealth, MarketTicker, Candle, WhaleTrade, CoinComparison
│   ├── providers/     # MarketProvider, WhaleTradesProvider
│   ├── screens/       # Splash, Home, LiveMarket, Heatmap, WhaleTrades, Candlestick, Compare, Secret
│   ├── services/      # ApiConfig, BackendStreamService (WS), REST API services
│   └── widgets/       # AsyncStateView, ShimmerBox, MarketTickerTile, treemap layout
└── test/              # Unit and widget tests
```

## Setup Steps

### Prerequisites
- Flutter SDK (`^3.13.5` / Dart `3.13+`)
- The Python backend from `/backend` running on port `8000`

### 1. Install dependencies
```bash
cd app
flutter pub get
```

### 2. Configure the backend URL
All URLs live in `lib/services/api_config.dart`. Override them at run time with `--dart-define` depending on your target:

- **Web / Windows / iOS Simulator** (default on non-Android targets):
  ```bash
  flutter run
  ```
  Connects to `http://127.0.0.1:8000` and `ws://127.0.0.1:8000/ws`.

- **Android Emulator**:
  ```bash
  flutter run \
    --dart-define=BACKEND_HTTP_BASE_URL=http://10.0.2.2:8000 \
    --dart-define=BACKEND_WS_BASE_URL=ws://10.0.2.2:8000
  ```

- **Real Android / iOS Device (same Wi-Fi)**:
  Find your computer's IPv4 address (`ipconfig` on Windows, `ifconfig` on macOS/Linux) and run:
  ```bash
  flutter run \
    --dart-define=BACKEND_HTTP_BASE_URL=http://<YOUR_PC_IP>:8000 \
    --dart-define=BACKEND_WS_BASE_URL=ws://<YOUR_PC_IP>:8000
  ```
  *(On Android, `INTERNET` permission and `usesCleartextTraffic="true"` are already enabled in `android/app/src/main/AndroidManifest.xml` for local HTTP/WS development.)*

  *(Current `defaultDeviceHost` in `api_config.dart` is set to `10.71.14.228:8000` for local Wi-Fi testing—update it or pass `--dart-define` when switching networks.)*

### 3. Run checks and tests
```bash
flutter analyze
flutter test
```

## Backend Endpoints Used

| Protocol | Endpoint | Purpose |
| --- | --- | --- |
| `GET` | `/` | Backend health check (`status`, `cachedPairs`, `wsConnected`, `connectedClients`) |
| `GET` | `/api/tickers` | Initial snapshot of the top 30 USDT pairs |
| `GET` | `/api/candles/{symbol}?interval=1m&limit=100` | Historical OHLC candles (`1m`, `15m`, `1h`, `1d`) |
| `GET` | `/api/compare?symbol1=BTCUSDT&symbol2=ETHUSDT&interval=1h&limit=168` | Normalized 7-day percentage-change comparison |
| `GET` | `/secret` | Unlocked feature description payload |
| `WS` | `/ws` | Real-time `ticker_snapshot`, `ticker_update`, and `whale_trade` events |

## Packages Used & Why

| Package | Version | Why it was chosen |
| --- | --- | --- |
| `web_socket_channel` | `^3.0.3` | Cross-platform WebSocket client used inside `BackendStreamService` for real-time price and whale streams with `channel.ready` handshake awareness. |
| `http` | `^1.7.0` | Lightweight, well-maintained REST client for `/api/tickers`, `/api/candles`, `/api/compare`, and `/secret` without unnecessary interceptor boilerplate. Also provides `MockClient` for clean unit tests. |
| `provider` | `^6.1.6` | Simple, idiomatic state management sharing `BackendStreamService`, `MarketProvider`, and `WhaleTradesProvider` across tabs and pushed screens. |
| `fl_chart` | `^1.3.2` | Native `CandlestickChart` and `LineChart` support in one actively maintained package, avoiding an extra candlestick dependency and keeping dark-theme styling consistent. |
| `cupertino_icons` | `^1.0.8` | Default Flutter icon set for clean cross-platform UI consistency. |
| `flutter_lints` *(dev)* | `^6.0.0` | Enforces recommended Dart and Flutter static analysis rules. |

The shimmer loader and squarified treemap layout were implemented directly in Flutter/Dart to avoid pulling in extra third-party packages for small, focused UI utilities.

## What I Would Improve With More Time

- **Interactive chart controls**: Add pinch-to-zoom, horizontal pan, crosshair scrubbing, and a volume histogram panel beneath the candlestick chart.
- **Resilient networking**: Add jitter to the exponential backoff timer, WebSocket ping/pong heartbeat detection for silent half-open drops, and a pull-to-refresh gesture on Markets and Heatmap.
- **In-app server settings**: Allow editing the backend host URL directly from a settings dialog instead of changing `api_config.dart` or passing `--dart-define`.
- **Search, sorting & favorites**: Filter the 30 USDT pairs by symbol, sort by price/change/volume, and pin favorite coins with local persistence (e.g., `shared_preferences` or `hive`).
- **Offline caching**: Persist the latest ticker snapshot and recent whale trades locally so the app renders immediately on cold start before the first network response completes.
- **Codebase & testing polish**: Remove the unused early placeholder screen files (`markets_screen.dart`, `heatmap_screen.dart`, `whales_screen.dart`, `more_screen.dart`), extract shared formatting helpers, add golden/integration tests covering end-to-end navigation, and add a GitHub Actions workflow running `flutter analyze` and `flutter test` on every push.
- **Security for production**: Replace `usesCleartextTraffic="true"` with HTTPS/WSS (`https://`, `wss://`) and a proper Android network security config outside local development.
