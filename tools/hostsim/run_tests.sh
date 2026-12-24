#!/bin/bash
#
# run_tests.sh
#
# BMA800XL - A bare metal Atari 800XL emulator for Raspberry Pi
# Copyright (C) 2026 aminch <https://github.com/aminch>
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.
#
# Modified for BMApple2 and BMAtariST.
#
# Runs the emulator port on the PC (see host_sim.c) through a set of
# scripted tests and checks the results.
#
#   tools/hostsim/run_tests.sh
#
# The tests boot EmuTOS (fetched by make_emutos.sh, as for the SD card) to
# its desktop. Output, including screenshots (.ppm), goes to
# tools/hostsim/out/.
#

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=$HERE/out
SIM=$HERE/build/bmatarist_sim

make -s -C "$HERE" -j"$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)" || exit 1

rm -rf "$OUT"
mkdir -p "$OUT/card"
"$ROOT/make_emutos.sh" "$OUT/card" > /dev/null || exit 1
TOS=$OUT/card/tos

FAILED=0
pass() { echo "PASS  $1"; }
fail() { echo "FAIL  $1: $2"; FAILED=$((FAILED + 1)); }

# run NAME REFRESH CMDLINE SCRIPT: runs the simulator in out/NAME, a
# stand-in SD card with EmuTOS in its tos folder.
run() {
    local name=$1 refresh=$2 cmdline=$3 script=$4
    mkdir -p "$OUT/$name"
    ln -s "$TOS" "$OUT/$name/tos" 2>/dev/null
    (cd "$OUT/$name" && printf "$script" | BMATARIST_REFRESH=$refresh \
        BMATARIST_CMDLINE="root=. $cmdline" "$SIM" > log.txt 2>&1)
}

# check_log NAME REGEX MESSAGE: the log must contain REGEX
check_log() {
    if grep -Eq "$2" "$OUT/$1/log.txt"; then
        pass "$1: $3"
    else
        fail "$1" "$3 (see out/$1/log.txt)"
    fi
}

# check_nolog NAME REGEX MESSAGE: out/NAME/log.txt must not have REGEX
check_nolog() {
    if grep -Eq "$2" "$OUT/$1/log.txt"; then
        fail "$1" "$3 (see out/$1/log.txt)"
    else
        pass "$1: $3"
    fi
}

# check_cfg NAME FILE REGEX MESSAGE: out/NAME/FILE must have a line REGEX
check_cfg() {
    if grep -Eq "$3" "$OUT/$1/$2" 2>/dev/null; then
        pass "$1: $4"
    else
        fail "$1" "$4 (not in out/$1/$2)"
    fi
}

no_underruns() {
    if grep -q "audio underrun" "$OUT/$1/log.txt"; then
        fail "$1" "audio underrun (see out/$1/log.txt)"
    else
        pass "$1: no audio underruns"
    fi
}

# every_frame NAME: every display refresh showed a frame
every_frame() {
    local line frame presented
    line=$(grep "frames presented" "$OUT/$1/log.txt" | tail -1)
    frame=$(echo "$line" | sed 's/.*frame \([0-9]*\):.*/\1/')
    presented=$(echo "$line" | sed 's/.*: \([0-9]*\) frames presented/\1/')
    if [ -n "$frame" ] && [ "${presented:-0}" -ge "$frame" ]; then
        pass "$1: no dropped frames ($presented/$frame)"
    else
        fail "$1" "frames presented: $line"
    fi
}

# sound_made NAME: something other than silence reached the output
sound_made() {
    local changes
    changes=$(grep "changing samples" "$OUT/$1/log.txt" | tail -1 | sed 's/.*changing samples \([0-9]*\).*/\1/')
    if [ "${changes:-0}" -gt 0 ]; then
        pass "$1: sound output"
    else
        fail "$1" "no sound reached the output"
    fi
}

# count NAME FILE R G B: how many pixels of that colour the screenshot has
count() {
    python3 - "$OUT/$1/$2.ppm" "$3" "$4" "$5" <<'EOF'
import sys
try:
    data = open(sys.argv[1], 'rb').read()
except OSError:
    print(0)
    sys.exit(0)
parts = data.split(b'\n', 3)
px = parts[3]
want = bytes(int(v) for v in sys.argv[2:5])
print(sum(1 for i in range(0, len(px), 3) if px[i:i + 3] == want))
EOF
}

