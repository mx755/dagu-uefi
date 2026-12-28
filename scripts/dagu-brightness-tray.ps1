<#
.SYNOPSIS
  dagu-brightness-tray.ps1 -- Xiaomi Pad 5 Pro 12.4 (dagu) 双 KTZ8866 亮度控制托盘 + 磁吸键盘亮度键守护
  作者：酷安@牙酷9527 (https://github.com/mx755/dagu-uefi)
.DESCRIPTION
  1. 系统托盘滑块：左键弹出触控友好的亮度滑块与 -/+ 按钮，右键预设档位 / 保存开机亮度 / 息屏。
  2. 原生磁吸键盘亮度键直通：通过 Win32 RawInput (WM_INPUT, Consumer UsagePage 0x0C Usage 0x01)
     零 CPU 监听 dagu-kb 上报的 0x006F (亮度-) / 0x0070 (亮度+)，支持长按连调！
  3. 备用全局快捷键：Ctrl+Alt+F7 (亮度-) / Ctrl+Alt+F8 (亮度+) / Ctrl+Alt+F6 (开关背光)。
  4. 无焦点悬浮 OSD 提示条：调节时在屏幕顶部居中显示当前百分比，1.3 秒自动隐藏。
  5. 防抖自动持久化：最后一次调光 2 秒后自动写入 BootLevel，重启记住亮度。
#>
$ErrorActionPreference = 'Stop'

$code = @'
using System;
using System.ComponentModel;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Microsoft.Win32.SafeHandles;

public static class DaguBlNative {
    public const uint IOCTL_GET_INFO  = 0x8A112400u;
    public const uint IOCTL_SET_LEVEL = 0x8A112404u;
    public const uint IOCTL_SET_POWER = 0x8A11240Cu;
    public const uint SETF_PERSIST    = 1u;
    public const int  INFO_SIZE       = 60;

    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr sa, uint disp, uint flags, IntPtr tmpl);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, byte[] inBuf, int inLen, byte[] outBuf, int outLen, out int ret, IntPtr ov);

    public static byte[] Ioctl(uint code, byte[] inBuf, int outLen) {
        using (SafeFileHandle h = CreateFileW("\\\\.\\ElishBacklight", 0xC0000000u, 3u, IntPtr.Zero, 3u, 0u, IntPtr.Zero)) {
            if (h.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error(), "open ElishBacklight");
            byte[] o = new byte[outLen > 0 ? outLen : 1];
            int r = 0;
            bool ok = DeviceIoControl(h, code, inBuf, inBuf == null ? 0 : inBuf.Length, outLen == 0 ? null : o, outLen, out r, IntPtr.Zero);
            if (!ok) throw new Win32Exception(Marshal.GetLastWin32Error(), "IOCTL 0x" + code.ToString("X8"));
            if (outLen == 0) return new byte[0];
            Array.Resize(ref o, r);
            return o;
        }
    }

    public struct BlInfo {
        public uint Version, State, Level, MaxLevel, MinLevel;
    }

    public static BlInfo GetInfo() {
        byte[] b = Ioctl(IOCTL_GET_INFO, null, INFO_SIZE);
        BlInfo i = new BlInfo();
        i.Version  = BitConverter.ToUInt32(b, 0);
        i.State    = BitConverter.ToUInt32(b, 4);
        i.Level    = BitConverter.ToUInt32(b, 8);
        i.MaxLevel = BitConverter.ToUInt32(b, 12);
        i.MinLevel = BitConverter.ToUInt32(b, 16);
        return i;
    }

    public static void SetLevel(uint code, bool persist) {
        byte[] inp = new byte[8];
        BitConverter.GetBytes(code).CopyTo(inp, 0);
        BitConverter.GetBytes(persist ? SETF_PERSIST : 0u).CopyTo(inp, 4);
        Ioctl(IOCTL_SET_LEVEL, inp, 0);
    }

    public static void SetPower(bool on) {
        Ioctl(IOCTL_SET_POWER, BitConverter.GetBytes(on ? 1u : 0u), 0);
    }

    // RawInput + HotKey P/Invoke
    public const int WM_INPUT  = 0x00FF;
    public const int WM_HOTKEY = 0x0312;
    public const uint RIDEV_INPUTSINK = 0x00000100u;
    public const uint RID_INPUT       = 0x10000003u;
    public const uint RIM_TYPEHID     = 2u;
    public const uint MOD_ALT         = 0x0001u;
    public const uint MOD_CONTROL     = 0x0002u;
    public const uint MOD_NOREPEAT    = 0x4000u;

    [StructLayout(LayoutKind.Sequential)]
    public struct RAWINPUTDEVICE {
        public ushort usUsagePage;
        public ushort usUsage;
        public uint dwFlags;
        public IntPtr hwndTarget;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RAWINPUTHEADER {
        public uint dwType;
        public uint dwSize;
        public IntPtr hDevice;
        public IntPtr wParam;
    }

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterRawInputDevices(RAWINPUTDEVICE[] pRawInputDevices, uint uiNumDevices, uint cbSize);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern uint GetRawInputData(IntPtr hRawInput, uint uiCommand, IntPtr pData, ref uint pcbSize, uint cbSizeHeader);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    public static int ParseConsumerUsage(IntPtr lParam, out string hexOut) {
        hexOut = "";
        uint size = 0;
        uint hdrSize = (uint)Marshal.SizeOf(typeof(RAWINPUTHEADER));
        if (GetRawInputData(lParam, RID_INPUT, IntPtr.Zero, ref size, hdrSize) != 0 || size == 0 || size > 4096) {
            return -1;
        }
        IntPtr buf = Marshal.AllocHGlobal((int)size);
        try {
            if (GetRawInputData(lParam, RID_INPUT, buf, ref size, hdrSize) != size) return -1;
            RAWINPUTHEADER hdr = (RAWINPUTHEADER)Marshal.PtrToStructure(buf, typeof(RAWINPUTHEADER));
            if (hdr.dwType != RIM_TYPEHID) return -1;
            int off = (int)hdrSize;
            uint dwSizeHid = (uint)Marshal.ReadInt32(buf, off);
            uint dwCount   = (uint)Marshal.ReadInt32(buf, off + 4);
            int dataOff = off + 8;
            if (dwSizeHid < 2 || dwCount < 1 || dataOff + dwSizeHid > size) return -1;
            byte[] raw = new byte[Math.Min(dwSizeHid, 8u)];
            Marshal.Copy(IntPtr.Add(buf, dataOff), raw, 0, raw.Length);
            hexOut = BitConverter.ToString(raw);
            if (raw.Length >= 3 && raw[0] == 0x03) {
                return raw[1] | (raw[2] << 8);
            }
            if (raw.Length == 2) {
                return raw[0] | (raw[1] << 8);
            }
            return -1;
        } finally {
            Marshal.FreeHGlobal(buf);
        }
    }
}

