import logging
from contextlib import asynccontextmanager
from pathlib import Path

from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

ENV_PATH = Path(__file__).resolve().parent.parent / ".env"
load_dotenv(dotenv_path=ENV_PATH)

from app.routes import market, secret, ws  # noqa: E402
from app.services.binance_service import BinanceService, ConnectionManager  # noqa: E402

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s | %(levelname)s | %(name)s | %(message)s",
)

manager = ConnectionManager()
binance_service = BinanceService(manager=manager)


@asynccontextmanager
async def lifespan(_app: FastAPI):
    await binance_service.start()
    try:
        yield
    finally:
        await binance_service.stop()


app = FastAPI(
    title="Crypto Live Backend",
    description="FastAPI backend streaming Binance top 30 USDT tickers, whale trades, and cached candles.",
    version="1.0.0",
    lifespan=lifespan,
)

app.state.manager = manager
app.state.binance_service = binance_service

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(market.router)
app.include_router(secret.router)
app.include_router(ws.router)
