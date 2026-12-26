import asyncio
import json
import logging
import os
import time
from typing import Any

import httpx
import websockets
from fastapi import WebSocket

logger = logging.getLogger(__name__)

TOP_PAIRS_COUNT = 30
TOP_PAIRS_TTL_SECONDS = 300
CANDLES_TTL_SECONDS = 30
RETRY_EMPTY_PAIRS_SECONDS = 15
WHALE_STREAMS = ("btcusdt", "ethusdt", "solusdt")
ALLOWED_INTERVALS = ("1m", "15m", "1h", "1d")


class ConnectionManager:
    """Manages active FastAPI WebSocket client connections and broadcasts."""

    def __init__(self) -> None:
        self._connections: set[WebSocket] = set()
        self._lock = asyncio.Lock()

    @property
    def count(self) -> int:
        return len(self._connections)

    async def connect(self, websocket: WebSocket) -> None:
        await websocket.accept()
        async with self._lock:
            self._connections.add(websocket)
        logger.info("Client connected. Active clients: %d", len(self._connections))

    async def disconnect(self, websocket: WebSocket) -> None:
        async with self._lock:
            self._connections.discard(websocket)
        logger.info("Client disconnected. Active clients: %d", len(self._connections))

    async def broadcast(self, message: dict[str, Any]) -> None:
        async with self._lock:
            clients = list(self._connections)

        if not clients:
            return

        payload = json.dumps(message)
        stale_clients: list[WebSocket] = []

        async def _send(client: WebSocket) -> None:
            try:
                await client.send_text(payload)
            except Exception:
                stale_clients.append(client)

        await asyncio.gather(*(_send(client) for client in clients), return_exceptions=True)

        if stale_clients:
            async with self._lock:
                for client in stale_clients:
                    self._connections.discard(client)
            logger.info("Removed %d stale WebSocket client(s).", len(stale_clients))