public class DaguOsdForm : Form {
    public DaguOsdForm() {
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        ShowInTaskbar = false;
        TopMost = true;
        BackColor = Color.FromArgb(28, 28, 32);
        Opacity = 0.92;
        Size = new Size(300, 62);
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override CreateParams CreateParams {
        get {
            CreateParams cp = base.CreateParams;
            cp.ExStyle |= 0x08000000 | 0x00000080 | 0x00000008; // NOACTIVATE | TOOLWINDOW | TOPMOST
            return cp;
        }
    }
}

public class DaguMsgForm : Form {
    public event Action<int, string> OnConsumerUsage;
    public event Action<int> OnHotkey;
    public DaguMsgForm() {
        ShowInTaskbar = false;
        FormBorderStyle = FormBorderStyle.None;
        Opacity = 0;
        Size = new Size(1, 1);
        Location = new Point(-10000, -10000);
        var _ = Handle; // force handle creation
    }
    protected override bool ShowWithoutActivation { get { return true; } }
    protected override void WndProc(ref Message m) {
        if (m.Msg == DaguBlNative.WM_INPUT) {
            string hex;
            int u = DaguBlNative.ParseConsumerUsage(m.LParam, out hex);
            if (u >= 0 && OnConsumerUsage != null) OnConsumerUsage(u, hex);
        } else if (m.Msg == DaguBlNative.WM_HOTKEY) {
            if (OnHotkey != null) OnHotkey(m.WParam.ToInt32());
        }
        base.WndProc(ref m);
    }
}
'@

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
if (-not ('DaguBlNative' -as [type])) {
    Add-Type -Language CSharp -ReferencedAssemblies System.Windows.Forms,System.Drawing -TypeDefinition $code
}

$logPath = 'C:\Windows\Temp\dagu_brightness.log'
function Write-BrtLog([string]$msg) {
    $line = "[{0}] {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff'), $msg
    Add-Content -Path $logPath -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}

# Single instance guard
$mutex = New-Object System.Threading.Mutex($false, 'Local\DaguBrightnessTrayMutex')
if (-not $mutex.WaitOne(0, $false)) {
    exit 0
}

$info = [DaguBlNative]::GetInfo()
$script:minLvl = [int]$info.MinLevel
$script:maxLvl = [int]$info.MaxLevel
if ($script:maxLvl -le $script:minLvl) { $script:minLvl = 50; $script:maxLvl = 2047 }

function CodeToPct([int]$c) {
    if ($c -le $script:minLvl) { return 0 }
    return [int][math]::Max(0, [math]::Min(100, [math]::Round(100.0 * ($c - $script:minLvl) / ($script:maxLvl - $script:minLvl))))
}
function PctToCode([int]$p) {
    $p = [math]::Max(0, [math]::Min(100, $p))
    return [uint32][math]::Round($script:minLvl + ($script:maxLvl - $script:minLvl) * $p / 100.0)
}

$script:curPct = CodeToPct ([int]$info.Level)
$script:blOn = (($info.State -band 0x40) -ne 0) -or (($info.State -band 0x10) -ne 0)
$script:rawLogs = 0
$script:holdDir = 0
$script:updatingUi = $false

# Sun icon drawn in memory (sharp on HiDPI)
$bmp = New-Object System.Drawing.Bitmap(32, 32)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$g.Clear([System.Drawing.Color]::Transparent)
$pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 255, 204, 64), 2.5)
$brush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 204, 64))
$g.FillEllipse($brush, 10, 10, 12, 12)
for ($a = 0; $a -lt 8; $a++) {
    $rad = $a * [math]::PI / 4.0
    $x1 = [float](16 + [math]::Cos($rad) * 8.5)
    $y1 = [float](16 + [math]::Sin($rad) * 8.5)
    $x2 = [float](16 + [math]::Cos($rad) * 13.0)
    $y2 = [float](16 + [math]::Sin($rad) * 13.0)
    $g.DrawLine($pen, $x1, $y1, $x2, $y2)
}
$g.Dispose(); $pen.Dispose(); $brush.Dispose()
$icon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())