# desktop NAME FILE: EmuTOS's green desktop is on the screen (an ST's
# green, 0x070, or an STE's, 0x0F0)
desktop() {
    local n
    n=$(( $(count "$1" "$2" 0 238 0) + $(count "$1" "$2" 0 255 0) ))
    if [ "$n" -gt 50000 ]; then
        pass "$1: EmuTOS's desktop ($2)"
    else
        fail "$1" "no desktop in $2.ppm ($n green pixels)"
    fi
}

same() {
    if [ -f "$OUT/$1/$2.ppm" ] && [ -f "$OUT/$1/$3.ppm" ] && cmp -s "$OUT/$1/$2.ppm" "$OUT/$1/$3.ppm"; then
        pass "$1: $2 and $3 are the same"
    else
        fail "$1" "$2 and $3 differ"
    fi
}
differ() {
    if [ -f "$OUT/$1/$2.ppm" ] && [ -f "$OUT/$1/$3.ppm" ] && ! cmp -s "$OUT/$1/$2.ppm" "$OUT/$1/$3.ppm"; then
        pass "$1: $2 and $3 differ"
    else
        fail "$1" "$2 and $3 should differ"
    fi
}

# USB HID usages used below.
F12=0x45 DOWN=0x51 ENTER=0x28 ESC=0x29 POWER=0x66 A=0x04

# KEY USAGE FRAME: press at FRAME, release two frames later
key() { printf '%d key %s 1\\n%d key %s 0\\n' "$2" "$1" $(($2 + 2)) "$1"; }
# DOWNS N FRAME: N presses of Down from FRAME, four frames apart
downs() {
    local i
    for ((i = 0; i < $1; i++)); do key $DOWN $(($2 + i * 4)); done
}

echo "Boot to EmuTOS's desktop, locked to a 60 Hz display"
# The 1024K EmuTOS is a US one: an NTSC ST, 60 Hz.
run boot 60 "" '1500 shot a.ppm\n1501 shot b.ppm\n1800 audio\n1801 quit\n'
check_log boot "ST 60\.0[0-9] Hz, synchronised to the display" "locked to 60 Hz"
check_log boot "1 TOS image" "EmuTOS found in tos/"
check_log boot "picture 832x552" "the ST's picture with its borders"
check_cfg boot hatari.cfg "^szTosImageFileName = .*etos1024k\.img" "a new card's hatari.cfg names EmuTOS"
desktop boot a
same boot a b
no_underruns boot
every_frame boot

echo "The start-up screen: the logo (by Xavier Pichard, Akze)"
run splash 60 "" '40 shot splash.ppm\n41 quit\n'
n=$(count splash splash 230 24 32)
if [ "$n" -gt 3000 ]; then pass "splash: the logo's red"; else fail splash "no logo red in splash.ppm ($n pixels)"; fi
n=$(count splash splash 74 161 213)
if [ "$n" -gt 8000 ]; then pass "splash: the logo's blue"; else fail splash "no logo blue in splash.ppm ($n pixels)"; fi

echo "Starting again from the saved settings"
mkdir -p "$OUT/boot2"
cp "$OUT/boot/hatari.cfg" "$OUT/boot2/hatari.cfg"
run boot2 60 "" '1500 shot a.ppm\n1501 quit\n'
desktop boot2 a

echo "Starting with an empty hatari.cfg (0.1.0 left one on the Pi)"
mkdir -p "$OUT/emptycfg"
: > "$OUT/emptycfg/hatari.cfg"
run emptycfg 60 "" '1500 shot a.ppm\n1501 quit\n'
check_log emptycfg "the TOS in hatari.cfg isn't there" "an empty hatari.cfg gets EmuTOS"
check_cfg emptycfg hatari.cfg "^szTosImageFileName = .*etos1024k\.img" "and it is saved in hatari.cfg"
desktop emptycfg a

echo "On a 50 Hz display"
run timer 50 "" '1500 shot a.ppm\n1800 audio\n1801 quit\n'
check_log timer "timer paced" "a 60 Hz ST on a 50 Hz display is timer paced"
desktop timer a
no_underruns timer

