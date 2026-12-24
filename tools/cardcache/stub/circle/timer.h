#pragma once
#include <circle/types.h>
class CTimer
{
public:
	static u64 GetClockTicks64 (void) { static u64 n; return n += 3; }
};
