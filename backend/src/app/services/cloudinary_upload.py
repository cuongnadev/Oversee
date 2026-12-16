import hashlib
import time
from dataclasses import dataclass

import httpx
from fastapi import HTTPException, status

from app.core.config import get_settings

MAX_CHAT_IMAGE_BYTES = 5 * 1024 * 1024  # 5 MB
_CLOUDINARY_FOLDER = "oversee/chat"

_ALLOWED_MIME_TYPES: frozenset[str] = frozenset(
    {
        "image/png",
        "image/jpeg",
        "image/jpg",
        "image/webp",
        "image/gif",
    }
)


@dataclass(frozen=True)
class CloudinaryUploadResult:
    """Validated metadata returned from a Cloudinary image upload."""

    file_name: str
    url: str
    public_id: str
    mime_type: str
    file_size: int
    width: int | None = None
    height: int | None = None


def detect_image_mime(data: bytes) -> str | None:
    """Sniff true image MIME type from binary magic bytes (rejects spoofed extensions)."""
    if len(data) < 12:
        return None
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if data.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if data.startswith((b"GIF87a", b"GIF89a")):
        return "image/gif"
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "image/webp"
    return None


def _build_cloudinary_signature(params: dict[str, str], api_secret: str) -> str:
    serialized = "&".join(
        f"{key}={params[key]}" for key in sorted(params.keys()) if params[key]
    )
    return hashlib.sha1(f"{serialized}{api_secret}".encode("utf-8")).hexdigest()


def upload_chat_image_to_cloudinary(
    *,
    file_bytes: bytes,
    file_name: str,
    content_type: str | None = None,
) -> CloudinaryUploadResult:
    """Validate image-only upload and push to Cloudinary using configured env credentials."""
    if not file_bytes:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Uploaded image file is empty.",
        )

    if len(file_bytes) > MAX_CHAT_IMAGE_BYTES:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail="Image exceeds the maximum allowed size of 5 MB.",
        )

    detected_mime = detect_image_mime(file_bytes)
    if detected_mime is None:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail="Only PNG, JPEG, WebP, and GIF image files are allowed.",
        )

    if content_type:
        normalized_ct = content_type.split(";")[0].strip().lower()
        if normalized_ct and normalized_ct not in _ALLOWED_MIME_TYPES:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail="Only image files are allowed.",
            )

    cfg = get_settings()
    if not cfg.cloudinary_configured:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Cloudinary image upload is not configured on the server.",
        )

    cloud_name = cfg.cloudinary_cloud_name.strip()
    upload_url = f"https://api.cloudinary.com/v1_1/{cloud_name}/image/upload"
    safe_name = (file_name or "image.png").strip()[:255] or "image.png"

    form_data: dict[str, str] = {"folder": _CLOUDINARY_FOLDER}
    if cfg.cloudinary_upload_preset and cfg.cloudinary_upload_preset.strip():
        form_data["upload_preset"] = cfg.cloudinary_upload_preset.strip()

    if (
        cfg.cloudinary_api_key
        and cfg.cloudinary_api_key.strip()
        and cfg.cloudinary_api_secret
        and cfg.cloudinary_api_secret.strip()
    ):
        timestamp = str(int(time.time()))
        sign_params: dict[str, str] = {
            "folder": _CLOUDINARY_FOLDER,
            "timestamp": timestamp,
        }
        if "upload_preset" in form_data:
            sign_params["upload_preset"] = form_data["upload_preset"]
        signature = _build_cloudinary_signature(
            sign_params, cfg.cloudinary_api_secret.strip()
        )
        form_data["timestamp"] = timestamp
        form_data["api_key"] = cfg.cloudinary_api_key.strip()
        form_data["signature"] = signature

    try:
        response = httpx.post(
            upload_url,
            data=form_data,
            files={"file": (safe_name, file_bytes, detected_mime)},
            timeout=30.0,
        )
    except httpx.HTTPError as exc:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=f"Failed to reach Cloudinary upload service: {exc}",
        ) from exc

    if response.status_code >= 400:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Cloudinary rejected the image upload.",
        )

    payload = response.json()
    secure_url = payload.get("secure_url")
    public_id = payload.get("public_id")
    if not secure_url or not public_id:
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail="Cloudinary response missing secure_url or public_id.",
        )

    return CloudinaryUploadResult(
        file_name=safe_name,
        url=str(secure_url),
        public_id=str(public_id),
        mime_type=detected_mime,
        file_size=int(payload.get("bytes") or len(file_bytes)),
        width=int(payload["width"]) if payload.get("width") is not None else None,
        height=int(payload["height"]) if payload.get("height") is not None else None,
    )