echo "Sound at 44.1 and 48 kHz: the keyboard's click"
# Keys pressed on the desktop click (the YM2149). The ST's 60.04 Hz locked
# to 60 Hz runs a little fast: the sound must be squeezed to fit, never
# cut off with the buffer full.
for rate in 44100 48000; do
    BMATARIST_SIM_RATE=$rate run sound$rate 60 "" \
        "$(key $A 1500)$(key $A 1560)$(key $A 1620)3000 audio\n3001 quit\n"
    line=$(grep "audio written" "$OUT/sound$rate/log.txt" | tail -1)
    max=$(echo "$line" | sed 's/.*after write max \([0-9]*\).*/\1/')
    cap=$(grep "sound open" "$OUT/sound$rate/log.txt" | head -1 | sed 's/.*, \([0-9]*\) frames.*/\1/')
    if [ -n "$max" ] && [ -n "$cap" ] && [ "$max" -le $((cap * 90 / 100)) ]; then
        pass "sound$rate: the sound buffer never fills ($max of $cap)"
    else
        fail sound$rate "the sound buffer filled: $line (capacity $cap)"
    fi
    no_underruns sound$rate
    sound_made sound$rate
done
run volume0 60 "volume=0" "$(key $A 1500)$(key $A 1560)1800 audio\n1801 quit\n"
check_log volume0 "changing samples 0" "volume=0 is silent"

echo "A sound buffer too short for the Pi 5's HDMI blocks"
BMATARIST_SOUND_MIN_MS=40 run minbuffer 60 "audio_buffer_ms=20" '300 audio\n301 quit\n'
check_log minbuffer "sound buffer 20 ms is too short on this Pi; using 40 ms" "raised to 40 ms"
no_underruns minbuffer

echo "Mouse"
# Moving the mouse moves the ST's pointer; the right button doesn't stop
# anything.
run mouse 60 "" '1500 shot before.ppm\n1510 mouse 40 30 0\n1511 mouse 40 30 0\n1512 mouse 40 30 0\n1530 shot after.ppm\n1540 mouse 0 0 2\n1542 mouse 0 0 0\n1560 shot right.ppm\n1561 quit\n'
differ mouse before after
desktop mouse right

echo "Menu (F12)"
# Open, Esc closes; the picture comes back as it was.
run menu 60 "" "1500 shot before.ppm\n$(key $F12 1510)1530 shot menu.ppm\n$(key $ESC 1540)1560 shot after.ppm\n1561 quit\n"
n=$(count menu menu 255 255 255)
if [ "$n" -gt 100000 ]; then
    pass "menu: F12 opens the menu"
else
    fail menu "no menu on the screen ($n white pixels)"
fi
same menu before after
run padmenu 60 "" '1500 pad 0 0\n1510 pad 0 0x0100\n1514 pad 0 0\n1530 shot menu.ppm\n1531 quit\n'
n=$(count padmenu menu 255 255 255)
if [ "$n" -gt 100000 ]; then
    pass "padmenu: a gamepad's Home opens the menu"
else
    fail padmenu "no menu on the screen ($n white pixels)"
fi

echo "Settings are saved"
# Menu, Video (eight down), Show Disk Activity (five down): off.
run settings 60 "" "$(key $F12 1500)$(downs 8 1510)$(key $ENTER 1550)$(downs 5 1560)$(key $ENTER 1590)$(key $F12 1600)1620 quit\n"
check_cfg settings bmatarist.cfg "^disk_activity=0" "Video > Show Disk Activity saved to bmatarist.cfg"

echo "Machine: switching to an STE"
# Menu, Machine (six down), Machine, two down to the STE. Hatari resets
# the ST and saves the choice in hatari.cfg.
run machine 60 "" "$(key $F12 1500)$(downs 6 1510)$(key $ENTER 1540)$(key $ENTER 1550)$(downs 2 1560)$(key $ENTER 1570)$(key $ESC 1580)$(key $ESC 1590)3200 shot ste.ppm\n3201 quit\n"
check_cfg machine hatari.cfg "^nModelType = 2" "the STE saved in hatari.cfg"
desktop machine ste

echo "Save and load a state"
# Menu, Save State (two down), slot 1; the pointer moves; menu (it opens on
# Save State again), Load State (one down), slot 1: the screen is as saved
# (once the "State saved" note has gone).
run states 60 "" "1500 shot saved.ppm\n$(key $F12 1510)$(downs 2 1520)$(key $ENTER 1535)$(key $ENTER 1545)1600 mouse 60 40 0\n1601 mouse 60 40 0\n1620 shot moved.ppm\n$(key $F12 1630)$(downs 1 1640)$(key $ENTER 1650)$(key $ENTER 1660)1900 shot loaded.ppm\n1901 quit\n"
check_log states "Memory state file saved: .*snapshots/state1\.sav" "saved to snapshots/state1.sav"
check_log states "Memory state file restored" "loaded"
differ states saved moved
same states saved loaded

