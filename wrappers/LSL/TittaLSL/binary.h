#pragma once
#include "lsl_cpp.h"
#include <bit>
#include <cstddef>
#include <cstdint>
#include <memory>
#include <type_traits>

namespace TittaLSL::binary
{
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

    inline void push(lsl::stream_outlet& outlet, const uint8_t* bytes, uint32_t size, int64_t timestamp)
    {
        const auto* data = reinterpret_cast<const char*>(bytes);
        lsl::check_error(lsl_push_sample_buftp(outlet.handle().get(), &data, &size,
            static_cast<double>(timestamp) / 1'000'000., 1));
    }

    template<class T>
    double pull(lsl::stream_inlet& inlet, T& sample, T (*decode)(const uint8_t*, uint32_t))
    {
        char* data = nullptr;
        uint32_t size = 0;
        int32_t ec = 0;
        const double timestamp = lsl_pull_sample_buf(inlet.handle().get(), &data, &size, 1, 0.1, &ec);
        std::unique_ptr<char, decltype(&lsl_destroy_string)> owner(data, lsl_destroy_string);
        lsl::check_error(ec);
        if (timestamp > 0.)
            sample = decode(reinterpret_cast<const uint8_t*>(data), size);
        return timestamp;
    }
}
