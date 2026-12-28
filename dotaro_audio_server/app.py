"""
Dotaro Private Audio Server (Tier 3 — Self-Hosted)
--------------------------------------------------
Lightweight FastAPI + yt-dlp HTTP 206 AAC (.m4a) streaming server designed for
Dotaro's native iOS AVPlayer and Android MediaPlayer (full Lock Screen cover art,
live scrubber, AirPods Prev/Next, and screen-off playback).

Environment Variables:
  API_TOKEN       Optional shared secret required via `Authorization: Bearer <token>`
                  or `?token=<token>` on every endpoint except `/health`.
  YT_COOKIES_B64  Optional base64-encoded Netscape `cookies.txt` (recommended on
                  cloud hosts such as Render / Oracle to prevent YouTube cloud-IP checks).
  YT_COOKIES      Optional raw Netscape `cookies.txt` text (alternative to YT_COOKIES_B64).
  CACHE_MAX_MB    Max local temp audio cache size in MB (default: 180).
  MAX_DURATION_S  Max VOD duration in seconds to cache on disk (default: 5400 = 90m).
"""

from __future__ import annotations

import asyncio
import base64
import hmac
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Optional

from fastapi import FastAPI, Header, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse, Response, StreamingResponse

APP_VERSION = "1.0.0"
API_TOKEN = os.environ.get("API_TOKEN", "").strip()
CACHE_MAX_BYTES = max(32, int(os.environ.get("CACHE_MAX_MB", "180"))) * 1024 * 1024
MAX_VOD_DURATION_SEC = max(600, int(os.environ.get("MAX_DURATION_S", "5400")))
CACHE_DIR = Path(tempfile.gettempdir()) / "dotaro_audio_cache"
COOKIES_PATH = Path(tempfile.gettempdir()) / "dotaro_yt_cookies.txt"

CACHE_DIR.mkdir(parents=True, exist_ok=True)

VIDEO_ID_RE = re.compile(r"^[A-Za-z0-9_-]{11}$")
BAD_MATCH_WORDS = (
    "karaoke",
    "instrumental",
    "sped up",
    "slowed",
    "reverb",
    "nightcore",
    "8d audio",
    "cover",
    "piano version",
    "1 hour",
    "10 hours",
    "reaction",
    "shorts",
)

_video_locks: dict[str, asyncio.Lock] = {}
_yt_dlp_version_cache: Optional[str] = None
_ffmpeg_path_cache: Optional[str] = None


def _find_ffmpeg() -> Optional[str]:
    global _ffmpeg_path_cache
    if _ffmpeg_path_cache is not None:
        return _ffmpeg_path_cache or None
    found = shutil.which("ffmpeg")
    if not found:
        try:
            import imageio_ffmpeg  # type: ignore

            found = imageio_ffmpeg.get_ffmpeg_exe()
        except Exception:
            found = None
    _ffmpeg_path_cache = found or ""
    return found


def _get_lock(key: str) -> asyncio.Lock:
    lock = _video_locks.get(key)
    if lock is None:
        lock = asyncio.Lock()
        _video_locks[key] = lock
    return lock


def _setup_cookies_file() -> Optional[Path]:
    raw_b64 = os.environ.get("YT_COOKIES_B64", "").strip()
    raw_txt = os.environ.get("YT_COOKIES", "").strip()
    content: Optional[bytes] = None
    if raw_b64:
        try:
            content = base64.b64decode(raw_b64)
        except Exception:
            content = None
    elif raw_txt:
        content = raw_txt.encode("utf-8")

    if content and len(content) > 20:
        COOKIES_PATH.write_bytes(content)
        try:
            os.chmod(COOKIES_PATH, 0o600)
        except Exception:
            pass
        return COOKIES_PATH
    if COOKIES_PATH.exists():
        try:
            COOKIES_PATH.unlink()
        except Exception:
            pass
    return None


_ACTIVE_COOKIES: Optional[Path] = _setup_cookies_file()

app = FastAPI(title="Dotaro Private Audio Server", version=APP_VERSION)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["GET", "HEAD", "OPTIONS"],
    allow_headers=["*"],
)


def _verify_auth(authorization: Optional[str], token_query: Optional[str]) -> None:
    if not API_TOKEN:
        return
    provided = ""
    if authorization:
        parts = authorization.strip().split(" ", 1)
        if len(parts) == 2 and parts[0].lower() == "bearer":
            provided = parts[1].strip()
        else:
            provided = authorization.strip()
    elif token_query:
        provided = token_query.strip()

    if not provided or not hmac.compare_digest(provided, API_TOKEN):
        raise HTTPException(status_code=401, detail="Invalid or missing API token.")


