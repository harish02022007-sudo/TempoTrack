from __future__ import annotations

import threading
import time
from collections import defaultdict, deque

from fastapi import HTTPException, Request, status

from app.core.config import get_settings


class SlidingWindowRateLimiter:
    """Thread-safe in-memory sliding-window rate limiter (zero paid infra, Render Free friendly)."""

    def __init__(self) -> None:
        self._buckets: dict[str, deque[float]] = defaultdict(deque)
        self._lock = threading.Lock()

    def clear(self) -> None:
        with self._lock:
            self._buckets.clear()

    def check(self, key: str, *, max_requests: int, window_seconds: int) -> None:
        settings = get_settings()
        if not settings.rate_limit_enabled:
            return
        now = time.monotonic()
        cutoff = now - window_seconds
        with self._lock:
            q = self._buckets[key]
            while q and q[0] <= cutoff:
                q.popleft()
            if len(q) >= max_requests:
                retry_after = max(1, int(window_seconds - (now - q[0])))
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Too many requests. Please wait and try again.",
                    headers={"Retry-After": str(retry_after)},
                )
            q.append(now)


def get_client_ip(request: Request) -> str:
    """Resolves client IP safely without blindly trusting spoofed X-Forwarded-For headers.

    When trusted_proxy_hops == 0 (default), ignores X-Forwarded-For and uses
    the direct peer address. When behind N trusted reverse proxies (e.g. 1 on
    Render), reads the N-th entry from the right of X-Forwarded-For.
    """
    settings = get_settings()
    hops = max(0, int(settings.trusted_proxy_hops))
    peer = request.client.host if request.client and request.client.host else "unknown"
    if hops == 0:
        return peer

    xff = request.headers.get("x-forwarded-for", "")
    if not xff:
        return peer
    parts = [p.strip() for p in xff.split(",") if p.strip()]
    if not parts:
        return peer
    idx = len(parts) - hops
    return parts[idx] if idx >= 0 else parts[0]


rate_limiter = SlidingWindowRateLimiter()
