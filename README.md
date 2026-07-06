# HP Legacy Driver Revival for macOS

A broad, generic macOS utility for bringing old HP printers back to life on modern macOS, including Apple Silicon Macs and newer macOS releases such as Sequoia and Tahoe.

The core idea is simple: many old HP printer drivers still work, but their old installer packages refuse to run because their metadata says “Intel only” or “macOS too new.” This utility locally repackages those installers so people who already own older HP printers can keep using them.

## What this does

- Downloads Apple’s official legacy HP printer-driver package by default.
- Accepts **any local HP / Apple legacy printer-driver `.pkg` or `.dmg`** with `--input`.
- Patches installer metadata to allow modern macOS and Apple Silicon hosts.
- Rebuilds a patched local installer package.
- Optionally installs it.
- Can list HP printer drivers currently visible to macOS/CUPS.

## What this does not do

- It does **not** include, host, or redistribute HP or Apple driver binaries.
- It does **not** modify driver binaries.
- It does **not** bypass printer ownership, activation, network, firmware, ink, toner, or hardware restrictions.
- It cannot guarantee that every ancient HP printer works, but it makes the old driver packages installable so you can try the correct driver family.

## Why this exists

Apple still hosts an HP 5.1.1 Printer Software Update, but Apple lists it as a macOS 10.14-era download and says it is not compatible with macOS v12 and newer. HP’s own support material for older LaserJets also points users to legacy Apple/HP driver packages for many older printer families.

This repo automates the same kind of local installer-metadata patch that has already revived printers such as the HP LaserJet P1102w on newer macOS releases.

## Quick start

```bash
curl -L -o hp-legacy-driver-patcher.sh \
  https://raw.githubusercontent.com/trevordcampbell/hp-legacy-driver-revival/main/bin/hp-legacy-driver-patcher.sh
chmod +x hp-legacy-driver-patcher.sh
./hp-legacy-driver-patcher.sh --install
```

Then open:

```text
System Settings → Printers & Scanners → Add Printer
```

When macOS asks which software/driver to use, choose the closest **real HP model-family driver**, not Generic, AirPrint, or Secure AirPrint unless the HP driver fails.

## Local clone usage

```bash
git clone https://github.com/trevordcampbell/hp-legacy-driver-revival.git
cd hp-legacy-driver-revival
chmod +x bin/hp-legacy-driver-patcher.sh
bin/hp-legacy-driver-patcher.sh --install
```

## Patch Apple’s default legacy HP package

```bash
bin/hp-legacy-driver-patcher.sh --install
```

By default, this downloads Apple’s official `HewlettPackardPrinterDrivers.dmg`, patches the contained `HewlettPackardPrinterDrivers.pkg`, and writes a patched package to:

```text
~/Downloads/hp-legacy-driver-revival/HP-Legacy-Printer-Drivers-macOS-Patched.pkg
```

## Patch a local HP package

```bash
bin/hp-legacy-driver-patcher.sh --input ~/Downloads/OldHPDriver.pkg --install
```

## Patch a local HP DMG

```bash
bin/hp-legacy-driver-patcher.sh --input ~/Downloads/OldHPDriver.dmg --install
```

## Future macOS releases

The script defaults to a broad upper macOS cap of `99.0`:

```bash
bin/hp-legacy-driver-patcher.sh --max-macos 99.0 --install
```

That is intentional. This project is meant to age forward as macOS version numbers change.

## If the installer still refuses

Try the more forceful patch mode:

```bash
bin/hp-legacy-driver-patcher.sh --aggressive --install
```

`--aggressive` neutralizes common installer-check failure strings in addition to raising version caps and adding `arm64` to host architectures.

## List installed HP drivers

After installation, you can see which HP drivers macOS/CUPS knows about:

```bash
bin/hp-legacy-driver-patcher.sh --list-installed-models
```

You can also run:

```bash
lpinfo -m | grep -Ei 'hp|hewlett|laserjet|officejet|photosmart|deskjet|pagewide'
```

## Choosing the right driver manually

Many old HP printers share driver families. For example, some P1100-series models use a driver named like:

```text
HP LaserJet Professional P1100, 6.9
HP LaserJet Professional P1100w, 6.9
```

If your exact model is not listed, try the closest model-family driver. Common examples:

- LaserJet P1100 / P1100w family
- LaserJet P1000 / P1005 / P1006 family
- LaserJet 1020 / 1022 family
- LaserJet P1500 / P1560 / P1600 family
- OfficeJet / Photosmart / DeskJet families covered by Apple’s package

## Troubleshooting

### The package installs, but my printer does not print

1. Delete the printer from Printers & Scanners.
2. Reset the printing system.
3. Reconnect via USB first if possible.
4. Add the printer again.
5. Manually select the closest HP model-family driver.
6. Try another cable, USB-C adapter, hub, or direct USB connection.

### The printer appears, but macOS chooses AirPrint or Generic

Delete it and re-add it. During setup, choose **Select Software…** and pick the HP driver manually.

### I downloaded an HP DMG and the script says it is a firmware updater

Many HP downloads are firmware updaters, not print-driver installers. Firmware updaters usually contain firmware payloads and an HP Firmware Update Utility app, not a `HewlettPackardPrinterDrivers.pkg` or similar driver package.

Use Apple’s default package or find the actual old HP printer-driver installer for your printer family.

### Apple Silicon notes

Many legacy HP components are Intel-era binaries. On Apple Silicon, Rosetta 2 may be required. The script attempts to install Rosetta 2 unless you pass:

```bash
--no-rosetta
```

## Repository scope

This is intentionally broad:

- default Apple HP 5.1.1 path for lots of older HP printers;
- arbitrary `.pkg` / `.dmg` input for other legacy HP packages;
- future macOS version cap by default;
- aggressive mode for stubborn packages;
- issue templates so users can report printer/model success.

## Legal / redistribution note

This repository contains only patching code and documentation. It does not ship HP or Apple software. Users download official packages themselves or provide their own locally obtained driver installers for printers they own.

## Contributing printer reports

Please open an issue with:

- printer model;
- macOS version;
- Intel or Apple Silicon;
- connection method: USB, Wi‑Fi, Ethernet, IPP, JetDirect, etc.;
- driver selected in Printers & Scanners;
- whether printing works;
- any setup steps that mattered.

Over time, this can become a community-maintained map of which legacy HP printers still work on current macOS.
