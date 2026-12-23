#pragma once
#include "Titta.h"
#include <cstddef>
#include <cstdint>
#include <limits>

namespace titta_buffer::defaults
{
    inline constexpr size_t                extSignalBufSize          = 2<<9;
    inline constexpr size_t                timeSyncBufSize           = 2<<9;
    inline constexpr size_t                positioningBufSize        = 2<<11;
    inline constexpr int64_t               clearTimeRangeStart       = 0;
    inline constexpr int64_t               clearTimeRangeEnd         = std::numeric_limits<int64_t>::max();
    inline constexpr bool                  stopBufferEmpties         = false;
    inline constexpr Titta::BufferSide     consumeSide               = Titta::BufferSide::Start;
    inline constexpr size_t                consumeNSamp              = std::numeric_limits<size_t>::max(); // consume all
    inline constexpr int64_t               consumeTimeRangeStart     = 0;
    inline constexpr int64_t               consumeTimeRangeEnd       = std::numeric_limits<int64_t>::max();
    inline constexpr Titta::BufferSide     peekSide                  = Titta::BufferSide::End;
    inline constexpr size_t                peekNSamp                 = 1;
    inline constexpr int64_t               peekTimeRangeStart        = 0;
    inline constexpr int64_t               peekTimeRangeEnd          = std::numeric_limits<int64_t>::max();
}