echo "Save and load a state: a Mega STE, with TT-RAM set from a TT before"
# A machine without TT-RAM keeps the TT-RAM setting a TT had: Hatari would
# save the TT-RAM it doesn't have, and the state failed (a broken file).
mkdir -p "$OUT/ttstates"
cp "$OUT/boot/hatari.cfg" "$OUT/ttstates/hatari.cfg"
python3 - "$OUT/ttstates/hatari.cfg" <<'EOF'
import sys
cfg = sys.argv[1]
lines = open(cfg).read().split('\n')
set_to = {'nMemorySize': '14336', 'nTTRamSize': '262144', 'nModelType': '3'}
lines = [(l.split(' =')[0] + ' = ' + set_to[l.split(' =')[0]]) if l.split(' =')[0] in set_to else l
         for l in lines]
open(cfg, 'w').write('\n'.join(lines))
EOF
run ttstates 60 "" "1500 shot saved.ppm\n$(key $F12 1510)$(downs 2 1520)$(key $ENTER 1535)$(key $ENTER 1545)1600 mouse 60 40 0\n1601 mouse 60 40 0\n1620 shot moved.ppm\n$(key $F12 1630)$(downs 1 1640)$(key $ENTER 1650)$(key $ENTER 1660)1900 shot loaded.ppm\n1901 quit\n"
check_log ttstates "Memory state file saved: .*snapshots/state1\.sav" "saved"
check_log ttstates "Memory state file restored" "loaded"
differ ttstates saved moved
same ttstates saved loaded

echo "A broken state file: not loaded, the ST goes on"
mkdir -p "$OUT/badstate/snapshots"
cp "$OUT/boot/hatari.cfg" "$OUT/badstate/hatari.cfg"
head -c 100000 "$OUT/states/snapshots/state1.sav" > "$OUT/badstate/snapshots/state1.sav"
run badstate 60 "" "1500 shot a.ppm\n$(key $F12 1510)$(downs 3 1520)$(key $ENTER 1535)$(key $ENTER 1545)1600 shot msg.ppm\n$(key $ENTER 1610)$(key $ESC 1630)1700 shot b.ppm\n1701 quit\n"
check_log badstate "state1\.sav is broken, not loaded" "a broken state isn't loaded"
check_nolog badstate "Memory state file restored" "nothing restored"
desktop badstate b

echo "A state saved by a version with another layout isn't loaded"
# The state of the test above without the layout menu.c adds, as 0.2.0's.
mkdir -p "$OUT/oldstate/snapshots"
python3 - "$OUT/states/snapshots/state1.sav" "$OUT/oldstate/snapshots/state1.sav" <<'PY'
import gzip, sys
data = gzip.open(sys.argv[1]).read()
assert data[-12:-3] == b"\xef\xbe\xad\xdeBMAST", data[-12:]
gzip.open(sys.argv[2], "wb").write(data[:-8])
PY
run oldstate 60 "" "$(key $F12 1510)$(downs 3 1520)$(key $ENTER 1535)$(key $ENTER 1545)1600 shot msg.ppm\n$(key $ENTER 1610)$(key $ESC 1630)1700 shot b.ppm\n1701 quit\n"
check_log oldstate "state1\.sav is another version's, not loaded" "an older version's state isn't loaded"
check_nolog oldstate "Memory state file restored" "nothing restored"
desktop oldstate b

echo "USB sticks"
# Stick 1 is the folder usb/. The menu's file browser lists it as the folder
# USB: in the card's top folder while it is in (fswrap.c, as on the Pi), and
# /USB:/x is the stick's x. A floppy from the stick in A: and one from the
# card in B:, from hatari.cfg: pulling the stick out ejects the first only,
# and hatari.cfg keeps both for the next boot.
mkdir -p "$OUT/usbsticks/usb/games" "$OUT/usbsticks/disks"
python3 - "$OUT/usbsticks/usb/game.st" "$OUT/usbsticks/disks/card.st" <<'EOF'
import struct, sys
for path in sys.argv[1:]:
    bs = bytearray(512)
    bs[0:3] = b'\xeb\x34\x90'
    struct.pack_into('<HBHBHHBHHHI', bs, 11, 512, 2, 1, 2, 112, 1440, 0xf9, 3, 9, 2, 0)
    disk = bytearray(1440 * 512)
    disk[0:512] = bs
    open(path, 'wb').write(disk)
