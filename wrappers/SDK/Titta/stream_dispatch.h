#pragma once
#include "Titta.h"
#include <stdexcept>

namespace titta_buffer
{
    template <class Source, bool TimeRange, class F>
    auto dispatch(Titta::Stream stream, F operation)
    {
        switch (stream)
        {
        case Titta::Stream::Gaze:
        case Titta::Stream::EyeOpenness:
            return operation.template operator()<typename Source::gaze>();
        case Titta::Stream::ExtSignal:
            return operation.template operator()<typename Source::extSignal>();
        case Titta::Stream::TimeSync:
            return operation.template operator()<typename Source::timeSync>();
        case Titta::Stream::Positioning:
            if constexpr (TimeRange)
                throw std::invalid_argument("Time ranges are not supported for positioning");
            else
                return operation.template operator()<typename Source::positioning>();
        case Titta::Stream::EyeImage:
            return operation.template operator()<typename Source::eyeImage>();
        case Titta::Stream::Notification:
            return operation.template operator()<typename Source::notification>();
        default:
            break;
        }
        throw std::invalid_argument("Unsupported sample stream");
    }
}