class BinanceService:
    """Handles Binance REST caching and persistent WebSocket streaming."""

    def __init__(self, manager: ConnectionManager) -> None:
        self.manager = manager
        self.rest_base_url = os.getenv("BINANCE_REST_URL", "https://api.binance.com").rstrip("/")
        self.ws_base_url = os.getenv("BINANCE_WS_URL", "wss://stream.binance.com:9443/stream").rstrip("/")
        self.whale_threshold_usd = float(os.getenv("WHALE_TRADE_THRESHOLD_USD", "100000"))

        self._http_client: httpx.AsyncClient | None = None
        self._stop_event = asyncio.Event()
        self._refresh_task: asyncio.Task[None] | None = None
        self._ws_task: asyncio.Task[None] | None = None

        self._pairs_lock = asyncio.Lock()
        self._top_symbols: list[str] = []
        self._top_symbols_set: set[str] = set()
        self._top_pairs_map: dict[str, dict[str, Any]] = {}
        self._top_pairs_updated_at: float = 0.0
        self._top_pairs_updated_epoch: float | None = None

        self._candles_lock = asyncio.Lock()
        self._candles_cache: dict[tuple[str, str, int], tuple[float, list[dict[str, Any]]]] = {}

        self.ws_connected: bool = False

    @property
    def cached_pair_count(self) -> int:
        return len(self._top_symbols)

    @property
    def last_pairs_update_epoch(self) -> float | None:
        return self._top_pairs_updated_epoch

    def _build_ws_url(self) -> str:
        if "streams=" in self.ws_base_url:
            return self.ws_base_url
        streams = ["!miniTicker@arr", *(f"{pair}@trade" for pair in WHALE_STREAMS)]
        return f"{self.ws_base_url}?streams={'/'.join(streams)}"

    async def start(self) -> None:
        """Initialize HTTP client, warm caches, and launch background tasks."""
        self._stop_event.clear()
        self._http_client = httpx.AsyncClient(
            timeout=httpx.Timeout(15.0, connect=10.0),
            headers={"Accept": "application/json"},
        )

        try:
            await self.refresh_top_pairs(force=True)
        except Exception as exc:
            logger.warning("Initial Binance 24hr ticker fetch failed: %s", exc)

        self._refresh_task = asyncio.create_task(
            self._pairs_refresh_loop(), name="binance-top-pairs-refresh"
        )
        self._ws_task = asyncio.create_task(
            self._binance_ws_loop(), name="binance-ws-stream"
        )

    async def stop(self) -> None:
        """Gracefully stop background tasks and close the HTTP client."""
        self._stop_event.set()
        tasks = [task for task in (self._refresh_task, self._ws_task) if task is not None]
        for task in tasks:
            task.cancel()
        if tasks:
            await asyncio.gather(*tasks, return_exceptions=True)

        self.ws_connected = False
        if self._http_client is not None:
            await self._http_client.aclose()
            self._http_client = None

    async def _get_http_client(self) -> httpx.AsyncClient:
        if self._http_client is None:
            self._http_client = httpx.AsyncClient(
                timeout=httpx.Timeout(15.0, connect=10.0),
                headers={"Accept": "application/json"},
            )
        return self._http_client

    async def refresh_top_pairs(self, force: bool = False) -> list[dict[str, Any]]:
        """Fetch 24hr tickers from Binance and cache the top 30 USDT pairs by quote volume."""
        async with self._pairs_lock:
            now = time.monotonic()
            if (
                not force
                and self._top_symbols
                and (now - self._top_pairs_updated_at) < TOP_PAIRS_TTL_SECONDS
            ):
                return [self._top_pairs_map[sym] for sym in self._top_symbols if sym in self._top_pairs_map]

            client = await self._get_http_client()
            response = await client.get(f"{self.rest_base_url}/api/v3/ticker/24hr")
            response.raise_for_status()
            raw_tickers = response.json()

            if not isinstance(raw_tickers, list):
                raise ValueError("Unexpected Binance 24hr ticker response format.")

            parsed: list[dict[str, Any]] = []
            for item in raw_tickers:
                symbol = str(item.get("symbol", "")).upper()
                if not symbol.endswith("USDT"):
                    continue
                try:
                    quote_volume = float(item.get("quoteVolume", 0))
                    if quote_volume <= 0:
                        continue
                    parsed.append(
                        {
                            "symbol": symbol,
                            "price": float(item["lastPrice"]),
                            "openPrice": float(item["openPrice"]),
                            "highPrice": float(item["highPrice"]),
                            "lowPrice": float(item["lowPrice"]),
                            "priceChange": float(item["priceChange"]),
                            "priceChangePercent": float(item["priceChangePercent"]),
                            "volume": float(item["volume"]),
                            "quoteVolume": quote_volume,
                            "eventTime": int(item.get("closeTime", 0)),
                        }
                    )
                except (KeyError, TypeError, ValueError):
                    continue

            parsed.sort(key=lambda t: t["quoteVolume"], reverse=True)
            top_30 = parsed[:TOP_PAIRS_COUNT]

            self._top_symbols = [t["symbol"] for t in top_30]
            self._top_symbols_set = set(self._top_symbols)
            self._top_pairs_map = {t["symbol"]: t for t in top_30}
            self._top_pairs_updated_at = time.monotonic()
            self._top_pairs_updated_epoch = time.time()

            logger.info("Cached top %d USDT pairs from Binance.", len(top_30))
            return top_30

    async def get_top_pairs(self) -> list[dict[str, Any]]:
        """Return cached top 30 USDT pairs, refreshing if missing or stale."""
        if (
            not self._top_symbols
            or (time.monotonic() - self._top_pairs_updated_at) >= TOP_PAIRS_TTL_SECONDS
        ):
            try:
                return await self.refresh_top_pairs()
            except Exception as exc:
                logger.warning("Failed to refresh top pairs cache: %s", exc)
                if not self._top_symbols:
                    raise

        return [
            self._top_pairs_map[sym]
            for sym in self._top_symbols
            if sym in self._top_pairs_map
        ]

    async def _pairs_refresh_loop(self) -> None:
        """Background task refreshing the top 30 USDT pairs cache every 5 minutes."""
        while not self._stop_event.is_set():
            wait_seconds = TOP_PAIRS_TTL_SECONDS if self._top_symbols else RETRY_EMPTY_PAIRS_SECONDS
            try:
                await asyncio.wait_for(self._stop_event.wait(), timeout=wait_seconds)
                break
            except asyncio.TimeoutError:
                pass

            try:
                await self.refresh_top_pairs(force=True)
            except asyncio.CancelledError:
                raise
            except Exception as exc:
                logger.warning("Scheduled top pairs refresh failed: %s", exc)

    async def _binance_ws_loop(self) -> None:
        """Persistent background WebSocket task connected to Binance Spot combined streams."""
        url = self._build_ws_url()
        backoff = 1.0

        while not self._stop_event.is_set():
            try:
                logger.info("Connecting to Binance WebSocket: %s", url)
                async with websockets.connect(
                    url,
                    ping_interval=20,
                    ping_timeout=20,
                    close_timeout=10,
                ) as ws:
                    self.ws_connected = True
                    backoff = 1.0
                    logger.info("Connected to Binance WebSocket stream.")

                    async for raw_message in ws:
                        if self._stop_event.is_set():
                            break
                        await self._handle_ws_message(raw_message)

            except asyncio.CancelledError:
                raise
            except Exception as exc:
                logger.warning("Binance WebSocket error: %s. Reconnecting in %.1fs...", exc, backoff)
            finally:
                self.ws_connected = False

            if self._stop_event.is_set():
                break

            try:
                await asyncio.wait_for(self._stop_event.wait(), timeout=backoff)
                break
            except asyncio.TimeoutError:
                backoff = min(backoff * 2.0, 30.0)

    async def _handle_ws_message(self, raw_message: str | bytes) -> None:
        """Parse Binance combined stream messages and broadcast relevant events."""
        try:
            envelope = json.loads(raw_message)
        except json.JSONDecodeError:
            return

        data = envelope.get("data", envelope) if isinstance(envelope, dict) else envelope

        if isinstance(data, list):
            await self._process_mini_ticker_array(data)
        elif isinstance(data, dict) and data.get("e") == "trade":
            await self._process_trade_event(data)

    async def _process_mini_ticker_array(self, items: list[Any]) -> None:
        if not self._top_symbols_set:
            return

        updates: list[dict[str, Any]] = []
        for item in items:
            if not isinstance(item, dict):
                continue
            symbol = str(item.get("s", "")).upper()
            if symbol not in self._top_symbols_set:
                continue

            try:
                close_price = float(item["c"])
                open_price = float(item["o"])
                price_change = close_price - open_price
                price_change_pct = (price_change / open_price * 100.0) if open_price > 0 else 0.0
                ticker = {
                    "symbol": symbol,
                    "price": close_price,
                    "openPrice": open_price,
                    "highPrice": float(item["h"]),
                    "lowPrice": float(item["l"]),
                    "priceChange": round(price_change, 8),
                    "priceChangePercent": round(price_change_pct, 4),
                    "volume": float(item["v"]),
                    "quoteVolume": float(item["q"]),
                    "eventTime": int(item.get("E", 0)),
                }
            except (KeyError, TypeError, ValueError):
                continue

            self._top_pairs_map[symbol] = ticker
            updates.append(ticker)

        if updates:
            await self.manager.broadcast(
                {
                    "type": "ticker_update",
                    "data": updates,
                }
            )

    async def _process_trade_event(self, trade: dict[str, Any]) -> None:
        try:
            price = float(trade["p"])
            quantity = float(trade["q"])
        except (KeyError, TypeError, ValueError):
            return

        usd_value = price * quantity
        if usd_value <= self.whale_threshold_usd:
            return

        event = {
            "type": "whale_trade",
            "data": {
                "symbol": str(trade.get("s", "")).upper(),
                "tradeId": trade.get("t"),
                "price": price,
                "quantity": quantity,
                "usdValue": round(usd_value, 2),
                "side": "SELL" if trade.get("m") else "BUY",
                "tradeTime": int(trade.get("T", trade.get("E", 0))),
            },
        }
        await self.manager.broadcast(event)

    async def get_candles(
        self, symbol: str, interval: str = "1m", limit: int = 100
    ) -> tuple[list[dict[str, Any]], bool]:
        """Fetch klines from Binance REST API with a 30-second in-memory cache."""
        normalized_symbol = symbol.strip().upper()
        if not normalized_symbol:
            raise ValueError("Symbol must not be empty.")
        if interval not in ALLOWED_INTERVALS:
            raise ValueError(
                f"Unsupported interval '{interval}'. Allowed intervals: {', '.join(ALLOWED_INTERVALS)}."
            )

        cache_key = (normalized_symbol, interval, limit)
        now = time.monotonic()

        async with self._candles_lock:
            cached = self._candles_cache.get(cache_key)
            if cached and now < cached[0]:
                return cached[1], True

            client = await self._get_http_client()
            response = await client.get(
                f"{self.rest_base_url}/api/v3/klines",
                params={
                    "symbol": normalized_symbol,
                    "interval": interval,
                    "limit": limit,
                },
            )
            response.raise_for_status()
            raw_klines = response.json()

            candles = [
                {
                    "openTime": int(k[0]),
                    "open": float(k[1]),
                    "high": float(k[2]),
                    "low": float(k[3]),
                    "close": float(k[4]),
                    "volume": float(k[5]),
                    "closeTime": int(k[6]),
                    "quoteVolume": float(k[7]),
                    "trades": int(k[8]),
                }
                for k in raw_klines
            ]

            expires_at = time.monotonic() + CANDLES_TTL_SECONDS
            self._candles_cache[cache_key] = (expires_at, candles)

            if len(self._candles_cache) > 200:
                cutoff = time.monotonic()
                expired_keys = [
                    key for key, (exp, _) in self._candles_cache.items() if cutoff >= exp
                ]
                for key in expired_keys:
                    self._candles_cache.pop(key, None)

            return candles, False