def _extract_video_id(raw: str) -> Optional[str]:
    text = raw.strip()
    if VIDEO_ID_RE.match(text):
        return text
    patterns = [
        r"(?:v=|/v/|youtu\.be/|/embed/|/shorts/|/live/)([A-Za-z0-9_-]{11})",
    ]
    for pat in patterns:
        m = re.search(pat, text)
        if m:
            return m.group(1)
    return None


def _base_yt_dlp_cmd() -> list[str]:
    cmd = [sys.executable, "-m", "yt_dlp", "--no-warnings", "--no-check-certificates"]
    if shutil.which("node"):
        cmd.extend(["--js-runtimes", "node"])
    if _ACTIVE_COOKIES and _ACTIVE_COOKIES.exists():
        cmd.extend(["--cookies", str(_ACTIVE_COOKIES)])
    return cmd


async def _run_cmd(cmd: list[str], timeout: float = 45.0) -> tuple[int, str, str]:
    def _exec() -> tuple[int, str, str]:
        completed = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=timeout,
        )
        return completed.returncode, completed.stdout or "", completed.stderr or ""

    try:
        return await asyncio.to_thread(_exec)
    except subprocess.TimeoutExpired:
        raise HTTPException(status_code=504, detail="Audio extractor timed out.")


async def _get_yt_dlp_version() -> str:
    global _yt_dlp_version_cache
    if _yt_dlp_version_cache is None:
        code, out, _ = await _run_cmd([sys.executable, "-m", "yt_dlp", "--version"], timeout=10.0)
        _yt_dlp_version_cache = out.strip() if code == 0 and out.strip() else "unknown"
    return _yt_dlp_version_cache


def _prune_cache_if_needed() -> None:
    files = []
    total = 0
    for p in CACHE_DIR.glob("*.m4a"):
        try:
            st = p.stat()
            total += st.st_size
            files.append((st.st_mtime, st.st_size, p))
        except OSError:
            continue
    if total <= CACHE_MAX_BYTES:
        return
    files.sort(key=lambda x: x[0])  # oldest first
    for _, size, path in files:
        if total <= int(CACHE_MAX_BYTES * 0.75):
            break
        try:
            path.unlink()
            path.with_suffix(".meta.json").unlink(missing_ok=True)
            total -= size
        except OSError:
            pass


def _pick_artwork(info: dict[str, Any], video_id: str) -> str:
    thumb = info.get("thumbnail")
    if isinstance(thumb, str) and thumb.startswith("http"):
        return thumb
    thumbs = info.get("thumbnails")
    if isinstance(thumbs, list) and thumbs:
        for item in reversed(thumbs):
            if isinstance(item, dict) and isinstance(item.get("url"), str):
                return item["url"]
    return f"https://i.ytimg.com/vi/{video_id}/hqdefault.jpg"


async def _fetch_video_info(video_id: str) -> dict[str, Any]:
    url = f"https://www.youtube.com/watch?v={video_id}"
    cmd = _base_yt_dlp_cmd() + ["--dump-single-json", "--no-playlist", url]
    code, out, err = await _run_cmd(cmd, timeout=35.0)
    if code != 0 or not out.strip():
        msg = (err.strip().splitlines()[-1] if err.strip() else "Could not inspect video.")
        raise HTTPException(status_code=502, detail=f"yt-dlp info failed: {msg}")
    try:
        return json.loads(out)
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=502, detail=f"Invalid metadata JSON: {exc}")


