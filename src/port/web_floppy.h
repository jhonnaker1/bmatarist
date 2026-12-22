/*
 * web_floppy.h - the web UI puts disks in the ST's floppy drives and takes
 * them out while it runs (platform.c), without the restart that "Start"
 * makes. BMA800XL's media requests are the model.
 *
 * This file is part of BMAtariST, a bare metal Atari ST emulator for the
 * Raspberry Pi. See LICENSE for licensing details.
 */

#ifndef BMATARIST_WEB_FLOPPY_H
#define BMATARIST_WEB_FLOPPY_H

#define BMATARIST_FLOPPY_DRIVES 2
#define BMATARIST_FLOPPY_PATH_MAX 620

#ifdef __cplusplus
extern "C" {
#endif

/* For the web UI, which runs on another core: the emulator does it between
   frames. PATH is the image to put in DRIVE (0 or 1), with its volume
   ("SD:/disks/x.st", "USB:/x.st"), or "" to eject; a disk in the other drive
   is moved. 0 if one is still being
   done. Only the caller whose request was accepted may collect its result;
   with TIMEOUT it gives up. */
enum bmatarist_floppy_result {
	BMATARIST_FLOPPY_PENDING, BMATARIST_FLOPPY_DONE,
	BMATARIST_FLOPPY_NOT_AN_IMAGE,  /* by its name */
	BMATARIST_FLOPPY_UNREADABLE,    /* what was in the drive stays in */
	BMATARIST_FLOPPY_TIMED_OUT
};
int bmatarist_request_floppy(int drive, const char *path);
enum bmatarist_floppy_result bmatarist_floppy_request_result(int timeout);

/* What is in DRIVE, as above ("" if it's empty). Returns whether the drive
   is connected. From any core. */
int bmatarist_floppy_status(int drive, char path[BMATARIST_FLOPPY_PATH_MAX]);

#ifdef __cplusplus
}
#endif

#endif
