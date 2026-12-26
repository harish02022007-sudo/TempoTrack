import logging
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.core.config import get_settings
from app.routers import admin, auth, driver, health

logger = logging.getLogger("tempotrack.api")

settings = get_settings()

app = FastAPI(
    title="TempoTrack Auth & API",
    version="1.0.0",
    description="Custom FastAPI JWT Authentication & Transportation Management Backend.",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origin_list,
    allow_origin_regex=r"^http://(localhost|127\.0\.0\.1)(:\d+)?$" if not settings.cookie_secure else None,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.exception_handler(Exception)
async def _unhandled_exception_handler(request: Request, exc: Exception):
    logger.exception("Unhandled error on %s %s", request.method, request.url.path)
    return JSONResponse(
        status_code=500,
        content={"detail": f"{type(exc).__name__}: {str(exc).splitlines()[0][:180]}"},
    )

app.include_router(health.router, prefix="/api/v1")
app.include_router(auth.router, prefix="/api/v1")
app.include_router(driver.router, prefix="/api/v1")
app.include_router(admin.router, prefix="/api/v1")