async def _download_with_metadata(video_id: str) -> tuple[Path, dict[str, Any]]:
    """Single-pass yt-dlp download + metadata capture (2x faster on Render 0.1 vCPU!)."""
    target = CACHE_DIR / f"{video_id}.m4a"
    meta_path = CACHE_DIR / f"{video_id}.meta.json"
    if target.exists() and target.stat().st_size > 4096 and meta_path.exists():
        try:
            os.utime(target, None)
            return target, json.loads(meta_path.read_text(encoding="utf-8"))
        except Exception:
            pass

    async with _get_lock(video_id):
        if target.exists() and target.stat().st_size > 4096 and meta_path.exists():
            try:
                return target, json.loads(meta_path.read_text(encoding="utf-8"))
            except Exception:
                pass

        _prune_cache_if_needed()
        tmp_stem = CACHE_DIR / f"{video_id}_{int(time.time() * 1000)}.tmp"
        url = f"https://www.youtube.com/watch?v={video_id}"
        ffmpeg_exe = _find_ffmpeg()

        # Skip live streams & overly huge tracks in one pass via --match-filter
        cmd = _base_yt_dlp_cmd() + [
            "--no-playlist",
            "--no-part",
            "--match-filter",
            f"!is_live & duration <= {MAX_VOD_DURATION_SEC}",
            "-f",
            "bestaudio[ext=m4a]/bestaudio[acodec^=mp4a]/bestaudio",
            "--print-json",
            "-o",
            f"{tmp_stem}.%(ext)s",
            url,
        ]
        code, out, err = await _run_cmd(cmd, timeout=90.0)
        candidates = sorted(
            CACHE_DIR.glob(f"{tmp_stem.name}.*"),
            key=lambda p: p.stat().st_size if p.exists() else 0,
            reverse=True,
        )

        # If --match-filter skipped it (e.g. 24/7 live stream or >90m video), inspect metadata cleanly
        if code == 0 and not candidates:
            info = await _fetch_video_info(video_id)
            return target, info

        if code != 0 or not candidates:
            for c in candidates:
                c.unlink(missing_ok=True)
            msg = (err.strip().splitlines()[-1] if err.strip() else "Download failed.")
            raise HTTPException(status_code=502, detail=f"yt-dlp audio download failed: {msg}")

        info: dict[str, Any] = {}
        for line in reversed(out.splitlines()):
            line = line.strip()
            if line.startswith("{") and line.endswith("}"):
                try:
                    info = json.loads(line)
                    break
                except Exception:
                    continue

        downloaded = candidates[0]
        if downloaded.stat().st_size < 2048:
            downloaded.unlink(missing_ok=True)
            raise HTTPException(status_code=502, detail="Audio stream returned empty file.")

        final_tmp = CACHE_DIR / f"{tmp_stem.name}_faststart.m4a"
        if ffmpeg_exe:
            ext_lower = downloaded.suffix.lower()
            if ext_lower in (".m4a", ".mp4", ".aac"):
                ff_cmd = [
                    ffmpeg_exe, "-y", "-loglevel", "error",
                    "-i", str(downloaded),
                    "-vn", "-c:a", "copy",
                    "-movflags", "+faststart",
                    str(final_tmp),
                ]
            else:
                ff_cmd = [
                    ffmpeg_exe, "-y", "-loglevel", "error",
                    "-i", str(downloaded),
                    "-vn", "-c:a", "aac", "-b:a", "128k",
                    "-movflags", "+faststart",
                    str(final_tmp),
                ]
            ff_code, _, _ = await _run_cmd(ff_cmd, timeout=60.0)
            if ff_code == 0 and final_tmp.exists() and final_tmp.stat().st_size > 2048:
                final_tmp.replace(target)
                downloaded.unlink(missing_ok=True)
            else:
                final_tmp.unlink(missing_ok=True)
                downloaded.replace(target)
        else:
            downloaded.replace(target)

        for extra in candidates[1:]:
            extra.unlink(missing_ok=True)

        compact_meta = {
            "title": str(info.get("title") or "YouTube Audio").strip(),
            "artist": str(
                info.get("artist")
                or info.get("channel")
                or info.get("uploader")
                or "YouTube"
            ).strip(),
            "artwork_url": _pick_artwork(info, video_id),
            "duration": float(info.get("duration") or 0),
            "is_live": False,
        }
        try:
            meta_path.write_text(json.dumps(compact_meta), encoding="utf-8")
        except OSError:
            pass
        _prune_cache_if_needed()
        return target, compact_meta


async def _ensure_cached_m4a(video_id: str) -> Path:
    target = CACHE_DIR / f"{video_id}.m4a"
    if target.exists() and target.stat().st_size > 4096:
        try:
            os.utime(target, None)
        except OSError:
            pass
        return target
    path, info = await _download_with_metadata(video_id)
    if not path.exists():
        if info.get("is_live"):
            raise HTTPException(status_code=400, detail="Use HLS manifest URL for live streams.")
        raise HTTPException(status_code=502, detail="Audio cache missing after download.")
    return path


@app.get("/")
@app.get("/health")
async def health() -> dict[str, Any]:
    return {
        "status": "ok",
        "service": "dotaro-audio-server",
        "version": APP_VERSION,
        "yt_dlp_version": await _get_yt_dlp_version(),
        "ffmpeg": _find_ffmpeg() is not None,
        "node": shutil.which("node") is not None,
        "cookies_configured": bool(_ACTIVE_COOKIES and _ACTIVE_COOKIES.exists()),
        "auth_required": bool(API_TOKEN),
    }


