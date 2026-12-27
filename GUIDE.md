# 小米平板 5 Pro 12.4 (`dagu`) 刷入 Windows 11 ARM64 完整教程

> **作者 / 适配：酷安@牙酷9527**  
> **适用机型**：小米平板 5 Pro 12.4（代号 `dagu`，型号 `22081281AC`，骁龙 870 / `SM8250-AC`）  
> **方案特点**：**非破坏性双系统**——不刷写安卓 `boot` 分区，通过 `fastboot boot` 临时引导 UEFI 进入 Windows 11 ARM64，随时重启即可回到原版安卓。

---

## 一、准备工作与文件下载

### 1. 前置条件
- **已解锁 Bootloader 并且已刷入 TWRP** 的小米平板 5 Pro 12.4（建议预留至少 60GB~120GB 可用空间给 Windows；如未刷入 TWRP，也可在 Fastboot 下用 `fastboot boot twrp_dagu.img` 临时启动）。
- **USB-A 转 USB-C 数据线**（实测部分 C-to-C 线在 Fastboot 模式下可能无法被电脑识别，强烈推荐使用 A-to-C 线）。

### 2. 所需文件直链（Release `v1.1.0`）
- **本仓库全部工具与驱动合集**：[Releases / v1.1.0](https://github.com/mx755/dagu-uefi/releases/tag/v1.1.0)
  - **UEFI 引导镜像**：[boot-dagu-silicium.img](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/boot-dagu-silicium.img)（基于 Mu-Silicium SM8250-AC + `dagu` 原厂 DTB 打包）
  - **Fastboot 一键启动脚本**：[Win11.cmd](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/Win11.cmd)（与 `boot-dagu-silicium.img` 放同一文件夹双击即可）
  - **触控驱动 (`v14`)**：[dagu-touch-v14.zip](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/dagu-touch-v14.zip)（Himax HX83121A 10 点 250Hz 触控驱动）
  - **静态 ARM64 分区工具**：[parted](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/parted)
  - **TWRP UMS 挂载脚本**：[twrp-ums.sh](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/twrp-ums.sh)
  - **磁吸键盘驱动（`v7` 实验版，可选）**：[dagu-keyboard-v7-exp.zip](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/dagu-keyboard-v7-exp.zip) + [install-dagu-kb.ps1](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/install-dagu-kb.ps1)（已修复开机卡死 Bug，待实机复测，**强烈建议先备份系统后再测试**）
- **外部必备工具**：
  - **Android Platform-Tools**（`adb.exe`、`fastboot.exe`）：[官方下载](https://developer.android.com/tools/releases/platform-tools)
  - **Windows 11 ARM64 镜像**：官方 26H2 (`26300.9457`) ARM64 ISO（可通过 [UUP dump](https://uupdump.net/) 或微软官方渠道获取）
  - **SM8250 基础驱动包**：[lgs3137/windows_oem_xiaomi_elish](https://github.com/lgs3137/windows_oem_xiaomi_elish)（提供 PEP、Wi-Fi、蓝牙、音频、电池、背光等驱动）

---

## 二、进入 TWRP 并备份原厂分区表

1. 平板关机后按住 **音量上 + 电源键** 进入已刷入的 **TWRP**（若未刷入，可在 Fastboot 下执行 `fastboot boot twrp_dagu.img` 临时进入），连接电脑。
2. 通过 ADB **备份 `/dev/block/sda` 前 256KB GPT 分区表**（极其重要！日后想彻底还原回完整 256GB 安卓分区全靠这个文件）：
   ```cmd
   adb shell dd if=/dev/block/sda of=/tmp/sda_gpt_backup.bin bs=4096 count=64
   adb pull /tmp/sda_gpt_backup.bin .
   ```

---

## 三、无损分区（保留安卓双系统）

> ⚠️ **注意**：小米平板 5 Pro 12.4 的 UFS 逻辑扇区大小为 **4096 字节**，`sda1..sda33` 为系统底层分区，**严禁修改**；我们仅缩容 `sda34 (userdata)`。

1. 推送静态 `parted` 到 TWRP：
   ```cmd
   adb push parted /sbin/parted
   adb shell chmod +x /sbin/parted
   ```
2. 在 `adb shell` 中先卸载 `/data` 与 `/sdcard`，检查 `sda34` 原始起止位置（以 256GB 版为例，原 `userdata` 为 `10496MiB .. 241824MiB`）：
   ```sh
   umount /data /sdcard 2>/dev/null
   parted /dev/block/sda unit MiB print
   ```
3. 删除并重建缩容后的 `userdata`（示例保留 `12GiB` 给安卓，其余划给 ESP + Windows）：
   ```sh
   parted /dev/block/sda rm 34
   parted /dev/block/sda mkpart userdata ext4 10496MiB 22784MiB
   parted /dev/block/sda mkpart esp fat32 22784MiB 23296MiB
   parted /dev/block/sda set 35 esp on
   parted /dev/block/sda set 35 boot on
   parted /dev/block/sda mkpart win ntfs 23296MiB 241823MiB
   ```
4. 格式化新分区：
   ```sh
   mke2fs -t ext4 /dev/block/sda34
   mkfs.fat -F32 -n ESP /dev/block/sda35
   mkfs.ntfs -f -L WINDOWS /dev/block/sda36
   ```

---

## 四、开启 UMS 大容量存储并部署 Windows 11 ARM64

1. 在 TWRP 中推送并执行 `twrp-ums.sh`，将 `/dev/block/sda` 暴露给电脑为物理磁盘：
   ```cmd
   adb push twrp-ums.sh /tmp/twrp-ums.sh
   adb shell sh /tmp/twrp-ums.sh
   ```
   - 在电脑端磁盘管理或 `diskpart` 中分配盘符：`WINDOWS` → `F:\`，`ESP` → `Y:\`。
2. 挂载 Windows 11 ARM64 ISO（假设为 `H:\`），释放镜像（Index 3 为专业版）到 `F:\`：
   ```cmd
   dism /Apply-Image /ImageFile:H:\sources\install.wim /Index:3 /ApplyDir:F:\
   ```
3. 生成 UEFI 引导文件到 `Y:\`（ESP 分区）：
   ```cmd
   bcdboot F:\Windows /s Y: /f UEFI /l zh-cn
   ```
4. 开启测试签名与跳过完整性检查（自研触控驱动需要）：
   ```cmd
   bcdedit /store Y:\EFI\Microsoft\Boot\BCD /set {default} testsigning on
   bcdedit /store Y:\EFI\Microsoft\Boot\BCD /set {default} nointegritychecks on
   bcdedit /store Y:\EFI\Microsoft\Boot\BCD /set {default} bootstatuspolicy ignoreallfailures
   bcdedit /store Y:\EFI\Microsoft\Boot\BCD /set {default} recoveryenabled no
   ```
5. 注入 SM8250 (`elish`) 基础驱动（**注意避坑**：跳过无 INF 的 `11_elish-otg`、`15_elish-rtc`，并**不要**注入 `06_elish-touch` Novatek 驱动）：
   ```powershell
   dism /Image:F:\ /Add-Driver /Driver:<elish-pack>\Platform\Drivers\01_elish-pep /Recurse
   # 依次注入 02_elish-pwr, 03_WLAN_QCA6390, 04_elish-batt, 05_elish-backlight, 08_elish-audio, 09_elish-sensors, 10_elish-gps, 12_elish-torch 等
   ```

---

## 五、关键避坑：显示与远程桌面 (RDP) 修复

`dagu` 使用的是 **`L81A` 双 DSI 屏幕**，直接启用 `elishrgpu` 的 `DisplayEnable=1` 并关闭 `BasicDisplay` 会导致开机转圈卡死或黑屏。

在离线修改 `F:\Windows\System32\config\SYSTEM` 注册表时，请确保：
- `ControlSet001\Services\BasicDisplay`：`Start = 3`（保持启用）
- `ControlSet001\Services\elishrgpu`：`Start = 4`（暂禁用，防止冻结显示）
- 如需远程桌面（RDP），关闭 WDDM 远程显示驱动冲突：
  - `HKLM\...\Control\Terminal Server\WinStations`：`fEnableWddmDriver = 0`、`bEnumerateHWBeforeSW = 0`

---

## 六、启动 Windows 11 并安装 `dagu` 触控驱动

1. 在电脑端安全弹出磁盘后，平板重启进 **Fastboot**。
2. 将 `Win11.cmd` 与 `boot-dagu-silicium.img` 放在同一目录，双击运行 `Win11.cmd`（或手动执行 `fastboot boot boot-dagu-silicium.img`）。
3. 首次进入 Windows 11 完成 OOBE 初始化后，解压 [dagu-touch-v14.zip](https://github.com/mx755/dagu-uefi/releases/download/v1.1.0/dagu-touch-v14.zip) 到 `C:\dagu-touch\`，在**管理员 PowerShell** 中安装触控驱动：
   ```powershell
   certutil -addstore -f Root C:\dagu-touch\DaguTouchCert.cer
   certutil -addstore -f TrustedPublisher C:\dagu-touch\DaguTouchCert.cer
   pnputil /add-driver C:\dagu-touch\elish-touch.inf /install
   ```
4. 安装后即可获得 **250Hz、10 点触控、全屏 1:1 精准映射**的原生触控体验！

### （可选）测试磁吸键盘驱动（实验性）
将 `dagu-keyboard-v7-exp.zip` 解压并与 `install-dagu-kb.ps1` 放在同一目录，在**管理员 PowerShell** 中执行：
```powershell
powershell -ExecutionPolicy Bypass -File .\install-dagu-kb.ps1
```

---

## 七、双系统切换与还原回完整安卓

- **进入 Windows 11**：关机/重启 → 音量下进 Fastboot → 电脑运行 `Win11.cmd`。
- **回到安卓**：直接正常重启平板即可（原厂 `boot` 分区未被修改）。
- **彻底删除 Windows、恢复完整 256GB 安卓分区**：
  1. 进入 TWRP，将第二步备份的 `sda_gpt_backup.bin` 写回：
     ```cmd
     adb push sda_gpt_backup.bin /tmp/sda_gpt_backup.bin
     adb shell dd if=/tmp/sda_gpt_backup.bin of=/dev/block/sda bs=4096 count=64
     ```
  2. 重启进入 TWRP（让内核重新读取 GPT 分区表），格式化 `Data`（`Format Data`）或通过 MiFlash 线刷原厂包即可恢复完整存储空间。

---

> 整理与适配：**酷安@牙酷9527**
