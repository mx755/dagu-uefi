@echo off
chcp 65001 >nul
echo === 临时测试 kShimC4dagu 双系统菜单 (不改写分区) ===
echo 作者：酷安@牙酷9527  ^|  默认倒计时：8 秒
echo 镜像：boot_a-kshim-dagu-v3-hv2.img
echo 请确认平板处于 Fastboot 模式。
pause
set "FB=fastboot.exe"
if exist "%~dp0fastboot.exe" set "FB=%~dp0fastboot.exe"
if exist "%~dp0..\..\platform-tools\fastboot.exe" set "FB=%~dp0..\..\platform-tools\fastboot.exe"
"%FB%" devices
"%FB%" boot "%~dp0boot_a-kshim-dagu-v3-hv2.img"
pause
