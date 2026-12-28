@echo off
chcp 65001 >nul
echo === 刷入 kShimC4dagu 双系统启动菜单到 boot_a ===
echo 作者：酷安@牙酷9527  ^|  默认倒计时：8 秒
echo 镜像：boot_a-kshim-dagu-v3-hv2.img
echo 注意：已通过 fastboot boot 实测进入 Win11 桌面；其他入口暂未测试。
echo 原厂备份位置：..\stock_backup\stock_boot_a.img
echo 随时可用 restore-stock-boot_a.cmd 还原。
pause
set "FB=fastboot.exe"
if exist "%~dp0fastboot.exe" set "FB=%~dp0fastboot.exe"
if exist "%~dp0..\..\platform-tools\fastboot.exe" set "FB=%~dp0..\..\platform-tools\fastboot.exe"
"%FB%" devices
"%FB%" flash boot_a "%~dp0boot_a-kshim-dagu-v3-hv2.img"
if errorlevel 1 (
  echo [失败] 刷入失败。
  pause
  exit /b 1
)
echo [完成] 已刷入 boot_a，现在重启即可直接看到开机双系统菜单。
pause
