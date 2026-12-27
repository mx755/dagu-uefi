# Xiaomi Pad 5 Pro 12.4 (`dagu`) — Windows 11 ARM64 UEFI & Himax HX83121A Touch Driver

[![Build Touch Driver](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-touch.yml/badge.svg)](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-touch.yml)
[![Build Keyboard Driver](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-keyboard.yml/badge.svg)](https://github.com/mx755/dagu-uefi/actions/workflows/build-dagu-keyboard.yml)

**作者 / 适配：酷安@牙酷9527**

小米平板 5 Pro 12.4（代号 `dagu`，型号 `22081281AC`，骁龙 870 / `SM8250-AC`）运行 **Windows 11 Pro ARM64 (`26300.9457`)** 的 UEFI 引导与自研 **Himax HX83121A** SPI 10 点多点触控驱动项目。

---

## 📥 快速下载 & 教程入口

- **📖 完整刷机教程**：[GUIDE.md](https://github.com/mx755/dagu-uefi/blob/main/GUIDE.md)
- **📦 全部文件打包下载 (`Release v1.1.0`)**：[Releases / v1.1.0](https://github.com/mx755/dagu-uefi/releases/tag/v1.1.0)
  - [boot-dagu-silicium.img](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/boot-dagu-silicium.img)（UEFI 引导镜像，2.31 MB，非破坏性 `fastboot boot`）
  - [dagu-touch-v14.zip](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/dagu-touch-v14.zip)（Himax HX83121A 触控驱动 `v14`，修复休眠唤醒重初始化与残留触点）
  - [dagu-keyboard-v7-exp.zip](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/dagu-keyboard-v7-exp.zip)（Nanosic 803 磁吸键盘驱动 `v7` **实验版**，已修复开机卡死与位反转 Bug，待实机复测）
  - [install-dagu-kb.ps1](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/install-dagu-kb.ps1)（磁吸键盘幂等安装脚本，防止重复创建虚拟设备）
  - [Win11.cmd](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/Win11.cmd)（Fastboot 一键启动脚本，自动识别同目录与 `images/` 目录）
  - [parted](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/parted)（静态 ARM64 分区工具，976 KB）
  - [twrp-ums.sh](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/twrp-ums.sh)（TWRP UMS 大容量存储挂载脚本）
- **🔧 SM8250 基础驱动包**：[lgs3137/windows_oem_xiaomi_elish](https://github.com/lgs3137/windows_oem_xiaomi_elish)

---

## ✨ 功能状态一览

| 模块 | 状态 | 说明 |
| --- | --- | --- |
| **UEFI 引导 (`fastboot boot`)** | ✅ 正常 | 基于 Mu-Silicium SM8250-AC UEFI + `dagu` 原厂 DTB，非破坏性启动，保留安卓双系统 |
| **Windows 11 Pro ARM64** | ✅ 正常 | `26300.9457` (26H2) 简体中文，NTFS 分区稳定运行 |
| **屏幕显示** | ✅ 正常 | `L81A` 双 DSI 屏，`1600×2560`（`BasicDisplay` 稳定；`elishrgpu` 暂禁用） |
| **触控屏 (Himax HX83121A)** | ✅ 完美 | **自研原生 KMDF HID 驱动 (`v14`, `2.0.1.14`)**：10 点多点触控、250Hz 轮询、8× 原生亚像素精度 (`12799×20479`)，全屏四角 1:1 精准映射，v14 新增休眠唤醒重初始化与防幽灵触点清理 |
| **Wi-Fi (QCA6390)** | ✅ 正常 | 5GHz / 2.4GHz 联网稳定 |
| **蓝牙 / 音频 / 电池 / 背光** | ✅ 正常 | 来自 `SM8250` (`elish`) 驱动包适配 |
| **远程桌面 (RDP)** | ✅ 正常 | 关闭 WDDM RDP 后流畅无黑屏 |
| **磁吸键盘保护壳 (Nanosic 803)** | 🧪 实验性 | `v7` 已修复开机卡死（延迟非阻塞初始化 + 5ms 超时退避 + 单实例 MMIO 保护）、原生 MSB-first GENI I2C 打包与多包解析（键盘/鼠标/多媒体键），当前代码已通过云端编译，**待 Win11 实机复测** |

---

## 🧠 核心技术发现

### 1. 触控芯片 (`Himax HX83121A`)
与 11 寸小米平板 5 Pro (`elish`, Novatek `NT36523`) 不同，**12.4 寸 (`dagu`)** 采用的是 **Himax HX83121A**（板载 Flash 固件 `TOUCH_VER: B9`，无需外部固件下载）：

- **ACPI 节点**：`ACPI\QCOM250F`（QUP0 SE4 GENI SPI，物理基址 `0x00990000`，CS0）
- **SPI 参数**：`SPI_MODE_3`（`SE_SPI_CPHA = BIT(0) = 1`，`SE_SPI_CPOL = BIT(2) = 4`），时钟 `3.84 MHz`（`dagu` DTS `spi-max-frequency = 4 MHz`）
- **关键时钟与引脚**：
  - `GCC 0x00152008`（`APCS_CLOCK_BRANCH_ENA_VOTE_1`）：显式投票开启 `bit 6, 7, 8, 9, 14`（`m_ahb`, `s_ahb`, `core`, `core_2x`, `gcc_qupv3_wrap0_s4_clk`），并等待 `CBCR 0x001174CC` `CLK_OFF = 0` 后再访问 GENI/SPI 寄存器
  - `TLMM_NORTH GPIO 8..11`：切换为 `func = 1` (`qup4` SPI)
  - `TLMM_NORTH GPIO 100` (`rst-gpio`)：启动/唤醒时拉低 `25 ms` → 拉高 `300 ms` 复位芯片进入正常采集态（`central_state = 0x05`，芯片 ID `0x83121A`）
- **协议与事件帧**：
  - 写：`[0xF2, cmd, data...]`；读：`[0xF3, cmd, 0x00, ...]`
  - 读取事件栈 `0x30`（`68` 字节 = `56` 字节坐标区 + `12` 字节手写笔区），校验和 `(sum[0..55] & 0xFF) == 0` 或 `(sum[0..67] & 0xFF) == 0`
  - **实测原生坐标倍率**：`8×`（`1600 × 8 = 12800` → **`LX = 12799`**，`2560 × 8 = 20480` → **`LY = 20479`**）
  - **抬手释放与休眠恢复**：连续 4 次空帧主动补发 `tip = 0`；`D0Exit` 释放残留触点，`D0Entry` 自动重新初始化芯片

### 2. 磁吸键盘 (`Nanosic 803`, 实验性)
- **总线**：QUP0 SE2 GENI I2C（物理基址 `0x00988000`，从机地址 `0x4C`），I2C 引脚 `TLMM_NORTH GPIO 115/116`（`func = 1`），`irq` = `NORTH GPIO 83`，`reset` = `WEST GPIO 141`，`vdd` = `SOUTH GPIO 127`，`sleep` = `WEST GPIO 155`，`status` = `SOUTH GPIO 46`。
- **v7 关键修复**：
  - 增加全局单实例原子锁 `g_activeInst`，防止多个 `ROOT\DAGU_KB` 设备并发访问 `0x00988000` MMIO 导致总线锁死。
  - `D0Entry` 不再同步延时，改为延迟 `2.5s` 在 Passive 定时器中初始化；I2C 轮询超时缩至 `5ms` 并加入 `50ms -> 200ms -> 500ms` 指数退避，杜绝未吸附键盘时 NACK 风暴拖死开机。
  - 修复 GENI I2C FIFO 为原生 MSB-first 打包（移除 `BitRev8` 临时补丁），并对照 `dagu` 内核 `nano_i2c.c` 实现完整多包解析（`0x05` 键盘、`0x02` 鼠标、`0x06` 多媒体键）。

---

## 🛠️ 驱动编译与安装

本仓库通过 GitHub Actions 在 `windows-2022` runner 上使用 Visual Studio 2022 + WDK 自动编译并测试签名 ARM64 驱动：
- 触控驱动：[build-dagu-touch.yml](.github/workflows/build-dagu-touch.yml)
- 磁吸键盘驱动（实验性）：[build-dagu-keyboard.yml](.github/workflows/build-dagu-keyboard.yml)

### 平板端安装触控驱动

1. 确保 Windows 已开启测试签名模式：
   ```cmd
   bcdedit /set testsigning on
   bcdedit /set nointegritychecks on
   ```
2. 下载并解压 [dagu-touch-v14.zip](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/dagu-touch-v14.zip) 到 `C:\dagu-touch\`，在**管理员 PowerShell** 中执行：
   ```powershell
   certutil -addstore -f Root C:\dagu-touch\DaguTouchCert.cer
   certutil -addstore -f TrustedPublisher C:\dagu-touch\DaguTouchCert.cer
   pnputil /add-driver C:\dagu-touch\elish-touch.inf /install
   ```
3. 安装完成后可在设备管理器中看到 **`Xiaomi Pad 5 Pro 12.4 Touchscreen (HX83121A)`** 及 **`符合 HID 标准的触摸屏`**（`OK`）。

---

## ⚠️ 已知注意事项

- **不要**在 `elish-touch`（`mshidkmdf` 下层过滤驱动）中调用 `WdfDeviceStopIdle`：过滤驱动不是 Power Policy Owner，会导致 `WDF_VIOLATION (0x10D)` 崩溃。
- **`SE_SPI_CPOL` 寄存器位**：Qualcomm GENI SPI 规范中 `CPOL` 为 `BIT(2)`（值 `4`），`CPHA` 为 `BIT(0)`（值 `1`）。
- **保持 `BasicDisplay` 启用、`elishrgpu` 禁用**：`dagu` 的 `L81A` 双 DSI 面板在直接启用 `elishrgpu` `DisplayEnable=1` 时会冻结画面。

---

## 🙏 致谢

- [lgs3137/windows_oem_xiaomi_elish](https://github.com/lgs3137/windows_oem_xiaomi_elish) — SM8250 `elish` UEFI 与 KMDF 触控驱动工程模板
- [Project-Aloha/mu_aloha_platforms](https://github.com/Project-Aloha/mu_aloha_platforms) — Kona/SM8250 UEFI 平台参考
- [Rinko-Studio/android_kernel_xiaomi_dagu](https://github.com/Rinko-Studio/android_kernel_xiaomi_dagu) — `dagu` Himax HX83121A 与 Nanosic 803 内核驱动及设备树参考
- Linux mainline `drivers/clk/qcom/gcc-sm8250.c` 与 `drivers/spi/spi-geni-qcom.c`

---

> 适配与测试：**酷安@牙酷9527**
