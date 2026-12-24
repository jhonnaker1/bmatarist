#pragma once
#include <circle/device.h>
class CDeviceNameService
{
public:
	static CDeviceNameService *Get (void);
	CDevice *GetDevice (const char *pName, boolean bBlockDevice);
};
