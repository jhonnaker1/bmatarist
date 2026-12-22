//
// network_time_sync.cpp
//
// BMC64 - A bare metal Commodore emulator for Raspberry Pi
// Copyright (C) 2026 aminch <https://github.com/aminch>
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.
//
// From BMC64's src/network_time_sync.cpp, with clock status and manual sync.
//
// Modified for BMApple2 and BMAtariST; the clock status and manual sync are
// from BMA800XL 2.0.
//

#include "network_time_sync.h"
#include "host.h"

#include <circle/logger.h>
#include <circle/net/dnsclient.h>
#include <circle/net/netsubsystem.h>
#include <circle/net/ntpclient.h>
#include <circle/sched/scheduler.h>
#include <circle/spinlock.h>
#include <circle/timer.h>

#include <reent.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>

bool ConfigureSystemTimeZone(int offset_minutes) {
  int absolute_offset = offset_minutes;
  if (absolute_offset < 0) {
    absolute_offset = -absolute_offset;
  }

  char timezone[16];
  snprintf(timezone, sizeof(timezone), "UTC%c%d:%02d",
           offset_minutes > 0 ? '-' : '+', absolute_offset / 60,
           absolute_offset % 60);
  if (_setenv_r(_REENT, "TZ", timezone, 1) != 0) {
    return false;
  }
  _tzset_r(_REENT);
  return CTimer::Get()->SetTimeZone(offset_minutes);
}

namespace {

CSpinLock clockLock(TASK_LEVEL);
host_clock_state state = HOST_CLOCK_OFF;
bool timeSet = false;
unsigned nextAttempt = 0;

class NetworkTimeSyncTask : public CTask {
public:
  explicit NetworkTimeSyncTask(CNetSubSystem *network) : mNetwork(network) {
    SetName("ntpwait");
  }

  void Run(void) override {
    for (;;) {
      bool online = mNetwork->IsRunning();
      clockLock.Acquire();
      if (!online) {
        state = HOST_CLOCK_WAITING;
        clockLock.Release();
        CScheduler::Get()->Sleep(1);
        continue;
      }
      if (state == HOST_CLOCK_IDLE &&
          (int)(nextAttempt - CTimer::Get()->GetUptime()) > 0) {
        clockLock.Release();
        CScheduler::Get()->Sleep(1);
        continue;
      }
      state = HOST_CLOCK_SYNCING;
      clockLock.Release();

      bool success = false;
      unsigned delay = Sync(success);
      clockLock.Acquire();
      timeSet = timeSet || success;
      nextAttempt = CTimer::Get()->GetUptime() + delay;
      state = HOST_CLOCK_IDLE;
      clockLock.Release();
    }
  }

private:
  unsigned Sync(bool &success) {
    CIPAddress server;
    CDNSClient dns(mNetwork);
    if (!dns.Resolve("pool.ntp.org", &server)) {
      CLogger::Get()->Write("ntp", LogWarning,
                            "Cannot resolve NTP server: pool.ntp.org");
      return 300;
    }

    CNTPClient client(mNetwork);
    unsigned timestamp = client.GetTime(server);
    if (timestamp == 0) {
      CLogger::Get()->Write("ntp", LogWarning,
                            "Cannot get time from NTP server: pool.ntp.org");
      return 300;
    }

    success = CTimer::Get()->SetTime(timestamp, FALSE);
    if (success) {
      CLogger::Get()->Write("ntp", LogNotice,
                            "System time set from NTP: %u UTC", timestamp);
    } else {
      CLogger::Get()->Write("ntp", LogWarning,
                            "Cannot set system time from NTP");
    }
    return 900;
  }

  CNetSubSystem *mNetwork;
};

}  // namespace

void StartNetworkTimeSync(CNetSubSystem *network) {
  clockLock.Acquire();
  state = HOST_CLOCK_WAITING;
  clockLock.Release();
  new NetworkTimeSyncTask(network);
}

host_clock_state host_clock_status(int *minute, unsigned *retry) {
  clockLock.Acquire();
  host_clock_state status = state;
  int remaining = (int)(nextAttempt - CTimer::Get()->GetUptime());
  *retry = status == HOST_CLOCK_IDLE && remaining > 0 ? remaining : 0;
  *minute = timeSet ? (int)(CTimer::Get()->GetLocalTime() / 60 % 1440) : -1;
  clockLock.Release();
  return status;
}

void host_clock_sync(void) {
  clockLock.Acquire();
  if (state == HOST_CLOCK_IDLE) {
    state = HOST_CLOCK_SYNCING;
  }
  clockLock.Release();
}