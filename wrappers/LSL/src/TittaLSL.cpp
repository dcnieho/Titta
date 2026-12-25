#include "TittaLSL/TittaLSL.h"
#include "TittaLSL/clock.h"
#include "TittaLSL/eye_image.h"
#include "TittaLSL/notification.h"
#include "Titta/sample_buffer.h"
#include "Titta/buffer_defaults.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <functional>
#include <iterator>
#include <limits>
#include <memory>
#include <mutex>
#include <numeric>
#include <optional>
#include <shared_mutex>
#include <stdexcept>
#include <string>
#include <thread>
#include <type_traits>
#include <utility>
#include <variant>
#include <vector>

#include "Titta/utils.h"

namespace
{
    // default argument values
    namespace defaults
    {
        using namespace titta_buffer::defaults;
        constexpr bool                  createStartsSending     = true;
        constexpr bool                  createStartsRecording   = false;

        constexpr size_t                gazeBufSize             = 1<<16;        // about 109 seconds at 600 Hz

        constexpr bool                  timeIsLocalTime         = true;
    }

    template <class...> constexpr std::false_type always_false_t{};
    template <auto...> constexpr std::false_type always_false_nt{};

    template <Titta::Stream T> struct TittaStreamToLSLInletType { static_assert(always_false_nt<T>, "TittaStreamToLSLInletType not implemented for this enum value: this stream type is not supported as an TittaLSL inlet"); };
    template <>                struct TittaStreamToLSLInletType<Titta::Stream::Gaze> { using type = TittaLSL::Receiver::gaze; };
    template <>                struct TittaStreamToLSLInletType<Titta::Stream::EyeOpenness> { using type = TittaLSL::Receiver::gaze; };
    template <>                struct TittaStreamToLSLInletType<Titta::Stream::Notification> { using type = TittaLSL::Receiver::notification; };
    template <>                struct TittaStreamToLSLInletType<Titta::Stream::EyeImage> { using type = TittaLSL::Receiver::eyeImage; };
    template <>                struct TittaStreamToLSLInletType<Titta::Stream::ExtSignal> { using type = TittaLSL::Receiver::extSignal; };
    template <>                struct TittaStreamToLSLInletType<Titta::Stream::TimeSync> { using type = TittaLSL::Receiver::timeSync; };
    template <>                struct TittaStreamToLSLInletType<Titta::Stream::Positioning> { using type = TittaLSL::Receiver::positioning; };
    template <Titta::Stream T>
    using TittaStreamToLSLInletType_t = typename TittaStreamToLSLInletType<T>::type;

    template <typename T> struct LSLInletTypeToTittaStream { static_assert(always_false_t<T>, "LSLInletTypeToTittaStream not implemented for this type"); static constexpr Titta::Stream value = Titta::Stream::Unknown; };
    template <>           struct LSLInletTypeToTittaStream<TittaLSL::Receiver::gaze> { static constexpr Titta::Stream value = Titta::Stream::Gaze; };
    template <>           struct LSLInletTypeToTittaStream<TittaLSL::Receiver::notification> { static constexpr Titta::Stream value = Titta::Stream::Notification; };
    template <>           struct LSLInletTypeToTittaStream<TittaLSL::Receiver::eyeImage> { static constexpr Titta::Stream value = Titta::Stream::EyeImage; };
    template <>           struct LSLInletTypeToTittaStream<TittaLSL::Receiver::extSignal> { static constexpr Titta::Stream value = Titta::Stream::ExtSignal; };
    template <>           struct LSLInletTypeToTittaStream<TittaLSL::Receiver::timeSync> { static constexpr Titta::Stream value = Titta::Stream::TimeSync; };
    template <>           struct LSLInletTypeToTittaStream<TittaLSL::Receiver::positioning> { static constexpr Titta::Stream value = Titta::Stream::Positioning; };
    template <typename T>
    constexpr Titta::Stream LSLInletTypeToTittaStream_v = LSLInletTypeToTittaStream<T>::value;

    template <typename T> struct LSLInletTypeNumSamples { static_assert(always_false_t<T>, "LSLInletTypeNumSamples not implemented for this type"); static constexpr size_t value = 0; };
    template <>           struct LSLInletTypeNumSamples<TittaLSL::Receiver::gaze> { static constexpr size_t value = 37; };
    template <>           struct LSLInletTypeNumSamples<TittaLSL::Receiver::notification> { static constexpr size_t value = 1; };
    template <>           struct LSLInletTypeNumSamples<TittaLSL::Receiver::eyeImage> { static constexpr size_t value = 1; };
    template <>           struct LSLInletTypeNumSamples<TittaLSL::Receiver::extSignal> { static constexpr size_t value = 4; };
    template <>           struct LSLInletTypeNumSamples<TittaLSL::Receiver::timeSync> { static constexpr size_t value = 3; };
    template <>           struct LSLInletTypeNumSamples<TittaLSL::Receiver::positioning> { static constexpr size_t value = 8; };
    template <typename T>
    constexpr size_t LSLInletTypeNumSamples_v = LSLInletTypeNumSamples<T>::value;

    template <typename T> struct LSLInletTypeToChannelFormat { static_assert(always_false_t<T>, "LSLInletTypeToChannelFormat not implemented for this type"); static constexpr enum lsl::channel_format_t value = lsl::cf_undefined; };
    template <>           struct LSLInletTypeToChannelFormat<TittaLSL::Receiver::gaze> { static constexpr enum lsl::channel_format_t value = lsl::cf_double64; };
    template <>           struct LSLInletTypeToChannelFormat<TittaLSL::Receiver::notification> { static constexpr enum lsl::channel_format_t value = lsl::cf_string; };
    template <>           struct LSLInletTypeToChannelFormat<TittaLSL::Receiver::eyeImage> { static constexpr enum lsl::channel_format_t value = lsl::cf_string; };
    template <>           struct LSLInletTypeToChannelFormat<TittaLSL::Receiver::extSignal> { static constexpr enum lsl::channel_format_t value = lsl::cf_int64; };
    template <>           struct LSLInletTypeToChannelFormat<TittaLSL::Receiver::timeSync> { static constexpr enum lsl::channel_format_t value = lsl::cf_int64; };
    template <>           struct LSLInletTypeToChannelFormat<TittaLSL::Receiver::positioning> { static constexpr enum lsl::channel_format_t value = lsl::cf_float32; };
    template <typename T>
    constexpr enum lsl::channel_format_t LSLInletTypeToChannelFormat_v = LSLInletTypeToChannelFormat<T>::value;

    template <enum lsl::channel_format_t T> struct LSLChannelFormatToCppType { static_assert(always_false_nt<T>, "LSLChannelFormatToCppType not implemented for this enum value: this channel format is not supported by TittaLSL"); };
    template <>                struct LSLChannelFormatToCppType<lsl::cf_float32> { using type = float; };
    template <>                struct LSLChannelFormatToCppType<lsl::cf_double64> { using type = double; };
    template <>                struct LSLChannelFormatToCppType<lsl::cf_int64> { using type = int64_t; };
    template <enum lsl::channel_format_t T>
    using LSLChannelFormatToCppType_t = typename LSLChannelFormatToCppType<T>::type;

    template<class T> struct SampleType { using type = LSLChannelFormatToCppType_t<LSLInletTypeToChannelFormat_v<T>>; };
    template<> struct SampleType<LSLTypes::eyeImage> { using type = Titta::eyeImage; };
    template<> struct SampleType<LSLTypes::notification> { using type = Titta::notification; };

