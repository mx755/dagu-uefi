# 小米平板 5 Pro 12.4 (`dagu`) 免电脑开机双系统菜单 (`kShimC4dagu` + `hv=2`)

> **作者 / 适配：酷安@牙酷9527**  
> **适用机型**：小米平板 5 Pro 12.4（代号 `dagu`，型号 `22081281AC`，骁龙 870 / `SM8250-AC`）  
> **菜单显示**：开机默认倒计时 **8 秒** · 默认入口 **UEFI (Windows 11)** · 中文字体 **`noto_sans_cjk_sc.ksf`** · 页眉署名 **`@酷安 牙酷9527`**

本项目在 [lgs3137/kShimC4elish](https://github.com/lgs3137/kShimC4elish) 基础上适配 `dagu`，并通过 **Android bootimg `v2` (`hv=2`) 重打包**彻底解决了此前 `Silicium UEFI -> Windows 11` 长期卡在 **`SI 转圈`** 的关键兼容性问题。

---

## 一、实测状态（如实记录）

| 测试项 | 状态 | 说明 |
| --- | --- | --- |
| 开机菜单 UI 显示 | ✅ 实测通过 | 8 秒倒计时、`@酷安 牙酷9527` 正常渲染，无缺字（`noto_sans_cjk_sc.ksf`） |
| `fastboot boot boot_a-kshim-dagu-v3-hv2.img` → Win11 | ✅ 实测通过 | `2026-12-29 00:37:15` 临时引导，完整菜单正常进入 Windows 11 桌面 |
| `fastboot flash boot_a` | ✅ 已刷入 | 镜像大小 `120,926,208 B`（`boot_a` 分区剩余 `80,400,384 B`），`00:39:49` 已执行 `fastboot reboot`（冷启动结果待最终确认） |
| Android 启动入口 | ⏳ 暂未测试 | 按当前测试范围先跳过其他入口（`其他入口先不测`） |
| `dagu-rgpu DisplayEnable=1`（原生 120Hz） | ⏸ 暂缓 | 当前保持稳定的 `DisplayEnable=0` + `BasicDisplay` |

---

## 二、核心根因发现：`hv=3` vs `hv=2`

`kShimC4elish` 的 `make_boot.py` 会直接沿用 `stock_boot_a.img` 的 **Android `bootimg v3` 头（`header_version=3`, `os_version=0x1a000196`）**。但在小米平板 5 Pro 12.4 (`dagu`) 上，即便完全跳过 kShim C 逻辑与菜单直接跳转 `BootShim`，**`hv=3` 头仍会导致 `Silicium UEFI -> ntoskrnl.exe` 卡死在 `SI 转圈`**。

通过二分排查确认：

| 阶段 / Run | 配置 / 变量 | 实机结果 | 结论 |
| --- | --- | --- | --- |
| Run `#7` (`52330893768`) | `normal`（完整菜单）+ `hv=3` | 卡在 `SI 转圈` | 待定位 |
| Run `#8` (`52332109860`) | `skip_menu_direct_uefi` + `hv=3` | 仍卡在 `SI 转圈` | 排除菜单 / LVGL / 字体 / SPMI / 按键 / PSCI |
| Run `#9` (`52332207418`) | `skip_early_mmu` + `hv=3` | 黑屏 | 预期内：`start_menu()` 回退映射未覆盖 `0..0x80000000` 外设 |
| `tinyrd` 对照 | `32 KB` 空 ramdisk + `hv=3` | 仍卡在 `SI 转圈` | 排除 `50.5 MB` 原厂 Android ramdisk 体积 |
| Run `#11` (`52337011256`) | `pure_chainload_uefi`（零 MMU / 零菜单直跳）+ `hv=3` | **仍卡在 `SI 转圈`** | 彻底排除 kShim 运行时逻辑本身 |
| **突破对照** | 同一 `pure_chainload` 内核 + **`hv=2` 头** | **✅ ~55 秒进入 Win11 桌面** | **根因为 `bootimg v3` 头不兼容** |
| **最终成品 (`v3-hv2`)** | Run `#7` `normal` 运行时 + **`hv=2` 头** + `dagu-uefi-v21.dtb` + 原厂 `50.5 MB` ramdisk | **✅ 完整 8 秒菜单正常进入 Win11 桌面** | **最终定稿方案** |

> 注：Run `#12` (`52337062343`, `early_mmu_only_uefi`) 已构建备用，突破后无需再测。

### `bootimg v2` 与 `v3` 头字段偏移陷阱

手动或脚本重打包时需严格区分偏移：

- **`bootimg v3`**：`kernel_size@8`, `ramdisk_size@12`, `os_version@16`, `header_size@20`, `header_version@40 (=3)`
- **`bootimg v2`**：`kernel_size@8`, `kernel_addr@12 (0x8000)`, `ramdisk_size@16`, `ramdisk_addr@20 (0x1000000)`, `second_size@24`, `second_addr@28`, `tags_addr@32 (0x100)`, `page_size@36 (4096)`, `header_version@40 (=2)`, `os_version@44 (0x1400013b)`, `recovery_dtbo_size@1632`, `recovery_dtbo_offset@1636`, `header_size@1644 (1660)`, `dtb_size@1648`, `dtb_addr@1652 (0x1f00000)`

`boot-dagu-silicium-v21.img` 的 `cmdline`：
```text
console=ttyMSM0,115200n8 earlycon=msm_geni_serial,0xa90000 androidboot.hardware=qcom androidboot.console=ttyMSM0 androidboot.memcg=1 lpm_levels.sleep_disabled=1 video=vfb:640x400,bpp=32,memsize=3072000 msm_rtb.filter=0x237 service_locator.enable=1 androidboot.usbcontroller=a600000.dwc3 swiotlb=2048 loop.max_part=7 cgroup.memory=nokmem,nosocket reboot=panic_warm buildvariant=userdebug
```

---

## 三、kShimC4dagu 关键补丁清单（对应工作流 Run `#7`）

工作流：[`.github/workflows/build-kshim-dagu.yml`](.github/workflows/build-kshim-dagu.yml)（默认 `diag_mode=normal`，与已验证的 Run `#7` [`52330893768`](https://github.com/mx755/dagu-uefi/actions/runs/52330893768) 完全一致）

1. **`device_info.c` / `qcom_reboot.c`**：增加 `xiaomi,dagu` 设备识别（与 `elish` 同属 SM8250 PM8150）。
2. **`vendor/kshim/CMakeLists.txt`**：字体切换为 `noto_sans_cjk_sc.ksf`，修复 `酷` / `牙` 缺字。
3. **`menu_atlas.h`**：标题改为 `Xiaomi Pad 5 Pro 12.4 · dagu · v... · @酷安 牙酷9527`，芯片标签改为 `dagu · SM8250`。
4. **`mmu.c`**：完善 `SCTLR/TCR/MAIR/TTBR0/HCR_EL2` 保存恢复、支持 `CCIDX` 的完整 ARMv8 `dc cisw`、`kshim_mmu_add_region` 的 `WB->NC` 刷写及 EL2 `tlbi alle2`。
5. **`main.c`**：延迟 `dt_diagnostic_report_slots` 避免 `FreeExec` 改写 ABL DT；跳转时 `x1..x3` 置 `0`。
6. **`elish_defconfig`**：关闭 `CONFIG_KSHIM_BOOT_LAST` 与 `CONFIG_KSHIM_CHARGER_MODE`。
7. **工具目录补充**：上游 `kShimC4elish` 缺少 `vendor/kshim/tools` 时自动从 `tc1911/kShimC4sheng` 补齐。

### Silicium UEFI 内存布局参考（`dagu`）

| 区域 | 基址 | 大小 |
| --- | --- | --- |
| `DXE Heap` | `0x98900000` | `0x3300000` |
| `Display Reserved` | `0x9c000000` | `0x2400000` |
| `UEFI FD` | `0x9fc00000` | `0x300000` |
| `CPU Vectors` | `0x9ff8c000` | `0x1000` |
| `UEFI Stack` | `0x9ff90000` | `0x40000` |
| `Info Blk` | `0x9ffff000` | `0x1000` |
| `IMEM Cookie Base` | `0x146bf000` | `0x1000` |

---

## 四、可复现打包步骤（不含专有原厂文件）

> **版权说明**：本仓库与 Release **不包含**小米原厂 `boot_a` 内核或 ramdisk，也不会上传打包后的完整 `boot_a-kshim-dagu-v3-hv2.img`。请从你本机备份提取 `stock_boot_a.img` 后自行生成。

1. 从 [Release `v1.2.0`](https://github.com/mx755/dagu-uefi/releases/tag/v1.2.0) 下载：
   - `runtime-dagu.bin`（`4,194,304 B`，Run `#7` `normal`）
   - `kshim-dagu-packer.tar.gz`（解压得到 `packer/` 与 `prebuilt/windows/`）
   - `repack_hv2.py`
   - `scripts/dualboot/` 下的三个 `.cmd` 脚本
2. 准备本机备份的 `stock_boot_a.img`（`201,326,592 B`）以及 `hv=2` 参考 UEFI 镜像 `boot-dagu-silicium-v21.img`（提取出 `dagu-uefi-v21.dtb`，`478,300 B`）。
3. 使用 `make_boot.py` 生成中间 `hv=3` 镜像（默认进入 UEFI，8 秒倒计时）：
   ```powershell
   python packer\make_boot.py `
     --stock-boot stock_backup\stock_boot_a.img `
     --uefi-boot boot-dagu-silicium-v21.img `
     --runtime runtime-dagu.bin `
     --default uefi `
     --timeout-ms 8000 `
     --packer prebuilt\windows\MultiBootKernelPatcher.exe `
     --out boot_a-kshim-dagu-v2-nodtb.img
   ```
   > 如你的 `boot-dagu-silicium-v21.img` 使用了外置 DTB，请配合 `--uefi-dtb dagu-uefi-v21.dtb` 或在下一步通过 `--dtb` 显式写入。
4. 使用本仓库的 [`tools/repack_hv2.py`](tools/repack_hv2.py) 重打包为 **`hv=2`** 成品镜像：
   ```powershell
   python tools\repack_hv2.py `
     --src boot_a-kshim-dagu-v2-nodtb.img `
     --template boot-dagu-silicium-v21.img `
     --dtb dagu-uefi-v21.dtb `
     --out boot_a-kshim-dagu-v3-hv2.img `
     --meta boot_a-kshim-dagu-v3-hv2.img.json
   ```
5. **先临时测试，再刷入 `boot_a`**：
   - 运行 `scripts/dualboot/test-dualboot.cmd`（即 `fastboot boot boot_a-kshim-dagu-v3-hv2.img`，**不改写分区**）。
   - 确认菜单显示与 Win11 启动正常后，再运行 `scripts/dualboot/flash-dualboot-boot_a.cmd`（`fastboot flash boot_a boot_a-kshim-dagu-v3-hv2.img`）。
   - **随时可回滚**：保留 `stock_backup\stock_boot_a.img`，运行 `scripts/dualboot/restore-stock-boot_a.cmd` 即可恢复原厂 `boot_a`。

---

## 五、校验和（SHA256）

| 文件 | 大小 (B) | SHA256 | 说明 |
| --- | --- | --- | --- |
| `runtime-dagu.bin` | `4,194,304` | `7ca79a98f1e49d2bfdb85286f3e869c80b65472d95277a2ceb130e0d9a8efe76` | Run `#7` `normal` 运行时（Release `v1.2.0` 提供） |
| `kshim-dagu-packer.tar.gz` | `85,605` | `a7f62413837d794e2fc76878fb83228c9bae51d8d66107cb22e91f988c44352e` | 打包工具包（Release `v1.2.0` 提供） |
| `boot-dagu-silicium-v21.img` | `1,474,560` | `f10e2a07027a41ea8ae0db4673e7524250675477fbb030d85bcb372dde4cda21` | `hv=2` 参考模板镜像（本地自备） |
| `dagu-uefi-v21.dtb` | `478,300` | `fa16dda3c485b267f2e103777d876eccd04ec6b80e7d2606248c4e3223f31a0a` | `dagu` UEFI DTB（`dtb_addr=0x1f00000`） |
| `stock_boot_a.img` | `201,326,592` | `6266b3b550ccf11a4e58e7d94ec2932baf73efff926e31c33350028d42a74af4` | 本机原厂 `boot_a` 备份参考（**不上传**） |
| `boot_a-kshim-dagu-v2-nodtb.img` | `120,446,976` | `ab418e8d74b4a36d14f380ab51c1bb41ac322adec2575a4507378467d8e2f151` | `make_boot.py` 中间 `hv=3` 产物（**不上传**） |
| `boot_a-kshim-dagu-v3-hv2.img` | `120,926,208` | `27297b40483f44181eb65b4e7f743ecc6b1b46d7a19323ed10dd9968acd2800a` | 最终 `hv=2` 成品镜像，已用 `repack_hv2.py` 逐字节复现验证（**不上传**） |

---

> 整理与适配：**酷安@牙酷9527**
