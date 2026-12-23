#pragma once
#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <iterator>
#include <type_traits>
#include <utility>
#include <vector>
#include "Titta/Titta.h"
#include "Titta/utils.h"
#include "cpp_mex_helpers/mex_type_utils.h"

namespace mxTypes
{
    template<class T>
    const Titta::eyeImage& imageData(const T& item)
    {
        if constexpr (std::is_same_v<T, Titta::eyeImage>)
            return item;
        else
            return item.eyeImageData;
    }

    template<class T>
    mxArray* eyeImagesToMatlab(std::vector<T>&& data_)
    {
        if (data_.empty())
            return mxCreateDoubleMatrix(0, 0, mxREAL);

        const auto& first = imageData(data_.front());
        bool same = true;
        for (const auto& item : data_)
        {
            const auto& frame = imageData(item);
            frame.validateLayout();
            same = same && frame.is_gif == first.is_gif && frame.width == first.width &&
                frame.height == first.height && frame.data_size == first.data_size;
        }
        auto* out = same
            ? mxCreateUninitNumericMatrix(first.data_size, data_.size(), mxUINT8_CLASS, mxREAL)
            : mxCreateCellMatrix(1, data_.size());
        // Metadata is already in MATLAB. Release each frame's pixel buffer
        // after copying it, keeping the original column or cell index.
        while (!data_.empty())
        {
            const auto i = data_.size() - 1;
            const auto& frame = imageData(data_.back());
            auto* target = same ? out : mxCreateUninitNumericMatrix(1, frame.data_size, mxUINT8_CLASS, mxREAL);
            if (frame.data_size)
            {
                auto* storage = static_cast<uint8_t*>(mxGetData(target));
                std::memcpy(storage + (same ? i * frame.data_size : 0), frame.data(), frame.data_size);
            }
            if (!same)
                mxSetCell(out, i, target);
            data_.pop_back();
        }
        return out;
    }

    template<class T, class... Fields>
    mxArray* imagesToMatlab(std::vector<T>& data_, Fields... fields)
    {
        constexpr int base = sizeof...(Fields) ? 2 : 0;
        const bool allGif = std::all_of(data_.begin(), data_.end(), [](const auto& item) { return imageData(item).is_gif; });

        // fieldnames for all structs
        mxArray* out;
        if (allGif)
        {
            const char* fieldNames[] = {"remoteSystemTimeStamp","localSystemTimeStamp","deviceTimeStamp","systemTimeStamp","regionID","regionTop","regionLeft","type","cameraID","isGif","image"};
            out = mxCreateStructMatrix(1, 1, static_cast<int>(std::size(fieldNames)) - 2 + base, fieldNames + (2 - base));
        }
        else
        {
            const char* fieldNames[] = {"remoteSystemTimeStamp","localSystemTimeStamp","deviceTimeStamp","systemTimeStamp","regionID","regionTop","regionLeft","bitsPerPixel","paddingPerPixel","width","height","type","cameraID","isGif","image"};
            out = mxCreateStructMatrix(1, 1, static_cast<int>(std::size(fieldNames)) - 2 + base, fieldNames + (2 - base));
        }

        if constexpr (base != 0)
        {
            mxSetFieldByNumber(out, 0, 0, FieldToMatlab(data_, true, &T::remoteSystemTimeStamp));
            mxSetFieldByNumber(out, 0, 1, FieldToMatlab(data_, true, &T::localSystemTimeStamp));
        }
        // all simple fields
        mxSetFieldByNumber(out, 0, base + 0, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::device_time_stamp));
        mxSetFieldByNumber(out, 0, base + 1, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::system_time_stamp));
        mxSetFieldByNumber(out, 0, base + 2, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::region_id, 0.));             // 0. causes values to be stored as double
        mxSetFieldByNumber(out, 0, base + 3, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::region_top, 0.));            // 0. causes values to be stored as double
        mxSetFieldByNumber(out, 0, base + 4, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::region_left, 0.));           // 0. causes values to be stored as double
        if (!allGif)
        {
            mxSetFieldByNumber(out, 0, base + 5, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::bits_per_pixel, 0.));    // 0. causes values to be stored as double
            mxSetFieldByNumber(out, 0, base + 6, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::padding_per_pixel, 0.)); // 0. causes values to be stored as double
            mxSetFieldByNumber(out, 0, base + 7, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::width, 0.));             // 0. causes values to be stored as double
            mxSetFieldByNumber(out, 0, base + 8, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::height, 0.));            // 0. causes values to be stored as double
        }
        int off = 4 * (!allGif);
        mxSetFieldByNumber(out, 0, base + 5 + off, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::type, [](auto in_) {return TobiiResearchEyeImageToString(in_);}));
        mxSetFieldByNumber(out, 0, base + 6 + off, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::camera_id, 0.));       // 0. causes values to be stored as double
        mxSetFieldByNumber(out, 0, base + 7 + off, FieldToMatlab(data_, true, fields..., &Titta::eyeImage::is_gif));
        mxSetFieldByNumber(out, 0, base + 8 + off, eyeImagesToMatlab(std::move(data_)));

        return out;
    }
}
