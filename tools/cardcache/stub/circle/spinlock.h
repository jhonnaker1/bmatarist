#pragma once
#include <assert.h>
class CSpinLock
{
public:
	void Acquire (void) { assert (!m_bHeld); m_bHeld = true; }
	void Release (void) { assert (m_bHeld); m_bHeld = false; }
private:
	bool m_bHeld = false;
};