    Titta::Stream outletType(Titta::Stream stream)
    {
        switch (stream)
        {
        case Titta::Stream::EyeOpenness: return Titta::Stream::Gaze;
        case Titta::Stream::Gaze:
        case Titta::Stream::Notification:
        case Titta::Stream::EyeImage:
        case Titta::Stream::ExtSignal:
        case Titta::Stream::TimeSync:
        case Titta::Stream::Positioning: return stream;
        default:
            throw std::invalid_argument("Unsupported LSL stream. Supported streams are: " +
                Titta::getAllStreamsString());
        }
    }
}

namespace TittaLSL
{
TobiiResearchSDKVersion getTobiiSDKVersion()
{
    TobiiResearchSDKVersion sdk_version;
    const TobiiResearchStatus status = tobii_research_get_sdk_version(&sdk_version);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get Tobii SDK version", status);
    return sdk_version;
}
int32_t getLSLVersion()
{
    return lsl::library_version();
}


// callbacks
template <class F>
void Sender::dispatch(void* user_data, F&& deliver) noexcept
{
    if (!user_data)
        return;
    auto& link = *static_cast<CallbackLink*>(user_data);
    std::shared_lock lock(link.mutex);
    if (!link.sender)
        return;     // sender was destroyed, but could not unsubscribe
    try { deliver(*link.sender); }
    catch (...) { link.sender->_callbackError.capture(); }
}
void GazeCallback(TobiiResearchGazeData* gaze_data_, void* user_data)
{
    Sender::dispatch(user_data, [&](Sender& sender) { sender.receiveSample(gaze_data_, nullptr); });
}
void EyeOpennessCallback(TobiiResearchEyeOpennessData* openness_data_, void* user_data)
{
    Sender::dispatch(user_data, [&](Sender& sender) { sender.receiveSample(nullptr, openness_data_); });
}
void ExtSignalCallback(TobiiResearchExternalSignalData* ext_signal_, void* user_data)
{
    Sender::dispatch(user_data, [&](Sender& sender)
    {
        auto& out = sender.outlet(Titta::Stream::ExtSignal);
        std::lock_guard lock(out.mutex);
        if (out.sending)
            sender.pushSample(*ext_signal_);
    });
}
void TimeSyncCallback(TobiiResearchTimeSynchronizationData* time_sync_data_, void* user_data)
{
    Sender::dispatch(user_data, [&](Sender& sender)
    {
        auto& out = sender.outlet(Titta::Stream::TimeSync);
        std::lock_guard lock(out.mutex);
        if (out.sending)
            sender.pushSample(*time_sync_data_);
    });
}
void PositioningCallback(TobiiResearchUserPositionGuide* position_data_, void* user_data)
{
    Sender::dispatch(user_data, [&](Sender& sender)
    {
        auto& out = sender.outlet(Titta::Stream::Positioning);
        std::lock_guard lock(out.mutex);
        if (out.sending)
            sender.pushSample(*position_data_);
    });
}
}

namespace TittaLSL
{
Sender::Sender(std::string address_)
{
    connect(std::move(address_));
}
Sender::Sender(TobiiResearchEyeTracker* et_)
{
    connect(et_);
}
Sender::Sender(const TobiiTypes::eyeTracker& et_)
{
    connect(et_.et);
}
Sender::~Sender()
{
    destroy(Titta::Stream::Gaze);
    destroy(Titta::Stream::Notification);
    destroy(Titta::Stream::EyeImage);
    destroy(Titta::Stream::ExtSignal);
    destroy(Titta::Stream::TimeSync);
    destroy(Titta::Stream::Positioning);

    {
        // waits for running callbacks
        std::unique_lock lock(_callbackLink->mutex);
        _callbackLink->sender = nullptr;
    }
    // If unsubscribing failed, the SDK may still call us with this pointer, so it has to remain valid
    if (std::any_of(_registered.begin(), _registered.end(), [](bool r) { return r; }))
        static_cast<void>(_callbackLink.release());
}

void Sender::CheckClocks()
{
    if constexpr (!clock::isShared)
        return;     // timestamps are converted when sending

    // check tobii/titta clock and lsl clock are the same
    // 1. warm up clocks by calling them once
    Titta::getSystemTimestamp();
    lsl::local_clock();

    // acquire a bunch of samples, in both orders of calling
    constexpr size_t nSample = 20;
    std::array<double, nSample> tobiiTime;
    std::array<double, nSample> lslTime;

    for (size_t i = 0; i < nSample / 2; i++)
    {
        tobiiTime[i] = Titta::getSystemTimestamp() / 1'000'000.;
        lslTime[i] = lsl::local_clock();
    }
    for (size_t i = nSample / 2; i < nSample; i++)
    {
        lslTime[i] = lsl::local_clock();
        tobiiTime[i] = Titta::getSystemTimestamp() / 1'000'000.;
    }
    // get differences
    std::array<double, nSample> diff;
    std::transform(tobiiTime.begin(), tobiiTime.end(), lslTime.begin(), diff.begin(), std::minus<double>{});

    // get average value
    const auto average = std::reduce(diff.begin(), diff.end(), 0.) / nSample;

    // should be well within a millisecond (actually, if different clocks are used
    // it would be super wrong), so check
    if (std::abs(average) > 0.001)
        throw std::runtime_error(string_format("LSL and Tobii/Titta clocks are not the same (average offset over %zu samples was %.3f s), or you are having some serious clock trouble. Cannot continue", nSample, average));
}


void Sender::connect(std::string address_)
{
    TobiiResearchEyeTracker* et;
    const TobiiResearchStatus status = tobii_research_get_eyetracker(address_.c_str(), &et);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp::Sender: Cannot get eye tracker \"" + address_ + "\"", status);
    connect(et);
}

void Sender::connect(TobiiResearchEyeTracker* et_)
{
    _localEyeTracker = et_;
    CheckClocks();
}


TobiiTypes::eyeTracker Sender::getEyeTracker()
{
    std::lock_guard control(_control);
    _localEyeTracker.refreshInfo();
    return _localEyeTracker;
}

static std::string sourceID(const std::string& streamName, const std::string& serialNumber)
{
    return string_format("TittaLSL:%s@%s", streamName.c_str(), serialNumber.c_str());
}

