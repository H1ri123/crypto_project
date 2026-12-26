import asyncio
import logging
from typing import Any

import httpx
from fastapi import APIRouter, HTTPException, Query, Request

from app.services.binance_service import ALLOWED_INTERVALS, BinanceService

logger = logging.getLogger(__name__)
router = APIRouter()


def _build_compare_series(symbol: str, candles: list[dict[str, Any]]) -> dict[str, Any]:
    if not candles:
        return {
            "symbol": symbol,
            "startPrice": 0.0,
            "finalPrice": 0.0,
            "finalPercent": 0.0,
            "points": [],
        }

    start_price = candles[0]["close"]
    final_price = candles[-1]["close"]
    points = [
        {
            "time": c["openTime"],
            "price": c["close"],
            "percentChange": round(
                ((c["close"] - start_price) / start_price * 100.0) if start_price > 0 else 0.0,
                4,
            ),
        }
        for c in candles
    ]

    return {
        "symbol": symbol,
        "startPrice": start_price,
        "finalPrice": final_price,
        "finalPercent": points[-1]["percentChange"],
        "points": points,
    }


@router.get("/")
async def root(request: Request) -> dict[str, Any]:
    binance_service: BinanceService = request.app.state.binance_service
    manager = request.app.state.manager
    return {
        "status": "ok",
        "cachedPairs": binance_service.cached_pair_count,
        "wsConnected": binance_service.ws_connected,
        "connectedClients": manager.count,
    }


@router.get("/api/tickers")
async def get_tickers(request: Request) -> dict[str, Any]:
    """Return the cached top 30 USDT pairs sorted by 24h quote volume."""
    binance_service: BinanceService = request.app.state.binance_service
    try:
        tickers = await binance_service.get_top_pairs()
    except httpx.HTTPError as exc:
        logger.error("Binance REST error fetching top tickers: %s", exc)
        raise HTTPException(
            status_code=502,
            detail="Failed to fetch 24hr ticker data from Binance.",
        ) from exc

    return {
        "count": len(tickers),
        "updatedAt": binance_service.last_pairs_update_epoch,
        "tickers": tickers,
    }


@router.get("/api/candles/{symbol}")
async def get_candles(
    request: Request,
    symbol: str,
    interval: str = Query(
        default="1m",
        description=f"Kline interval. Supported: {', '.join(ALLOWED_INTERVALS)}",
    ),
    limit: int = Query(default=100, ge=1, le=1000),
) -> dict[str, Any]:
    """Fetch cached candlestick (kline) data for a trading pair from Binance."""
    binance_service: BinanceService = request.app.state.binance_service
    normalized_symbol = symbol.strip().upper()
    if interval not in ALLOWED_INTERVALS:
        raise HTTPException(
            status_code=400,
            detail=f"Invalid interval '{interval}'. Supported intervals: {', '.join(ALLOWED_INTERVALS)}.",
        )

    try:
        candles, from_cache = await binance_service.get_candles(
            symbol=normalized_symbol,
            interval=interval,
            limit=limit,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except httpx.HTTPStatusError as exc:
        status_code = 400 if exc.response.status_code == 400 else 502
        detail = f"Binance API error ({exc.response.status_code}) for symbol '{normalized_symbol}'."
        try:
            binance_msg = exc.response.json().get("msg")
            if binance_msg:
                detail = binance_msg
        except ValueError:
            pass
        raise HTTPException(status_code=status_code, detail=detail) from exc
    except httpx.HTTPError as exc:
        logger.error("Binance REST error fetching candles for %s: %s", normalized_symbol, exc)
        raise HTTPException(
            status_code=502,
            detail="Failed to fetch candlestick data from Binance.",
        ) from exc

    return {
        "symbol": normalized_symbol,
        "interval": interval,
        "cached": from_cache,
        "count": len(candles),
        "candles": candles,
    }


@router.get("/api/compare")
async def compare_coins(
    request: Request,
    symbol1: str = Query(..., description="First trading pair, e.g. BTCUSDT"),
    symbol2: str = Query(..., description="Second trading pair, e.g. ETHUSDT"),
    interval: str = Query(
        default="1h",
        description=f"Kline interval. Supported: {', '.join(ALLOWED_INTERVALS)}",
    ),
    limit: int = Query(
        default=168,
        ge=1,
        le=1000,
        description="Number of candles (default 168 = 7 days of 1h candles)",
    ),
) -> dict[str, Any]:
    """Compare two coins' price moves as percent change from the start (default 7 days)."""
    binance_service: BinanceService = request.app.state.binance_service
    s1 = symbol1.strip().upper()
    s2 = symbol2.strip().upper()
    if not s1 or not s2:
        raise HTTPException(status_code=400, detail="Both symbol1 and symbol2 are required.")
    if interval not in ALLOWED_INTERVALS:
        raise HTTPException(
            status_code=400,
            detail=f"Invalid interval '{interval}'. Supported intervals: {', '.join(ALLOWED_INTERVALS)}.",
        )

    try:
        (candles1, cached1), (candles2, cached2) = await asyncio.gather(
            binance_service.get_candles(symbol=s1, interval=interval, limit=limit),
            binance_service.get_candles(symbol=s2, interval=interval, limit=limit),
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    except httpx.HTTPStatusError as exc:
        status_code = 400 if exc.response.status_code == 400 else 502
        detail = f"Binance API error ({exc.response.status_code})."
        try:
            binance_msg = exc.response.json().get("msg")
            if binance_msg:
                detail = binance_msg
        except ValueError:
            pass
        raise HTTPException(status_code=status_code, detail=detail) from exc
    except httpx.HTTPError as exc:
        logger.error("Binance REST error comparing %s vs %s: %s", s1, s2, exc)
        raise HTTPException(
            status_code=502,
            detail="Failed to fetch comparison data from Binance.",
        ) from exc

    return {
        "interval": interval,
        "limit": limit,
        "cached": cached1 and cached2,
        "coin1": _build_compare_series(s1, candles1),
        "coin2": _build_compare_series(s2, candles2),
    }