EOF
cp "$OUT/boot/hatari.cfg" "$OUT/usbsticks/hatari.cfg"
python3 - "$OUT/usbsticks/hatari.cfg" <<'EOF'
import sys
cfg = sys.argv[1]
set_to = {'szDiskAFileName': 'usb/game.st', 'szDiskBFileName': 'disks/card.st'}
lines = [(l.split(' =')[0] + ' = ' + set_to[l.split(' =')[0]]) if l.split(' =')[0] in set_to else l
         for l in open(cfg).read().split('\n')]
open(cfg, 'w').write('\n'.join(lines))
EOF
BMATARIST_USB=1 run usbsticks 60 "" '100 ls .\n101 stat ./USB:\n102 stat ./USB:/game.st\n103 ls ./USB:/\n104 stat ./USB2:\n300 usb 1 0\n360 ls .\n361 stat ./USB:\n400 quit\n'
check_log usbsticks "ls \\.:.* disks.* USB:$" "the card's top folder lists the stick as USB:"
check_log usbsticks "stat \\./USB:: dir" "USB: is a folder"
check_log usbsticks "stat \\./USB:/game\\.st: file" "and /USB:/game.st the stick's file"
check_log usbsticks "ls \\./USB:/:.* games" "USB: lists the stick's files"
check_log usbsticks "stat \\./USB2:: missing" "USB2:, with no second stick, isn't there"
check_log usbsticks "Inserted disk 'usb/game\\.st' to drive A:" "a floppy on the stick goes in A:"
check_log usbsticks "USB stick USB: removed: 1 ejected" "pulling the stick out ejects it, not the card's"
check_log usbsticks "Floppy A: has been removed" "drive A: is empty"
check_nolog usbsticks "Floppy B: has been removed" "drive B: keeps the card's floppy"
check_log usbsticks "frame 360: ls \\.: [^U]*$" "and USB: is gone from the listing"
check_log usbsticks "frame 361: stat \\./USB:: missing" "and from stat()"
check_cfg usbsticks hatari.cfg "^szDiskAFileName = usb/game\\.st" "hatari.cfg keeps the stick's floppy for the next boot"
# The web UI starts a floppy on the stick by its own path, "USB:/game.st".
mkdir -p "$OUT/usbstart"
cp -R "$OUT/usbsticks/usb" "$OUT/usbstart/"
# On the Pi it goes in as /USB:/game.st, which fswrap.c turns into the
# stick's file (Hatari's own calls go through it only on the Pi).
BMATARIST_USB=1 run usbstart 60 "" '1500 run USB:/game.st\n1501 stat /USB:/game.st\n1600 quit\n'
check_log usbstart "Web UI: starting /USB:/game\\.st" "the web UI starts a floppy on the stick as /USB:/game.st"
check_log usbstart "stat /USB:/game\\.st: file" "which is the stick's file"

echo "A folder as drive C:"
mkdir -p "$OUT/gemdos/hd/C"
echo "hello" > "$OUT/gemdos/hd/C/HELLO.TXT"
cp "$OUT/boot/hatari.cfg" "$OUT/gemdos/hatari.cfg"
python3 - "$OUT/gemdos/hatari.cfg" "$OUT/gemdos/hd/C" <<'EOF'
import sys
cfg, folder = sys.argv[1], sys.argv[2]
s = open(cfg).read()
s = s.replace('bUseHardDiskDirectory = FALSE', 'bUseHardDiskDirectory = TRUE')
lines = [('szHardDiskDirectory = ' + folder) if l.startswith('szHardDiskDirectory =') else l
         for l in s.split('\n')]
open(cfg, 'w').write('\n'.join(lines))
EOF
run gemdos 60 "" '1500 shot c.ppm\n1501 quit\n'
cp "$OUT/boot/a.ppm" "$OUT/gemdos/noc.ppm"
differ gemdos noc c
check_log gemdos "GEMDOS HDD emulation, C: <-> " "Hatari's GEMDOS drive C:"

