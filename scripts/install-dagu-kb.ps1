#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Xiaomi Pad 5 Pro 12.4 (dagu) Nanosic 803 磁吸键盘驱动幂等安装脚本
    作者：酷安@牙酷9527 (https://github.com/mx755/dagu-uefi)
.DESCRIPTION
    自动导入测试证书、安装 dagu-keyboard.inf，并确保系统中仅存在唯一一个 ROOT\DAGU_KB 虚拟设备，
    避免重复创建多个设备实例导致 GENI I2C MMIO 并发冲突。
#>
param(
    [string]$DriverDir = $PSScriptRoot
)

$ErrorActionPreference = 'Stop'
$cer = Join-Path $DriverDir 'DaguKbCert.cer'
$inf = Join-Path $DriverDir 'dagu-keyboard.inf'

if (!(Test-Path $cer) -or !(Test-Path $inf)) {
    throw "未在 $DriverDir 中找到 DaguKbCert.cer 或 dagu-keyboard.inf，请先解压 dagu-keyboard-v7-exp.zip 并将本脚本放在同目录运行。"
}

Write-Host "[1/4] 导入测试证书..." -ForegroundColor Cyan
certutil -addstore -f Root $cer | Out-Null
certutil -addstore -f TrustedPublisher $cer | Out-Null

Write-Host "[2/4] 安装驱动包到驱动存储..." -ForegroundColor Cyan
pnputil /add-driver $inf /install

Write-Host "[3/4] 清理多余的 ROOT\DAGU_KB 设备实例（防止重复挂载冲突）..." -ForegroundColor Cyan
$existing = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
    $_.HardwareID -contains 'ROOT\DAGU_KB' -or $_.FriendlyName -like '*Nanosic 803*'
})

if ($existing.Count -gt 1) {
    $existing | Select-Object -Skip 1 | ForEach-Object {
        Write-Host "  移除重复实例: $($_.InstanceId)" -ForegroundColor Yellow
        pnputil /remove-device $_.InstanceId | Out-Null
    }
}

if ($existing.Count -eq 0) {
    Write-Host "[4/4] 创建唯一虚拟设备节点 ROOT\DAGU_KB 并绑定驱动..." -ForegroundColor Cyan
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public class DaguKbDev {
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode)]
    public static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid g, IntPtr h);
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode)]
    public static extern bool SetupDiCreateDeviceInfo(IntPtr s, string n, ref Guid g, string d, IntPtr h, uint f, byte[] o);
    [DllImport("setupapi.dll", CharSet=CharSet.Unicode)]
    public static extern bool SetupDiSetDeviceRegistryProperty(IntPtr s, byte[] o, uint p, byte[] b, uint l);
    [DllImport("setupapi.dll")]
    public static extern bool SetupDiCallClassInstaller(uint f, IntPtr s, byte[] o);
    [DllImport("setupapi.dll")]
    public static extern bool SetupDiDestroyDeviceInfoList(IntPtr s);
    [DllImport("newdev.dll", CharSet=CharSet.Unicode)]
    public static extern bool UpdateDriverForPlugAndPlayDevices(IntPtr h, string id, string inf, uint f, out bool r);
}
'@
    $guid = [Guid]"{745a17a0-74d3-11d0-b6fe-00a0c90f57da}"
    $set = [DaguKbDev]::SetupDiCreateDeviceInfoList([ref]$guid, [IntPtr]::Zero)
    $devInfo = New-Object byte[] 32
    [BitConverter]::GetBytes(32).CopyTo($devInfo, 0)
    [DaguKbDev]::SetupDiCreateDeviceInfo($set, "HIDClass", [ref]$guid, "Xiaomi Pad 5 Pro 12.4 Magnetic Keyboard (Nanosic 803)", [IntPtr]::Zero, 1, $devInfo) | Out-Null
    $hwId = [Text.Encoding]::Unicode.GetBytes("ROOT\DAGU_KB`0`0")
    [DaguKbDev]::SetupDiSetDeviceRegistryProperty($set, $devInfo, 1, $hwId, $hwId.Length) | Out-Null
    [DaguKbDev]::SetupDiCallClassInstaller(0x19, $set, $devInfo) | Out-Null
    [DaguKbDev]::SetupDiDestroyDeviceInfoList($set) | Out-Null

    $reboot = $false
    [DaguKbDev]::UpdateDriverForPlugAndPlayDevices([IntPtr]::Zero, "ROOT\DAGU_KB", $inf, 1, [ref]$reboot) | Out-Null
} else {
    Write-Host "[4/4] 检测到已有 ROOT\DAGU_KB 设备，跳过重复创建并更新驱动..." -ForegroundColor Green
    pnputil /scan-devices | Out-Null
}

Write-Host "`n安装完成！请等待 3 秒后检查诊断日志 C:\Windows\Temp\nanosic_diag.txt。" -ForegroundColor Green
