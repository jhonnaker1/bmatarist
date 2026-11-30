# Changelog

## 0.2.0 – 2026-11-30

BMA800XL 1.4.3 to 1.4.6, through BMApple2 0.4.5, and fixes from BMAmiga
and BMNeXT.

- A logo, by Xavier Pichard (Akze): on a start-up screen, with the
  version, for two seconds at boot (a key skips it), and at the top of the
  README. Credited in the menu's About page and in THIRD_PARTY.md
- The Pi 5 runs at its full clock, 2.4 GHz instead of the 1.5 GHz it
  starts at, as the Pi 4 and older already did (as BMNeXT and BMMacintosh):
  for the TT and Falcon above all
- The network, Wi-Fi and the web UI get at least 1 ms a frame on the Pi 4
  and 5 (`task_time_us`, from BMAmiga): one turn a frame starved them while
  the ST was busy
- USB sticks: up to three FAT sticks, as the folders USB:, USB2: and USB3:
  in the card's top folder in the menu's file browser, and as drives in the
  web UI. Pulling a stick out ejects the floppies loaded from it; hatari.cfg
  keeps them for the next boot. A floppy on a stick started from the web UI
  goes in as /USB:/x.st, so Hatari doesn't put a folder in front of it
- Pi 5: the fan is run by the SoC's temperature, as on Raspberry Pi OS;
  before it stayed off. Its power button code is in src/pi45
- Web UI uploads no longer stop with "upload truncated", and are faster;
  idle connections are kept open until a request arrives (Safari's);
  column sorting in the file view
- Pi 5: HDMI sound's clock is set when the display mode isn't changed
- A sound buffer shorter than the board's HDMI blocks is raised (40 ms on
  the Pi 5, 32 ms on the Pi 4) and logged; the default, 60 ms, is above both
- Disk images: past 2 GB (64-bit file positions, from BMAmiga), and fast
  seeking in big files (FatFs fast seek, from BMNeXT)
- The licence notices in the files from BMA800XL and BMC64
- Build: each kernel is checked against Circle's kernel space; the scaler
  test runs where ThreadSanitizer can't (a Compute Module 5)
- GitHub's CI builds each board on its own runner, alongside the PC tests,
  and puts the SD card together from them (from BMA800XL, as BMMacintosh
  has it): a release builds in about a fifth of the time. The PC tests
  include tools/bigalloc
- A sweep: stale KEGS and Apple II comments; the display mode test checks
  the ST's 60.04 Hz instead of the IIgs's; bigalloc_size.cpp moved to src/
  (it got the port's C flags); the docs brought up to date (USB sticks, the
  patches, the minimum sound buffer, the TT and Falcon's longer start, a
  missing tos folder)
- Simulator tests for the USB sticks and the short sound buffer

## 0.1.1 – 2026-11-10

Fixes from the first runs on a Pi 5.

- Settings are saved on the Pi: Hatari writes hatari.cfg through a
  temporary file, and newlib's tmpfile() fails on the card (there's no
  /tmp), so hatari.cfg stayed empty, no setting was kept, and the second
  start of a card stopped with "Failed to load TOS image". Temporary files
  are now kept in memory; a card with an empty hatari.cfg gets EmuTOS again
- Saved states on a machine without TT-RAM (an ST or a Mega STE) after the
  TT-RAM setting was raised for a TT: Hatari saved TT-RAM that wasn't
  there, and the state was broken. TT-RAM is now saved as 0 there
- A state file is checked after it's saved (a failed one is deleted, and
  the menu says so) and before it's loaded: a broken one isn't loaded
  (loading one froze the Pi)
- Memory isn't used up after many changes of machine, TOS or memory, floppy
  changes and saved states: Circle never reuses a freed block over 512 KB,
  and Hatari frees and allocates the ST's memory at every cold reset
  (src/port/bigalloc.c, from BMNeXT, keeps them for reuse)
- Simulator tests for an empty hatari.cfg, a Mega STE's saved state with
  TT-RAM set, a broken state file; tools/bigalloc tests the memory reuse

## 0.1.0 – 2026-10-21

The first BMAtariST: BMApple2 0.4.2 (itself from BMCoco, BMA800XL and
BMC64), with KEGS replaced by Hatari (master after 2.6.1).

- Emulates the Atari ST, Mega ST, STE and Mega STE, and the TT and Falcon
  030 (for a Pi 4 or 5), with Hatari's own CPU, chips and timing
- EmuTOS 1.4 on the card, so it starts with nothing added; the user's own
  TOS images in the tos folder, chosen in the menu
- Floppy images (.st, .msa, .dim, .stx, .scp, zipped or gzipped), written
  back to the card two seconds after the ST writes to them, so the Pi can
  be switched off at any time; a folder on the card as drive C: (GEMDOS),
  ACSI and IDE hard disk images
- Saved states, four slots
- The ST's picture with its borders, locked to the display's refresh (50,
  60 or 71 Hz, which the Pi 4 and 5 switch the display to), with the sound
  kept in step at 44.1 or 48 kHz
- USB keyboards by key position (F11 Help, End Undo), USB mice, USB
  gamepads and GPIO joysticks in either joystick port, or the arrow keys
- A menu (F12) in the ST's font for the disks, states, machine, TOS,
  memory, monitor, joysticks, video, sound and network; the speed of the
  emulation, as a percentage of the real machine's
- The web UI starts floppy images and edits hatari.cfg; an Atari ST theme
- The PC simulator boots EmuTOS in its tests, and runs live in a browser

BMApple2's own history is in its repository:
https://github.com/jhonnaker1/bmapple2/blob/main/CHANGELOG.md
