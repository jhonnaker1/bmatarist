#!/bin/bash
#
# Tests circle_fatfs_sectorcache_patch.diff on the PC: Circle's
# addon/fatfs/diskio.cpp, patched, on a disk in memory.
#
#   tools/cardcache/run_tests.sh
#
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
CIRCLE="$ROOT/third_party/circle-stdlib/libs/circle"
rm -rf "$HERE/build"
mkdir -p "$HERE/build/addon/fatfs"
cd "$HERE/build"
# As Circle has them, whether or not make_all.sh has patched its copy.
for f in diskio.cpp diskio.h ff.h ffconf.h
do
    git -C "$CIRCLE" show "HEAD:addon/fatfs/$f" > "addon/fatfs/$f"
done
for p in "$ROOT"/src/patches/circle_fatfs_*.diff
do
    patch -s -p1 < "$p"
done
c++ -std=c++14 -O1 -g -Wall -fsanitize=address,undefined -I"$HERE/stub" -Iaddon/fatfs \
    -o cardcache_test "$HERE/test.cpp" addon/fatfs/diskio.cpp
./cardcache_test
