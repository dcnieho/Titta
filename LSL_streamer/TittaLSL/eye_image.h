#pragma once
#include "Titta/Titta.h"
#include <bit>
#include <cstring>
#include <limits>
#include <type_traits>
#include <vector>

namespace TittaLSL::image
{
    constexpr uint8_t version = 1;
    constexpr uint8_t gifFlag = 1;
    constexpr uint32_t headerSize = 32;

    // Fixed offsets, little endian, independent of SDK struct packing.
    template<class T>
    void put(uint8_t* dst, T value)
    {
        auto bits = static_cast<std::make_unsigned_t<T>>(value);
        for (size_t i = 0; i < sizeof(T); ++i)
            dst[i] = static_cast<uint8_t>(bits >> (8 * i));
    }

    template<class T>
    T get(const uint8_t* src)
    {
        std::make_unsigned_t<T> bits = 0;
        for (size_t i = 0; i < sizeof(T); ++i)
            bits |= static_cast<decltype(bits)>(src[i]) << (8 * i);
        return std::bit_cast<T>(bits);
    }

    template<class T>
    T checked(int value)
    {
        if (value < 0 || value > (std::numeric_limits<T>::max)())
            throw std::runtime_error("Eye image metadata outside wire format range");
        return static_cast<T>(value);
    }

    inline void validate(const uint8_t* header, size_t bytes)
    {
        if (!bytes || (header[1] & ~gifFlag) || header[7] ||
            header[2] > TOBII_RESEARCH_EYE_IMAGE_TYPE_UNKNOWN)
            throw std::runtime_error("Invalid eye image header or empty payload");

        const auto width = get<uint16_t>(header + 24);
        const auto height = get<uint16_t>(header + 26);
        if (header[1] & gifFlag)
        {
            if (width || height || header[5] || header[6])
                throw std::runtime_error("Unexpected raw pixel metadata in GIF header");
        }
        else if (!header[5] || header[5] + header[6] != 8 || size_t(width) * height != bytes)
            throw std::runtime_error("Invalid raw eye image size or pixel format");
    }

    template<class Frame>
    uint32_t encode(const Frame& frame, std::vector<uint8_t>& buffer)
    {
        constexpr bool isGif = std::is_same_v<Frame, TobiiResearchEyeImageGif>;
        const void* pixels;
        size_t bytes;
        uint8_t header[headerSize]{};
        header[0] = version;
        header[1] = isGif ? gifFlag : 0;
        header[2] = checked<uint8_t>(frame.type);
        header[3] = checked<uint8_t>(frame.camera_id);
        header[4] = checked<uint8_t>(frame.region_id);
        put<int64_t>(header + 8, frame.device_time_stamp);
        put<int64_t>(header + 16, frame.system_time_stamp);
        put(header + 28, checked<uint16_t>(frame.top));
        put(header + 30, checked<uint16_t>(frame.left));
        if constexpr (isGif)
        {
            pixels = frame.image_data;
            bytes = frame.image_size;
        }
        else
        {
            pixels = frame.data;
            bytes = frame.data_size;
            header[5] = checked<uint8_t>(frame.bits_per_pixel);
            header[6] = checked<uint8_t>(frame.padding_per_pixel);
            put(header + 24, checked<uint16_t>(frame.width));
            put(header + 26, checked<uint16_t>(frame.height));
        }
        if (!pixels || bytes > UINT32_MAX - headerSize)
            throw std::runtime_error("Missing or oversized eye image payload");
        validate(header, bytes);
        const auto size = static_cast<uint32_t>(headerSize + bytes);
        if (buffer.size() < size)
            buffer.resize(size);
        std::memcpy(buffer.data(), header, headerSize);
        std::memcpy(buffer.data() + headerSize, pixels, bytes);
        return size;
    }

    inline Titta::eyeImage decode(const uint8_t* data, uint32_t size)
    {
        if (!data || !size || data[0] != version)
            throw std::runtime_error("Missing or unsupported eye image version");
        if (size < headerSize)
            throw std::runtime_error("Truncated eye image header");
        validate(data, size - headerSize);

        Titta::eyeImage frame;
        frame.is_gif = (data[1] & gifFlag) != 0;
        frame.type = static_cast<TobiiResearchEyeImageType>(data[2]);
        frame.camera_id = data[3];
        frame.region_id = data[4];
        frame.bits_per_pixel = data[5];
        frame.padding_per_pixel = data[6];
        frame.device_time_stamp = get<int64_t>(data + 8);
        frame.system_time_stamp = get<int64_t>(data + 16);
        frame.width = get<uint16_t>(data + 24);
        frame.height = get<uint16_t>(data + 26);
        frame.region_top = get<uint16_t>(data + 28);
        frame.region_left = get<uint16_t>(data + 30);
        frame.setData(data + headerSize, size - headerSize);
        return frame;
    }
}
