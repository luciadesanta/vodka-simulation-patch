@echo off
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if defined PROCESSOR_ARCHITEW6432 set "PS=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
start "VODKA Simulation Patch" "%PS%" -WindowStyle Hidden -NoLogo -NoProfile -ExecutionPolicy Bypass -STA -File "%~dp0VodkaSimulationPatch.ps1"