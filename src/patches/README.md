# BMAtariST Patches

## Circle

The following patches are applied by `make_all.sh`, in this order, while
preparing the Circle dependency. They carry changes that are not part of the
checked-out upstream revision. `make_all.sh --skip-patches` (and
`build_sdcard.sh --skip-patches`) leave Circle and circle-newlib as they are.

Patches are applied to the submodule revisions pinned by circle-stdlib v21
(Circle 51.1.1, tag `Step51.1.1`), the same revisions BMC64 uses.

| Patch | Description |
| --- | --- |
| `circle_bolt_keyboard_patch.diff` | Adds Logitech Bolt keyboard receiver support (from BMC64). |
| `circle_linux_bug_patch.diff` | Turns off `BUG_ON`. Circle's Linux emulation, which VCHIQ uses for the display and sound, asserts with `BUG_ON` that it only runs on core 0; BMAtariST calls it from core 1, where the emulator runs (as BMC64 does with VICE). Without it the Pi halts with `mutex.cpp(9): assertion failed`. From BMC64's `circle_patch.diff`. |
| `circle_fatfs_exfat_patch.diff` | Turns on FatFs's exFAT (`FF_FS_EXFAT` in `addon/fatfs/ffconf.h`), for USB sticks: those over 32 GB are sold formatted with it. It changes FatFs's structures, as the next patch does, so circle-newlib must be built with it too. From BMDOS. |
| `circle_fatfs_fastseek_patch.diff` | Turns on FatFs's fast seek (`FF_USE_FASTSEEK` in `addon/fatfs/ffconf.h`), for `newlib_fastseek_patch.diff`. It changes FatFs's `FIL`, so circle-newlib must be built with it too (`make_all.sh` builds both). From BMNeXT. |
| `circle_fatfs_sectorcache_patch.diff` | A 4 MB cache of single sectors in FatFs's `addon/fatfs/diskio.cpp` (how FatFs reads directories and the FAT), write-through, from the heap when first used; reads of up to 16 KB are kept in it too. Hatari looks names up in a hard disk folder all the time, each one reading the same directory's sectors from the card again. It also counts and times the card's reads and writes (`fatfs_disk_stats()`), for the log's `card:` line. From BMAmiga. Tested by `tools/cardcache`. |
| `circle_property_tags_lock_patch.diff` | Holds the firmware request page (`CBcmPropertyTags`, `lib/bcmpropertytags.cpp`) with a spinlock for the whole request: only the mailbox was locked, so with the Pi 5's fan reading the temperature on core 0 while another core asked for something else, an answer could reach the wrong core. From BMDOS; in Circle's develop branch since November 2026 (PR #774), so it can go when Circle is updated. |
| `circle_sysconfig_patch.diff` | Enables multi-core support and the USB FIQ in `sysconfig.h`. From BMC64's `circle_patch.diff`. Also saves the floating point registers on interrupts on the Pi Zero, as Circle already does on the Pi 2 and later with GCC 12 or newer; on its one core, interrupts would otherwise clobber the emulator's (BMC64's Pi Zero build does the same). |
| `circle_tcp_receive_window_patch.diff` | Adds `CTCPConnection::SetReceiveWindow()`, which sets the TCP receive window, in segments, for connections opened after it (1 to 44; Circle's default is 10). BMAtariST uses 10 on Ethernet and 44 (64,240 bytes, the largest that fits without window scaling) on Wi-Fi, for faster web UI uploads. From BMC64. |

## circle-newlib

Applied by `make_all.sh` after Circle's, to circle-newlib (Circle's C
library), reset first in the same way. From BMNeXT.

| Patch | Description |
| --- | --- |
| `newlib_fastseek_patch.diff` | Fast seek for files of 1 MB or more opened as they are (disk images): their cluster map is made when they are opened, so a seek back no longer follows the cluster chain from the file's start, a read from the SD card for every 128 clusters. A file in fast seek mode can't grow, so the map is let go before a write or seek past its end, and before truncating. |
| `newlib_file_times_patch.diff` | File times: `stat()` and `fstat()` give a file's date (it was 0, 1970), and `utimes()` and `utimensat()` set it (they were stubs). For the dates of files in a hard disk folder. circle-newlib's own change (PR #3 and the fixes after it, up to 0bbfca780), with the few lines `libgloss/Makefile.in` needs instead of its regenerated build files; it can go when circle-newlib is updated. |
| `newlib_fread_patch.diff` | `fread()` of more than the file's buffer (1 KB) reads straight into the caller's memory, in one read, instead of through the buffer 1 KB at a time, each a read of the card that the ST waited for: hard disk images, files in a hard disk folder, floppy images and TOS. From BMAmiga. |
| `newlib_seek64_patch.diff` | 64-bit file positions in `lseek()` (`CGlueIO::LSeek()` and `_lseek()` took and gave an `int`, so a hard disk image's data past 2 GB couldn't be reached though FAT32's files go to 4 GB). A position past what FatFs can hold is `EOVERFLOW`, not wrapped round. From BMAmiga. |

Hatari is not patched; see `docs/UPDATING.md`.
