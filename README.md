# ios-guamna

**Apple's iOS 16 running on a Motorola Moto G Play 2021.**

This is a port of [ios-sweet](https://github.com/dipa-studio/ios-sweet) (iOS 16 on the Redmi Note 10 Pro) to the
Motorola Moto G Play 2021 (`guamna`, Qualcomm SM4250 / Snapdragon 460). Apple's open-source XNU kernel (xnu-8796, the
iOS 16 generation) boots directly on the phone, and on top of it runs the **unmodified iOS 16.7.16 (20H392) userland of
the iPhone X**: launchd, the system daemons, backboardd, SpringBoard and the stock apps.

As of **2026-12-27** the phone boots to the **iOS lock screen and home screen on all 8 cores, with working touch**.
You can unlock it, open apps and go through Settings (General > About included).

> Experimental bring-up, not a usable phone OS. Most hardware has no driver yet, Apple's security model is mostly
> switched off, and the iOS root lives in the `userdata` partition, which **erases Android's user data**.

## Status

| Area | State |
| --- | --- |
| Boot | Stock Motorola bootloader (unlocked) → `fastboot boot` of our shim → XNU. Can also be flashed to `boot_b` |
| CPU | **All 8 cores**: 4× Cortex-A53 + 4× Cortex-A73 via PSCI (`cpus=8`), GICv3, arch timer |
| Memory | 1.25 GiB contiguous at `0xb0000000` (above Qualcomm's carve-outs) |
| Storage | Own eMMC (SDHC1) driver that brings the controller up from reset; iOS root = journaled HFS+ in `userdata`, read/write |
| Display | 720×1600 panel; iOS sees an iPhone X screen (1125×2436) that the kernel scales to fit, up to 60 Hz (`sweetfb_hz`) |
| Touch | **Works.** Himax HX83102D TDDI over GENI SPI, zero-flash: the kernel uploads Motorola's touch firmware at boot |
| GUI | Lock screen, home screen, Settings, Control Center |
| Identity | iPhone X (`iPhone10,3` / `D22AP`), gesture UI, "iOS" (not iPadOS) |
| GPU | **None yet.** CoreAnimation renders on the CPU. Adreno 610 bring-up has started (`gpu-time` branch) |

**Not working yet:** GPU, Wi-Fi, Bluetooth, cellular, audio, camera, sensors, buttons, battery readout. Settings pages that
ask those services (General > About) take a few minutes to load while their requests time out. Right after boot,
use slow swipes; it speeds up after a minute.

## How it boots

```
ABL (stock Motorola bootloader, unlocked)
  -> fastboot boot shim-boot-guamna-kernel.img   (or flashed to boot_b)
     -> shim: MMU setup, reads the live FDT, loads the payload from the ramdisk
        -> XNU + generated Apple Device Tree (ADT) + boot-args
           -> eMMC driver -> HFS+ root in userdata
              -> dyld + shared cache -> launchd -> daemons -> backboardd + SpringBoard
```

The kernel draws its console into the framebuffer ABL leaves at `0x5c000000` until the GUI takes over.

## Try it

You need a Moto G Play 2021 (`guamna`, XT2093) with an **unlocked bootloader**, a PC with `fastboot`, and a GitHub
account (the kernel and the iOS root are built on GitHub Actions). **Everything on `userdata` is lost.** The steps never
touch the bootloaders, recovery, modem or persist partitions.

### 0. Back up

Back up at least `boot_a/b`, `dtbo`, `vbmeta`, `persist`, `modemst1/2`, `fsg`, `fsc` before anything else, and keep the
backups out of git (they contain per-device calibration data and serials).

### 1. Build (GitHub Actions on your fork)

```sh
# kernel (macOS runner) + boot image (Linux runner) in one run
gh workflow run xnu.yml -R YOU/ios-guamna -f machine_config=GUAMNA -f boot_image=true \
  -f boot_cmdline="debug=0xc serial=3 keepsyms=1 -noprogress rd=emmcroot0 emmcrw=1 rootrw=1 unentitled_ios_sim_launch=1 ignition_level=1 wdt_test=no_user_checkin launchd_unsecure_cache=1 wdt=-1 sweetsample=- sweetfb_noconsole=1 sweetfb_hz=60 cpus=8"

# iOS root: downloads the iPhone X 16.7.16 IPSW from Apple inside CI (never committed)
gh workflow run iosroot.yml -R YOU/ios-guamna
```

`shim.yml` rebuilds just the boot image (with other boot-args) from the latest kernel in a couple of minutes, no Mac
needed. The Himax touch firmware is downloaded inside CI from a pinned LineageOS vendor commit (SHA-256 checked) and
is never committed.

### 2. Flash the root and boot

The bootloader's fastboot refuses to flash `userdata`; use **fastbootd** from LineageOS recovery:

```sh
fastboot flash userdata ios16-root.simg -S 256M     # from LineageOS recovery's fastbootd
fastboot reboot bootloader
fastboot boot shim-boot-guamna-kernel.img           # temporary; nothing is flashed
```

The first boot sits on the Apple logo for a few minutes, then the lock screen appears. Swipe up slowly to unlock.
Hold Power + Volume down to get back to the bootloader. To make it boot by itself, `fastboot flash boot_b` the same
image (keep your backup of `boot_b`).

### Useful boot-args

| Boot-arg | Effect |
| --- | --- |
| `rd=emmcroot0 emmcrw=1 rootrw=1` | Root on `userdata`, writable |
| `cpus=8` | All cores; `cpus=4` = the four A53s only, `cpus=1` = safe fallback |
| `sweetfb_hz=60` | How often the kernel copies the frame to the panel (20–60) |
| `sweetfb_noconsole=1` | Stop drawing kernel text over the GUI |
| `guamnatouch=0` | Disable the touch driver |
| `guamnatouchlog=1 guamnatouchnohid=1` | Touch diagnostics on screen instead of input to iOS |
| `guamnatouchzf=0` | Old (Motorola FlashMode=0) touch start-up path, for comparison |

## Repository layout

| Path | What |
| --- | --- |
| `xnu/patches/` | XNU patch series, applied in order by CI. `0082`–`0094` are guamna's (below) |
| `shim/` | Bare-metal boot shim packed as an Android boot image v2 |
| `tools/mkadt.py` | Builds the Apple Device Tree (`--board guamna`) from the live FDT facts + iPhone X identity |
| `tools/mkpayload.py` | Packs kernel + ADT + boot-args into the shim payload |
| `tools/mkiosroot.sh`, `sweet-root-tweaks.py` | Build and tweak the HFS+ iOS root |
| `tools/fdt-survey.py`, `isa-scan.py` | Read the phone's live device tree; check the kernel for non-ARMv8.0 instructions |
| `.github/workflows/` | `xnu.yml` kernel, `shim.yml` boot image, `iosroot.yml` root image, `split-root.yml` root in parts |
| `docs/PORTING_GUAMNA.md` | What differs from sweet and how each part was ported |
| `docs/README-sweet.md` | The original ios-sweet README (Redmi Note 10 Pro) |
| `NOTES.md` | Engineering log: every boot, CI run, result and decision |

Not in git: partition backups, live device trees, Apple firmware and root images, Motorola firmware.

## Guamna patches

| # | What |
| --- | --- |
| 0082 | GUAMNA machine config (SM4250, ARMv8.0: no LSE, no PAC) |
| 0083, 0091 | eMMC root device; full SDHC1 bring-up from the reset state ABL leaves it in |
| 0084 | Xcode 16 build fix |
| 0085–0088 | 4K-page Qualcomm memory map: user/kernel VA layout, zone map size, commpage alignment |
| 0089–0090 | Interrupt bring-up diagnostics; GIC redistributor re-enable |
| 0092 | Scale the 1125×2436 iPhone X canvas to the 720×1600 panel |
| 0093–0094 | Himax HX83102D touch: SPI probe, zero-flash firmware upload, sense-on, events as HID touches |

## Key hardware facts

- SM4250 "bengal": 4× A53 (MPIDR `0x0`–`0x3`) + 4× A73 (`0x100`–`0x103`), ARMv8.0, GICv3 at `0x0f200000`, 19.2 MHz timer.
- RPM (not RPMh) power management; eMMC 5.1 on SDHC1 `0x04744000`; TLMM at `0x00400000`.
- Touch: Himax HX83102D on QUP0 SE2 SPI (`0x04a88000`), CS0, mode 3; IRQ GPIO 67, reset GPIO 66. Zero-flash firmware
  `hlt_Himax_firmware.bin`; the fix that made it work was disabling flash reload (`0x10007F00 = 0x9AA9`) and starting
  the firmware without a reset pulse, as the mainline HX83102J zero-flash driver does.
- GPU: Adreno 610 (`0x05900000`), no GMU.

More in [`NOTES.md`](NOTES.md) and [`docs/PORTING_GUAMNA.md`](docs/PORTING_GUAMNA.md).

## Credits

[ios-sweet](https://github.com/dipa-studio/ios-sweet), the project this is ported from. Apple's open-source releases
(xnu, IOHIDFamily, libpthread, hfs), [BearSSL](https://bearssl.org),
[blacktop/darwin-xnu-build](https://github.com/blacktop/darwin-xnu-build), [ipsw](https://github.com/blacktop/ipsw).
LineageOS's guamna device and kernel trees, and [TheMuppets](https://github.com/TheMuppets) vendor blobs (touch firmware,
fetched in CI). [richardbwest/linux-lenovo-tb350fu](https://github.com/richardbwest/linux-lenovo-tb350fu)'s Himax
zero-flash driver for the touch fix. [HakiOS](https://github.com/oosexgang/hakios-xnu-kernel) for the Adreno/Metal
groundwork the GPU work follows. iOS itself is Apple's and is not distributed here.
