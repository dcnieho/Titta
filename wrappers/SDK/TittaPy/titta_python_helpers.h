#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <initializer_list>
#include <memory>
#include <optional>
#include <stdexcept>
#include <string>
#include <type_traits>
#include <utility>
#include <variant>
#include <vector>

#include <nanobind/nanobind.h>
#include <nanobind/ndarray.h>
#include <nanobind/stl/array.h>

#include "Titta/Titta.h"
#include "Titta/stream_dispatch.h"
#include "Titta/utils.h"
#include "cpp_mex_helpers/get_field_nested.h"
#include "cpp_mex_helpers/mem_var_trait.h"
#include "cpp_mex_helpers/pack_utils.h"
#include "tobii_elem_count.h"

// Expand the SDK version before pasting it into the extension name.
#ifdef NDEBUG
#   define TITTA_PY_NAME_IMPL(base, version) base ## _v ## version
#else
#   define TITTA_PY_NAME_IMPL(base, version) base ## _v ## version ## _d
#endif
#define TITTA_PY_NAME(base, version) TITTA_PY_NAME_IMPL(base, version)
#define TITTA_PY_MODULE(base) TITTA_PY_NAME(base, TOBII_SDK_MAJOR_VERSION)

namespace titta_python
{
template <typename T>
nanobind::ndarray<nanobind::numpy, T> makeOwnedArray(
    std::unique_ptr<T[]> storage,
    std::initializer_list<size_t> shape)
{
    auto* data = storage.get();
    nanobind::capsule owner(data, [](void* pointer) noexcept
    {
        delete[] static_cast<T*>(pointer);
    });
    storage.release();
    return nanobind::ndarray<nanobind::numpy, T>(data, shape, owner);
}

template <class F>
auto withoutGIL(F&& operation)
{
    nanobind::gil_scoped_release release;
    return operation();
}

// binary data (licenses, calibrations) is returned as bytes, and also accepted as a list of ints
using Bytes = std::variant<nanobind::bytes, std::vector<uint8_t>>;

inline std::vector<uint8_t> toVector(const Bytes& data)
{
    if (auto* bytes = std::get_if<nanobind::bytes>(&data))
    {
        const auto* first = static_cast<const uint8_t*>(bytes->data());
        return {first, first + bytes->size()};
    }
    return std::get<std::vector<uint8_t>>(data);
}

inline nanobind::bytes toBytes(const std::vector<uint8_t>& data)
{
    return nanobind::bytes(data.data(), data.size());
}

using Stream = std::variant<std::string, Titta::Stream>;
using Side = std::optional<std::variant<std::string, Titta::BufferSide>>;

inline Titta::Stream streamType(const Stream& stream)
{
    if (auto* name = std::get_if<std::string>(&stream))
        return Titta::stringToStream(*name, true);
    return std::get<Titta::Stream>(stream);
}

inline std::optional<Titta::BufferSide> bufferSide(const Side& side)
{
    if (!side)
        return {};
    if (auto* name = std::get_if<std::string>(&*side))
        return Titta::stringToBufferSide(*name);
    return std::get<Titta::BufferSide>(*side);
}

template <bool UseArray, typename V, typename... Fs>
void FieldToNpArray(nanobind::dict& out_, const std::vector<V>& data_, const std::string& name_, Fs... fields_)
{
    using U = decltype(nested_field::getWrapper(std::declval<V>(), fields_...));
    const auto nElem = data_.size();

    if constexpr (UseArray)
    {
        auto storage = std::make_unique_for_overwrite<U[]>(nElem);
        size_t index = 0;
        for (auto&& item : data_)
            storage[index++] = nested_field::getWrapper(item, fields_...);

        out_[name_.c_str()] = makeOwnedArray(std::move(storage), { nElem });
    }
    else
    {
        nanobind::list values;
        for (auto&& item : data_)
            values.append(nested_field::getWrapper(item, fields_...));

        out_[name_.c_str()] = values;
    }
}

template <typename V, typename... Fs>
void TobiiFieldToNpArray(nanobind::dict& out_, const std::vector<V>& data_, const std::string& name_, Fs... fields_)
{
    // The final field pointer in the path identifies the point type being split into rows.
    using memVar = std::conditional_t<std::is_member_object_pointer_v<last<0, V, Fs...>>, last<0, V, Fs...>, last<1, V, Fs...>>;
    using retT = memVarType_t<memVar>;
    constexpr auto numElements = getNumElements<retT>();

    FieldToNpArray<true>(out_, data_, name_ + "_x", std::forward<Fs>(fields_)..., &retT::x);
    FieldToNpArray<true>(out_, data_, name_ + "_y", std::forward<Fs>(fields_)..., &retT::y);
    if constexpr (numElements == 3)
        FieldToNpArray<true>(out_, data_, name_ + "_z", std::forward<Fs>(fields_)..., &retT::z);
}

template <typename V, typename... Fs>
void eyeDataToNumpyArrays(nanobind::dict& out_, const std::vector<V>& data_, const std::string& name_, Fs... fields_)
{
    auto localName = name_ + "_gaze_point_";
    TobiiFieldToNpArray(out_, data_, localName + "on_display_area", fields_..., &TobiiTypes::eyeData::gaze_point, &TobiiTypes::gazePoint::position_on_display_area);
    TobiiFieldToNpArray(out_, data_, localName + "in_user_coordinates", fields_..., &TobiiTypes::eyeData::gaze_point, &TobiiTypes::gazePoint::position_in_user_coordinates);
    FieldToNpArray<true>(out_, data_, localName + "valid", fields_..., &TobiiTypes::eyeData::gaze_point, &TobiiTypes::gazePoint::validity, TOBII_RESEARCH_VALIDITY_VALID);
    FieldToNpArray<true>(out_, data_, localName + "available", fields_..., &TobiiTypes::eyeData::gaze_point, &TobiiTypes::gazePoint::available);

    localName = name_ + "_pupil_";
    FieldToNpArray<true>(out_, data_, localName + "diameter", fields_..., &TobiiTypes::eyeData::pupil, &TobiiTypes::pupilData::diameter);
    FieldToNpArray<true>(out_, data_, localName + "valid", fields_..., &TobiiTypes::eyeData::pupil, &TobiiTypes::pupilData::validity, TOBII_RESEARCH_VALIDITY_VALID);
    FieldToNpArray<true>(out_, data_, localName + "available", fields_..., &TobiiTypes::eyeData::pupil, &TobiiTypes::pupilData::available);

    localName = name_ + "_gaze_origin_";
    TobiiFieldToNpArray(out_, data_, localName + "in_user_coordinates", fields_..., &TobiiTypes::eyeData::gaze_origin, &TobiiTypes::gazeOrigin::position_in_user_coordinates);
    FieldToNpArray<true>(out_, data_, localName + "valid", fields_..., &TobiiTypes::eyeData::gaze_origin, &TobiiTypes::gazeOrigin::validity, TOBII_RESEARCH_VALIDITY_VALID);
    FieldToNpArray<true>(out_, data_, localName + "available", fields_..., &TobiiTypes::eyeData::gaze_origin, &TobiiTypes::gazeOrigin::available);

    localName = name_ + "_eye_openness_";
    FieldToNpArray<true>(out_, data_, localName + "diameter", fields_..., &TobiiTypes::eyeData::eye_openness, &TobiiTypes::eyeOpenness::diameter);
    FieldToNpArray<true>(out_, data_, localName + "valid", fields_..., &TobiiTypes::eyeData::eye_openness, &TobiiTypes::eyeOpenness::validity, TOBII_RESEARCH_VALIDITY_VALID);
    FieldToNpArray<true>(out_, data_, localName + "available", fields_..., &TobiiTypes::eyeData::eye_openness, &TobiiTypes::eyeOpenness::available);
}

template <typename S, typename T, typename R>
bool allEquals(const std::vector<S>& data_, T S::* field_, const R& ref_)
{
    for (const auto& item : data_)
        if (item.*field_ != ref_)
            return false;
    return true;
}

template <typename S, typename T, typename SS, typename TT, typename R>
bool allEquals(const std::vector<S>& data_, T S::* field_, TT SS::* field2_, const R& ref_)
{
    for (const auto& item : data_)
        if (item.*field_.*field2_ != ref_)
            return false;
    return true;
}

inline nanobind::object pointToList(const TobiiResearchPoint3D& data_)
{
    return nanobind::cast(std::array<float, 3>{data_.x, data_.y, data_.z});
}

inline nanobind::dict displayAreaToDict(const TobiiResearchDisplayArea& data_)
{
    nanobind::dict d;
    d["bottom_left"] = pointToList(data_.bottom_left);
    d["bottom_right"] = pointToList(data_.bottom_right);
    d["top_left"] = pointToList(data_.top_left);
    d["top_right"] = pointToList(data_.top_right);
    d["width"] = data_.width;
    d["height"] = data_.height;

    return d;
}

template<class T, class... Fields>
void notificationsToDict(nanobind::dict& out, const std::vector<T>& data_, Fields... fields)
{
    FieldToNpArray<true> (out, data_, "system_time_stamp" , fields..., &Titta::notification::system_time_stamp);
    FieldToNpArray<false>(out, data_, "notification_type" , fields..., &Titta::notification::notification_type);
    nanobind::list explanations;
    for (const auto& item : data_)
        explanations.append(TobiiResearchNotificationToExplanation(nested_field::getWrapper(item, fields..., &Titta::notification::notification_type)));
    out["explanation"] = explanations;
    FieldToNpArray<false>(out, data_, "output_frequency"  , fields..., &Titta::notification::output_frequency);
    nanobind::list areas;
    for (const auto& item : data_)
    {
        const auto& area = nested_field::getWrapper(item, fields..., &Titta::notification::display_area);
        if (area)
            areas.append(displayAreaToDict(*area));
        else
            areas.append(nanobind::none());
    }
    out["display_area"] = areas;
    FieldToNpArray<false>(out, data_, "errors_or_warnings", fields..., &Titta::notification::errors_or_warnings);
}

inline nanobind::ndarray<nanobind::numpy, uint8_t> imageToNumpy(Titta::eyeImage&& frame)
{
    frame.validateLayout();
    auto storage = std::make_unique<Titta::eyeImage>(std::move(frame));
    auto* image = storage.get();
    nanobind::capsule owner(image, [](void* p) noexcept { delete static_cast<Titta::eyeImage*>(p); });
    storage.release();
    if (image->is_gif)
        return {image->data(), {image->data_size}, owner};
    return {image->data(), {static_cast<size_t>(image->height), static_cast<size_t>(image->width)}, owner};
}

template<class T, class... Fields>
void eyeImagesToDict(nanobind::dict& out, std::vector<T>& data_, Fields... fields)
{
    // check if all gif, then don't output unneeded fields
    const bool allGif = titta_python::allEquals(data_, fields..., &Titta::eyeImage::is_gif, true);

    FieldToNpArray<true>(out, data_, "device_time_stamp", fields..., &Titta::eyeImage::device_time_stamp);
    FieldToNpArray<true>(out, data_, "system_time_stamp", fields..., &Titta::eyeImage::system_time_stamp);
    FieldToNpArray<true>(out, data_, "region_id"        , fields..., &Titta::eyeImage::region_id);
    FieldToNpArray<true>(out, data_, "region_top"       , fields..., &Titta::eyeImage::region_top);
    FieldToNpArray<true>(out, data_, "region_left"      , fields..., &Titta::eyeImage::region_left);
    if (!allGif)
    {
        FieldToNpArray<true>(out, data_, "bits_per_pixel"   , fields..., &Titta::eyeImage::bits_per_pixel);
        FieldToNpArray<true>(out, data_, "padding_per_pixel", fields..., &Titta::eyeImage::padding_per_pixel);
        FieldToNpArray<true>(out, data_, "width"            , fields..., &Titta::eyeImage::width);
        FieldToNpArray<true>(out, data_, "height"           , fields..., &Titta::eyeImage::height);
    }
    FieldToNpArray<false>(out, data_, "type"     , fields..., &Titta::eyeImage::type);
    FieldToNpArray<true> (out, data_, "camera_id", fields..., &Titta::eyeImage::camera_id);
    FieldToNpArray<true> (out, data_, "is_gif"   , fields..., &Titta::eyeImage::is_gif);
    nanobind::list images;
    for (auto& item : data_)
    {
        if constexpr (std::is_same_v<T, Titta::eyeImage>)
            images.append(imageToNumpy(std::move(item)));
        else
            images.append(imageToNumpy(std::move(item.eyeImageData)));
    }
    out["image"] = images;
}

inline nanobind::list capabilitiesToList(TobiiResearchCapabilities data_)
{
    nanobind::list values;
    if (data_ & TOBII_RESEARCH_CAPABILITIES_CAN_SET_DISPLAY_AREA)
        values.append(TOBII_RESEARCH_CAPABILITIES_CAN_SET_DISPLAY_AREA);
    if (data_ & TOBII_RESEARCH_CAPABILITIES_HAS_EXTERNAL_SIGNAL)
        values.append(TOBII_RESEARCH_CAPABILITIES_HAS_EXTERNAL_SIGNAL);
    if (data_ & TOBII_RESEARCH_CAPABILITIES_HAS_EYE_IMAGES)
        values.append(TOBII_RESEARCH_CAPABILITIES_HAS_EYE_IMAGES);
    if (data_ & TOBII_RESEARCH_CAPABILITIES_HAS_GAZE_DATA)
        values.append(TOBII_RESEARCH_CAPABILITIES_HAS_GAZE_DATA);
    if (data_ & TOBII_RESEARCH_CAPABILITIES_CAN_DO_SCREEN_BASED_CALIBRATION)
        values.append(TOBII_RESEARCH_CAPABILITIES_CAN_DO_SCREEN_BASED_CALIBRATION);
    if (data_ & TOBII_RESEARCH_CAPABILITIES_CAN_DO_MONOCULAR_CALIBRATION)
        values.append(TOBII_RESEARCH_CAPABILITIES_CAN_DO_MONOCULAR_CALIBRATION);
    if (data_ & TOBII_RESEARCH_CAPABILITIES_HAS_EYE_OPENNESS_DATA)
        values.append(TOBII_RESEARCH_CAPABILITIES_HAS_EYE_OPENNESS_DATA);
    return values;
}

inline nanobind::dict eyeTrackerToDict(const TobiiTypes::eyeTracker& data_)
{
    nanobind::dict info;
    info["device_name"] = data_.deviceName;
    info["serial_number"] = data_.serialNumber;
    info["model"] = data_.model;
    info["firmware_version"] = data_.firmwareVersion;
    info["runtime_version"] = data_.runtimeVersion;
    info["address"] = data_.address;
    info["frequency"] = data_.frequency;
    info["tracking_mode"] = data_.trackingMode;
    info["capabilities"] = capabilitiesToList(data_.capabilities);
    info["supported_frequencies"] = data_.supportedFrequencies;
    info["supported_modes"] = data_.supportedModes;
    return info;
}
}
