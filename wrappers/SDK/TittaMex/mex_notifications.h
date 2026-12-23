#pragma once
#include <cstddef>
#include <type_traits>
#include <vector>
#include "Titta/Titta.h"
#include "Titta/utils.h"
#include "mex_type_conversions.h"

namespace mxTypes
{
    template<class T>
    mxArray* notificationsToMatlab(const std::vector<T>& events)
    {
        constexpr bool remote = !std::is_same_v<T, Titta::notification>;
        const char* names[] = { "systemTimeStamp", "notification", "explanation", "value",
            "remoteSystemTimeStamp", "localSystemTimeStamp" };
        auto* out = mxCreateStructMatrix(events.size(), 1, remote ? 6 : 4, names);
        for (size_t i = 0; i < events.size(); ++i)
        {
            const auto& item = events[i];
            const Titta::notification& event = [&]() -> const Titta::notification& {
                if constexpr (remote)
                    return item.notificationData;
                else
                    return item;
            }();
            mxSetFieldByNumber(out, i, 0, ToMatlab(event.system_time_stamp));
            mxSetFieldByNumber(out, i, 1, ToMatlab(TobiiResearchNotificationToString(event.notification_type)));
            mxSetFieldByNumber(out, i, 2, ToMatlab(TobiiResearchNotificationToExplanation(event.notification_type)));
            if (event.output_frequency)
                mxSetFieldByNumber(out, i, 3, ToMatlab(*event.output_frequency));
            else if (event.display_area)
                mxSetFieldByNumber(out, i, 3, ToMatlab(*event.display_area));
            else if (event.errors_or_warnings)
                mxSetFieldByNumber(out, i, 3, ToMatlab(*event.errors_or_warnings));
            if constexpr (remote)
            {
                mxSetFieldByNumber(out, i, 4, ToMatlab(item.remoteSystemTimeStamp));
                mxSetFieldByNumber(out, i, 5, ToMatlab(item.localSystemTimeStamp));
            }
        }
        return out;
    }
}