$ni = New-Object System.Windows.Forms.NotifyIcon
$ni.Icon = $icon
$ni.Text = "dagu 亮度: $($script:curPct)%"
$ni.Visible = $true

# OSD pill
$osd = New-Object DaguOsdForm
$osdLabel = New-Object System.Windows.Forms.Label
$osdLabel.ForeColor = [System.Drawing.Color]::White
$osdLabel.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 11, [System.Drawing.FontStyle]::Bold)
$osdLabel.Location = New-Object System.Drawing.Point(16, 10)
$osdLabel.Size = New-Object System.Drawing.Size(268, 24)
$osdLabel.Text = "亮度 $($script:curPct)%"
$osd.Controls.Add($osdLabel)

$osdBarBg = New-Object System.Windows.Forms.Panel
$osdBarBg.BackColor = [System.Drawing.Color]::FromArgb(70, 70, 80)
$osdBarBg.Location = New-Object System.Drawing.Point(16, 40)
$osdBarBg.Size = New-Object System.Drawing.Size(268, 10)
$osd.Controls.Add($osdBarBg)

$osdBarFill = New-Object System.Windows.Forms.Panel
$osdBarFill.BackColor = [System.Drawing.Color]::FromArgb(255, 204, 64)
$osdBarFill.Location = New-Object System.Drawing.Point(0, 0)
$osdBarFill.Size = New-Object System.Drawing.Size(([int](268 * $script:curPct / 100)), 10)
$osdBarBg.Controls.Add($osdBarFill)

$osdTimer = New-Object System.Windows.Forms.Timer
$osdTimer.Interval = 1300
$osdTimer.add_Tick({ $osdTimer.Stop(); $osd.Hide() })

function Show-Osd([int]$pct, [string]$prefix = '亮度') {
    $osdLabel.Text = "$prefix  $pct%"
    $osdBarFill.Width = [int][math]::Max(0, [math]::Min(268, [math]::Round(268.0 * $pct / 100.0)))
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $osd.Location = New-Object System.Drawing.Point(($wa.Left + [int](($wa.Width - $osd.Width) / 2)), ($wa.Top + 40))
    if (-not $osd.Visible) { $osd.Show() }
    $osdTimer.Stop(); $osdTimer.Start()
}

# Debounced BootLevel persistence timer (saves 2s after last change)
$saveTimer = New-Object System.Windows.Forms.Timer
$saveTimer.Interval = 2000
$saveTimer.add_Tick({
    $saveTimer.Stop()
    try {
        [DaguBlNative]::SetLevel((PctToCode $script:curPct), $true)
    } catch {
        Write-BrtLog "Persist failed: $($_.Exception.Message)"
    }
})

