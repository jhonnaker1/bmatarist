# Build Instructions

BMAtariST builds on Linux (Debian, Ubuntu, WSL) and macOS.

## Prerequisites

On Debian or Ubuntu:

```
sudo apt-get install build-essential git python3 curl xz-utils
```

On macOS (Apple silicon or Intel), with the Xcode command line tools and
[Homebrew](https://brew.sh):

```
xcode-select --install
brew install bash gnu-getopt
```

circle-stdlib's `configure` needs bash 4 or later and GNU `getopt`, which
`make_all.sh` puts first on the PATH on macOS. newlib's build would like
`makeinfo` (texinfo) for its manuals and Circle's Wi-Fi firmware download
uses `wget`; without them, `make_all.sh` and `make_wifi_firmware.sh` use
stand-ins (the manuals aren't needed, and `curl` does the download).

The Arm GNU Toolchain 15.2.rel1 is downloaded into
`~/.cache/bmatarist/toolchains` the first time a build needs it
(`get_gnu_toolchain.sh`), built for your computer (Linux or macOS):
`arm-none-eabi` for the 32-bit Pi Zero, 2 and 3 kernels, `aarch64-none-elf`
for the 64-bit Pi 4 and 5 kernels. If it can't be downloaded,
`BMATARIST_ALLOW_ANY_TOOLCHAIN=1` lets the build use whatever
`arm-none-eabi-gcc` (or `aarch64-none-elf-gcc`) is on the PATH.

## Downloading the files

```
git clone --recursive https://github.com/jhonnaker1/bmatarist.git
```

or, in an existing clone, `git submodule update --init --recursive`.

## Building an SD card

```
./build_sdcard.sh
```

builds everything from clean and stages the boot partition in
`build/sdcard`, with a kernel for each board: `kernel8-32.img` for the Pi 3
and Pi Zero 2 W, `kernel7.img` for the Pi 2, `kernel.img` for the Pi Zero
and Zero W, `kernel8-rpi4.img` (with `armstub8-rpi4.bin`) for the Pi 4 B
and Pi 400, and `kernel_2712.img` for the Pi 5, Pi 500 and Pi 500+.
`./build_sdcard.sh pi3`, `./build_sdcard.sh pi2`, `./build_sdcard.sh pi0`,
`./build_sdcard.sh pi4` or `./build_sdcard.sh pi5` builds just one, and
`./build_sdcard.sh pi4 pi5` several. Copy the contents of that folder to the root of a FAT32
formatted SD card.

The PC tests (`tools/hostsim`, `tools/pi4kms` and `tools/pi4scaler`, below)
run first, and the build stops if any of them fails; `--skip-tests` leaves
them out.

While developing, `./build_sdcard.sh --skip-patches` keeps the third party
libraries already built and only rebuilds the kernel, which takes seconds.
The libraries are built for one board at a time, so without a board it
rebuilds the kernel for the board built last; a board they aren't built for
is built from clean. With
[networking](USER_GUIDE.md#networking-and-the-web-ui) on, a new kernel can
then be uploaded to the Pi from the web UI and the Pi
rebooted from there, without touching the SD card.

## The individual steps

1. `./clean_all.sh` cleans everything, including the third party builds,
   and resets Circle to its pinned revision.
2. `./make_all.sh [pi0|pi2|pi3|pi4|pi5] [--skip-patches]` applies `src/patches/` to
   Circle, builds circle-stdlib (Circle and newlib) and the Circle addons
   for one board (pi3 if none is given), then the kernel: `kernel8-32.img`
   for pi3, `kernel7.img` for pi2, `kernel.img` for pi0 (Circle's Raspberry
   Pi 1), `kernel8-rpi4.img` (64-bit) for pi4,
   which also builds Circle's `armstub8-rpi4.bin`, `kernel_2712.img`
   (64-bit) for pi5. It only needs running again after
   `clean_all.sh` or a change to the patches or circle-stdlib. To change
   board, run `clean_all.sh` first (make_all.sh refuses otherwise).
3. `source get_gnu_toolchain.sh && make` rebuilds just the kernel (for the
   Pi 4 and 5: `BMATARIST_AARCH=64 source get_gnu_toolchain.sh && make`).
4. `./make_wifi_firmware.sh DIR` puts the Wi-Fi firmware in `DIR/firmware`
   (`build_sdcard.sh` does this).

The Pi 3 kernel also runs on the Pi Zero 2 W. `config.txt` has a section
per board that picks its kernel. The Pi Zero has one core, so its kernel
runs the emulator on core 0 and looks after USB between frames, where the
other boards use core 1 for the emulator. See [PI4.md](PI4.md) and [PI5.md](PI5.md)
for how the Pi 4 and 5 builds differ.

## Testing on a PC

`tools/hostsim` builds the emulator port (Hatari plus `src/port/`) for the
PC, with a simulated display, sound and input in place of the Raspberry Pi.
It runs scripted tests, booting EmuTOS (fetched as for the SD card) to its
desktop: the display lock and timer pacing, the sound at 44.1 and 48 kHz,
the keyboard and mouse, the menu, saved settings and states, switching
machines, a folder as drive C:, web UI requests and the power key.

```
tools/hostsim/run_tests.sh
```

Screenshots (`.ppm`) are written to `tools/hostsim/out/`.

To play with the port on the PC, run it live:

```
tools/hostsim/live.sh
```

and open http://127.0.0.1:8064/ in a browser: the screen, keyboard, mouse,
sound and gamepads (through the browser's Gamepad API) are in the page. The
simulator's SD card is `tools/hostsim/out/live`, set up as the Pi's. This
runs BMAtariST's port and Hatari on the PC, not the Pi kernel (no emulator
shows the Pi's VideoCore display). The web page is served on 127.0.0.1
only.

The simulator can also be driven by a script of key presses, mouse moves
and screenshots; see the top of `tools/hostsim/host_sim.c` for the
commands. [SIMULATOR.md](SIMULATOR.md) has more: setting it up, debugging
it with gdb, lldb or strace, and getting a log from the Pi.

`tools/pi4scaler` tests the shared Pi 4/5 ARM smooth scaling and CRT shader
(`src/av/scaler.*`): every pixel is checked against crt-pi worked out in
floating point, and the pictures are written to `tools/pi4scaler/out/`.
It also tests where the picture goes on the display (`src/av/layout.h`,
every Pi).
`tools/pi4kms` tests the Pi 4/5 direct display drivers (`src/kms/`, see
[PI4.md](PI4.md) and [PI5.md](PI5.md)): shared filter kernels, EDID, mode
choice, HDMI packets and audio clocks, each board's display lists and
PHY settings, and how frames are paced and buffered.
Both come from BMA800XL. `tools/bigalloc` tests `src/port/bigalloc.c`
against a heap that loses big blocks as Circle's does. `tools/cardcache`
tests the cache for the SD card and USB sticks
(`src/patches/circle_fatfs_sectorcache_patch.diff`) on disks in memory.

```
tools/pi4scaler/run_tests.sh
tools/pi4kms/run_tests.sh
tools/bigalloc/run_tests.sh
tools/cardcache/run_tests.sh
```

## The web UI

The web UI's pages are in `src/webui/assets/`. They are compiled into the
kernel through `src/webui/webui_assets.c`, which the Makefile regenerates
with `tools/gen_webui_assets.py` whenever an asset changes.

## The logo

The start-up screen's logo (by Xavier Pichard, Akze) is compiled into the
kernel as RGB565 pixels in `src/port/logo.c`, made from
`docs/images/bmatarist-logo.svg` by `tools/make_logo.py`. The build doesn't
run it: after changing the logo, run `python3 tools/make_logo.py` (it needs
`rsvg-convert`, from `brew install librsvg` or Debian's `librsvg2-bin`).

## Layout

| Path                         | What                                        |
|------------------------------|---------------------------------------------|
| `src/main.cpp`, `kernel.*`   | Circle kernel; USB, GPIO, SD card, cores    |
| `src/network.*`              | Ethernet / Wi-Fi start up (from BMC64)      |
| `src/network_time_sync.*`    | Clock from the network (from BMC64)         |
| `src/webui/`                 | Web UI server, file manager and pages (from BMC64) |
| `src/sdcard/`                | SD card helpers used by the web UI (from BMC64) |
| `src/fbl.*`, `crt_pi_*`      | Display layer and CRT shaders (from BMC64)  |
| `src/vchiqsound*`            | Sound through the VideoCore (from BMC64)    |
| `src/options.*`              | `cmdline.txt` options                       |
| `src/host.h`                 | Interface between kernel and emulator       |
| `src/port/platform.c`        | Hatari's front end: starting it, TOS images, the frame loop, writing floppies back, web UI requests |
| `src/port/screen.c`          | Hatari's picture to the display (for its src/sdl/screen.c) |
| `src/port/audio.c`           | Hatari's sound output, kept in step with the display |
| `src/port/timing.c`          | Stops Hatari's CPU at each VBL for the frame loop |
| `src/port/keymap.c`          | USB HID usages to ST scan codes             |
| `src/port/gui_event.c`       | Keyboard, mouse and gamepads into Hatari    |
| `src/port/joy_ui.c`          | Gamepads and GPIO joysticks as the ST's joysticks |
| `src/port/statusbar.c`       | The disk activity light                     |
| `src/port/microphone.c`      | The Falcon's microphone, which has nothing to record |
| `src/port/menu.c`, `osd.c`   | The menu and its on-screen display          |
| `src/port/fswrap.c`          | Hatari's file calls on the Pi (`--wrap`): `stat()` of the card's root, which FatFs can't do, the USB sticks' folders, `tmpfile()` in memory |
| `src/port/usbsticks.c`       | USB sticks in the menu's file browser; pulling one out ejects its floppies |
| `src/port/bigalloc.c`, `src/bigalloc_size.cpp` | Big blocks Hatari frees kept for reuse (`--wrap=malloc`...), as Circle's heap loses them |
| `src/port/logo.c`            | The start-up screen's logo (made by `tools/make_logo.py`) |
| `src/port/posix_extra.c`     | scandir(), utime(), access(), chmod() for newlib |
| `src/port/compat/`           | Included before Hatari's files              |
| `src/port/config.h`          | Hatari's build options                      |
| `src/port/hatari.mk`         | Which Hatari and zlib sources are built     |
| `src/patches/`               | Changes applied to Circle and circle-newlib by `make_all.sh` |
| `sdcard/`                    | Files for the SD card                       |
| `third_party/hatari`         | Hatari (submodule)                          |
| `third_party/zlib`           | zlib (submodule)                            |
| `third_party/circle-stdlib`  | Circle and newlib (submodule)               |
| `src/av/`                    | Shared Pi 4/5 video, ARM scaling / CRT shader and sound |
| `src/v3d/`                   | Shared Pi 4/5 GPU driver and CRT rendering  |
| `src/kms/common/`            | Shared Pi 4/5 filter kernels and mode calculations |
| `src/kms/pi4/`               | Pi 4 direct display driver and PHY          |
| `src/kms/pi5/`               | Pi 5 direct display driver and PHY          |
| `src/pi45/`                  | Pi 5 fan control and power button           |
| `tools/hostsim`              | PC test harness                             |
| `tools/pi4scaler`            | PC test of shared Pi 4/5 ARM scaling and CRT rendering |
| `tools/pi4kms`               | PC test of Pi 4/5 display driver calculations |
| `tools/bigalloc`             | PC test of `src/port/bigalloc.c`             |
