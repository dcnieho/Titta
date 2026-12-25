#pragma once
#include "Titta/Titta.h"
#include "lsl_cpp.h"
#include <cmath>
#include <cstdint>
#include <limits>

// The timestamps of LSL samples have to be on LSL's clock. On Windows and Linux
// that is the clock of the Tobii SDK too. On macOS, LSL uses CLOCK_MONOTONIC_RAW
// and the Tobii SDK CLOCK_MONOTONIC. These have different zero points, and drift
// as only the latter follows adjustments of the system time.
namespace TittaLSL::clock
{
#ifdef __APPLE__
    inline constexpr bool isShared = false;
#else
    inline constexpr bool isShared = true;
#endif

    // Current LSL time minus Tobii time in microseconds. Reads the LSL clock in
    // between two readings of the Tobii clock, and uses the tightest of three
    // attempts in case the thread is interrupted.
    template <class TobiiClock, class LSLClock>
    int64_t measureOffset(TobiiClock&& tobiiUs, LSLClock&& lslSeconds)
    {
        int64_t offset = 0;
        auto width = std::numeric_limits<int64_t>::max();
        for (int i = 0; i < 3; ++i)
        {
            const int64_t before = tobiiUs();
            const double  lsl    = lslSeconds();
            const int64_t after  = tobiiUs();
            if (after - before < width)
            {
                width  = after - before;
                offset = std::llround(lsl * 1'000'000.) - (before + width / 2);
            }
        }
        return offset;
    }

    // Zero if the clocks are the same. Because of drift, get it anew for each sample
    inline int64_t offset()
    {
        if constexpr (isShared)
            return 0;
        else
            return measureOffset(Titta::getSystemTimestamp, lsl::local_clock);
    }

    // Tobii system time in microseconds to LSL time in microseconds
    inline int64_t fromTobii(const int64_t time_)
    {
        return time_ + offset();
    }
}
