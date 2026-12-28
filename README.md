# Xiaomi Pad 5 Pro 12.4 (`dagu`) — Windows 11 ARM64 UEFI、驱动与免电脑双系统菜单

[![Build Touch Driver](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-touch.yml/badge.svg)](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-touch.yml)
[![Build Keyboard Driver](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-keyboard.yml/badge.svg)](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-keyboard.yml)
[![Build kShimC4dagu](https://github.com/mx755/dagu-uefi/actions/workflows/build-kshim-dagu.yml/badge.svg)](https://github.com/mx755/dagu-uefi/actions/workflows/build-kshim-dagu.yml)

**作者 / 适配：酷安@牙酷9527**

小米平板 5 Pro 12.4（代号 `dagu`，型号 `22081281AC`，骁龙 870 / `SM8250-AC`）运行 **Windows 11 Pro ARM64 (`26300.9457`)** 的 UEFI 引导、自研外设驱动与 **`kShimC4dagu` 免电脑开机双系统菜单**项目。

---

## 📥 快速入口与下载

- **🆕 免电脑双系统菜单教程与 `hv=2` 排障记录**：[DUALBOOT.md](DUALBOOT.md)
- **📖 完整刷机与分区教程**：[GUIDE.md](GUIDE.md)
- **📦 最新发布 ([Release `v1.2.0`](https://github.com/mx755/dagu-uefi/releases/tag/v1.2.0))**：
  - `kShimC4dagu` 双系统打包套件（**不含原厂专有内核/ramdisk**）：
    - `runtime-dagu.bin`（Run `#7` `normal`，8 秒倒计时，`noto_sans_cjk_sc.ksf`，UI 署名 `@酷安 牙酷9527`）
    - `kshim-dagu-packer.tar.gz`、`repack_hv2.py`、`test-dualboot.cmd`、`flash-dualboot-boot_a.cmd`、`restore-stock-boot_a.cmd`
  - 自研驱动与守护脚本：
    - `dagu-audio-v1.zip`（四扬声器音频 `1.1.0.1`）
    - `dagu-bl-v4.zip`（双 KTZ8866 背光 `3.4.0.1`）
    - `dagu-keyboard-v12.zip`（Nanosic 803 磁吸键盘 + 霍尔合盖检测 `1.0.1.12`）
    - `dagu-lid-watch.ps1`、`dagu-brightness-tray.ps1`、`SHA256SUMS-v1.2.0.txt`
- **📦 基础引导与触控包 ([Release `v1.1.0`](https://github.com/mx755/dagu-uefi/releases/tag/v1.1.0))**：
  - [boot-dagu-silicium.img](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/boot-dagu-silicium.img)、[dagu-touch-v14.zip](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/dagu-touch-v14.zip)、[Win11.cmd](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/Win11.cmd)、[parted](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/parted)、[twrp-ums.sh](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/twrp-ums.sh)
- **🔧 SM8250 基础驱动包**：[lgs3137/windows_oem_xiaomi_elish](https://github.com/lgs3137/windows_oem_xiaomi_elish)

---

## ✨ 功能状态一览

| 模块 | 状态 | 说明 |
| --- | --- | --- |
| **免电脑开机双系统菜单 (`kShimC4dagu` + `hv=2`)** | ✅ Win11 实测通过 | 8 秒倒计时，默认 UEFI，中文无缺字，页眉 `@酷安 牙酷9527`；已刷入 `boot_a`（`2026-12-29 00:39:49` 冷重启待最终确认），Android 入口按需求暂未测试。详见 [DUALBOOT.md](DUALBOOT.md) |
| **UEFI 引导 (`fastboot boot`)** | ✅ 正常 | 基于 Mu-Silicium SM8250-AC UEFI + `dagu` DTB，非破坏性启动 |
| **Windows 11 Pro ARM64** | ✅ 正常 | `26300.9457` (26H2) 简体中文，NTFS 分区稳定运行 |
| **屏幕显示** | ✅ 稳定 (`BasicDisplay`) | `L81A` 双 DSI 屏，`1600×2560`，当前保持 `DisplayEnable=0`；`dagu-rgpu` 原生 `DisplayEnable=1`（120Hz）暂缓 |
| **触控屏 (`Himax HX83121A`)** | ✅ 完美 | **自研原生 KMDF HID 驱动 (`dagu-touch-v14`, `2.0.1.14`)**：10 点触控、250Hz 轮询、8× 亚像素精度 (`12799×20479`)，休眠唤醒重初始化与防幽灵触点 |
| **Wi-Fi / 蓝牙 (`QCA6390`)** | ✅ 正常 | 5GHz / 2.4GHz 联网与蓝牙稳定 |
| **电池 / RTC / 满血频率** | ✅ 正常 | `04_elish-batt`、`15_elish-rtc`（解决重启时间回退）、`elishclk`（解锁 SM8250-AC / DDR 频率） |
| **四扬声器音频 (`dagu-audio-v1`)** | ✅ 正常 | `1.1.0.1`，实测有声音输出 |
| **背光驱动 (`dagu-bl-v4`)** | ✅ 基础正常 | 双 KTZ8866 TLMM-I2C `3.4.0.1`（`BootLevel=923`），配套托盘调光脚本 `dagu-brightness-tray.ps1` |
| **磁吸键盘 (`Nanosic 803`) & 霍尔合盖** | ✅ 可用 | `dagu-keyboard-v12` (`1.0.1.12`)，配套 `dagu-lid-watch.ps1 -LockOnClose` 支持合盖息屏锁屏、开盖亮屏 |
| **远程桌面 (RDP)** | ✅ 正常 | 关闭 WDDM RDP 后流畅无黑屏 |

---

## 🧠 关键技术突破

### 1. 免电脑双系统菜单 `SI 转圈` 根因 (`hv=3` → `hv=2`)
`make_boot.py` 沿用原厂 `boot_a` 的 `bootimg v3` 头（`os_version=0x1a000196`），即使在零逻辑 `pure_chainload_uefi` 直跳下仍会让 `Silicium UEFI -> ntoskrnl.exe` 卡死在 `SI 转圈`。使用 [`tools/repack_hv2.py`](tools/repack_hv2.py) 将同一份已打补丁的内核与原厂 Android ramdisk 重打包进 **`bootimg v2` 头（`os_version=0x1400013b`, `kaddr=0x8000`, `raddr=0x1000000`, `tags_addr=0x100`, `dtb_addr=0x1f00000`）** 并嵌入 `dagu-uefi-v21.dtb` 后，完整 8 秒 `@酷安 牙酷9527` 启动菜单顺利进入 Windows 11 桌面。完整二分过程与 SHA256 见 [DUALBOOT.md](DUALBOOT.md)。

### 2. 触控芯片 (`Himax HX83121A`)
与 11 寸小米平板 5 Pro (`elish`, Novatek `NT36523`) 不同，12.4 寸 (`dagu`) 采用 **Himax HX83121A**（板载 Flash 固件 `TOUCH_VER: B9`，无需外部固件下载）：
- **ACPI / 总线**：`ACPI\QCOM250F`（QUP0 SE4 GENI SPI，基址 `0x00990000`，CS0，`SPI_MODE_3`，`3.84 MHz`）
- **时钟与引脚**：`GCC 0x00152008` 开启 `bit 6, 7, 8, 9, 14` 并等待 `CBCR 0x001174CC` `CLK_OFF=0`；`TLMM_NORTH GPIO 8..11` 切 `func=1`，`GPIO 100` 拉低 `25 ms` → 拉高 `300 ms` 复位
- **协议与映射**：事件栈 `0x30`（`68` 字节），原生 `8×` 倍率（`LX=12799`, `LY=20479`），连续 4 次空帧释放抬手，`D0Exit/D0Entry` 清理与重初始化

### 3. 磁吸键盘 (`Nanosic 803`)、背光 (`KTZ8866`) 与音频
- **键盘**：QUP0 SE2 GENI I2C（`0x00988000`，地址 `0x4C`），`v12` 包含单实例 MMIO 保护、非阻塞初始化、多包解析及霍尔传感器合盖状态上报（配合 `dagu-lid-watch.ps1 -LockOnClose`）。
- **背光**：`dagu-bl-v4` 采用双 KTZ8866 TLMM-I2C 方案；配套 `dagu-brightness-tray.ps1` 支持托盘滑块、RawInput 亮度键直通与 OSD 悬浮条（注：若实机按键方向与预期相反，可按需对调脚本内 `0x006F` / `0x0070` 增减方向）。
- **音频**：`dagu-audio-v1` 适配 `dagu` 四扬声器配置。

---

## 🛠️ 编译工作流与安装

所有驱动程序与双系统运行时均通过 GitHub Actions 自动编译：
- 双系统启动菜单运行时：[`build-kshim-dagu.yml`](.github/workflows/build-kshim-dagu.yml)（默认 `diag_mode=normal`）
- 触控驱动：[`build-dagu-touch.yml`](.github/workflows/build-dagu-touch.yml)
- 磁吸键盘驱动：[`build-dagu-keyboard.yml`](.github/workflows/build-dagu-keyboard.yml)
- 双 KTZ8866 背光驱动：[`build-dagu-bl-v4.yml`](.github/workflows/build-dagu-bl-v4.yml)
- 音频/基础驱动套件：[`build-dagu-suite.yml`](.github/workflows/build-dagu-suite.yml)

### 安装自研驱动（管理员 PowerShell）

确认已开启测试签名模式：
```cmd
bcdedit /set testsigning on
bcdedit /set nointegritychecks on
```

安装触控驱动示例（`dagu-audio-v1`、`dagu-bl-v4`、`dagu-keyboard-v12` 同理导入对应 `.cer` 后用 `pnputil /add-driver *.inf /install`）：
```powershell
certutil -addstore -f Root C:\dagu-touch\DaguTouchCert.cer
certutil -addstore -f TrustedPublisher C:\dagu-touch\DaguTouchCert.cer
pnputil /add-driver C:\dagu-touch\elish-touch.inf /install
```

---

## ⚠️ 已知注意事项

- **不要**将小米原厂 `stock_boot_a.img` 或打包完成的 `boot_a-kshim-dagu-v3-hv2.img` 上传至公开仓库；请仅按 [DUALBOOT.md](DUALBOOT.md) 用本机备份自行重打包，并保留 `restore-stock-boot_a.cmd` 随时回滚。
- **不要**在 `elish-touch`（`mshidkmdf` 下层过滤驱动）中调用 `WdfDeviceStopIdle`（会导致 `WDF_VIOLATION 0x10D`）。
- **`SE_SPI_CPOL`**：Qualcomm GENI SPI 中 `CPOL` 为 `BIT(2)`（`4`），`CPHA` 为 `BIT(0)`（`1`）。
- **保持 `DisplayEnable=0`**：`dagu` 的 `L81A` 双 DSI 屏在直接启用 `elishrgpu` `DisplayEnable=1` 时可能冻结或黑屏。

---

## 🙏 致谢

- [lgs3137/kShimC4elish](https://github.com/lgs3137/kShimC4elish) & [tc1911/kShimC4sheng](https://github.com/tc1911/kShimC4sheng) — 双系统开机菜单与打包工具
- [lgs3137/windows_oem_xiaomi_elish](https://github.com/lgs3137/windows_oem_xiaomi_elish) — SM8250 `elish` UEFI 与驱动工程模板
- [Project-Aloha/mu_aloha_platforms](https://github.com/Project-Aloha/mu_aloha_platforms) — Kona/SM8250 UEFI 平台参考
- [Rinko-Studio/android_kernel_xiaomi_dagu](https://github.com/Rinko-Studio/android_kernel_xiaomi_dagu) — `dagu` 内核驱动与设备树参考
- Linux mainline `drivers/clk/qcom/gcc-sm8250.c` 与 `drivers/spi/spi-geni-qcom.c`

---

> 适配与测试：**酷安@牙酷9527**
