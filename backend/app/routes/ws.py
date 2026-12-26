import logging

from fastapi import APIRouter, WebSocket, WebSocketDisconnect

logger = logging.getLogger(__name__)
router = APIRouter()


@router.websocket("/ws")
async def websocket_endpoint(websocket: WebSocket) -> None:
    """Stream live top-30 USDT ticker updates and whale_trade events to Flutter clients."""
    manager = websocket.app.state.manager
    binance_service = websocket.app.state.binance_service

    await manager.connect(websocket)
    try:
        if binance_service.cached_pair_count > 0:
            snapshot = await binance_service.get_top_pairs()
            await websocket.send_json(
                {
                    "type": "ticker_snapshot",
                    "data": snapshot,
                }
            )

        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        pass
    except Exception as exc:
        logger.debug("WebSocket client error: %s", exc)
    finally:
        await manager.disconnect(websocket)
