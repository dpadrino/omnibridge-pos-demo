@echo off
setlocal
title OmniBridge POS - Diagnostico de Bascula Serial
echo ====================================================================
echo   Iniciando Suite de Diagnostico de Bascula Serial...
echo ====================================================================

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0diagnose_scale.ps1" %*

echo.
echo Presione cualquier tecla para salir...
pause >nul
