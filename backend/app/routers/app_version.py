from fastapi import APIRouter

from app.core.config import get_settings

router = APIRouter(prefix="/app", tags=["App"])


@router.get("/version")
def get_app_version():
    """Returns latest Android APK release metadata for in-app update checks."""
    settings = get_settings()
    return {
        "latest_version": settings.app_latest_version.strip(),
        "min_version": settings.app_min_version.strip(),
        "download_url": settings.app_download_url.strip(),
        "release_notes": settings.app_release_notes.strip(),
    }
