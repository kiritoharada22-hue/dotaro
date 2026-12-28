# Dotaro Private Audio Server (Tier 3)

Lightweight FastAPI + `yt-dlp` audio server that streams clean, RFC 7233 `HTTP 206` AAC `.m4a` audio to Dotaro's native iOS `AVPlayer` and Android `MediaPlayer` (Spotify-style Lock Screen cover artwork, live scrubber, AirPods Prev/Next, and screen-off playback).

## 3-Minute Free Deploy on Render.com (No Credit Card)

1. Sign in at **https://dashboard.render.com** with GitHub.
2. Click **New + -> Web Service** -> select your `dotaro` repository.
3. Configure:
   - **Name:** `dotaro-audio` (or any name)
   - **Root Directory:** `dotaro_audio_server`
   - **Runtime:** `Docker`
   - **Instance Type:** `Free` (\$0/month)
4. Under **Environment Variables**, add:
   - `API_TOKEN` = any secret password you choose (e.g. a 32-char random token)
   - *(Recommended for cloud hosts)* `YT_COOKIES_B64` = base64-encoded Netscape `cookies.txt` exported from a secondary YouTube account
5. Click **Create Web Service**.
6. Once live, copy your `https://<name>.onrender.com` URL and `API_TOKEN` into **Dotaro -> Settings -> Private Audio Server** and tap **Test Connection**.

## Local Run (Windows / macOS / Linux)

```bash
pip install -r requirements.txt
set API_TOKEN=my-secret-token
uvicorn app:app --host 0.0.0.0 --port 8787
```
