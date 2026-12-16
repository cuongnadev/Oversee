import uuid
from collections import defaultdict
from typing import Any

from fastapi import WebSocket


class ChatConnectionManager:
    """
    In-memory WebSocket connection registry keyed by user_id.
    Encapsulated behind a single interface so Redis Pub/Sub can replace fan-out
    for multi-worker deployments without altering endpoints.
    """

    def __init__(self) -> None:
        self._connections: dict[uuid.UUID, set[WebSocket]] = defaultdict(set)

    async def connect(self, user_id: uuid.UUID, websocket: WebSocket) -> None:
        await websocket.accept()
        self._connections[user_id].add(websocket)

    def disconnect(self, user_id: uuid.UUID, websocket: WebSocket) -> None:
        sockets = self._connections.get(user_id)
        if not sockets:
            return
        sockets.discard(websocket)
        if not sockets:
            self._connections.pop(user_id, None)

    async def broadcast_to_users(
        self,
        user_ids: list[uuid.UUID],
        payload: dict[str, Any],
    ) -> None:
        stale: list[tuple[uuid.UUID, WebSocket]] = []
        for uid in set(user_ids):
            for ws in list(self._connections.get(uid, ())):
                try:
                    await ws.send_json(payload)
                except (RuntimeError, OSError):
                    stale.append((uid, ws))
        for uid, ws in stale:
            self.disconnect(uid, ws)


chat_ws_manager = ChatConnectionManager()
