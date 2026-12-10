@echo off
title GOKTURKSS Yonetim Paneli
cd /d "%~dp0"
start "" http://localhost:4747/#ann
node sunucu.js
pause
