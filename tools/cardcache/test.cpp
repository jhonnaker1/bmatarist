/*
 * Tests the sector cache in FatFs's diskio.cpp
 * (src/patches/circle_fatfs_sectorcache_patch.diff): whatever is read has
 * to be what is on the disk, through every mix of reads and writes, sticks
 * changed for others and writes that fail.
 *
 * This file is part of BMAtariST, a bare metal Atari ST emulator for the
 * Raspberry Pi. See LICENSE for licensing details.
 */

#include "ff.h"
#include "diskio.h"
#include <circle/device.h>
#include <circle/devicenameservice.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <vector>

extern "C" void fatfs_disk_stats (unsigned long long Stats[9]);

#define SECTORS 20000	/* more than the cache holds, so slots are shared */

static CDevice *s_pCard, *s_pStick;
static unsigned s_nPassed, s_nFailed;

static void check (bool bOK, const char *pWhat)
{
	bOK ? s_nPassed++ : s_nFailed++;
	printf ("%s  %s\n", bOK ? "pass" : "FAIL", pWhat);
}

CDevice::CDevice (unsigned nSectors)
:	m_pData (new u8[(size_t) nSectors * 512]), m_ullSize ((u64) nSectors * 512)
{
	for (size_t i = 0; i < m_ullSize; i++)
	{
		m_pData[i] = rand () >> 7;
	}
}

CDevice::~CDevice (void) { delete [] m_pData; }

int CDevice::Read (void *pBuffer, size_t nCount)
{
	m_nReads++;
	if (((uintptr) pBuffer & 3) != 0 || m_ullOffset + nCount > m_ullSize) abort ();
	memcpy (pBuffer, m_pData + m_ullOffset, nCount);
	return nCount;
}

int CDevice::Write (const void *pBuffer, size_t nCount)
{
	m_nWrites++;
	if (((uintptr) pBuffer & 3) != 0 || m_ullOffset + nCount > m_ullSize) abort ();
	if (m_nFailWriteAfter >= 0)
	{
		memcpy (m_pData + m_ullOffset, pBuffer, m_nFailWriteAfter);
		return -1;
	}
	memcpy (m_pData + m_ullOffset, pBuffer, nCount);
	return nCount;
}

CDeviceNameService *CDeviceNameService::Get (void)
{
	static CDeviceNameService Service;
	return &Service;
}

CDevice *CDeviceNameService::GetDevice (const char *pName, boolean)
{
	return !strcmp (pName, "emmc1") ? s_pCard : !strcmp (pName, "umsd1") ? s_pStick : 0;
}

static bool same (BYTE pdrv, CDevice *pDevice, LBA_t sector, UINT count, unsigned nShift)
{
	std::vector<BYTE> Buffer (count * 512 + 8);
	return disk_read (pdrv, &Buffer[nShift], sector, count) == RES_OK
	       && !memcmp (&Buffer[nShift], pDevice->m_pData + (size_t) sector * 512, count * 512);
}

int main (void)
{
	const BYTE Card = 0, Stick = 2;
	s_pCard = new CDevice (SECTORS);
	s_pStick = new CDevice (SECTORS);
	check (disk_initialize (Card) == 0 && disk_initialize (Stick) == 0, "the card and a stick start");

	bool bOK = same (Card, s_pCard, 100, 1, 0);
	unsigned nReads = s_pCard->m_nReads;
	for (int i = 0; i < 50; i++) bOK &= same (Card, s_pCard, 100, 1, 0);
	check (bOK && s_pCard->m_nReads == nReads, "a sector read again doesn't reach the card");
	check (same (Stick, s_pStick, 100, 1, 0), "the same sector of the stick is the stick's");

	bOK = same (Card, s_pCard, 1000, 32, 0);
	nReads = s_pCard->m_nReads;
	bOK &= same (Card, s_pCard, 1000, 32, 1) && same (Card, s_pCard, 1010, 4, 0);
	check (bOK && s_pCard->m_nReads == nReads, "16 KB is kept, and pieces of it");
	bOK = same (Card, s_pCard, 1020, 32, 0);
	check (bOK && s_pCard->m_nReads == nReads + 1, "a read that is only partly here is one read");

	bOK = true;
	for (int i = 0; i < 200000 && bOK; i++)
	{
		BYTE pdrv = rand () % 4 ? Card : Stick;
		CDevice *pDevice = pdrv == Card ? s_pCard : s_pStick;
		UINT count = rand () % 3 ? 1 : 1 + rand () % (rand () % 8 ? 32 : 128);
		LBA_t sector = rand () % 2 ? rand () % 500 : rand () % (SECTORS - count);
		unsigned nShift = rand () % 5;
		if (rand () % 3)
		{
			bOK = same (pdrv, pDevice, sector, count, nShift);
		}
		else
		{
			std::vector<BYTE> Buffer (count * 512 + 8);
			for (BYTE &b : Buffer) b = rand () >> 7;
			bOK = disk_write (pdrv, &Buffer[nShift], sector, count) == RES_OK
			      && !memcmp (&Buffer[nShift], pDevice->m_pData + (size_t) sector * 512, count * 512);
		}
	}
	check (bOK, "200000 mixed reads and writes give what is on the disks");

	/* A stick pulled out and another put in. */
	CDevice *pOld = s_pStick;
	bOK = same (Stick, s_pStick, 7, 1, 0);
	pOld->Remove ();
	BYTE Sector[512];
	check (bOK && disk_read (Stick, Sector, 7, 1) == RES_NOTRDY, "a stick that is out isn't read from memory");
	nReads = s_pCard->m_nReads;
	bOK = same (Card, s_pCard, 100, 1, 0);
	s_pStick = new CDevice (SECTORS);
	disk_initialize (Stick);
	check (same (Stick, s_pStick, 7, 1, 0) && bOK, "another stick's sectors are its own");

	/* A write that fails half way. */
	bOK = same (Card, s_pCard, 300, 4, 0);
	std::vector<BYTE> Zero (4 * 512);
	s_pCard->m_nFailWriteAfter = 700;
	bOK &= disk_write (Card, Zero.data (), 300, 4) == RES_ERROR;
	s_pCard->m_nFailWriteAfter = -1;
	check (bOK && same (Card, s_pCard, 300, 4, 0), "after a failed write the card is read again");

	unsigned long long Before[9], After[9];
	fatfs_disk_stats (Before);
	same (Card, s_pCard, 4000, 64, 0);
	same (Card, s_pCard, 300, 1, 0);
	disk_write (Card, Zero.data (), 300, 1);
	disk_write (Card, Zero.data (), 300, 4);
	fatfs_disk_stats (After);
	check (After[0] - Before[0] == 2 && After[1] - Before[1] == 1 && After[2] - Before[2] == 64
	       && After[4] - Before[4] == 2 && After[5] - Before[5] == 1 && After[6] - Before[6] == 5,
	       "the log's counts");

	delete pOld;
	delete s_pStick;
	delete s_pCard;
	printf ("%u passed, %u failed\n", s_nPassed, s_nFailed);
	return s_nFailed != 0;
}