# Popup slider window (touch friendly)
$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'FixedToolWindow'
$form.StartPosition = 'Manual'
$form.TopMost = $true
$form.BackColor = [System.Drawing.Color]::FromArgb(32, 32, 36)
$form.ForeColor = [System.Drawing.Color]::White
$form.Size = New-Object System.Drawing.Size(380, 128)
$form.Text = 'dagu 屏幕亮度'
$form.ShowInTaskbar = $false

$lblPct = New-Object System.Windows.Forms.Label
$lblPct.Location = New-Object System.Drawing.Point(16, 10)
$lblPct.Size = New-Object System.Drawing.Size(220, 24)
$lblPct.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 11, [System.Drawing.FontStyle]::Bold)
$lblPct.Text = "亮度：$($script:curPct)%"
$form.Controls.Add($lblPct)

$btnMinus = New-Object System.Windows.Forms.Button
$btnMinus.Text = '－'
$btnMinus.Location = New-Object System.Drawing.Point(12, 42)
$btnMinus.Size = New-Object System.Drawing.Size(44, 40)
$btnMinus.FlatStyle = 'Flat'
$btnMinus.BackColor = [System.Drawing.Color]::FromArgb(56, 56, 64)
$btnMinus.ForeColor = [System.Drawing.Color]::White
$form.Controls.Add($btnMinus)

$tb = New-Object System.Windows.Forms.TrackBar
$tb.Minimum = 0; $tb.Maximum = 100; $tb.TickFrequency = 10
$tb.Location = New-Object System.Drawing.Point(62, 40)
$tb.Size = New-Object System.Drawing.Size(242, 46)
$tb.Value = $script:curPct
$form.Controls.Add($tb)

$btnPlus = New-Object System.Windows.Forms.Button
$btnPlus.Text = '＋'
$btnPlus.Location = New-Object System.Drawing.Point(310, 42)
$btnPlus.Size = New-Object System.Drawing.Size(44, 40)
$btnPlus.FlatStyle = 'Flat'
$btnPlus.BackColor = [System.Drawing.Color]::FromArgb(56, 56, 64)
$btnPlus.ForeColor = [System.Drawing.Color]::White
$form.Controls.Add($btnPlus)

function Apply-Brightness([int]$pct, [bool]$showOsd, [bool]$persistNow = $false) {
    $pct = [math]::Max(0, [math]::Min(100, $pct))
    try {
        [DaguBlNative]::SetLevel((PctToCode $pct), $persistNow)
        $script:curPct = $pct
        $ni.Text = "dagu 亮度: $pct%"
        $lblPct.Text = "亮度：$pct%"
        if (-not $script:updatingUi) {
            $script:updatingUi = $true
            $tb.Value = $pct
            $script:updatingUi = $false
        }
        if ($showOsd) { Show-Osd $pct }
        if (-not $persistNow) { $saveTimer.Stop(); $saveTimer.Start() }
    } catch {
        $ni.Text = 'dagu 亮度: 通讯错误'
        Write-BrtLog "SetLevel($pct) failed: $($_.Exception.Message)"
    }
}

$tb.add_ValueChanged({
    if (-not $script:updatingUi) {
        Apply-Brightness $tb.Value $false $false
    }
})
$btnMinus.add_Click({ Apply-Brightness ($script:curPct - 5) $false $false })
$btnPlus.add_Click({ Apply-Brightness ($script:curPct + 5) $false $false })
$form.add_Deactivate({ $form.Hide() })
$form.add_FormClosing({ param($s, $e) if ($e.CloseReason -eq 'UserClosing') { $e.Cancel = $true; $form.Hide() } })

$ni.add_MouseClick({
    param($s, $e)
    if ($e.Button -eq 'Left') {
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $form.Location = New-Object System.Drawing.Point(($wa.Right - $form.Width - 10), ($wa.Bottom - $form.Height - 10))
        $script:updatingUi = $true
        $tb.Value = $script:curPct
        $script:updatingUi = $false
        $form.Show(); $form.Activate()
    }
})

$menu = New-Object System.Windows.Forms.ContextMenuStrip
foreach ($p in 10, 25, 40, 55, 70, 85, 100) {
    $it = $menu.Items.Add("$p %")
    $it.Tag = $p
    $it.add_Click({ param($s, $e) Apply-Brightness ([int]$s.Tag) $true $true })
}
[void]$menu.Items.Add('-')
$sv = $menu.Items.Add('保存当前为开机亮度')
$sv.add_Click({ Apply-Brightness $script:curPct $true $true; Write-BrtLog "Manual save pct=$($script:curPct)" })
$offItem = $menu.Items.Add('临时关闭背光 (Ctrl+Alt+F6)')
$offItem.add_Click({
    $script:blOn = $false
    try { [DaguBlNative]::SetPower($false) } catch {}
})
$ex = $menu.Items.Add('退出')
$ex.add_Click({
    $ni.Visible = $false
    [System.Windows.Forms.Application]::Exit()
})
$ni.ContextMenuStrip = $menu

