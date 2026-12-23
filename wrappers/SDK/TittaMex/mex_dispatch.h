#pragma once
#include "Titta/stream_dispatch.h"
#include "mex_notifications.h"

namespace mxTypes
{
    template<class Source, bool TimeRange, class F>
    mxArray* readSamples(Titta::Stream stream, F read)
    {
        return titta_buffer::dispatch<Source, TimeRange>(stream, [&]<class T>() {
            if constexpr (std::is_same_v<T, typename Source::notification>)
                return notificationsToMatlab(read.template operator()<T>());
            else
                return ToMatlab(read.template operator()<T>());
        });
    }
}
