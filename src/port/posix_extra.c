/*
 * posix_extra.c - POSIX functions Hatari uses that circle-newlib lacks.
 *
 * scandir(), alphasort(): Hatari's GEMDOS drive (a folder on the SD card
 * as the ST's hard disk, gemdos.c) lists folders with them. Hatari's own
 * versions (scandir.c) need dirent's d_reclen, which newlib's doesn't have.
 *
 * utime(): the GEMDOS drive sets a file's date when the ST does (Fdatime).
 * newlib has no utime(); it is made of circle-newlib's utimes()
 * (src/patches/newlib_file_times_patch.diff).
 *
 * access(): the GEMDOS drive checks files can be read and written.
 * Everything on the SD card can be (from BMCoco).
 *
 * chmod(): the GEMDOS drive makes a file read only when the ST asks
 * (Fattrib). newlib declares it but Circle doesn't have it; it fails, and
 * Hatari tells the ST so.
 *
 * Only the Pi needs these: the PC test harness (tools/hostsim) has its C
 * library's. On a Mac, the harness needs Paths_GetMacScreenShotDir()
 * instead, which Hatari's Mac front end has (gui-osx/paths.m).
 *
 * This file is part of BMAtariST, a bare metal Atari ST emulator for the
 * Raspberry Pi. See LICENSE for licensing details.
 */

#ifndef BMATARIST_HOST_LIBC

#include <dirent.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <unistd.h>
#include <utime.h>

#include "bmatarist.h"

/* circle-newlib's MAX_OPEN_FILES */
#define OPEN_FILES 20

int alphasort(const struct dirent **a, const struct dirent **b)
{
	return strcmp((*a)->d_name, (*b)->d_name);
}

int scandir(const char *dirname, struct dirent ***namelist,
            int (*filter)(const struct dirent *),
            int (*compare)(const struct dirent **, const struct dirent **))
{
	DIR *dir;
	struct dirent *entry, **list = NULL;
	size_t count = 0, allocated = 0;

	*namelist = NULL;
	dir = opendir(dirname);
	if (dir == NULL)
		return -1;
	while ((entry = readdir(dir)) != NULL) {
		struct dirent *copy;
		if (filter != NULL && !filter(entry))
			continue;
		if (count == allocated) {
			size_t n = allocated ? allocated * 2 : 32;
			struct dirent **bigger = realloc(list, n * sizeof(*list));
			if (bigger == NULL)
				goto fail;
			list = bigger;
			allocated = n;
		}
		copy = malloc(sizeof(*copy));
		if (copy == NULL)
			goto fail;
		memcpy(copy, entry, sizeof(*copy));
		list[count++] = copy;
	}
	closedir(dir);
	if (compare != NULL && count > 1)
		qsort(list, count, sizeof(*list),
		      (int (*)(const void *, const void *)) compare);
	*namelist = list;
	return (int) count;

fail:
	closedir(dir);
	while (count > 0)
		free(list[--count]);
	free(list);
	errno = ENOMEM;
	return -1;
}

int utime(const char *path, const struct utimbuf *times)
{
	struct timeval tv[2];
	char buf[1024];
	int fd;

	if (path == NULL) {
		errno = EFAULT;
		return -1;
	}
	if (bmatarist_usb_path(path, buf, sizeof(buf)) >= 0)
		path = buf;
	/* Hatari sets the date of a file it still has open. FatFs dates a file
	   that was written to when it is closed, which would undo it, unless
	   it is synced first. */
	for (fd = 3; fd < 3 + OPEN_FILES; fd++)
		fsync(fd);
	if (times != NULL) {
		tv[0].tv_sec = times->actime;
		tv[1].tv_sec = times->modtime;
		tv[0].tv_usec = tv[1].tv_usec = 0;
	}
	return utimes(path, times != NULL ? tv : NULL);
}

int access(const char *path, int mode)
{
	struct stat st;
	(void) mode;
	return stat(path, &st);
}

int chmod(const char *path, mode_t mode)
{
	(void) path;
	(void) mode;
	errno = ENOSYS;
	return -1;
}

#elif defined(__APPLE__)

/* Screenshots go to the folder Hatari runs in (paths.c, when this is NULL). */
char *Paths_GetMacScreenShotDir(void);
char *Paths_GetMacScreenShotDir(void)
{
	return NULL;
}

#endif /* BMATARIST_HOST_LIBC */
