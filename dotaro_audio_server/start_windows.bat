@echo off
title Dotaro Private Audio Server (Tier 3)
cd /d "%~dp0"
if not exist ".venv\Scripts\python.exe" (
  echo [Dotaro] Creating local Python virtual environment...
  python -m venv .venv
  .venv\Scripts\pip.exe install -r requirements.txt imageio-ffmpeg
)
if exist ".env" (
  for /f "usebackq tokens=1,* delims==" %%A in (".env") do (
    if not "%%A"=="" set "%%A=%%B"
  )
)
if "%API_TOKEN%"=="" (
  set /p API_TOKEN=Enter your API_TOKEN secret (or press Enter for none): 
)
echo [Dotaro] Starting Tier 3 Private Audio Server on http://0.0.0.0:8787 ...
.venv\Scripts\python.exe -m uvicorn app:app --host 0.0.0.0 --port 8787 --workers 1
pause
