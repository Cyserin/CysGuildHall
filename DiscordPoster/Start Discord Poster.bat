@echo off
title Cys's Guild Hall - Discord poster
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0DiscordPoster.ps1" %*
if errorlevel 1 pause
