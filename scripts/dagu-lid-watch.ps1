<#
.SYNOPSIS
  dagu-lid-watch.ps1 -- Xiaomi Pad 5 Pro 12.4 (dagu) 磁吸合盖息屏/锁屏 + 开盖瞬亮守护脚本
  作者：酷安@牙酷9527 (https://github.com/mx755/dagu-uefi)
.DESCRIPTION
  通过 RegNotifyChangeKeyValue 零 CPU 监听 HKLM\SYSTEM\CurrentControlSet\Services\dagu-kb\Parameters\LidClosed：
    - LidClosed = 1：立刻通过 \\.\ElishBacklight (IOCTL_ELISHBL_SET_POWER = 0) 关闭双 KTZ8866 背光，可选自动锁屏
    - LidClosed = 0：立刻恢复背光 (SET_POWER = 1)
  完全不触碰 S0ix / DPU 睡眠状态，无睡死/黑屏风险，瞬开瞬关。
#>
param(
    [switch]$LockOnClose
)
$ErrorActionPreference = 'Stop'

$code = @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public static class DaguLidNative {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr sa, uint disp, uint flags, IntPtr tmpl);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] inBuf, int inLen, byte[] outBuf, int outLen, out int ret, IntPtr ov);
    [DllImport("advapi32.dll", CharSet = CharSet.Unicode)]
    public static extern int RegOpenKeyExW(UIntPtr hKey, string subKey, uint options, int samDesired, out IntPtr hkResult);
    [DllImport("advapi32.dll")]
    public static extern int RegNotifyChangeKeyValue(IntPtr hKey, bool watchSubtree, uint dwNotifyFilter, IntPtr hEvent, bool fAsynchronous);
    [DllImport("advapi32.dll")]
    public static extern int RegCloseKey(IntPtr hKey);
    [DllImport("user32.dll")]
    public static extern bool LockWorkStation();

    public static readonly UIntPtr HKEY_LOCAL_MACHINE = (UIntPtr)0x80000002u;
    public const int KEY_NOTIFY = 0x0010;
    public const int KEY_READ = 0x20019;
    public const uint REG_NOTIFY_CHANGE_LAST_SET = 0x00000004u;
    const uint IOCTL_ELISHBL_SET_POWER = 0x8A11240Cu;

    public static bool SetBacklightPower(bool on) {
        using (SafeFileHandle h = CreateFileW("\\\\.\\ElishBacklight", 0xC0000000u, 3u, IntPtr.Zero, 3u, 0u, IntPtr.Zero)) {
            if (h.IsInvalid) return false;
            byte[] inp = BitConverter.GetBytes(on ? 1u : 0u);
            int ret = 0;
            return DeviceIoControl(h, IOCTL_ELISHBL_SET_POWER, inp, 4, null, 0, out ret, IntPtr.Zero);
        }
    }
}
'@

if (-not ('DaguLidNative' -as [type])) {
    Add-Type -Language CSharp -TypeDefinition $code
}

$subKey = 'SYSTEM\CurrentControlSet\Services\dagu-kb\Parameters'
$regPath = "HKLM:\$subKey"
$logPath = 'C:\Windows\Temp\dagu_lid_watch.log'

function Write-LidLog([string]$msg) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'), $msg
    Add-Content -Path $logPath -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

Write-LidLog "dagu-lid-watch started LockOnClose=$LockOnClose"
$lastClosed = -1

# Ensure key exists before opening notify handle
if (-not (Test-Path $regPath)) {
    New-Item -Path $regPath -Force | Out-Null
}

$hk = [IntPtr]::Zero
$rc = [DaguLidNative]::RegOpenKeyExW([DaguLidNative]::HKEY_LOCAL_MACHINE, $subKey, 0, ([DaguLidNative]::KEY_NOTIFY -bor [DaguLidNative]::KEY_READ), [ref]$hk)
if ($rc -ne 0) {
    Write-LidLog "RegOpenKeyExW failed rc=$rc"
    exit 1
}

try {
    while ($true) {
        $props = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
        $mode = if ($null -ne $props.LidMode) { [int]$props.LidMode } else { 0 }
        $closed = if ($null -ne $props.LidClosed) { [int]$props.LidClosed } else { 0 }

        if ($mode -eq 1 -and $closed -ne $lastClosed) {
            if ($closed -eq 1) {
                # 400ms debounce to ignore brief magnetic cover bounce
                Start-Sleep -Milliseconds 400
                $recheck = Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue
                $stillClosed = if ($null -ne $recheck.LidClosed) { [int]$recheck.LidClosed } else { 0 }
                if ($stillClosed -ne 1) {
                    continue
                }
                $ok = [DaguLidNative]::SetBacklightPower($false)
                Write-LidLog "CLOSE -> BL_EN=0 ok=$ok"
                if ($LockOnClose) {
                    [void][DaguLidNative]::LockWorkStation()
                    Write-LidLog "CLOSE -> LockWorkStation"
                }
            } else {
                $ok = [DaguLidNative]::SetBacklightPower($true)
                Write-LidLog "OPEN  -> BL_EN=1 ok=$ok"
            }
            $lastClosed = $closed
        } elseif ($mode -ne 1) {
            $lastClosed = -1
        }

        # Synchronous zero-CPU wait until any value in dagu-kb\Parameters changes
        [void][DaguLidNative]::RegNotifyChangeKeyValue($hk, $false, [DaguLidNative]::REG_NOTIFY_CHANGE_LAST_SET, [IntPtr]::Zero, $false)
    }
} finally {
    if ($hk -ne [IntPtr]::Zero) { [void][DaguLidNative]::RegCloseKey($hk) }
}
