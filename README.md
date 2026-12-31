# Quadro 2000 UEFI GOP Mod

Simple guide + PowerShell script to add working UEFI GOP (`0x10017`) to an **NVIDIA Quadro 2000** (`10DE:0DD8`, Fermi `GF106`, 128 KB ROM) so you actually get the BIOS/boot screen with **CSM off** and **Secure Boot on**.

No ROMs or NVIDIA tools are included here — you dump your own backup and build it yourself.

**Tested on:** Dell Precision T5810 (BIOS `A34`), Quadro 2000 (`70.06.31.02.01`, `MX25L1005` 128 KB), AOC `24G2W1G4` on DisplayPort, Windows 11 (driver `377.83`). Pure UEFI + Secure Boot ON worked (`ACPI BGRT = 56`). Newer motherboards that drop Microsoft UEFI CA 2011 may need Secure Boot off.

Also ran a stress test after flashing — the GPU doesn't seem affected at all and works fine.

## Quick heads up
- Use **`0x10017`**, not `0x1002D` (`0x1002D` shows UEFI in GPU-Z but gave a black screen on boot).
- I recommend using **FreeDOS for flashing + `NVFlash 5.134.0.1`** and avoiding Windows, because it might blue screen during the update, which could brick your card. Happened to me before.
- Skip `YTEC-info/GOP_Updater` `.exe` files (malware report in their issue #5).
- Make sure you have a **128 KB EEPROM chip**. If you have a 64 KB chip, **STOP!** You could end up bricking your card.
- Optionally, keep a second GPU installed and connect your monitor to it while flashing.

## What you need
- **You'll need a spare USB drive, as it will be wiped during the process.**
- **NVFlash 5.134.0.1 (DOS)** (`NVFLASH.exe` + `CWSDPMI.EXE`): https://www.techpowerup.com/download/nvidia-nvflash/
- **FreeDOS 1.3** via [Rufus](https://rufus.ie/) (boot selection: `FreeDOS`).
- **One `0x10017` donor ROM** *(never flash this directly — the script only pulls the EFI block out)*:
  - [MSI GT 730 (`177129`)](https://www.techpowerup.com/vgabios/177129/msi-gt730-2048-140904)
  - [Gigabyte GT 630 (`140531`)](https://www.techpowerup.com/vgabios/140531/gigabyte-gt630-2048-130118) or [(`144737`)](https://www.techpowerup.com/vgabios/144737/gigabyte-gt630-2048-130111)

## Steps

### 1. Prep the FreeDOS USB
Format your spare USB as **FreeDOS** with Rufus, then copy `NVFLASH.EXE`, `CWSDPMI.EXE`, `patch_q2000_gop.ps1`, and `COMMANDS.TXT` onto it.

### 2. Back up your stock ROM (in FreeDOS)
I recommend keeping two GPUs in with the monitor plugged into the 2nd GPU (in my case I used a GTX 750 Ti). In BIOS (`F2` or `Delete`), set **Legacy Option ROMs (CSM) → Enabled** and **Secure Boot → Disabled**. Boot the USB (`F12` or your boot menu key) and in FreeDOS run:

```dos
nvflash --list
nvflash --index=N --check
nvflash --index=N --save Q2000ORG.ROM
```

Replace `N` with the index for **`Quadro 2000 (10DE,0DD8)`**. Make sure `--check` shows a **128 KB** chip (`1024Kx1S`, e.g. `MX25L1005`).

### 3. Patch it (in Windows)
Boot back into Windows and save an untouched copy of `Q2000ORG.ROM` somewhere safe on your PC (don't only keep it on the USB). Also make sure you've downloaded one of the donor ROMs above.

Then open **PowerShell as Admin**, switch to your USB drive, and run the script:

```powershell
cd E:\ # replace E with your USB drive letter

powershell -ExecutionPolicy Bypass -File .\patch_q2000_gop.ps1 `
  -StockRom ".\Q2000ORG.ROM" `
  -DonorRom "$env:USERPROFILE\Downloads\MSI.GT730.2048.140904.rom" `
  -OutRom   ".\Q2000_17.ROM"
```

*(Change the `-DonorRom` path if you saved it somewhere else or picked one of the Gigabyte GT 630 ROMs.)*

It should finish at **`121,344` bytes** (under the `131,072`-byte limit), and `Q2000_17.ROM` will already be saved right on your USB next to `Q2000ORG.ROM`.

### 4. Flash (in FreeDOS)
Boot back into FreeDOS (monitor still on the 2nd GPU) and run:

```dos
nvflash --list
nvflash --version Q2000_17.ROM
nvflash --index=N Q2000_17.ROM
nvflash --index=N --verify Q2000_17.ROM
```

Double-check `N` again, and only flash if `nvflash --version Q2000_17.ROM` reads cleanly. If anything fails, **don't reboot** — flash your backup right back:

```dos
nvflash --index=N Q2000ORG.ROM
```

### 5. Test
1. Shut down, remove the 2nd GPU, and plug into the **Quadro 2000** using **DisplayPort** first (leave DVI unplugged while testing).
2. Boot into BIOS and turn **Legacy Option ROMs (CSM) → Disabled** (Secure Boot still off) → check for the boot screen.
3. If that works, turn **Secure Boot → Enabled** → check if it still shows up!

## Disclaimer
Flashing a GPU BIOS can brick your card. I'm not responsible for any issues, bricked GPUs, wiped drives, or any other damage — back up everything first and do this at your own risk.
