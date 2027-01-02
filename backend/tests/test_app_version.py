from unittest.mock import patch

from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import app


def test_app_version_endpoint_returns_release_metadata():
    client = TestClient(app)
    custom = Settings(
        _env_file=None,
        app_latest_version="1.2.0",
        app_min_version="1.1.0",
        app_download_url="https://github.com/harish02022007-sudo/TempoTrack/releases/latest/download/app-release.apk",
        app_release_notes="Edit Trip and improved payment picker.",
    )
    with patch("app.routers.app_version.get_settings", return_value=custom):
        res = client.get("/api/v1/app/version")
    assert res.status_code == 200
    body = res.json()
    assert body["latest_version"] == "1.2.0"
    assert body["min_version"] == "1.1.0"
    assert body["download_url"].endswith("/app-release.apk")
    assert body["release_notes"] == "Edit Trip and improved payment picker."