std::string Sender::getStreamSourceID(std::string stream_, bool snake_case_on_stream_not_found /*= false*/) const
{
    return getStreamSourceID(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}
std::string Sender::getStreamSourceID(Titta::Stream stream_) const
{
    std::lock_guard control(_control);
    const auto streamName = Titta::streamToString(outletType(stream_));
    const auto lslStreamName = string_format("Tobii_%s", streamName.c_str());
    return sourceID(lslStreamName, _localEyeTracker.serialNumber);
}

bool Sender::create(std::string stream_, std::optional<bool> doStartSending_, std::optional<bool> asGif_, const bool snake_case_on_stream_not_found /*= false*/)
{
    return create(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found), doStartSending_, asGif_);
}
bool Sender::create(Titta::Stream requested, std::optional<bool> doStartSending_, std::optional<bool> asGif_)
{
    std::lock_guard control(_control);
    const auto stream_ = outletType(requested);
    auto& out = outlet(stream_);
    if (out.stream)
        return false;
    if (stream_ == Titta::Stream::EyeImage)
    {
        if (!(_localEyeTracker.capabilities & TOBII_RESEARCH_CAPABILITIES_HAS_EYE_IMAGES))
            throw std::runtime_error("This eye tracker does not support eye images");
        // A failed unsubscribe leaves the previous callback registered.
        if (_registered.at(static_cast<size_t>(stream_)) && !unsubscribe(stream_))
            throw std::runtime_error("Could not remove the previous eye image subscription");
        _imageAsGif = asGif_.value_or(false);
    }
    const bool merge = stream_ == Titta::Stream::Gaze &&
        (_includeEyeOpennessInGaze || requested == Titta::Stream::EyeOpenness);

    // for gaze signal, get info about the eye tracker's gaze stream
    const auto hasFreq = stream_ == Titta::Stream::Gaze || stream_ == Titta::Stream::EyeOpenness;
    if (hasFreq)
        _localEyeTracker.refreshInfo();

    std::string type;
    int nChannel = 0;
    enum lsl::channel_format_t format = lsl::cf_undefined;
    switch (stream_)
    {
    case Titta::Stream::Gaze:
    case Titta::Stream::EyeOpenness:
        type = "Gaze";
        nChannel = LSLInletTypeNumSamples_v<TittaStreamToLSLInletType_t<Titta::Stream::Gaze>>;
        format = LSLInletTypeToChannelFormat_v<TittaStreamToLSLInletType_t<Titta::Stream::Gaze>>;
        break;
    case Titta::Stream::Notification:
        type = "Notification";
        nChannel = LSLInletTypeNumSamples_v<TittaStreamToLSLInletType_t<Titta::Stream::Notification>>;
        format = LSLInletTypeToChannelFormat_v<TittaStreamToLSLInletType_t<Titta::Stream::Notification>>;
        break;
    case Titta::Stream::EyeImage:
        type = "EyeImage";
        nChannel = LSLInletTypeNumSamples_v<TittaStreamToLSLInletType_t<Titta::Stream::EyeImage>>;
        format = LSLInletTypeToChannelFormat_v<TittaStreamToLSLInletType_t<Titta::Stream::EyeImage>>;
        break;
    case Titta::Stream::ExtSignal:
        type = "TTL";
        nChannel = LSLInletTypeNumSamples_v<TittaStreamToLSLInletType_t<Titta::Stream::ExtSignal>>;
        format = LSLInletTypeToChannelFormat_v<TittaStreamToLSLInletType_t<Titta::Stream::ExtSignal>>;
        break;
    case Titta::Stream::TimeSync:
        type = "TimeSync";
        nChannel = LSLInletTypeNumSamples_v<TittaStreamToLSLInletType_t<Titta::Stream::TimeSync>>;
        format = LSLInletTypeToChannelFormat_v<TittaStreamToLSLInletType_t<Titta::Stream::TimeSync>>;
        break;
    case Titta::Stream::Positioning:
        type = "Positioning";
        nChannel = LSLInletTypeNumSamples_v<TittaStreamToLSLInletType_t<Titta::Stream::Positioning>>;
        format = LSLInletTypeToChannelFormat_v<TittaStreamToLSLInletType_t<Titta::Stream::Positioning>>;
        break;
    default:
        throw std::runtime_error(string_format("TittaLSL::cpp::Sender::create: opening an outlet for %s stream is not supported.", Titta::streamToString(stream_).c_str()));
        break;
    }

    // set up the outlet
    const auto streamName = Titta::streamToString(stream_);
    const auto lslStreamName = string_format("Tobii_%s", streamName.c_str());
    lsl::stream_info info(lslStreamName,
        type,
        nChannel,
        hasFreq ? _localEyeTracker.frequency : lsl::IRREGULAR_RATE,
        format,
        sourceID(lslStreamName, _localEyeTracker.serialNumber));

    // create meta-data
    info.desc()
        .append_child("acquisition")
        .append_child_value("manufacturer", "Tobii")
        .append_child_value("model", _localEyeTracker.model)
        .append_child_value("serial_number", _localEyeTracker.serialNumber)
        .append_child_value("firmware_version", _localEyeTracker.firmwareVersion)
        .append_child_value("tracking_mode", _localEyeTracker.trackingMode);
    auto channels = info.desc().append_child("channels");

    // describe the streams
    switch (stream_)
    {
    case Titta::Stream::Gaze:
        [[fallthrough]];
    case Titta::Stream::EyeOpenness:
        channels.append_child("channel")
            .append_child_value("label", "x.position_on_display_area.gaze_point.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "ScreenX")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "y.position_on_display_area.gaze_point.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "ScreenY")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "x.position_in_user_coordinates.gaze_point.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "IntersectionX")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "y.position_in_user_coordinates.gaze_point.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "IntersectionY")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "z.position_in_user_coordinates.gaze_point.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "IntersectionZ")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.gaze_point.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.gaze_point.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "diameter.pupil.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "Diameter")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.pupil.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.pupil.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "x.position_in_user_coordinates.gaze_origin.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "PupilX")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "y.position_in_user_coordinates.gaze_origin.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "PupilY")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "z.position_in_user_coordinates.gaze_origin.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "PupilZ")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.gaze_origin.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.gaze_origin.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "diameter.eye_openness.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "EyeLidDistance")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.eye_openness.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.eye_openness.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");


        channels.append_child("channel")
            .append_child_value("label", "x.position_on_display_area.gaze_point.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "ScreenX")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "y.position_on_display_area.gaze_point.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "ScreenY")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "x.position_in_user_coordinates.gaze_point.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "IntersectionX")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "y.position_in_user_coordinates.gaze_point.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "IntersectionY")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "z.position_in_user_coordinates.gaze_point.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "IntersectionZ")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.gaze_point.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.gaze_point.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "diameter.pupil.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "Diameter")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.pupil.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.pupil.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "x.position_in_user_coordinates.gaze_origin.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "PupilX")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "y.position_in_user_coordinates.gaze_origin.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "PupilY")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "z.position_in_user_coordinates.gaze_origin.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "PupilZ")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.gaze_origin.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.gaze_origin.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "diameter.eye_openness.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "EyeLidDistance")
            .append_child_value("unit", "mm");
        channels.append_child("channel")
            .append_child_value("label", "valid.eye_openness.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        channels.append_child("channel")
            .append_child_value("label", "available.eye_openness.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "AvailableFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "device_time_stamp")
            .append_child_value("type", "TimeStamp")
            .append_child_value("unit", "s");
        break;
    case Titta::Stream::Notification:
        channels.append_child("channel")
            .append_child_value("label", "notification")
            .append_child_value("type", "Notification")
            .append_child_value("version", std::to_string(notifications::version));
        break;
    case Titta::Stream::EyeImage:
        channels.append_child("channel")
            .append_child_value("label", "eye_image")
            .append_child_value("type", "EyeImage")
            .append_child_value("version", std::to_string(image::version));
        break;
    case Titta::Stream::ExtSignal:
        channels.append_child("channel")
            .append_child_value("label", "device_time_stamp")
            .append_child_value("type", "TimeStamp")
            .append_child_value("unit", "us");
        channels.append_child("channel")
            .append_child_value("label", "system_time_stamp")
            .append_child_value("type", "TimeStamp")
            .append_child_value("unit", "us");
        channels.append_child("channel")
            .append_child_value("label", "value")
            .append_child_value("type", "TTLIn");
        channels.append_child("channel")
            .append_child_value("label", "change_type")
            .append_child_value("type", "flag");
        break;
    case Titta::Stream::TimeSync:
        channels.append_child("channel")
            .append_child_value("label", "system_request_time_stamp")
            .append_child_value("type", "TimeStamp")
            .append_child_value("unit", "us");
        channels.append_child("channel")
            .append_child_value("label", "device_time_stamp")
            .append_child_value("type", "TimeStamp")
            .append_child_value("unit", "us");
        channels.append_child("channel")
            .append_child_value("label", "system_response_time_stamp")
            .append_child_value("type", "TimeStamp")
            .append_child_value("unit", "us");
        break;
    case Titta::Stream::Positioning:
        channels.append_child("channel")
            .append_child_value("label", "x.user_position.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "PositionX")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "y.user_position.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "PositionY")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "z.user_position.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "PositionZ")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "valid.user_position.left_eye")
            .append_child_value("eye", "left")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");

        channels.append_child("channel")
            .append_child_value("label", "x.user_position.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "PositionX")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "y.user_position.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "PositionY")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "z.user_position.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "PositionZ")
            .append_child_value("unit", "normalized");
        channels.append_child("channel")
            .append_child_value("label", "valid.user_position.right_eye")
            .append_child_value("eye", "right")
            .append_child_value("type", "ValidFlag")
            .append_child_value("unit", "bool");
        break;
    }

    auto target = stream_ == Titta::Stream::EyeImage
        ? std::make_unique<lsl::stream_outlet>(info, 1, imageBufferSamples, transp_bufsize_samples)
        : std::make_unique<lsl::stream_outlet>(info, 1);
    subscribe(stream_);
    if (merge)
    {
        try { subscribe(Titta::Stream::EyeOpenness); }
        catch (...)
        {
            unsubscribe(stream_);
            throw;
        }
    }
    std::lock_guard lock(out.mutex);
    out.stream = std::move(target);
    out.merge = merge;
    out.sending = doStartSending_.value_or(defaults::createStartsSending);
    return true;
}

