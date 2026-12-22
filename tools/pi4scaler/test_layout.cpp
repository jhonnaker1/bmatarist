//
// test_layout.cpp
//
// Tests where the ST's picture goes on the display and the size the CRT
// shader draws at (src/av/layout.h) on the PC: on 16:9, 16:10, 5:4 and 4:3
// displays the picture fits, is centred and keeps its shape.
//
//   tools/pi4scaler/run_tests.sh
//
// This file is part of BMAtariST, a bare metal Atari ST emulator for the
// Raspberry Pi. See LICENSE for licensing details.
//

#include "../../src/av/layout.h"

#include <math.h>
#include <stdio.h>

static int g_failed = 0;

static void Expect(const char *name, unsigned dest_w, unsigned dest_h, unsigned view_h,
                   unsigned max_h, unsigned w, unsigned h, bool sharp) {
  unsigned got_w, got_h;
  bool got_sharp;
  CrtDrawSize(dest_w, dest_h, view_h, max_h, &got_w, &got_h, &got_sharp);
  bool ok = got_w == w && got_h == h && got_sharp == sharp;
  printf("%s  %s: drawn at %ux%u, enlarged %s\n", ok ? "PASS" : "FAIL", name, got_w, got_h,
         got_sharp ? "sharply" : "smoothly");
  if (!ok) {
    printf("      wanted %ux%u, %s\n", w, h, sharp ? "sharply" : "smoothly");
    g_failed++;
  }
}

// The picture must be W x H at X, Y, with REPEAT lines to one of the view.
static void ExpectAt(const char *name, unsigned display_w, unsigned display_h,
                     unsigned view_w, unsigned view_h, double aspect, double scale, bool sharp,
                     unsigned x, unsigned y, unsigned w, unsigned h, unsigned repeat) {
  PictureLayout l = LayOutPicture(display_w, display_h, view_w, view_h, aspect, scale, sharp);
  bool ok = l.x == x && l.y == y && l.w == w && l.h == h && l.repeat == repeat;
  printf("%s  %s: %ux%u at %u,%u x%u\n", ok ? "PASS" : "FAIL", name, l.w, l.h, l.x, l.y,
         l.repeat);
  if (!ok) {
    printf("      wanted %ux%u at %u,%u x%u\n", w, h, x, y, repeat);
    g_failed++;
  }
}

// Every picture of the ST's, TT's and Falcon's on every display: on it,
// centred, and its shape kept to within a pixel's rounding.
static void EveryDisplay(void) {
  static const unsigned displays[][2] = {{1280, 720},  {1920, 1080}, {1920, 1200},
                                         {1280, 1024}, {1024, 768},  {3840, 2160},
                                         {1680, 1050}, {1366, 768},  {720, 576}};
  static const struct { unsigned w, h; double aspect; } views[] = {
      {832, 552, 4.0 / 3}, {640, 400, 1.6}, {640, 480, 4.0 / 3}, {832, 588, 832.0 / 588}};
  static const double scales[] = {1.0, 0.95, 0.9, 0.8, 0.5};
  int bad = 0;
  for (auto &d : displays) {
    for (auto &v : views) {
      for (double scale : scales) {
        for (int sharp = 0; sharp < 2; sharp++) {
          PictureLayout l = LayOutPicture(d[0], d[1], v.w, v.h, v.aspect, scale, sharp != 0);
          bool ok = l.x + l.w <= d[0] && l.y + l.h <= d[1] && l.x == (d[0] - l.w) / 2 &&
                    l.y == (d[1] - l.h) / 2 &&
                    fabs((double)l.w / l.h - v.aspect) <= (v.aspect + 1.0) / l.h + 1e-9;
          if (!ok) {
            printf("FAIL  %ux%u on %ux%u, %s, scale %.2f: %ux%u at %u,%u\n", v.w, v.h, d[0],
                   d[1], sharp ? "sharp" : "filtered", scale, l.w, l.h, l.x, l.y);
            bad++;
          }
        }
      }
    }
  }
  g_failed += bad;
  if (bad == 0) {
    printf("PASS  every picture on every display: on it, centred, its shape kept\n");
  }
}

int main(void) {
  // 832x552: the ST's colour picture with its borders, shown at 4:3.
  // 640x400: the monochrome monitor's.
  const double tv = 4.0 / 3, mono = 1.6;
  ExpectAt("colour on 1280x1024, filtered", 1280, 1024, 832, 552, tv, 1.0, false,
           0, 32, 1280, 960, 1);
  ExpectAt("mono on 1280x1024, filtered", 1280, 1024, 640, 400, mono, 1.0, false,
           0, 112, 1280, 800, 1);
  ExpectAt("mono on 1280x1024, sharp", 1280, 1024, 640, 400, mono, 1.0, true,
           0, 112, 1280, 800, 2);
  ExpectAt("mono on 1024x768, filtered", 1024, 768, 640, 400, mono, 1.0, false,
           0, 64, 1024, 640, 1);
  // Wide displays: as before, the height filled.
  ExpectAt("colour on 1920x1080, filtered", 1920, 1080, 832, 552, tv, 1.0, false,
           240, 0, 1440, 1080, 1);
  ExpectAt("colour on 1280x720, sharp", 1280, 720, 832, 552, tv, 1.0, true,
           272, 84, 736, 552, 1);
  ExpectAt("colour on 1920x1080 at 90%", 1920, 1080, 832, 552, tv, 0.9, false,
           312, 54, 1296, 972, 1);
  ExpectAt("no picture", 1280, 720, 0, 0, 1.0, 1.0, true, 0, 0, 1, 1, 1);
  EveryDisplay();

  // The ST's colour picture with its borders is 552 lines (276 doubled),
  // the monochrome one 400.
  Expect("552 lines on 1080", 1440, 1080, 552, 1080, 1440, 1080, true);
  Expect("552 lines on 1200", 1600, 1200, 552, 1080, 1440, 1080, false);
  Expect("552 lines on 1440", 1920, 1440, 552, 1080, 960, 720, true);
  Expect("552 lines on 2160", 2880, 2160, 552, 1080, 1440, 1080, true);
  Expect("400 lines on 1200", 1920, 1200, 400, 1080, 960, 600, true);
  // Curved and smooth, drawn by the ARM: 720 lines at most.
  Expect("552 lines on 720, ARM curved", 960, 720, 552, 720, 960, 720, true);
  Expect("552 lines on 1080, ARM curved", 1440, 1080, 552, 720, 960, 720, false);
  Expect("400 lines on 1080, ARM curved", 1440, 1080, 400, 720, 720, 540, true);

  // Any size: never more than the limit, never larger than shown, and
  // when it is made smaller, with 1.2 lines drawn to one of the view.
  bool sane = true;
  for (unsigned dest = 200; dest <= 2160; dest++) {
    for (unsigned view = 200; view <= 600; view += 8) {
      for (unsigned max = 720; max <= 1080; max += 360) {
        unsigned w, h;
        bool sharp;
        CrtDrawSize(dest * 4 / 3, dest, view, max, &w, &h, &sharp);
        if (h > max || h > dest || w > dest * 4 / 3 || w == 0 ||
            (dest > max && h * 5 < view * 6 && h != max)) {
          sane = false;
        }
      }
    }
  }
  printf("%s  every height from 200 to 2160 lines\n", sane ? "PASS" : "FAIL");
  if (!sane) {
    g_failed++;
  }
  printf("\n%s\n", g_failed ? "Layout tests FAILED." : "All layout tests passed.");
  return g_failed ? 1 : 0;
}
