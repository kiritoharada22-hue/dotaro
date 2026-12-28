# Dotaro Private Audio Server (Tier 3)

Lightweight FastAPI + `yt-dlp` audio server that streams clean, RFC 7233 `HTTP 206` AAC `.m4a` audio to Dotaro's native iOS `AVPlayer` and Android `MediaPlayer` (Spotify-style Lock Screen cover artwork, live scrubber, AirPods Prev/Next, ad-free, and screen-off playback).

---

## Option 1: Windows PC + Free Tailscale (\$0 Forever, Zero Credit Card)

Works on **both Wi-Fi and 4G/5G anywhere in the world** using your clean home IP (zero cloud-IP bot blocks, zero port forwarding).

1. Install **[Tailscale](https://tailscale.com/download)** (free personal account) on your Windows PC and on your iPhone/Android, signed into the same account.
2. Double-click `start_windows.bat` (or run in PowerShell):
   ```powershell
   pip install -r requirements.txt
   $env:API_TOKEN = "choose-your-secret-password"
   uvicorn app:app --host 0.0.0.0 --port 8787
   ```
3. Copy your PC's Tailscale IP (e.g. `100.x.y.z`) into **Dotaro -> Settings -> Private Audio Server (Optional)**:
   - **Server URL:** `http://100.x.y.z:8787`
   - **API Token:** `choose-your-secret-password`
4. Tap **Test Connection** -> **Save**.

---

## Option 2: Spare Android Phone 24/7 with Termux + Tailscale (\$0 Forever, Zero Card, PC Off)

Plug any old Android phone into a charger on home Wi-Fi (~1W power):

1. Install **Termux** (from F-Droid) and **Tailscale** on the spare Android phone.
2. In Termux:
   ```bash
   pkg update && pkg upgrade -y
   pkg install -y python ffmpeg nodejs git
   pip install fastapi "uvicorn[standard]" "yt-dlp[default]"
   git clone https://github.com/kiritoharada22-hue/dotaro.git
   cd dotaro/dotaro_audio_server
   API_TOKEN="choose-your-secret-password" CACHE_MAX_MB=64 python app.py
   ```
3. Paste `http://<spare-phone-tailscale-ip>:8787` + your `API_TOKEN` into Dotaro Settings.

---

## Option 3: Docker on Any Cloud VPS (Oracle Always-Free / Render / Hetzner)

```bash
docker build -t dotaro-audio .
docker run -d --restart unless-stopped -p 8787:8787 \
  -e API_TOKEN="choose-your-secret-password" \
  -e CACHE_MAX_MB=128 \
  -e YT_COOKIES_B64="<optional-base64-cookies-txt>" \
  dotaro-audio
```