@app.get("/auth-check")
async def auth_check(
    authorization: Optional[str] = Header(default=None),
    token: Optional[str] = Query(default=None),
) -> dict[str, Any]:
    _verify_auth(authorization, token)
    return {
        "ok": True,
        "yt_dlp_version": await _get_yt_dlp_version(),
        "cookies_configured": bool(_ACTIVE_COOKIES and _ACTIVE_COOKIES.exists()),
    }


@app.get("/search")
async def search_track(
    q: str = Query(..., min_length=1, max_length=240),
    duration: float = Query(default=0.0, ge=0.0),
    authorization: Optional[str] = Header(default=None),
    token: Optional[str] = Query(default=None),
) -> dict[str, Any]:
    _verify_auth(authorization, token)
    cmd = _base_yt_dlp_cmd() + [
        "--flat-playlist",
        "--dump-single-json",
        f"ytsearch6:{q}",
    ]
    code, out, err = await _run_cmd(cmd, timeout=25.0)
    if code != 0 or not out.strip():
        msg = (err.strip().splitlines()[-1] if err.strip() else "Search failed.")
        raise HTTPException(status_code=502, detail=f"yt-dlp search failed: {msg}")

    data = json.loads(out)
    entries = [e for e in (data.get("entries") or []) if isinstance(e, dict) and e.get("id")]
    if not entries:
        return {"matches": []}

    q_lower = q.lower()

    def score_entry(item: dict[str, Any]) -> float:
        title = str(item.get("title") or "").lower()
        dur = float(item.get("duration") or 0)
        score = 0.0
        if "official audio" in title or "topic" in str(item.get("channel") or "").lower():
            score += 35.0
        elif "audio" in title or "lyrics" in title:
            score += 18.0
        for bad in BAD_MATCH_WORDS:
            if bad in title and bad not in q_lower:
                score -= 45.0
        if dur > 0:
            if dur < 45:
                score -= 50.0  # avoid YouTube Shorts / previews
            if duration > 30:
                diff = abs(dur - duration)
                if diff <= 8:
                    score += 40.0
                elif diff <= 20:
                    score += 20.0
                elif diff > 90:
                    score -= 35.0
        return score

    ranked = sorted(entries, key=score_entry, reverse=True)
    matches = []
    for e in ranked[:5]:
        vid = str(e["id"])
        matches.append({
            "video_id": vid,
            "title": str(e.get("title") or "").strip(),
            "artist": str(e.get("channel") or e.get("uploader") or "YouTube").strip(),
            "duration_seconds": float(e.get("duration") or 0),
            "artwork_url": _pick_artwork(e, vid),
        })
    return {"matches": matches}


@app.get("/playlist")
async def fetch_playlist(
    url: str = Query(..., min_length=6),
    limit: int = Query(default=25, ge=1, le=50),
    authorization: Optional[str] = Header(default=None),
    token: Optional[str] = Query(default=None),
) -> dict[str, Any]:
    _verify_auth(authorization, token)
    cmd = _base_yt_dlp_cmd() + [
        "--flat-playlist",
        "--playlist-end",
        str(limit),
        "--dump-single-json",
        url.strip(),
    ]
    code, out, err = await _run_cmd(cmd, timeout=30.0)
    if code != 0 or not out.strip():
        msg = (err.strip().splitlines()[-1] if err.strip() else "Playlist fetch failed.")
        raise HTTPException(status_code=502, detail=f"yt-dlp playlist failed: {msg}")

    data = json.loads(out)
    entries = data.get("entries") or []
    tracks = []
    for e in entries:
        if not isinstance(e, dict):
            continue
        vid = str(e.get("id") or "")
        if not VIDEO_ID_RE.match(vid):
            continue
        tracks.append({
            "video_id": vid,
            "title": str(e.get("title") or "YouTube Track").strip(),
            "artist": str(e.get("channel") or e.get("uploader") or "YouTube").strip(),
            "duration_seconds": float(e.get("duration") or 0),
            "artwork_url": _pick_artwork(e, vid),
            "is_live": bool(e.get("live_status") == "is_live"),
        })
    return {
        "title": str(data.get("title") or "YouTube Playlist").strip(),
        "tracks": tracks,
    }


