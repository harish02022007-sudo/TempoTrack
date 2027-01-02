import logging
import uuid
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.core.config import get_settings
from app.routers import admin, app_version, auth, driver, health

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


@app.middleware("http")
async def _attach_request_id(request: Request, call_next):
    raw_rid = (request.headers.get("x-request-id") or "").strip()
    request_id = raw_rid if 1 <= len(raw_rid) <= 64 and raw_rid.replace("-", "").isalnum() else str(uuid.uuid4())
    request.state.request_id = request_id
    response = await call_next(request)
    response.headers["X-Request-ID"] = request_id
    return response


@app.exception_handler(Exception)
async def _unhandled_exception_handler(request: Request, exc: Exception):
    request_id = getattr(request.state, "request_id", str(uuid.uuid4()))
    logger.exception(
        "Unhandled error request_id=%s method=%s path=%s",
        request_id,
        request.method,
        request.url.path,
    )
    return JSONResponse(
        status_code=500,
        content={
            "detail": "An internal server error occurred. Please try again later.",
            "request_id": request_id,
        },
        headers={"X-Request-ID": request_id},
    )

app.include_router(health.router, prefix="/api/v1")
app.include_router(app_version.router, prefix="/api/v1")
app.include_router(auth.router, prefix="/api/v1")
app.include_router(driver.router, prefix="/api/v1")
app.include_router(admin.router, prefix="/api/v1")
