#pragma once
#include "binary.h"
#include "Titta/Titta.h"
#include <algorithm>
#include <array>
#include <bit>
#include <cstdint>
#include <cstring>
#include <iterator>
#include <stdexcept>

namespace TittaLSL::notifications
{
    constexpr uint8_t version = 1;
    constexpr uint32_t headerSize = 12;
    constexpr uint32_t areaSize = 14 * sizeof(float);
    constexpr uint32_t textLimit = sizeof(TobiiResearchNotificationString);
    using Buffer = std::array<uint8_t, headerSize + textLimit>;

    // Wire IDs are independent of the SDK enum order. Keep existing indices stable.
    constexpr TobiiResearchNotificationType types[] = {
        TOBII_RESEARCH_NOTIFICATION_UNKNOWN,
        TOBII_RESEARCH_NOTIFICATION_CONNECTION_LOST,
        TOBII_RESEARCH_NOTIFICATION_CONNECTION_RESTORED,
        TOBII_RESEARCH_NOTIFICATION_CALIBRATION_MODE_ENTERED,
        TOBII_RESEARCH_NOTIFICATION_CALIBRATION_MODE_LEFT,
        TOBII_RESEARCH_NOTIFICATION_CALIBRATION_CHANGED,
        TOBII_RESEARCH_NOTIFICATION_DISPLAY_AREA_CHANGED,
        TOBII_RESEARCH_NOTIFICATION_GAZE_OUTPUT_FREQUENCY_CHANGED,
        TOBII_RESEARCH_NOTIFICATION_EYE_TRACKING_MODE_CHANGED,
        TOBII_RESEARCH_NOTIFICATION_DEVICE_FAULTS,
        TOBII_RESEARCH_NOTIFICATION_DEVICE_WARNINGS,
#if TOBII_SDK_MAJOR_VERSION == 1
        TOBII_RESEARCH_NOTIFICATION_TRACK_BOX_CHANGED,
        TOBII_RESEARCH_NOTIFICATION_UNKNOWN
#else
        TOBII_RESEARCH_NOTIFICATION_UNKNOWN,
        TOBII_RESEARCH_NOTIFICATION_STREAM_BUFFER_OVERFLOW
#endif
    };

    template<class Area, class F>
    void areaFields(Area& area, F visit)
    {
        visit(area.height);
        visit(area.width);
        for (auto* point : {&area.bottom_left, &area.bottom_right, &area.top_left, &area.top_right})
        {
            visit(point->x);
            visit(point->y);
            visit(point->z);
        }
    }

    inline uint32_t encode(const TobiiResearchNotification& event, Buffer& buffer)
    {
        const auto type = std::find(std::begin(types), std::end(types), event.notification_type);
        buffer[0] = version;
        buffer[1] = 0; // flags
        buffer[2] = type == std::end(types) ? 0 : static_cast<uint8_t>(type - types);
        buffer[3] = 0;
        binary::put<int64_t>(buffer.data() + 4, event.system_time_stamp);
        auto* payload = buffer.data() + headerSize;
        auto write = [&](float value) {
            binary::put(payload, std::bit_cast<uint32_t>(value));
            payload += sizeof(float);
        };
        switch (event.notification_type)
        {
        case TOBII_RESEARCH_NOTIFICATION_DISPLAY_AREA_CHANGED:
            areaFields(event.value.display_area, write);
            return headerSize + areaSize;
        case TOBII_RESEARCH_NOTIFICATION_GAZE_OUTPUT_FREQUENCY_CHANGED:
            write(event.value.output_frequency);
            return headerSize + sizeof(float);
        case TOBII_RESEARCH_NOTIFICATION_DEVICE_FAULTS:
        case TOBII_RESEARCH_NOTIFICATION_DEVICE_WARNINGS:
        {
            const auto& text = event.value.text;
            const auto length = std::find(text, text + textLimit, '\0') - text;
            std::memcpy(payload, text, length);
            return headerSize + static_cast<uint32_t>(length);
        }
        default:
            return headerSize;
        }
    }

    inline Titta::notification decode(const uint8_t* data, uint32_t size)
    {
        if (!data || !size || data[0] != version)
            throw std::runtime_error("Missing or unsupported notification version");
        if (size < headerSize || data[1] || data[2] >= std::size(types) || data[3])
            throw std::runtime_error("Invalid notification header");
        Titta::notification event;
        event.notification_type = types[data[2]];
        event.system_time_stamp = binary::get<int64_t>(data + 4);
        const auto bytes = size - headerSize;
        auto* payload = data + headerSize;
        auto read = [&](float& value) {
            value = std::bit_cast<float>(binary::get<uint32_t>(payload));
            payload += sizeof(float);
        };
        switch (event.notification_type)
        {
        case TOBII_RESEARCH_NOTIFICATION_DISPLAY_AREA_CHANGED:
            if (bytes != areaSize)
                throw std::runtime_error("Invalid display area payload");
            areaFields(event.display_area.emplace(), read);
            break;
        case TOBII_RESEARCH_NOTIFICATION_GAZE_OUTPUT_FREQUENCY_CHANGED:
            if (bytes != sizeof(float))
                throw std::runtime_error("Invalid frequency payload");
            read(event.output_frequency.emplace());
            break;
        case TOBII_RESEARCH_NOTIFICATION_DEVICE_FAULTS:
        case TOBII_RESEARCH_NOTIFICATION_DEVICE_WARNINGS:
            if (bytes > textLimit || std::memchr(payload, 0, bytes))
                throw std::runtime_error("Invalid notification text");
            event.errors_or_warnings.emplace(reinterpret_cast<const char*>(payload), bytes);
            break;
        default:
            if (bytes)
                throw std::runtime_error("Unexpected notification payload");
        }
        return event;
    }
}