@app.get("/resolve")
async def resolve_video(
    v: Optional[str] = Query(default=None),
    url: Optional[str] = Query(default=None),
    prepare: bool = Query(default=True),
    authorization: Optional[str] = Header(default=None),
    token: Optional[str] = Query(default=None),
) -> dict[str, Any]:
    _verify_auth(authorization, token)
    raw = (v or url or "").strip()
    video_id = _extract_video_id(raw)
    if not video_id:
        raise HTTPException(status_code=400, detail="Provide a valid 11-character YouTube video ID or URL.")

    if prepare:
        target, info = await _download_with_metadata(video_id)
    else:
        info = await _fetch_video_info(video_id)
        target = CACHE_DIR / f"{video_id}.m4a"

    is_live = bool(info.get("is_live")) or info.get("live_status") == "is_live"
    duration = float(info.get("duration") or 0)
    title = str(info.get("title") or "YouTube Audio").strip()
    artist = str(info.get("artist") or info.get("channel") or info.get("uploader") or "YouTube").strip()
    artwork = str(info.get("artwork_url") or "") or _pick_artwork(info, video_id)

    if is_live:
        hls = info.get("manifest_url") or info.get("url")
        if not isinstance(hls, str) or not hls.startswith("http"):
            raise HTTPException(status_code=502, detail="Live stream HLS URL unavailable.")
        return {
            "video_id": video_id,
            "title": title,
            "artist": artist,
            "artwork_url": artwork,
            "duration_seconds": 0.0,
            "is_live": True,
            "hls_url": hls,
        }

    if duration > MAX_VOD_DURATION_SEC and not target.exists():
        raise HTTPException(
            status_code=413,
            detail=f"Track exceeds max server cache duration ({MAX_VOD_DURATION_SEC // 60} min).",
        )

    return {
        "video_id": video_id,
        "title": title,
        "artist": artist,
        "artwork_url": artwork,
        "duration_seconds": duration,
        "is_live": False,
        "stream_path": f"/stream/{video_id}",
    }


def _parse_range_header(range_header: str, file_size: int) -> tuple[int, int]:
    m = re.match(r"^bytes=(\d*)-(\d*)$", range_header.strip())
    if not m:
        raise HTTPException(status_code=416, detail="Malformed Range header.")
    start_s, end_s = m.group(1), m.group(2)
    if not start_s and not end_s:
        raise HTTPException(status_code=416, detail="Empty Range header.")
    if not start_s:
        suffix = int(end_s)
        start = max(0, file_size - suffix)
        end = file_size - 1
    else:
        start = int(start_s)
        end = int(end_s) if end_s else file_size - 1
    if start >= file_size or end < start:
        raise HTTPException(
            status_code=416,
            detail="Range Not Satisfiable",
            headers={"Content-Range": f"bytes */{file_size}"},
        )
    end = min(end, file_size - 1)
    return start, end


@app.api_route("/stream/{video_id}", methods=["GET", "HEAD"])
async def stream_audio(
    video_id: str,
    request: Request,
    authorization: Optional[str] = Header(default=None),
    token: Optional[str] = Query(default=None),
) -> Response:
    _verify_auth(authorization, token)
    if not VIDEO_ID_RE.match(video_id):
        raise HTTPException(status_code=400, detail="Invalid video_id.")

    file_path = await _ensure_cached_m4a(video_id)
    file_size = file_path.stat().st_size
    range_header = request.headers.get("range")

    base_headers = {
        "Accept-Ranges": "bytes",
        "Cache-Control": "private, max-age=3600",
        "Content-Disposition": f'inline; filename="{video_id}.m4a"',
    }

    if range_header:
        start, end = _parse_range_header(range_header, file_size)
        chunk_total = end - start + 1
        headers = {
            **base_headers,
            "Content-Range": f"bytes {start}-{end}/{file_size}",
            "Content-Length": str(chunk_total),
        }
        if request.method == "HEAD":
            return Response(status_code=206, headers=headers, media_type="audio/mp4")

        def iter_range():
            with file_path.open("rb") as f:
                f.seek(start)
                remaining = chunk_total
                while remaining > 0:
                    data = f.read(min(65536, remaining))
                    if not data:
                        break
                    remaining -= len(data)
                    yield data

        return StreamingResponse(
            iter_range(),
            status_code=206,
            headers=headers,
            media_type="audio/mp4",
        )

    headers = {
        **base_headers,
        "Content-Length": str(file_size),
    }
    if request.method == "HEAD":
        return Response(status_code=200, headers=headers, media_type="audio/mp4")

    def iter_full():
        with file_path.open("rb") as f:
            while True:
                data = f.read(65536)
                if not data:
                    break
                yield data

    return StreamingResponse(
        iter_full(),
        status_code=200,
        headers=headers,
        media_type="audio/mp4",
    )


@app.exception_handler(HTTPException)
async def _http_exc_handler(_: Request, exc: HTTPException) -> JSONResponse:
    return JSONResponse(
        status_code=exc.status_code,
        content={"error": exc.detail},
        headers=exc.headers,
    )


if __name__ == "__main__":
    import uvicorn

    port = int(os.environ.get("PORT", "8787"))
    uvicorn.run(app, host="0.0.0.0", port=port, workers=1)
