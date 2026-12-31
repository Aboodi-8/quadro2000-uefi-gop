# Quadro 2000 UEFI GOP Mod

Simple guide + PowerShell script to add working UEFI GOP (`0x10017`) to an **NVIDIA Quadro 2000** (`10DE:0DD8`, Fermi `GF106`, 128 KB ROM) so you actually get the BIOS/boot screen with **CSM off** and **Secure Boot on**.

No ROMs or NVIDIA tools are included here — you dump your own backup and build it yourself.

**Tested on:** Dell Precision T5810 (BIOS `A34`), Quadro 2000 (`70.06.31.02.01`, `MX25L1005` 128 KB), AOC `24G2W1G4` on DisplayPort, Windows 11 (driver `377.83`). Pure UEFI + Secure Boot ON worked (`ACPI BGRT = 56`). Newer motherboards that drop Microsoft UEFI CA 2011 may need Secure Boot off.

## Quick heads up
- Use **`0x10017`**, not `0x1002D` (`0x1002D` shows UEFI in GPU-Z but gave a black screen on boot).
- Flash from **FreeDOS + `NVFlash 5.134.0.1`**. Don't use `5.867` in Windows (BSOD) or `5.164` (`0xC0000417` error on `0x10017`).
- Skip `YTEC-info/GOP_Updater` `.exe` files (malware report in their issue #5).
- Must be a **128 KB** EEPROM chip (if 64 KB, stop). Never flash a `Quadro K2000` VBIOS.
- Keep a **2nd GPU** plugged in with your monitor connected to it while flashing.

## What you need
- **2nd GPU** + **spare USB drive** (gets wiped)
- **NVFlash 5.134.0.1 (DOS)** (`NVFLASH.exe` + `CWSDPMI.EXE`): https://www.techpowerup.com/download/nvidia-nvflash/
- **FreeDOS 1.3** via [Rufus](https://rufus.ie/) (boot selection: `FreeDOS`), or [`FD13-LiteUSB.zip`](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/distributions/1.3/official/) (if raw-writing the image, rename `setup.bat` → `setup.bak`)
- **One `0x10017` donor ROM** *(never flash this directly — the script only pulls the EFI block out)*:
  - [MSI GT 730 (`177129`)](https://www.techpowerup.com/vgabios/177129/msi-gt730-2048-140904)
  - [Gigabyte GT 630 (`140531`)](https://www.techpowerup.com/vgabios/140531/gigabyte-gt630-2048-130118) or [(`144737`)](https://www.techpowerup.com/vgabios/144737/gigabyte-gt630-2048-130111)

## Steps

### 1. Prep the FreeDOS USB
Format your spare USB as **FreeDOS** with Rufus, then copy `NVFLASH.EXE`, `CWSDPMI.EXE`, and `COMMANDS.TXT` onto it.

### 2. Back up your stock ROM (in FreeDOS)
Keep both GPUs in and monitor on the 2nd GPU. In BIOS (`F2 or delete`), set **Legacy Option ROMs (CSM) → Enabled** and **Secure Boot → Disabled**. Boot the USB (`F12`) and run:

```dos
nvflash --list
nvflash --index=N --check
nvflash --index=N --save Q2000ORG.ROM
```

Replace `N` with the index for **`Quadro 2000 (10DE,0DD8)`**. Make sure `--check` shows a **128 KB** chip (`1024Kx1S`, e.g. `MX25L1005`).

### 3. Patch it (in Windows)
Save an untouched copy of `Q2000ORG.ROM`, then run:

```powershell
powershell -ExecutionPolicy Bypass -File .\patch_q2000_gop.ps1 `
  -StockRom "C:\path\to\Q2000ORG.ROM" `
  -DonorRom "C:\path\to\MSI.GT730.2048.140904.rom" `
  -OutRom   "C:\path\to\Q2000_17.ROM"
```

It should finish at **`121,344` bytes** (under the `131,072`-byte limit). Copy `Q2000_17.ROM` to the USB.

### 4. Flash (in FreeDOS)
Monitor still on the 2nd GPU. Boot the USB (`F12`) and run:

```dos
nvflash --list
nvflash --version Q2000_17.ROM
nvflash --index=N Q2000_17.ROM
nvflash --index=N --verify Q2000_17.ROM
```

Only flash if `nvflash --version Q2000_17.ROM` reads cleanly. If anything fails, **don't reboot** — flash your backup right back: `nvflash --index=N Q2000ORG.ROM`.

### 5. Test
1. Swap to **only the Quadro 2000** using **DisplayPort** first (leave DVI unplugged while testing).
2. Turn **Legacy Option ROMs (CSM) → Disabled** (Secure Boot off) → check for boot screen.
3. Turn **Secure Boot → Enabled** → check if it still shows up!

*(Working `Q2000_17.ROM` SHA-256 from my `70.06.31.02.01` card: `26F0491F92F5ECA68035FE2AED3A04D59FE9ECE2873A97B642106E1B4A88421A`.)*

Flashing GPU BIOS can brick your card — back up first and do this at your own risk.
