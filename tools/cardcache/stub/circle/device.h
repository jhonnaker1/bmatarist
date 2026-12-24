#pragma once
#include <circle/types.h>
#define DEVICE_IOCTL_SYNC 1
class CDevice;
typedef void TDeviceRemovedHandler (CDevice *, void *);
/* A disk in memory; counts what reaches it. */
class CDevice
{
public:
	CDevice (unsigned nSectors);
	~CDevice (void);
	int Read (void *pBuffer, size_t nCount);
	int Write (const void *pBuffer, size_t nCount);
	u64 Seek (u64 ullOffset) { m_ullOffset = ullOffset; return ullOffset; }
	u64 GetSize (void) const { return m_ullSize; }
	int IOCtl (unsigned long, void *) { return 0; }
	boolean RemoveDevice (void) { Remove (); return TRUE; }
	void Remove (void) { if (m_pHandler) m_pHandler (this, m_pContext); }
	void RegisterRemovedHandler (TDeviceRemovedHandler *p, void *c) { m_pHandler = p; m_pContext = c; }

	u8 *m_pData;
	u64 m_ullSize, m_ullOffset = 0;
	unsigned m_nReads = 0, m_nWrites = 0;
	int m_nFailWriteAfter = -1;	/* writes this many bytes, then fails */
	TDeviceRemovedHandler *m_pHandler = 0;
	void *m_pContext = 0;
};
