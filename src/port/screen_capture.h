/*
 * screen_capture.h - PNG captures of the ST's picture (screen_capture.c).
 *
 * The request functions for the web UI are from BMA800XL's
 * screen_capture_request.h.
 *
 * This file is part of BMAtariST, a bare metal Atari ST emulator for the
 * Raspberry Pi. See LICENSE for licensing details.
 */

#ifndef BMATARIST_SCREEN_CAPTURE_H
#define BMATARIST_SCREEN_CAPTURE_H

/* "000001-name.png", with the name of the disk in drive A:. */
#define BMATARIST_CAPTURE_NUMBER_WIDTH 6
#define BMATARIST_CAPTURE_NUMBER_MAX 999999U
#define BMATARIST_CAPTURE_LABEL_MAX 40
#define BMATARIST_CAPTURE_FILENAME_MAX \
	(BMATARIST_CAPTURE_NUMBER_WIDTH + 1 + BMATARIST_CAPTURE_LABEL_MAX + 4)

#ifdef __cplusplus
extern "C" {
#endif

/* The key (Shift+F12): a capture before the next frame. */
void bmatarist_capture_key(void);
/* Between frames, and while a menu waits: takes the captures asked for. */
void bmatarist_do_captures(void);

/* For the web UI, which runs on another core. Only the caller whose request
   was accepted (not 0) may collect its result; with TIMEOUT it gives up. */
enum bmatarist_capture_result {
	BMATARIST_CAPTURE_PENDING, BMATARIST_CAPTURE_SAVED,
	BMATARIST_CAPTURE_FAILED, BMATARIST_CAPTURE_TIMED_OUT
};
int bmatarist_request_screen_capture(void);
enum bmatarist_capture_result
bmatarist_screen_capture_result(char name[BMATARIST_CAPTURE_FILENAME_MAX], int timeout);

#ifdef __cplusplus
}
#endif

#endif
