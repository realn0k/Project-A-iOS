@echo off
chcp 65001 >nul
cd /d "%~dp0"
if not exist ".github\workflows" mkdir ".github\workflows"
copy /y "build-ipa.yml" ".github\workflows\build-ipa.yml" >nul
if errorlevel 1 (
  echo   Не получилось скопировать build-ipa.yml
  pause
) else (
  echo   Готово: файл сборки лежит в .github\workflows\build-ipa.yml
  timeout /t 4 >nul
)