echo "An ACSI hard disk of 400 MB, with Fast Boot"
# Its sectors are 8 KB for TOS. The floppy drive is empty, and with Fast Boot
# EmuTOS looks there right after the hard disk: Hatari's hard disk still said
# "finished" for the floppy, and EmuTOS crashed (fixed in Hatari's 893432a4).
mkdir -p "$OUT/acsi"
cp "$OUT/boot/hatari.cfg" "$OUT/acsi/hatari.cfg"
python3 - "$OUT/acsi/hatari.cfg" "$OUT/acsi/big.hd" <<'EOF'
import re, struct, sys
cfg, image = sys.argv[1], sys.argv[2]
sectors, bps = 400 * 2048, 8192
size = (sectors - 2) * 512 // bps
fat = ((size // 2 + 2) * 2 + bps - 1) // bps
root = bytearray(512)
struct.pack_into('>I', root, 0x1c2, sectors)
root[0x1c6:0x1ca] = b'\x01BGM'
struct.pack_into('>II', root, 0x1ca, 2, sectors - 2)
boot = bytearray(512)
boot[8:11] = b'\1\2\3'
struct.pack_into('<HBHBHHBH', boot, 11, bps, 2, 1, 2, 256, size, 0xf8, fat)
with open(image, 'wb') as f:
    f.truncate(sectors * 512)
    f.write(root)
    f.seek(1024)
    f.write(boot)
    for i in 0, 1:
        f.seek(1024 + bps * (1 + i * fat))
        f.write(b'\xf8\xff\xff\xff')
s = open(cfg).read()
s = re.sub(r'bFastBoot = \w+', 'bFastBoot = TRUE', s)
s = re.sub(r'szDisk([AB])FileName = .*', r'szDisk\1FileName =', s)
i = s.index('[ACSI]')
s = s[:i] + re.sub(r'bUseDevice0 = \w+\nsDeviceFile0 = .*',
                   lambda m: 'bUseDevice0 = TRUE\nsDeviceFile0 = ' + image, s[i:], count=1)
open(cfg, 'w').write(s)
EOF
run acsi 60 "" '1500 shot c.ppm\n1501 quit\n'
check_log acsi "Mounting ACSI HD image" "Hatari's ACSI drive"
check_nolog acsi "Bus Error writing" "EmuTOS doesn't crash"
cp "$OUT/boot/a.ppm" "$OUT/acsi/noc.ppm"
differ acsi noc c
rm -f "$OUT/acsi/big.hd"

echo "hatari.cfg is only written when something changed"
mkdir -p "$OUT/samecfg"
sed "s#/out/boot/#/out/samecfg/#g" "$OUT/boot/hatari.cfg" > "$OUT/samecfg/hatari.cfg"
run samecfg 60 "" '100 quit\n'
cp "$OUT/samecfg/hatari.cfg" "$OUT/samecfg/first.cfg"
touch -t 202001010000 "$OUT/samecfg/hatari.cfg"
run samecfg 60 "" '100 quit\n'
if cmp -s "$OUT/samecfg/hatari.cfg" "$OUT/samecfg/first.cfg" \
   && [ -n "$(find "$OUT/samecfg/hatari.cfg" ! -newer "$OUT/samecfg/first.cfg")" ]; then
    pass "samecfg: hatari.cfg left alone"
else
    fail "samecfg" "hatari.cfg was written again"
fi

echo "Web UI requests"
run reboot 60 "" '1500 webui reboot\n1560 quit\n'
check_log reboot "reboot requested" "reboots"
run coldstart 60 "" '1500 webui coldstart\n1560 quit\n'
check_log coldstart "Web UI: restart" "restarts the ST"
python3 -c "open('$OUT/blank.st','wb').write(bytes(737280))"
run start 60 "" "1500 run $OUT/blank.st\n1600 quit\n"
check_log start "Web UI: starting .*blank\.st" "starts a floppy image"
check_cfg start hatari.cfg "^szDiskAFileName = .*blank\.st" "it is in drive A:"

echo "Disks changed from the web UI, without a restart"
mkdir -p "$OUT/floppy"
cp "$OUT/boot/hatari.cfg" "$OUT/floppy/hatari.cfg"
for d in "My Game a" "My Game b" other
do
	cp "$OUT/blank.st" "$OUT/floppy/$d.st"
done
echo "not a disk" > "$OUT/floppy/broken.msa"
echo text > "$OUT/floppy/read.txt"
run floppy 60 "" "1500 floppies\n1500 floppy A My Game a.st\n1500 floppy B other.st\n1500 floppy-result\n1505 floppy-result\n1506 floppies\n1510 floppy A My Game b.st\n1515 floppy-result\n1516 floppies\n1520 floppy A broken.msa\n1525 floppy-result\n1526 floppies\n1530 floppy A read.txt\n1535 floppy-result\n1540 floppy B other.st\n1545 floppy-result\n1546 floppies\n1550 floppy A\n1555 floppy-result\n1556 floppies\n$(key $F12 1570)1590 floppy A other.st\n1610 floppy-result\n1611 floppies\n1615 floppy A My Game a.st\n1615 floppy-result timeout\n1620 floppies\n1630 quit\n"
check_log floppy "frame 1500 drive A: empty" "drive A: starts empty"
check_log floppy "floppy request: busy" "one change at a time"
check_log floppy "floppy result: pending" "the web UI waits for it"
check_log floppy "frame 1506 drive A: My Game a\.st" "a disk goes in drive A:"
check_log floppy "frame 1516 drive A: My Game b\.st" "another takes its place"
check_log floppy "frame 1506 drive B: \./My Game b\.st" "its second disk goes in drive B: by itself"
check_log floppy "frame 1516 drive B: empty" "which it is moved from"
check_log floppy "floppy result: unreadable" "a file that isn't a disk is refused"
check_log floppy "frame 1526 drive A: My Game b\.st" "and the disk before stays in"
check_log floppy "floppy result: not an image" "other types of file are refused"
check_log floppy "frame 1546 drive B: other\.st" "a disk goes in drive B:"
check_log floppy "frame 1556 drive A: empty" "drive A: is ejected"
check_log floppy "frame 1611 drive A: other\.st" "it closes the menu, and is done"
check_log floppy "floppy result: timed out" "the web UI can give up"
check_log floppy "frame 1620 drive A: other\.st" "and then nothing is changed"
check_nolog floppy "Web UI: (restart|starting)" "the ST isn't restarted"
check_cfg floppy hatari.cfg "^szDiskAFileName = .*other\.st" "the settings keep the disk"

echo "Screen captures (Shift+F12, and the web UI's)"
# capture FRAME: Shift+F12
capture() { printf '%d key 0xe1 1\\n' "$1"; key $F12 $(($1 + 2)); printf '%d key 0xe1 0\\n' $(($1 + 6)); }
mkdir -p "$OUT/capture/screencaptures"
echo other > "$OUT/capture/screencaptures/000007-other-game.png"
cp "$OUT/blank.st" "$OUT/capture/My Game (Disk 1).st"
cp "$OUT/boot/hatari.cfg" "$OUT/capture/hatari.cfg"
run capture 60 "" "1500 shot clean.ppm\n$(capture 1510)1530 shot saved.ppm\n1750 shot after.ppm\n$(capture 1760)1800 run My Game (Disk 1).st\n1810 webui capture\n1810 capture-result\n1810 webui capture\n1815 capture-result\n$(key $F12 1830)1850 shot menu.ppm\n1851 webui capture\n1856 capture-result\n1870 shot menu2.ppm\n$(key $ESC 1880)1900 quit\n"
check_log capture "Screen capture saved: .*/screencaptures/000008-atari-st\.png" "numbered after the highest there"
check_log capture "Screen capture saved: .*/screencaptures/000009-atari-st\.png" "the next one"
check_log capture "screen capture result: pending" "the web UI waits for the file"
check_log capture "screen capture request: busy" "one web UI request at a time"
check_log capture "screen capture result: 000010-my-game-disk-1\.png" "the web UI gets the name, with the disk's"
check_log capture "screen capture result: 000011-my-game-disk-1\.png" "one while the menu is open"
same capture menu menu2
differ capture clean saved
same capture clean after
if python3 - "$OUT/capture" <<'PY'
import struct, sys, zlib
root = sys.argv[1]
def png(path):
    d = open(path, 'rb').read()
    assert d[:8] == b'\x89PNG\r\n\x1a\n'
    at, chunks = 8, {}
    while at < len(d):
        n, kind = struct.unpack('>I4s', d[at:at + 8])
        body = d[at + 8:at + 8 + n]
        assert struct.unpack('>I', d[at + 8 + n:at + 12 + n])[0] == zlib.crc32(kind + body)
        chunks[kind] = body
        at += 12 + n
    assert kind == b'IEND'
    w, h, bits, mode = struct.unpack('>IIBB', chunks[b'IHDR'][:10])
    raw, size = zlib.decompress(chunks[b'IDAT']), {2: 3, 3: 1}[mode]
    assert bits == 8 and len(raw) == h * (w * size + 1)
    out = b''
    for y in range(h):
        line = raw[y * (w * size + 1):(y + 1) * (w * size + 1)]
        assert line[0] == 0
        out += line[1:]
    if mode == 3:
        pal = chunks[b'PLTE']
        out = b''.join(pal[i * 3:i * 3 + 3] for i in out)
    return w, h, out
_, size, _, frame = open(root + '/clean.ppm', 'rb').read().split(b'\n', 3)
for name in ('000008-atari-st', '000009-atari-st'):
    w, h, picture = png('%s/screencaptures/%s.png' % (root, name))
    assert size == b'%d %d' % (w, h), (size, w, h)
    # The display has 5, 6 and 5 bits of each colour.
    masks = (0xf8, 0xfc, 0xf8)
    assert all((a ^ b) & masks[i % 3] == 0 for i, (a, b) in enumerate(zip(picture, frame)))
assert open(root + '/screencaptures/000007-other-game.png').read() == 'other\n'
PY
then
    pass "capture: the PNGs are the ST's picture, without the message"
else
    fail "capture" "wrong PNGs (see out/capture/screencaptures)"
fi
mkdir -p "$OUT/capturefail"
touch "$OUT/capturefail/screencaptures"
run capturefail 60 "" '1500 webui capture\n1500 capture-result timeout\n1510 webui capture\n1520 capture-result\n1530 quit\n'
check_log capturefail "screen capture result: timed out" "the web UI can give up"
check_log capturefail "screen capture result: failed" "the web UI hears of a failure"
check_log capturefail "Screen capture: cannot open" "a failure is logged"

echo "The clock and Sync Time Now in the Network menu"
# Menu, Network (ten down), Sync Time Now (eight down).
BMATARIST_IP=192.0.2.1 run clock 60 "" "$(key $F12 1500)$(downs 10 1510)$(key $ENTER 1560)$(downs 8 1570)1610 shot unset.ppm\n$(key $ENTER 1620)1650 shot syncing.ppm\n1750 shot set.ppm\n$(key $ENTER 1760)1790 shot again.ppm\n1890 shot done.ppm\n1900 quit\n"
check_log clock "clock sync asked for" "Sync Time Now asks for the time"
differ clock unset syncing
differ clock syncing set
differ clock set again
same clock set done
check_nolog clock "reboot requested" "nothing else is chosen"
run clockoff 60 "" "$(key $F12 1500)$(downs 10 1510)$(key $ENTER 1560)$(downs 8 1570)$(key $ENTER 1610)1640 shot off.ppm\n1650 quit\n"
check_nolog clockoff "clock sync asked for" "not without a network"

echo "Wi-Fi settings changed in the menu keep the Wi-Fi key"
# Menu, Network (ten down), Wi-Fi Country (four down): GB. wifi NAME PSK
wifi() {
    mkdir -p "$OUT/$1"
    printf 'country=US\n\nnetwork={\n\tssid="Home"\n\tpsk=%s\n\tkey_mgmt=WPA-PSK\n}\n' "$2" > "$OUT/$1/wpa_supplicant.conf"
    run "$1" 60 "" "$(key $F12 1500)$(downs 10 1510)$(key $ENTER 1560)$(downs 4 1570)$(key $ENTER 1595)$(key 0x2a 1600)$(key 0x2a 1605)1610 type GB\n$(key $ENTER 1630)1660 quit\n"
    check_cfg "$1" wpa_supplicant.conf "^country=GB" "the country changed"
    if grep -qF "psk=$2" "$OUT/$1/wpa_supplicant.conf"; then
        pass "$1: $3"
    else
        fail "$1" "the key was spoiled (see out/$1/wpa_supplicant.conf)"
    fi
}
# As wpa_passphrase writes it, not in quotes.
wifi wifikey 0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef "a key of 64 hex digits kept"
wifi wifiquote '"pass"word1"' "a password with a quote in it kept"

echo "The power key (Pi 400: Fn+F10) shuts down"
run powerkey 60 "" "$(key $POWER 1500)1560 quit\n"
check_log powerkey "Shutting down" "the power key while the ST runs"
check_log powerkey "power off requested" "the power key powers off"

echo
if [ $FAILED -eq 0 ]; then
    echo "All tests passed."
else
    echo "$FAILED test(s) failed."
fi
exit $((FAILED > 0))