# Key-hold repeat timer for keyboard brightness keys
$repTimer = New-Object System.Windows.Forms.Timer
$repTimer.Interval = 180
$repTimer.add_Tick({
    if ($script:holdDir -ne 0) {
        Apply-Brightness ($script:curPct + ($script:holdDir * 5)) $true $false
    } else {
        $repTimer.Stop()
    }
})

# Hidden message sink for RawInput (0x6F/0x70) + backup HotKeys
# When elishrgpu DisplayEnable=1 is active, Windows handles brightness via DXGK_BRIGHTNESS_INTERFACE_VERSION_1,
# so skip RawInput 0x6F/0x70 interception to avoid double-stepping with flags=0x3.
$deVal = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\elishrgpu\Parameters' -Name DisplayEnable -ErrorAction SilentlyContinue).DisplayEnable
$script:skipConsumerKeys = ($deVal -eq 1)

$msgForm = New-Object DaguMsgForm
$msgForm.Show()
$msgForm.Hide()

$rawOk = $false
if (-not $script:skipConsumerKeys) {
    $rid = New-Object DaguBlNative+RAWINPUTDEVICE
    $rid.usUsagePage = 0x0C
    $rid.usUsage = 0x01
    $rid.dwFlags = [DaguBlNative]::RIDEV_INPUTSINK
    $rid.hwndTarget = $msgForm.Handle
    $rawOk = [DaguBlNative]::RegisterRawInputDevices(@($rid), 1, [uint32][System.Runtime.InteropServices.Marshal]::SizeOf([type][DaguBlNative+RAWINPUTDEVICE]))
}

$hk1 = [DaguBlNative]::RegisterHotKey($msgForm.Handle, 1, ([DaguBlNative]::MOD_CONTROL -bor [DaguBlNative]::MOD_ALT), 0x76) # F7
$hk2 = [DaguBlNative]::RegisterHotKey($msgForm.Handle, 2, ([DaguBlNative]::MOD_CONTROL -bor [DaguBlNative]::MOD_ALT), 0x77) # F8
$hk3 = [DaguBlNative]::RegisterHotKey($msgForm.Handle, 3, ([DaguBlNative]::MOD_CONTROL -bor [DaguBlNative]::MOD_ALT -bor [DaguBlNative]::MOD_NOREPEAT), 0x75) # F6

$msgForm.add_OnConsumerUsage({
    param($usage, $hex)
    if ($script:skipConsumerKeys) { return }
    if ($script:rawLogs -lt 12) {
        $script:rawLogs++
        Write-BrtLog ("RAW_CON usage=0x{0:X4} bytes={1}" -f $usage, $hex)
    }
    if ($usage -eq 0x0070) {
        $script:holdDir = -1
        Apply-Brightness ($script:curPct - 5) $true $false
        $repTimer.Start()
    } elseif ($usage -eq 0x006F) {
        $script:holdDir = 1
        Apply-Brightness ($script:curPct + 5) $true $false
        $repTimer.Start()
    } elseif ($usage -eq 0x0000) {
        $script:holdDir = 0
        $repTimer.Stop()
    }
})

$msgForm.add_OnHotkey({
    param($id)
    if ($id -eq 1) {
        Apply-Brightness ($script:curPct - 5) $true $false
    } elseif ($id -eq 2) {
        Apply-Brightness ($script:curPct + 5) $true $false
    } elseif ($id -eq 3) {
        $script:blOn = -not $script:blOn
        try { [DaguBlNative]::SetPower($script:blOn) } catch {}
    }
})

Write-BrtLog "dagu-brightness-tray started pct=$($script:curPct)% lvl=$($info.Level) rawOk=$rawOk skipCon=$($script:skipConsumerKeys) hk=($hk1,$hk2,$hk3)"

try {
    [System.Windows.Forms.Application]::Run()
} finally {
    [void][DaguBlNative]::UnregisterHotKey($msgForm.Handle, 1)
    [void][DaguBlNative]::UnregisterHotKey($msgForm.Handle, 2)
    [void][DaguBlNative]::UnregisterHotKey($msgForm.Handle, 3)
    $ni.Visible = $false
    $ni.Dispose()
    $osd.Dispose()
    $form.Dispose()
    $msgForm.Dispose()
    $mutex.ReleaseMutex()
    $mutex.Dispose()
}
