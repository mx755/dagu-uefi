@echo off
chcp 65001 >nul
echo === Xiaomi Pad 5 Pro 12.4 (dagu) 恢复原厂 boot_a ===
echo 请确认平板处于 Fastboot 模式。
pause
set "FB=fastboot.exe"
if exist "%~dp0fastboot.exe" set "FB=%~dp0fastboot.exe"
if exist "%~dp0..\..\platform-tools\fastboot.exe" set "FB=%~dp0..\..\platform-tools\fastboot.exe"
"%FB%" devices
"%FB%" flash boot_a "%~dp0..\stock_backup\stock_boot_a.img"
if errorlevel 1 (
  echo [失败] 刷入失败，请检查 USB 连接或 Fastboot 状态。
  pause
  exit /b 1
)
echo [完成] 原厂 boot_a 已恢复。
pause
