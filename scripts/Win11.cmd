@echo off
chcp 65001 >nul
setlocal

echo ============================================================
echo   小米平板 5 Pro 12.4 (dagu) Windows 11 ARM64 无损引导脚本
echo   作者 / 适配：酷安@牙酷9527
echo ============================================================
echo.

set "IMG="
if exist "%~dp0boot-dagu-silicium.img" set "IMG=%~dp0boot-dagu-silicium.img"
if not defined IMG if exist "%~dp0images\boot-dagu-silicium.img" set "IMG=%~dp0images\boot-dagu-silicium.img"
if not defined IMG (
    echo [错误] 未找到 UEFI 引导镜像 boot-dagu-silicium.img！
    echo 请将 boot-dagu-silicium.img 放在本脚本同目录，或 images\ 目录下。
    pause
    exit /b 1
)

set "FB="
if exist "%~dp0fastboot.exe" set "FB=%~dp0fastboot.exe"
if not defined FB if exist "%~dp0platform-tools\fastboot.exe" set "FB=%~dp0platform-tools\fastboot.exe"
if not defined FB (
    where fastboot.exe >nul 2>&1
    if %errorlevel%==0 set "FB=fastboot.exe"
)
if not defined FB (
    echo [错误] 未找到 fastboot.exe！
    echo 请下载 Android Platform-Tools，解压到本脚本同目录或 platform-tools\ 目录，或加入系统 PATH。
    pause
    exit /b 1
)

echo [信息] 使用镜像: %IMG%
echo [信息] 使用工具: %FB%
echo [信息] 请确认平板已进入 Fastboot 模式并连接 USB-A 转 USB-C 数据线...
echo.
"%FB%" boot "%IMG%"
echo.
pause
