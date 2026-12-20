@echo off
rem XBPM for Salesforce installer for Windows: runs install.ps1 next to this file (no change to the execution policy).
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
if "%~1"=="" pause
