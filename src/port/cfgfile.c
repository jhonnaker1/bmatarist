/*
 * cfgfile.c - Hatari's settings file (hatari.cfg), saved in one write.
 *
 * Hatari saves its settings a section at a time (Configuration_Save(),
 * configuration.c), and update_config() (cfgopts.c) rewrites the whole file
 * for each of the 26: some 450 small writes to the SD card, and the ST
 * stopped for a second or two after each change in the menu. Hatari's
 * cfgopts.c is compiled here instead of by itself, unmodified, with its
 * fopen() and fclose() replaced: while the settings are saved, the file is
 * in memory. Then it is written once, if anything in it changed.
 */

#include "main.h"
#include "configuration.h"
#include "file.h"

#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "bmatarist.h"

static bool in_memory;      /* bmatarist_save_settings() is running */
static bool failed;         /* out of memory: save it Hatari's way */
static char *text;          /* the file, NULL if there is none */
static size_t text_len;
static FILE *writer;        /* the file being rewritten */
static char *new_text;
static size_t new_len;

static FILE *settings_fopen(const char *path, const char *mode)
{
	if (!in_memory)
		return fopen(path, mode);
	if (mode[0] == 'r')
		return text_len > 0 ? fmemopen(text, text_len, "r") : NULL;
	new_text = NULL;
	new_len = 0;
	writer = open_memstream(&new_text, &new_len);
	if (writer == NULL)
		failed = true;
	return writer;
}

static int settings_fclose(FILE *f)
{
	bool bad;
	int result;
	if (f != writer || !in_memory)
		return fclose(f);
	bad = ferror(f) != 0;
	result = fclose(f);
	writer = NULL;
	if (bad || result != 0 || new_text == NULL) {
		free(new_text);
		failed = true;
		return result;
	}
	free(text);
	text = new_text;
	text_len = new_len;
	return 0;
}

#define fopen settings_fopen
#define fclose settings_fclose
#include "cfgopts.c"
#undef fopen
#undef fclose

/* The whole file, or NULL if there is none (or it is empty). */
static char *read_file(const char *path, size_t *len)
{
	char *data = NULL;
	long size;
	FILE *f = fopen(path, "rb");
	*len = 0;
	if (f == NULL)
		return NULL;
	if (fseek(f, 0, SEEK_END) == 0 && (size = ftell(f)) > 0
	    && fseek(f, 0, SEEK_SET) == 0 && (data = malloc(size)) != NULL) {
		if (fread(data, 1, size, f) == (size_t) size) {
			*len = size;
		} else {
			free(data);
			data = NULL;
			failed = true;
		}
	} else if (data == NULL && ftell(f) > 0) {
		failed = true;
	}
	fclose(f);
	return data;
}

static bool write_file(const char *path, const char *data, size_t len)
{
	bool ok;
	FILE *f = fopen(path, "wb");
	if (f == NULL)
		return false;
	/* All of it at once, not a buffer at a time. */
	setvbuf(f, NULL, _IOFBF, len + 1);
	ok = fwrite(data, 1, len, f) == len;
	return fclose(f) == 0 && ok;
}

void bmatarist_save_settings(void)
{
	size_t old_len;
	char *old;
	failed = false;
	old = read_file(sConfigFileName, &old_len);
	text = NULL;
	text_len = 0;
	if (old != NULL) {
		text = malloc(old_len);
		if (text != NULL) {
			memcpy(text, old, old_len);
			text_len = old_len;
		} else {
			failed = true;
		}
	}
	if (!failed) {
		in_memory = true;
		Configuration_Save();
		in_memory = false;
	}
	if (failed || text_len == 0) {
		Configuration_Save();
	} else if (old == NULL || text_len != old_len || memcmp(text, old, old_len) != 0) {
		if (!write_file(sConfigFileName, text, text_len))
			printf("BMAtariST: cannot save %s\n", sConfigFileName);
	}
	free(old);
	free(text);
	text = NULL;
	text_len = 0;
}