bool Sender::hasStream(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/) const
{
    return hasStream(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}
bool Sender::hasStream(const Titta::Stream stream_) const
{
    auto& out = outlet(stream_);
    std::lock_guard lock(out.mutex);
    return out.stream && (stream_ != Titta::Stream::EyeOpenness || out.merge);
}


void Sender::setIncludeEyeOpennessInGaze(const bool include_)
{
    std::lock_guard control(_control);
    if (include_ && !(_localEyeTracker.capabilities & TOBII_RESEARCH_CAPABILITIES_HAS_EYE_OPENNESS_DATA))
        throw std::invalid_argument("This eye tracker does not provide eye openness");
    auto& out = outlet(Titta::Stream::Gaze);
    if (out.stream && out.merge != include_)
    {
        if (include_)
            subscribe(Titta::Stream::EyeOpenness);
        else if (!unsubscribe(Titta::Stream::EyeOpenness))
            throw std::runtime_error("Cannot unsubscribe from eye openness");
        std::lock_guard lock(out.mutex);
        out.merge = include_;
        flushGaze();
    }
    _includeEyeOpennessInGaze = include_;
}


void Sender::start(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/)
{
    start(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}

void Sender::start(const Titta::Stream stream_)
{
    std::lock_guard control(_control);
    _callbackError.check();
    auto& out = outlet(stream_);
    std::lock_guard lock(out.mutex);
    if (!out.stream || (stream_ == Titta::Stream::EyeOpenness && !out.merge))
        throw std::runtime_error("Create the requested stream before starting it");
    out.sending = true;
}

Sender::Outlet& Sender::outlet(Titta::Stream stream_) const
{
    return _outlets[static_cast<size_t>(outletType(stream_))];
}

template<class Frame>
void Sender::imageCallback(Frame* frame, void* userData) noexcept
{
    dispatch(userData, [&](Sender& sender)
    {
        auto& out = sender.outlet(Titta::Stream::EyeImage);
        std::lock_guard lock(out.mutex);
        if (!out.sending)
            return;
        const auto size = image::encode(*frame, sender._imageBuffer);
        binary::push(*out.stream, sender._imageBuffer.data(), size, clock::fromTobii(frame->system_time_stamp));
    });
}
void Sender::notificationCallback(TobiiResearchNotification* event, void* userData) noexcept
{
    dispatch(userData, [&](Sender& sender)
    {
        auto& out = sender.outlet(Titta::Stream::Notification);
        std::lock_guard lock(out.mutex);
        if (!out.sending)
            return;
        notifications::Buffer buffer;
        const auto size = notifications::encode(*event, buffer);
        binary::push(*out.stream, buffer.data(), size, clock::fromTobii(event->system_time_stamp));
    });
}
void Sender::subscribe(Titta::Stream stream_)
{
    auto& registered = _registered.at(static_cast<size_t>(stream_));
    if (registered)
        return;
    auto* const link = _callbackLink.get();
    TobiiResearchStatus result;
    switch (stream_)
    {
    case Titta::Stream::Gaze:
        result = tobii_research_subscribe_to_gaze_data(_localEyeTracker.et, GazeCallback, link);
        break;
    case Titta::Stream::EyeOpenness:
        result = tobii_research_subscribe_to_eye_openness(_localEyeTracker.et, EyeOpennessCallback, link);
        break;
    case Titta::Stream::Notification:
        result = tobii_research_subscribe_to_notifications(_localEyeTracker.et, notificationCallback, link);
        break;
    case Titta::Stream::EyeImage:
        result = _imageAsGif
            ? tobii_research_subscribe_to_eye_image_as_gif(_localEyeTracker.et, imageCallback<TobiiResearchEyeImageGif>, link)
            : tobii_research_subscribe_to_eye_image(_localEyeTracker.et, imageCallback<TobiiResearchEyeImage>, link);
        break;
    case Titta::Stream::ExtSignal:
        result = tobii_research_subscribe_to_external_signal_data(_localEyeTracker.et, ExtSignalCallback, link);
        break;
    case Titta::Stream::TimeSync:
        result = tobii_research_subscribe_to_time_synchronization_data(_localEyeTracker.et, TimeSyncCallback, link);
        break;
    case Titta::Stream::Positioning:
        result = tobii_research_subscribe_to_user_position_guide(_localEyeTracker.et, PositioningCallback, link);
        break;
    default:
        throw std::invalid_argument("Invalid LSL callback type");
    }
    if (result != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Cannot subscribe to " + Titta::streamToString(stream_), result);
    registered = true;
}
void Sender::receiveSample(const TobiiResearchGazeData* gaze_data_, const TobiiResearchEyeOpennessData* openness_data_)
{
    auto& out = outlet(Titta::Stream::Gaze);
    std::lock_guard lock(out.mutex);
    if (gaze_data_)
    {
        if (!out.sending || !out.merge)
            _unpairedGaze = gaze_data_->device_time_stamp;
        else if (_unpairedGaze && gaze_data_->device_time_stamp <= *_unpairedGaze)
            _unpairedGaze.reset();      // the eye tracker's clock was reset
    }
    if (!out.sending || (openness_data_ && !out.merge))
        return;
    // Eye openness arriving after its gaze was already sent or skipped would
    // become a second sample with the same timestamp
    if (openness_data_ && _unpairedGaze && openness_data_->device_time_stamp <= *_unpairedGaze)
        return;
    titta_buffer::assemble(_gazeStaging, out.merge, gaze_data_, openness_data_,
        [this](const Titta::gaze& sample) { pushSample(sample); });
}

void Sender::pushSample(const Titta::gaze& sample_)
{
    using lsl_inlet_type = TittaStreamToLSLInletType_t<Titta::Stream::Gaze>;
    using data_t = LSLChannelFormatToCppType_t<LSLInletTypeToChannelFormat_v<lsl_inlet_type>>;

    const data_t sample[LSLInletTypeNumSamples_v<lsl_inlet_type>] = {
        sample_.left_eye.gaze_point.position_on_display_area.x, sample_.left_eye.gaze_point.position_on_display_area.y,
        sample_.left_eye.gaze_point.position_in_user_coordinates.x, sample_.left_eye.gaze_point.position_in_user_coordinates.y, sample_.left_eye.gaze_point.position_in_user_coordinates.z,
        static_cast<data_t>(sample_.left_eye.gaze_point.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.left_eye.gaze_point.available),
        sample_.left_eye.pupil.diameter,
        static_cast<data_t>(sample_.left_eye.pupil.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.left_eye.pupil.available),
        sample_.left_eye.gaze_origin.position_in_user_coordinates.x, sample_.left_eye.gaze_origin.position_in_user_coordinates.y, sample_.left_eye.gaze_origin.position_in_user_coordinates.z,
        static_cast<data_t>(sample_.left_eye.gaze_origin.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.left_eye.gaze_origin.available),
        sample_.left_eye.eye_openness.diameter,
        static_cast<data_t>(sample_.left_eye.eye_openness.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.left_eye.eye_openness.available),

        sample_.right_eye.gaze_point.position_on_display_area.x, sample_.right_eye.gaze_point.position_on_display_area.y,
        sample_.right_eye.gaze_point.position_in_user_coordinates.x, sample_.right_eye.gaze_point.position_in_user_coordinates.y, sample_.right_eye.gaze_point.position_in_user_coordinates.z,
        static_cast<data_t>(sample_.right_eye.gaze_point.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.right_eye.gaze_point.available),
        sample_.right_eye.pupil.diameter,
        static_cast<data_t>(sample_.right_eye.pupil.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.right_eye.pupil.available),
        sample_.right_eye.gaze_origin.position_in_user_coordinates.x, sample_.right_eye.gaze_origin.position_in_user_coordinates.y, sample_.right_eye.gaze_origin.position_in_user_coordinates.z,
        static_cast<data_t>(sample_.right_eye.gaze_origin.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.right_eye.gaze_origin.available),
        sample_.right_eye.eye_openness.diameter,
        static_cast<data_t>(sample_.right_eye.eye_openness.validity == TOBII_RESEARCH_VALIDITY_VALID),static_cast<data_t>(sample_.right_eye.eye_openness.available),

        static_cast<data_t>(sample_.device_time_stamp) / 1'000'000.
    };
    outlet(Titta::Stream::Gaze).stream->push_sample(sample, static_cast<double>(clock::fromTobii(sample_.system_time_stamp)) / 1'000'000.);
}
void Sender::pushSample(const Titta::extSignal& sample_)
{
    using lsl_inlet_type = TittaStreamToLSLInletType_t<Titta::Stream::ExtSignal>;
    using data_t = LSLChannelFormatToCppType_t<LSLInletTypeToChannelFormat_v<lsl_inlet_type>>;

    const data_t sample[LSLInletTypeNumSamples_v<lsl_inlet_type>] = {
        sample_.device_time_stamp, sample_.system_time_stamp, sample_.value, sample_.change_type
    };
    outlet(Titta::Stream::ExtSignal).stream->push_sample(sample, static_cast<double>(clock::fromTobii(sample_.system_time_stamp)) / 1'000'000.);
}
void Sender::pushSample(const Titta::timeSync& sample_)
{
    using lsl_inlet_type = TittaStreamToLSLInletType_t<Titta::Stream::TimeSync>;
    using data_t = LSLChannelFormatToCppType_t<LSLInletTypeToChannelFormat_v<lsl_inlet_type>>;

    const data_t sample[LSLInletTypeNumSamples_v<lsl_inlet_type>] = {
        sample_.system_request_time_stamp, sample_.device_time_stamp, sample_.system_response_time_stamp
    };
    outlet(Titta::Stream::TimeSync).stream->push_sample(sample, static_cast<double>(clock::fromTobii(sample_.system_request_time_stamp)) / 1'000'000.);
}
void Sender::pushSample(const Titta::positioning& sample_)
{
    using lsl_inlet_type = TittaStreamToLSLInletType_t<Titta::Stream::Positioning>;
    using data_t = LSLChannelFormatToCppType_t<LSLInletTypeToChannelFormat_v<lsl_inlet_type>>;

    const data_t sample[LSLInletTypeNumSamples_v<lsl_inlet_type>] = {
        sample_.left_eye.user_position.x, sample_.left_eye.user_position.y, sample_.left_eye.user_position.z,
        static_cast<float>(sample_.left_eye.validity == TOBII_RESEARCH_VALIDITY_VALID),
        sample_.right_eye.user_position.x, sample_.right_eye.user_position.y, sample_.right_eye.user_position.z,
        static_cast<float>(sample_.right_eye.validity == TOBII_RESEARCH_VALIDITY_VALID)
    };
    outlet(Titta::Stream::Positioning).stream->push_sample(sample); // this stream doesn't have a timestamp
}

bool Sender::unsubscribe(Titta::Stream stream_)
{
    auto& registered = _registered.at(static_cast<size_t>(stream_));
    if (!registered)
        return true;
    TobiiResearchStatus result;
    switch (stream_)
    {
    case Titta::Stream::Gaze:
        result = tobii_research_unsubscribe_from_gaze_data(_localEyeTracker.et, GazeCallback);
        break;
    case Titta::Stream::EyeOpenness:
        result = tobii_research_unsubscribe_from_eye_openness(_localEyeTracker.et, EyeOpennessCallback);
        break;
    case Titta::Stream::Notification:
        result = tobii_research_unsubscribe_from_notifications(_localEyeTracker.et, notificationCallback);
        break;
    case Titta::Stream::EyeImage:
        result = _imageAsGif
            ? tobii_research_unsubscribe_from_eye_image_as_gif(_localEyeTracker.et, imageCallback<TobiiResearchEyeImageGif>)
            : tobii_research_unsubscribe_from_eye_image(_localEyeTracker.et, imageCallback<TobiiResearchEyeImage>);
        break;
    case Titta::Stream::ExtSignal:
        result = tobii_research_unsubscribe_from_external_signal_data(_localEyeTracker.et, ExtSignalCallback);
        break;
    case Titta::Stream::TimeSync:
        result = tobii_research_unsubscribe_from_time_synchronization_data(_localEyeTracker.et, TimeSyncCallback);
        break;
    case Titta::Stream::Positioning:
        result = tobii_research_unsubscribe_from_user_position_guide(_localEyeTracker.et, PositioningCallback);
        break;
    default:
        return false;
    }
    registered = result != TOBII_RESEARCH_STATUS_OK;
    return !registered;
}

bool Sender::isStreaming(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/) const
{
    return isStreaming(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}
bool Sender::isStreaming(const Titta::Stream stream_) const
{
    _callbackError.check();
    auto& out = outlet(stream_);
    std::lock_guard lock(out.mutex);
    return out.sending && (stream_ != Titta::Stream::EyeOpenness || out.merge);
}

void Sender::stop(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/)
{
    stop(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}

void Sender::stop(const Titta::Stream stream_)
{
    std::lock_guard control(_control);
    stopOutlet(outletType(stream_));
    _callbackError.check();
}

void Sender::stopOutlet(Titta::Stream stream_)
{
    auto& out = outlet(stream_);
    std::lock_guard lock(out.mutex);
    if (stream_ == Titta::Stream::Gaze)
        flushGaze();
    out.sending = false;
}

// Called with the gaze outlet locked, including during teardown. Eye openness
// still waiting for its gaze is dropped: that gaze may yet be sent by itself.
void Sender::flushGaze() noexcept
{
    try
    {
        for (const auto& sample : _gazeStaging)
        {
            if (!sample.left_eye.gaze_origin.available)
                continue;
            _unpairedGaze = sample.device_time_stamp;
            pushSample(sample);
        }
    }
    catch (...) { _callbackError.capture(); }
    _gazeStaging.clear();
}

void Sender::destroy(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/)
{
    destroy(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}

void Sender::destroy(const Titta::Stream stream_)
{
    std::lock_guard control(_control);
    const auto type = outletType(stream_);
    stopOutlet(type);
    if (type == Titta::Stream::Gaze)
        unsubscribe(Titta::Stream::EyeOpenness);
    unsubscribe(type);
    auto& out = outlet(type);
    std::lock_guard lock(out.mutex);
    out.stream.reset();
    if (type == Titta::Stream::EyeImage)
        std::vector<uint8_t>().swap(_imageBuffer);
    out.merge = false;
}
}

/* inlet stuff starts here */
namespace
{
inline int64_t timeStampSecondsToUs(double ts_)
{
    return std::llround(ts_ * 1'000'000);
}
Titta::Stream getInletTypeImpl(TittaLSL::Receiver::AllInlets& inlet_)
{
    return std::visit(
        [] <typename T>(TittaLSL::Receiver::Inlet<T>&) {
        return LSLInletTypeToTittaStream_v<T>;
    }
    , inlet_);
}

lsl::stream_inlet& getLSLInlet(TittaLSL::Receiver::AllInlets& inlet_)
{
    return std::visit(
        [](auto& in_) -> lsl::stream_inlet& {
            return in_._lsl_inlet;
        }, inlet_);
}

// helpers to make the below generic
template <typename DataType>
read_lock  lockForReading(TittaLSL::Receiver::Inlet<DataType>& inlet_) { return  read_lock(inlet_._mutex); }
template <typename DataType>
write_lock lockForWriting(TittaLSL::Receiver::Inlet<DataType>& inlet_) { return write_lock(inlet_._mutex); }
template <typename DataType>
std::vector<DataType>& getBuffer(TittaLSL::Receiver::Inlet<DataType>& inlet_)
{
    return inlet_._buffer;
}
template <class T>
auto sampleRange(std::vector<T>& buf, int64_t start, int64_t end, bool local)
{
    return titta_buffer::timeRange(buf, start, end, local ? &T::localSystemTimeStamp : &T::remoteSystemTimeStamp);
}
template <typename DataType>
void clearVec(TittaLSL::Receiver::Inlet<DataType>& inlet_, const int64_t timeStart_, const int64_t timeEnd_, const bool timeIsLocalTime_)
{
    auto l = lockForWriting(inlet_);  // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
    auto& buf = getBuffer(inlet_);
    titta_buffer::clear(buf, sampleRange(buf, timeStart_, timeEnd_, timeIsLocalTime_));
}
}

namespace TittaLSL
{
Receiver::Receiver(std::string streamSourceID_, const std::optional<size_t> initialBufferSize_, const std::optional<bool> startListening_)
{
    if (streamSourceID_.empty())
        throw std::runtime_error("TittaLSL::cpp::Receiver: must specify stream source ID, cannot be empty");

    // find stream with specified source ID
    const auto streams = lsl::resolve_stream("source_id", streamSourceID_, 1, 2.);
    if (streams.empty())
        throw std::runtime_error(string_format("TittaLSL::cpp::Receiver: stream with source ID %s could not be found", streamSourceID_.c_str()));
    else if (streams.size()>1)
        throw std::runtime_error(string_format("TittaLSL::cpp::Receiver: more than one stream with source ID %s found", streamSourceID_.c_str()));

    create(streams[0], initialBufferSize_, startListening_);
}
Receiver::Receiver(lsl::stream_info streamInfo_, std::optional<size_t> initialBufferSize_, std::optional<bool> doStartRecording_)
{
    create(std::move(streamInfo_), initialBufferSize_, doStartRecording_);
}
void Receiver::create(lsl::stream_info streamInfo_, std::optional<size_t> initialBufferSize_, std::optional<bool> doStartListening_)
{
    // deal with default arguments
    const auto doStartRecording = doStartListening_.value_or(defaults::createStartsRecording);

    if (!streamInfo_.source_id().starts_with("TittaLSL:Tobii_"))
        throw std::runtime_error(string_format("TittaLSL::cpp::Receiver: stream %s (source_id: %s) is not an TittaLSL stream, cannot be used.", streamInfo_.name().c_str(), streamInfo_.source_id().c_str()));

    auto makeInlet = [&]<class T>(size_t capacity)
    {
        if (streamInfo_.channel_count() != LSLInletTypeNumSamples_v<T> ||
            streamInfo_.channel_format() != LSLInletTypeToChannelFormat_v<T>)
            throw std::runtime_error("Unexpected channel count or format for TittaLSL " + streamInfo_.type());
        _inlet = std::make_unique<AllInlets>(std::in_place_type<Inlet<T>>, streamInfo_);
        auto& inlet = getInlet<T>();
        inlet._buffer.reserve(initialBufferSize_.value_or(capacity));
        inlet._correction = inlet._lsl_inlet.time_correction(5.);
    };
    const auto sType = streamInfo_.type();
    if (sType =="Gaze")
    {
        makeInlet.operator()<gaze>(defaults::gazeBufSize);
    }
    else if (sType == "Notification")
    {
        makeInlet.operator()<notification>(128);
    }
    else if (sType == "EyeImage")
    {
        makeInlet.operator()<eyeImage>(256);
    }
    else if (sType == "TTL")
    {
        makeInlet.operator()<extSignal>(defaults::extSignalBufSize);
    }
    else if (sType == "TimeSync")
    {
        makeInlet.operator()<timeSync>(defaults::timeSyncBufSize);
    }
    else if (sType == "Positioning")
    {
        makeInlet.operator()<positioning>(defaults::positioningBufSize);
    }
    else
        throw std::runtime_error(string_format("TittaLSL::cpp::Receiver: stream %s (source_id: %s) has type %s, which is not understood.", streamInfo_.name().c_str(), streamInfo_.source_id().c_str(), sType.c_str()));

    if (doStartRecording)
        start();
}
Receiver::~Receiver()
{
    try { stop(); }
    catch (...) {} // An inlet may have disappeared during shutdown.
}

template <typename DataType>
void TittaLSL::Receiver::checkInletType() const
{
    if (!std::holds_alternative<TittaLSL::Receiver::Inlet<DataType>>(*_inlet))
    {
        const auto wanted = LSLInletTypeToTittaStream_v<DataType>;
        const auto actual = getInletTypeImpl(*_inlet);
        throw std::runtime_error(string_format("TittaLSL::cpp::Receiver: Inlet should be of type %s, but instead was of type %s. Fatal error", Titta::streamToString(wanted).c_str(), Titta::streamToString(actual).c_str()));
    }
}

template <typename DataType>
TittaLSL::Receiver::Inlet<DataType>& Receiver::getInlet() const
{
    checkInletType<DataType>();

    return std::get<Inlet<DataType>>(*_inlet);
}

std::vector<lsl::stream_info> Receiver::GetStreams(std::string stream_, const std::optional<double> timeout_, const bool snake_case_on_stream_not_found)
{
    if (!stream_.empty())
        return GetStreams(Titta::stringToStream(std::move(stream_), snake_case_on_stream_not_found), timeout_);
    else
        return GetStreams(std::nullopt, timeout_);
}
std::vector<lsl::stream_info> Receiver::GetStreams(const std::optional<Titta::Stream> stream_, const std::optional<double> timeout_)
{
    // deal with default arguments
    const auto timeout = timeout_.value_or(1.);

    std::vector<lsl::stream_info> streams;
    if (stream_.has_value())
    {
        const auto streamName = string_format("Tobii_%s", Titta::streamToString(outletType(*stream_)).c_str());
        streams = lsl::resolve_stream("name", streamName, 0, timeout);
    }
    else
        streams = lsl::resolve_streams(timeout);
    std::erase_if(streams, [](const auto& info) { return !info.source_id().starts_with("TittaLSL:Tobii_"); });
    return streams;
}

Titta::Stream Receiver::getType() const
{
    return getInletTypeImpl(*_inlet);
}

lsl::stream_info Receiver::getInfo() const
{
    std::lock_guard control(_control);
    return getLSLInlet(*_inlet).info(2.);
}

void Receiver::start()
{
    std::lock_guard control(_control);
    if (!_stopped)
        return;
    stopWorker(); // reap a worker that exited on stream loss
    _workerError.check();
    auto& stream = getLSLInlet(*_inlet);
    if (_needNewInlet)
    {
        // An LSL inlet does not receive data anymore once its stream has been
        // closed, so to restart make a new inlet connected to the same stream.
        std::visit([](auto& inlet)
        {
            auto newInlet        = inlet.connect();
            inlet._correction    = newInlet.time_correction(5.);
            inlet._lsl_inlet     = std::move(newInlet);
        }, *_inlet);
        _needNewInlet = false;
    }
    stream.open_stream(5.);
    _stopped = false;
    try
    {
        std::visit([this]<class T>(Inlet<T>&) {
            _recorder = std::thread([this] {
                try { recorderThreadFunc<T>(); }
                catch (...) { _workerError.capture(); }
                _stopped = true;
            });
        }, *_inlet);
    }
    catch (...)
    {
        _stopped = true;
        stream.close_stream();
        _needNewInlet = true;
        throw;
    }
}

bool Receiver::isRecording() const
{
    std::lock_guard control(_control);
    _workerError.check();
    return !_stopped;
}

template <typename DataType>
void Receiver::recorderThreadFunc()
{
    using data_t = typename SampleType<DataType>::type;
    constexpr size_t numElem = LSLInletTypeNumSamples_v<DataType>;
    using array_t = data_t[numElem];
    auto& inlet = getInlet<DataType>();
    auto& lastTCorr = inlet._correction;
    while (!_stopped)
    {
        array_t sample{};
        double remoteT = 0.;
        double tCorr = 0.;
        try
        {
            if constexpr (std::is_same_v<DataType, eyeImage>)
                remoteT = binary::pull(inlet._lsl_inlet, sample[0], image::decode);
            else if constexpr (std::is_same_v<DataType, notification>)
                remoteT = binary::pull(inlet._lsl_inlet, sample[0], notifications::decode);
            else
                remoteT = inlet._lsl_inlet.template pull_sample<data_t, numElem>(sample, 0.1);
        }
        catch (const lsl::lost_error&)
        {
            break;
        }
        if (remoteT <= 0.)
            // no new sample available
            continue;

        try
        {
            tCorr = inlet._lsl_inlet.time_correction(0);
        }
        catch (const lsl::timeout_error&)
        {
            tCorr = lastTCorr;
        }
        catch (const lsl::lost_error&)
        {
            break;
        }
        lastTCorr = tCorr;
        // time_correction() maps to the LSL clock of this computer. Local times are Tobii system times
        tCorr -= static_cast<double>(clock::offset()) / 1'000'000.;

        // now parse into type
        auto l = lockForWriting(inlet);
        if constexpr (LSLInletTypeToChannelFormat_v<DataType> == lsl::cf_string)
        {
            inlet._buffer.push_back({std::move(sample[0]), timeStampSecondsToUs(remoteT),
                timeStampSecondsToUs(remoteT + tCorr)});
        }
        else if constexpr (std::is_same_v<DataType, TittaLSL::Receiver::gaze>)
        {
            data_t* ptr = sample;
            inlet._buffer.emplace_back(TittaLSL::Receiver::gaze{
                {
                    {   // left eye
                        {   // gazePoint
                            {   // position_on_display_area
                                static_cast<float>(*ptr++), static_cast<float>(*ptr++)
                            },
                            {   // position_in_user_coordinates
                                static_cast<float>(*ptr++), static_cast<float>(*ptr++), static_cast<float>(*ptr++)
                            },
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                        {   // pupilData
                            static_cast<float>(*ptr++),
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                        {   // gazeOrigin
                            {   // position_in_user_coordinates
                                static_cast<float>(*ptr++), static_cast<float>(*ptr++), static_cast<float>(*ptr++)
                            },
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                        {   // eyeOpenness
                            static_cast<float>(*ptr++),
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                    },
                    // right eye
                    {
                        {   // gazePoint
                            {   // position_on_display_area
                                static_cast<float>(*ptr++), static_cast<float>(*ptr++)
                            },
                            {   // position_in_user_coordinates
                                static_cast<float>(*ptr++), static_cast<float>(*ptr++), static_cast<float>(*ptr++)
                            },
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                        {   // pupilData
                            static_cast<float>(*ptr++),
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                        {   // gazeOrigin
                            {   // position_in_user_coordinates
                                static_cast<float>(*ptr++), static_cast<float>(*ptr++), static_cast<float>(*ptr++)
                            },
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                        {   // eyeOpenness
                            static_cast<float>(*ptr++),
                            *ptr++ == 1. ? TOBII_RESEARCH_VALIDITY_VALID : TOBII_RESEARCH_VALIDITY_INVALID,
                            *ptr++ == 1.
                        },
                    },
                    // device time
                    timeStampSecondsToUs(*ptr),
                    // system timestamp, transmitted as remote time
                    timeStampSecondsToUs(remoteT),
                },
            timeStampSecondsToUs(remoteT),
            timeStampSecondsToUs(remoteT + tCorr)
            });
        }
        else if constexpr (std::is_same_v<DataType, TittaLSL::Receiver::extSignal>)
        {
            data_t* ptr = sample;
            inlet._buffer.emplace_back(TittaLSL::Receiver::extSignal{
                {
                    *ptr++, *ptr++, static_cast<uint32_t>(*ptr++), *ptr==TOBII_RESEARCH_EXTERNAL_SIGNAL_VALUE_CHANGED? TOBII_RESEARCH_EXTERNAL_SIGNAL_VALUE_CHANGED: *ptr == TOBII_RESEARCH_EXTERNAL_SIGNAL_INITIAL_VALUE? TOBII_RESEARCH_EXTERNAL_SIGNAL_INITIAL_VALUE: TOBII_RESEARCH_EXTERNAL_SIGNAL_CONNECTION_RESTORED
                },
                timeStampSecondsToUs(remoteT),
                timeStampSecondsToUs(remoteT + tCorr)
            });
        }
        else if constexpr (std::is_same_v<DataType, TittaLSL::Receiver::timeSync>)
        {
            data_t* ptr = sample;
            inlet._buffer.emplace_back(TittaLSL::Receiver::timeSync{
                {
                    *ptr++, *ptr++, *ptr
                },
                timeStampSecondsToUs(remoteT),
                timeStampSecondsToUs(remoteT + tCorr)
            });
        }
        else if constexpr (std::is_same_v<DataType, TittaLSL::Receiver::positioning>)
        {
            data_t* ptr = sample;
            inlet._buffer.emplace_back(TittaLSL::Receiver::positioning{
                {
                    // left eye
                    {
                        {*ptr++, *ptr++, *ptr++},
                        *ptr++ == 1.f ? TOBII_RESEARCH_VALIDITY_VALID: TOBII_RESEARCH_VALIDITY_INVALID
                    },
                    // right eye
                    {
                        {*ptr++, *ptr++, *ptr++},
                        *ptr   == 1.f ? TOBII_RESEARCH_VALIDITY_VALID: TOBII_RESEARCH_VALIDITY_INVALID
                    }
                },
                timeStampSecondsToUs(remoteT),
                timeStampSecondsToUs(remoteT + tCorr)
            });
        }
    }
}


template <typename DataType>
std::vector<DataType> Receiver::consumeN(const std::optional<size_t> NSamp_, const std::optional<Titta::BufferSide> side_)
{
    _workerError.check();
    // deal with default arguments
    const auto N    = NSamp_.value_or(defaults::consumeNSamp);
    const auto side = side_ .value_or(defaults::consumeSide);

    auto& inlet = getInlet<DataType>();
    auto l      = lockForWriting(inlet);  // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
    auto& buf   = getBuffer(inlet);

    return titta_buffer::consume(buf, titta_buffer::countRange(buf, N, side));
}
template <typename DataType>
std::vector<DataType> Receiver::consumeTimeRange(const std::optional<int64_t> timeStart_, const std::optional<int64_t> timeEnd_, const std::optional<bool> timeIsLocalTime_)
{
    _workerError.check();
    // deal with default arguments
    const auto timeStart        = timeStart_      .value_or(defaults::consumeTimeRangeStart);
    const auto timeEnd          = timeEnd_        .value_or(defaults::consumeTimeRangeEnd);
    const auto timeIsLocalTime  = timeIsLocalTime_.value_or(defaults::timeIsLocalTime);

    auto& inlet = getInlet<DataType>();
    auto l      = lockForWriting(inlet);  // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
    auto& buf   = getBuffer(inlet);

    return titta_buffer::consume(buf, sampleRange(buf, timeStart, timeEnd, timeIsLocalTime));
}

template <typename DataType>
std::vector<DataType> Receiver::peekN(const std::optional<size_t> NSamp_, const std::optional<Titta::BufferSide> side_)
{
    _workerError.check();
    // deal with default arguments
    const auto N    = NSamp_.value_or(defaults::peekNSamp);
    const auto side = side_ .value_or(defaults::peekSide);

    auto& inlet = getInlet<DataType>();
    auto l      = lockForReading(inlet);
    auto& buf   = getBuffer(inlet);

    return titta_buffer::peek(titta_buffer::countRange(buf, N, side));
}
template <typename DataType>
std::vector<DataType> Receiver::peekTimeRange(const std::optional<int64_t> timeStart_, const std::optional<int64_t> timeEnd_, const std::optional<bool> timeIsLocalTime_)
{
    _workerError.check();
    // deal with default arguments
    auto timeStart       = timeStart_      .value_or(defaults::peekTimeRangeStart);
    auto timeEnd         = timeEnd_        .value_or(defaults::peekTimeRangeEnd);
    auto timeIsLocalTime = timeIsLocalTime_.value_or(defaults::timeIsLocalTime);

    auto& inlet     = getInlet<DataType>();
    auto l          = lockForReading(inlet);
    auto& buf       = getBuffer(inlet);

    return titta_buffer::peek(sampleRange(buf, timeStart, timeEnd, timeIsLocalTime));
}

void Receiver::clear()
{
    // visit with generic lambda so we get the inlet, lock and cal clear() on its buffer
    const auto stream = getType();
    if (stream == Titta::Stream::Positioning)
    {
        auto& inlet = getInlet<TittaLSL::Receiver::positioning>();
        auto l      = lockForWriting(inlet);    // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
        auto& buf   = getBuffer(inlet);
        if (std::empty(buf))
            return;
        buf.clear();
    }
    else
        clearTimeRange();
}
void Receiver::clearTimeRange(const std::optional<int64_t> timeStart_, const std::optional<int64_t> timeEnd_, const std::optional<bool> timeIsLocalTime_)
{
    // deal with default arguments
    const auto timeStart        = timeStart_      .value_or(defaults::clearTimeRangeStart);
    const auto timeEnd          = timeEnd_        .value_or(defaults::clearTimeRangeEnd);
    const auto timeIsLocalTime  = timeIsLocalTime_.value_or(defaults::timeIsLocalTime);

    // visit with templated lambda that allows us to get the data type, then
    // check if type is positioning, error, else forward. May need to split in two
    // overloaded lambdas actually, first for positioning, then templated generic
    switch (getType())
    {
        case Titta::Stream::Gaze:
        case Titta::Stream::EyeOpenness:
            clearVec(getInlet<TittaLSL::Receiver::gaze>(), timeStart, timeEnd, timeIsLocalTime);
            break;
        case Titta::Stream::Notification:
            clearVec(getInlet<TittaLSL::Receiver::notification>(), timeStart, timeEnd, timeIsLocalTime);
            break;
        case Titta::Stream::EyeImage:
            clearVec(getInlet<TittaLSL::Receiver::eyeImage>(), timeStart, timeEnd, timeIsLocalTime);
            break;
        case Titta::Stream::ExtSignal:
            clearVec(getInlet<TittaLSL::Receiver::extSignal>(), timeStart, timeEnd, timeIsLocalTime);
            break;
        case Titta::Stream::TimeSync:
            clearVec(getInlet<TittaLSL::Receiver::timeSync>(), timeStart, timeEnd, timeIsLocalTime);
            break;
        case Titta::Stream::Positioning:
            throw std::runtime_error("Titta::cpp::Receiver::clearTimeRange: not supported for the positioning stream.");
            break;
    }
}

void Receiver::stop(const std::optional<bool> clearBuffer_)
{
    std::lock_guard control(_control);
    // deal with default arguments
    const auto clearBuffer = clearBuffer_.value_or(defaults::stopBufferEmpties);

    stopWorker();

    // clean up if wanted
    if (clearBuffer)
        clear();
}

void Receiver::stopWorker()
{
    if (!_recorder.joinable())
        return;
    _stopped = true;
    _recorder.join();
    auto& stream = getLSLInlet(*_inlet);
    stream.close_stream();
    stream.flush();
    _needNewInlet = true;
}

// gaze data (including eye openness), instantiate templated functions
template std::vector<TittaLSL::Receiver::gaze> Receiver::consumeN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::gaze> Receiver::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);
template std::vector<TittaLSL::Receiver::gaze> Receiver::peekN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::gaze> Receiver::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);

// external signals, instantiate templated functions
template std::vector<TittaLSL::Receiver::notification> Receiver::consumeN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::notification> Receiver::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);
template std::vector<TittaLSL::Receiver::notification> Receiver::peekN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::notification> Receiver::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);
template std::vector<TittaLSL::Receiver::eyeImage> Receiver::consumeN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::eyeImage> Receiver::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);
template std::vector<TittaLSL::Receiver::eyeImage> Receiver::peekN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::eyeImage> Receiver::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);
template std::vector<TittaLSL::Receiver::extSignal> Receiver::consumeN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::extSignal> Receiver::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);
template std::vector<TittaLSL::Receiver::extSignal> Receiver::peekN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::extSignal> Receiver::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);

// time sync data, instantiate templated functions
template std::vector<TittaLSL::Receiver::timeSync> Receiver::consumeN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::timeSync> Receiver::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);
template std::vector<TittaLSL::Receiver::timeSync> Receiver::peekN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
template std::vector<TittaLSL::Receiver::timeSync> Receiver::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, std::optional<bool> timeIsLocalTime_);

// positioning data, instantiate templated functions
// NB: positioning data does not have timestamps, so the Time Range version of the below functions are not defined for the positioning stream
template std::vector<TittaLSL::Receiver::positioning> Receiver::consumeN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
//template std::vector<TittaLSL::Receiver::positioning> Receiver::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
template std::vector<TittaLSL::Receiver::positioning> Receiver::peekN(std::optional<size_t> NSamp_, std::optional<Titta::BufferSide> side_);
//template std::vector<TittaLSL::Receiver::positioning> Receiver::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
}
