#pragma once
#include "cpp_mex_helpers/include_matlab.h"
#include "Titta/Titta.h"
#include <cstddef>
#include <cstdint>
#include <memory>
#include <optional>
#include <stdexcept>
#include <string>
#include <type_traits>
#include <utility>

namespace titta_mex
{
inline std::string string(const mxArray* value)
{
    std::unique_ptr<char, decltype(&mxFree)> text(mxArrayToString(value), mxFree);
    if (!text)
        throw std::runtime_error("Cannot convert MATLAB string");
    return text.get();
}

class Arguments
{
public:
    Arguments(int count, const mxArray** values, const std::string& action)
        : count(count), values(values), action(action) {}

    bool logical(int index) const
    {
        if (index >= count || !mxIsLogicalScalar(values[index]))
            invalid(index, "logical scalar");
        return mxIsLogicalScalarTrue(values[index]);
    }

    template <class T>
    std::optional<T> optional(int index) const
    {
        if (index >= count || mxIsEmpty(values[index]))
            return {};
        const auto* value = values[index];
        if constexpr (std::is_same_v<T, bool>)
            return logical(index);
        else if constexpr (std::is_same_v<T, std::string> || std::is_same_v<T, Titta::BufferSide>)
        {
            if (!mxIsChar(value))
                invalid(index, "character array");
            if constexpr (std::is_same_v<T, std::string>)
                return string(value);
            else
                return Titta::stringToBufferSide(string(value));
        }
        else
        {
            if (!mxIsScalar(value) || mxIsComplex(value) || mxIsSparse(value))
                invalid(index, "real full scalar");
            if constexpr (std::is_same_v<T, size_t>)
            {
                if (!mxIsUint64(value))
                    invalid(index, "uint64 scalar");
                const auto n = *static_cast<const uint64_t*>(mxGetData(value));
                if (n > SIZE_MAX)
                    invalid(index, "size representable on this platform");
                return static_cast<size_t>(n);
            }
            else
            {
                static_assert(std::is_same_v<T, int64_t> || std::is_same_v<T, double>);
                if (std::is_same_v<T, int64_t> ? !mxIsInt64(value) : !mxIsDouble(value))
                    invalid(index, std::is_same_v<T, int64_t> ? "int64 scalar" : "double scalar");
                return *static_cast<const T*>(mxGetData(value));
            }
        }
    }

    auto timeRange(int first) const
    {
        return std::pair{optional<int64_t>(first), optional<int64_t>(first + 1)};
    }

private:
    [[noreturn]] void invalid(int index, const char* expected) const
    {
        throw std::invalid_argument(action + ": MEX input " + std::to_string(index + 1) + " must be a " + expected);
    }
    int count;
    const mxArray** values;
    const std::string& action;
};
}
