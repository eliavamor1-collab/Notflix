@echo off
chcp 65001 >nul
title Notflix Catalog Editor
cd /d "%~dp0"

where node >nul 2>nul
if errorlevel 1 (
  echo.
  echo Node.js is not installed or not on PATH.
  echo Install Node.js from https://nodejs.org and run this file again.
  echo.
  pause
  exit /b 1
)

node server.mjs %*
if errorlevel 1 (
  echo.
  echo The editor server stopped with an error. See the message above.
  echo.
  pause
)
