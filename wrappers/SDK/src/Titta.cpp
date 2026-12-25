#include "Titta/Titta.h"
#include "Titta/sample_buffer.h"
#include "Titta/buffer_defaults.h"
#include <algorithm>
#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <iterator>
#include <limits>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <stdexcept>
#include <string>
#include <thread>
#include <type_traits>
#include <utility>
#include <vector>

#include "Titta/utils.h"

namespace
{
    // default argument values
    namespace defaults
    {
        using namespace titta_buffer::defaults;
        constexpr bool                  doErrorWhenCheckCallMode  = false;
        constexpr bool                  forceExitCalibrationMode  = false;

        constexpr size_t                sampleBufSize             = 2<<19;        // about half an hour at 600Hz

        constexpr size_t                eyeImageBufSize           = 2<<11;        // about seven minutes at 2*5Hz
        constexpr bool                  eyeImageAsGIF             = false;

        constexpr size_t                notificationBufSize       = 2<<6;

        constexpr size_t                logBufSize                = 2<<8;
        constexpr bool                  logBufClear               = true;
    }

    struct StreamName
    {
        Titta::Stream stream;
        const char* camel;
        const char* snake;
    };
    constexpr StreamName streamNames[] = {
        {Titta::Stream::Gaze,         "gaze",           "gaze"},
        {Titta::Stream::EyeOpenness,  "eyeOpenness",    "eye_openness"},
        {Titta::Stream::EyeImage,     "eyeImage",       "eye_image"},
        {Titta::Stream::ExtSignal,    "externalSignal", "external_signal"},
        {Titta::Stream::TimeSync,     "timeSync",       "time_sync"},
        {Titta::Stream::Positioning,  "positioning",    "positioning"},
        {Titta::Stream::Notification, "notification",   "notification"}
    };

    // Serialize subscriptions and instance lifetime independently of the callback lock.
    std::mutex loggingControl;
    std::vector<Titta*> instances;
}

Titta::Stream Titta::stringToStream(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/)
{
    for (const auto& entry : streamNames)
        if (stream_ == entry.camel || stream_ == entry.snake)
            return entry.stream;
    throw std::invalid_argument("Titta::cpp: Requested stream \"" + stream_ + "\" is not recognized. Supported streams are: " + getAllStreamsString("\"", snake_case_on_stream_not_found));
}

std::string Titta::streamToString(Titta::Stream stream_, const bool snakeCase_ /*= false*/)
{
    for (const auto& entry : streamNames)
        if (entry.stream == stream_)
            return snakeCase_ ? entry.snake : entry.camel;
    throw std::invalid_argument("Unknown stream");
}

std::vector<std::string> Titta::getAllStreams(const bool snakeCase_ /*= false*/)
{
    std::vector<std::string> out;
    out.reserve(std::size(streamNames));
    for (const auto& entry : streamNames)
        out.emplace_back(snakeCase_ ? entry.snake : entry.camel);
    return out;
}

std::string Titta::getAllStreamsString(const char* quoteChar_ /*= "\""*/, const bool snakeCase_ /*= false*/)
{
    std::string out;
    for (const auto& entry : streamNames)
    {
        if (!out.empty())
            out += ", ";
        out += quoteChar_;
        out += snakeCase_ ? entry.snake : entry.camel;
        out += quoteChar_;
    }
    return out;
}


Titta::BufferSide Titta::stringToBufferSide(std::string bufferSide_)
{
    if (bufferSide_ == "start") return BufferSide::Start;
    if (bufferSide_ == "end") return BufferSide::End;
    throw std::invalid_argument("Unknown buffer side " + bufferSide_ + ". Expected start or end.");
}

std::string Titta::bufferSideToString(Titta::BufferSide bufferSide_)
{
    if (bufferSide_ == BufferSide::Start) return "start";
    if (bufferSide_ == BufferSide::End) return "end";
    throw std::invalid_argument("Unknown buffer side");
}

std::vector<std::string> Titta::getAllBufferSides()
{
    using val_t = std::underlying_type_t<Titta::BufferSide>;
    std::vector<std::string> out;

    for (auto val = static_cast<val_t>(Titta::BufferSide::Start); val < static_cast<val_t>(Titta::BufferSide::Last); val++)
        out.push_back(Titta::bufferSideToString(static_cast<Titta::BufferSide>(val)));

    return out;
}

std::string Titta::getAllBufferSidesString(const char* quoteChar_ /*= "\""*/)
{
    std::string out;
    bool first = true;
    for (auto const& s : Titta::getAllBufferSides())
    {
        if (first)
            first = false;
        else
            out += ", ";
        out += quoteChar_ + s + quoteChar_;
    }
    return out;
}

// The SDK keeps one subscription per eye tracker and callback function. When
// multiple Titta instances are connected to the same eye tracker they therefore
// have to share a subscription, else stopping a stream for one instance also
// stops it for the others. All instances that want data from a subscription are
// registered here, and the callbacks pass the data on to each of them.
struct TittaSubscription
{
    enum class Kind { Gaze, EyeOpenness, EyeImage, EyeImageGif, ExtSignal, TimeSync, Positioning, StreamError, Notification };

    using Unsubscribe = TobiiResearchStatus (*)(TobiiResearchEyeTracker*);

    // sdkSubscribe is called as sdkSubscribe(eyeTracker, userData)
    template <class F>
    static TobiiResearchStatus add(Titta* instance_, const Kind kind_, F&& sdkSubscribe)
    {
        auto& reg = registry();
        std::lock_guard control(reg.control);
        auto& sub = reg.subscriptions[{instance_->_logSerial, kind_}];
        if (sub.retryUnsubscribe)
        {
            // An earlier unsubscribe failed, so it is not known whether the SDK still
            // delivers data. Subscribe anew instead of relying on the old subscription.
            sub.retryUnsubscribe(sub.et);
            sub.retryUnsubscribe = nullptr;
            sub.active           = false;
            sub.forgetExtSignal();
        }
        sub.join(instance_);
        if (sub.active)
            return TOBII_RESEARCH_STATUS_OK;
        const TobiiResearchStatus status = sdkSubscribe(instance_->_eyeTracker.et, &sub);
        if (status == TOBII_RESEARCH_STATUS_OK)
        {
            sub.active = true;
            sub.et     = instance_->_eyeTracker.et;
        }
        else
            sub.setReceiver(instance_, false);
        return status;
    }
    // When this returns success, no callback is or will be accessing the instance for this kind.
    static TobiiResearchStatus remove(Titta* instance_, const Kind kind_, const Unsubscribe sdkUnsubscribe)
    {
        auto& reg = registry();
        std::lock_guard control(reg.control);
        auto& sub = reg.subscriptions[{instance_->_logSerial, kind_}];
        if (!sub.setReceiver(instance_, false) || !sub.receivers.empty() || !sub.active)
            return TOBII_RESEARCH_STATUS_OK;
        // NB: the receivers lock is not held here, so that a callback that is currently running can finish
        const TobiiResearchStatus status = sdkUnsubscribe(sub.et);
        if (status == TOBII_RESEARCH_STATUS_OK)
        {
            sub.active           = false;
            sub.retryUnsubscribe = nullptr;
            sub.forgetExtSignal();
        }
        else
        {
            sub.retryUnsubscribe = sdkUnsubscribe;
            sub.setReceiver(instance_, true);
        }
        return status;
    }
    // make sure no callback uses this instance anymore, also when unsubscribing failed
    static void forget(Titta* instance_)
    {
        auto& reg = registry();
        std::lock_guard control(reg.control);
        for (auto& [key, sub] : reg.subscriptions)
            sub.setReceiver(instance_, false);
    }
    // pass callback data on to all receivers
    template <class F>
    static void dispatch(void* user_data_, F&& deliver)
    {
        if (!user_data_)
            return;
        auto& sub = *static_cast<TittaSubscription*>(user_data_);
        auto l = read_lock(sub.mutex);
        for (auto* instance : sub.receivers)
        {
            try { deliver(*instance); }
            catch (...) { instance->_callbackError.capture(); }
        }
    }
    // The SDK reports the current value of the external signal only when subscribing.
    // Remember the last value for instances that join later, see join().
    static void dispatchExtSignal(void* user_data_, const TobiiResearchExternalSignalData& signal_)
    {
        if (!user_data_)
            return;
        auto& sub = *static_cast<TittaSubscription*>(user_data_);
        // exclusive, so that an instance that is joining gets this value exactly once
        auto l = write_lock(sub.mutex);
        sub.lastExtSignal = signal_;
        for (auto* instance : sub.receivers)
            deliverExtSignal(*instance, signal_);
    }

private:
    static void deliverExtSignal(Titta& instance_, const TobiiResearchExternalSignalData& signal_)
    {
        try
        {
            auto l = instance_.lockForWriting<Titta::extSignal>();
            instance_._extSignal.push_back(signal_);
        }
        catch (...) { instance_._callbackError.capture(); }
    }
    void forgetExtSignal()
    {
        auto l = write_lock(mutex);
        lastExtSignal.reset();
    }
    // add receiver. If it joins a running external signal subscription, provide the current
    // value like the SDK does when subscribing
    void join(Titta* instance_)
    {
        auto l = write_lock(mutex);
        if (std::find(receivers.begin(), receivers.end(), instance_) != receivers.end())
            return;
        auto signal = lastExtSignal;
        if (signal)
        {
            const auto now = Titta::getSystemTimestamp();
            signal->change_type        = TOBII_RESEARCH_EXTERNAL_SIGNAL_INITIAL_VALUE;
            signal->device_time_stamp += now - signal->system_time_stamp;
            signal->system_time_stamp  = now;
        }
        receivers.push_back(instance_);
        if (signal)
            deliverExtSignal(*instance_, *signal);
    }
    struct Registry
    {
        std::mutex control;
        std::map<std::pair<std::string, Kind>, TittaSubscription> subscriptions;    // NB: addresses of map elements are stable
    };
    static Registry& registry()
    {
        // never destroyed, instances may outlive static objects in this file
        static auto& reg = *new Registry;
        return reg;
    }
    // returns true if anything changed
    bool setReceiver(Titta* instance_, const bool receive_)
    {
        auto l = write_lock(mutex);
        const bool isReceiver = std::find(receivers.begin(), receivers.end(), instance_) != receivers.end();
        if (isReceiver == receive_)
            return false;
        if (receive_)
            receivers.push_back(instance_);
        else
            std::erase(receivers, instance_);
        return true;
    }

    mutex_type                  mutex;      // guards receivers and lastExtSignal
    std::vector<Titta*>         receivers;
    std::optional<TobiiResearchExternalSignalData> lastExtSignal;
    bool                        active = false;
    Unsubscribe                 retryUnsubscribe = nullptr; // set if unsubscribing failed
    TobiiResearchEyeTracker*    et = nullptr;
};

// callbacks
void TittaGazeCallback(TobiiResearchGazeData* gaze_data_, void* user_data_)
{
    TittaSubscription::dispatch(user_data_, [&](Titta& instance) { instance.receiveSample(gaze_data_, nullptr); });
}
void TittaEyeOpennessCallback(TobiiResearchEyeOpennessData* openness_data_, void* user_data_)
{
    TittaSubscription::dispatch(user_data_, [&](Titta& instance) { instance.receiveSample(nullptr, openness_data_); });
}
void TittaEyeImageCallback(TobiiResearchEyeImage* eye_image_, void* user_data_)
{
    TittaSubscription::dispatch(user_data_, [&](Titta& instance)
    {
        auto l = instance.lockForWriting<Titta::eyeImage>();
        instance._eyeImages.emplace_back(eye_image_);
    });
}
void TittaEyeImageGifCallback(TobiiResearchEyeImageGif* eye_image_, void* user_data_)
{
    TittaSubscription::dispatch(user_data_, [&](Titta& instance)
    {
        auto l = instance.lockForWriting<Titta::eyeImage>();
        instance._eyeImages.emplace_back(eye_image_);
    });
}
void TittaExtSignalCallback(TobiiResearchExternalSignalData* ext_signal_, void* user_data_)
{
    TittaSubscription::dispatchExtSignal(user_data_, *ext_signal_);
}
void TittaTimeSyncCallback(TobiiResearchTimeSynchronizationData* time_sync_data_, void* user_data_)
{
    TittaSubscription::dispatch(user_data_, [&](Titta& instance)
    {
        auto l = instance.lockForWriting<Titta::timeSync>();
        instance._timeSync.push_back(*time_sync_data_);
    });
}
void TittaPositioningCallback(TobiiResearchUserPositionGuide* position_data_, void* user_data_)
{
    TittaSubscription::dispatch(user_data_, [&](Titta& instance)
    {
        auto l = instance.lockForWriting<Titta::positioning>();
        instance._positioning.push_back(*position_data_);
    });
}
void TittaLogCallback(int64_t system_time_stamp_, TobiiResearchLogSource source_, TobiiResearchLogLevel level_, const char* message_)
try
{
    auto l = write_lock(Titta::_logsMutex);
    Titta::_logMessages.emplace_back(Titta::logMessage(system_time_stamp_, source_, level_, message_));
}
catch (...) { Titta::_logError.capture(); }
void TittaStreamErrorCallback(TobiiResearchStreamErrorData* errorData_, void* user_data_)
try
{
    if (!errorData_)
        return;
    // the log is shared by all instances, so log only once
    bool logged = false;
    TittaSubscription::dispatch(user_data_, [&](const Titta& instance)
    {
        if (std::exchange(logged, true))
            return;
        auto l = write_lock(Titta::_logsMutex);
        Titta::_logMessages.emplace_back(Titta::streamError(instance._logSerial, errorData_->system_time_stamp, errorData_->error, errorData_->source, errorData_->message));
    });
}
catch (...) { Titta::_logError.capture(); }
void TittaNotificationCallback(TobiiResearchNotification* notification_, void* user_data_)
{
    TittaSubscription::dispatch(user_data_, [&](Titta& instance)
    {
        auto l = instance.lockForWriting<Titta::notification>();
        instance._notification.emplace_back(*notification_);
    });
}

namespace
{
    using Kind = TittaSubscription::Kind;

    // eye image helpers
    TobiiResearchStatus doSubscribeEyeImage(Titta* instance_, const bool asGif_)
    {
        if (asGif_)
            return TittaSubscription::add(instance_, Kind::EyeImageGif, [](auto* et, void* data) { return tobii_research_subscribe_to_eye_image_as_gif(et, TittaEyeImageGifCallback, data); });
        else
            return TittaSubscription::add(instance_, Kind::EyeImage   , [](auto* et, void* data) { return tobii_research_subscribe_to_eye_image       (et,    TittaEyeImageCallback, data); });
    }
    TobiiResearchStatus doUnsubscribeEyeImage(Titta* instance_, const bool isGif_)
    {
        if (isGif_)
            return TittaSubscription::remove(instance_, Kind::EyeImageGif, [](auto* et) { return tobii_research_unsubscribe_from_eye_image_as_gif(et, TittaEyeImageGifCallback); });
        else
            return TittaSubscription::remove(instance_, Kind::EyeImage   , [](auto* et) { return tobii_research_unsubscribe_from_eye_image       (et,    TittaEyeImageCallback); });
    }

    // stream error helpers
    TobiiResearchStatus doSubscribeStreamErrors(Titta* instance_)
    {
        return TittaSubscription::add(instance_, Kind::StreamError, [](auto* et, void* data) { return tobii_research_subscribe_to_stream_errors(et, TittaStreamErrorCallback, data); });
    }
    TobiiResearchStatus doUnsubscribeStreamErrors(Titta* instance_)
    {
        return TittaSubscription::remove(instance_, Kind::StreamError, [](auto* et) { return tobii_research_unsubscribe_from_stream_errors(et, TittaStreamErrorCallback); });
    }
}

// info getter static functions
TobiiResearchSDKVersion Titta::getSDKVersion()
{
    TobiiResearchSDKVersion sdk_version;
    const TobiiResearchStatus status = tobii_research_get_sdk_version(&sdk_version);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get Tobii SDK version", status);
    return sdk_version;
}
int64_t Titta::getSystemTimestamp()
{
    int64_t system_time_stamp;
    const TobiiResearchStatus status = tobii_research_get_system_time_stamp(&system_time_stamp);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get Tobii SDK system time", status);
    return system_time_stamp;
}
std::vector<TobiiTypes::eyeTracker> Titta::findAllEyeTrackers()
{
    TobiiResearchEyeTrackers* tobiiTrackers = nullptr;
    const TobiiResearchStatus status = tobii_research_find_all_eyetrackers(&tobiiTrackers);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get eye trackers", status);
    const std::unique_ptr<TobiiResearchEyeTrackers, decltype(&tobii_research_free_eyetrackers)>
        owner(tobiiTrackers, tobii_research_free_eyetrackers);
    std::vector<TobiiTypes::eyeTracker> eyeTrackers;
    eyeTrackers.reserve(owner->count);
    for (size_t i = 0; i < owner->count; ++i)
        eyeTrackers.emplace_back(owner->eyetrackers[i]);
    return eyeTrackers;
}
TobiiTypes::eyeTracker Titta::getEyeTrackerFromAddress(std::string address_)
{
    TobiiResearchEyeTracker* et;
    const TobiiResearchStatus status = tobii_research_get_eyetracker(address_.c_str(), &et);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get eye tracker \"" + address_ + "\"", status);
    return et;
}

// logging static functions
bool Titta::isLogging()
{
    std::lock_guard control(loggingControl);
    return _isLogging;
}

bool Titta::eyeImagesAsGif()
{
    std::lock_guard control(_streamControl);
    return _recordingEyeImages && _eyeImIsGif;
}

bool Titta::startLogging(std::optional<size_t> initialBufferSize_)
{
    std::lock_guard control(loggingControl);
    if (_isLogging)
        return true;
    {
        auto l = write_lock(_logsMutex);
        _logMessages.reserve(initialBufferSize_.value_or(defaults::logBufSize));
    }
    if (tobii_research_logging_subscribe(TittaLogCallback) != TOBII_RESEARCH_STATUS_OK)
        return false;
    _isLogging = true;
    for (auto* inst : instances)
        doSubscribeStreamErrors(inst);
    return true;
}
std::vector<Titta::allLogTypes> Titta::getLog(std::optional<bool> clearLog_)
{
    _logError.check();
    auto l = write_lock(_logsMutex);
    if (clearLog_.value_or(defaults::logBufClear))
        return std::exchange(_logMessages, {});
    return _logMessages;
}
bool Titta::stopLogging()
{
    std::lock_guard control(loggingControl);
    if (!_isLogging)
        return true;
    if (tobii_research_logging_unsubscribe() != TOBII_RESEARCH_STATUS_OK)
        return false;
    _isLogging = false;
    for (auto* inst : instances)
        doUnsubscribeStreamErrors(inst);
    return true;
}

Titta::Titta(std::string address_)
{
    TobiiResearchEyeTracker* et;
    const TobiiResearchStatus status = tobii_research_get_eyetracker(address_.c_str(), &et);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get eye tracker \"" + address_ + "\"", status);
    _eyeTracker = TobiiTypes::eyeTracker(et);
    Init();
}
Titta::Titta(TobiiResearchEyeTracker* et_)
{
    _eyeTracker = TobiiTypes::eyeTracker(et_);
    Init();
}
Titta::~Titta()
{
    stop(Stream::Gaze,        true);
    stop(Stream::EyeOpenness, true);
    stop(Stream::EyeImage,    true);
    stop(Stream::ExtSignal,   true);
    stop(Stream::TimeSync,    true);
    stop(Stream::Positioning, true);
    stop(Stream::Notification,true);

    leaveCalibrationMode(false);
    std::lock_guard control(loggingControl);
    if (_isLogging)
        doUnsubscribeStreamErrors(this);
    std::erase(instances, this);
    TittaSubscription::forget(this);
}
void Titta::Init()
{
    _logSerial = _eyeTracker.serialNumber;
    std::lock_guard control(loggingControl);
    if (_isLogging)
    {
        const auto v = getSDKVersion();
        auto l = write_lock(_logsMutex);
        _logMessages.emplace_back(logMessage(0, TOBII_RESEARCH_LOG_SOURCE_SDK, TOBII_RESEARCH_LOG_LEVEL_INFORMATION,
            string_format("Using C SDK version: %d.%d.%d.%d", v.major, v.minor, v.revision, v.build)));
    }
    instances.push_back(this);
    try
    {
        start(Stream::Notification);
    }
    catch (...)
    {
        instances.pop_back();
        throw;
    }
    if (_isLogging)
        doSubscribeStreamErrors(this);
}

// getters and setters
TobiiTypes::eyeTracker Titta::getEyeTrackerInfo(std::optional<std::string> paramToRefresh_ /*= std::nullopt*/)
{
    // refresh ET info to make sure its up to date
    _eyeTracker.refreshInfo(std::move(paramToRefresh_));

    return _eyeTracker;
}
TobiiResearchDisplayArea Titta::getDisplayArea() const
{
    TobiiResearchDisplayArea display_area;
    const TobiiResearchStatus status = tobii_research_get_display_area(_eyeTracker.et, &display_area);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get eye tracker display area", status);
    return display_area;
}
#if TOBII_SDK_MAJOR_VERSION == 1
TobiiResearchTrackBox Titta::getTrackBox() const
{
    TobiiResearchTrackBox box{};
    const auto status = tobii_research_get_track_box(_eyeTracker.et, &box);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot get eye tracker track box", status);
    return box;
}
#endif
// setters
void Titta::setDeviceName(std::string deviceName_)
{
    const TobiiResearchStatus status = tobii_research_set_device_name(_eyeTracker.et, deviceName_.c_str());
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot set eye tracker device name", status);

    // refresh eye tracker info to get updated name
    _eyeTracker.refreshInfo("deviceName");
}
void Titta::setFrequency(const float frequency_)
{
    const TobiiResearchStatus status = tobii_research_set_gaze_output_frequency(_eyeTracker.et, frequency_);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot set eye tracker frequency", status);

    // refresh eye tracker info to get updated frequency
    _eyeTracker.refreshInfo();
}
void Titta::setTrackingMode(std::string trackingMode_)
{
    const TobiiResearchStatus status = tobii_research_set_eye_tracking_mode(_eyeTracker.et, trackingMode_.c_str());
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot set eye tracker tracking mode", status);

    // refresh eye tracker info to get updated tracking mode
    _eyeTracker.refreshInfo();
}
void Titta::setDisplayArea(const TobiiResearchDisplayArea& displayArea_)
{
    const TobiiResearchStatus status = tobii_research_set_display_area(_eyeTracker.et, &displayArea_);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot set eye tracker display area", status);
}
// modifiers
std::vector<TobiiResearchLicenseValidationResult> Titta::applyLicenses(std::vector<std::vector<uint8_t>> licenses_)
{
    std::vector<uint8_t*> licenseKeyRing;
    std::vector<size_t>   licenseLengths;
    for (auto& license : licenses_)
    {
        licenseKeyRing.push_back(license.data());
        licenseLengths.push_back(license.size());
    }
    std::vector<TobiiResearchLicenseValidationResult> validationResults(licenses_.size(), TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_UNKNOWN);
    const TobiiResearchStatus status = tobii_research_apply_licenses(_eyeTracker.et, const_cast<const void**>(reinterpret_cast<void**>(licenseKeyRing.data())), licenseLengths.data(), validationResults.data(), licenses_.size());
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot apply eye tracker license(s)", status);

    // refresh eye tracker info, e.g. capabilities may have changed after license applied
    _eyeTracker.refreshInfo();

    return validationResults;
}
void Titta::clearLicenses()
{
    const TobiiResearchStatus status = tobii_research_clear_applied_licenses(_eyeTracker.et);
    if (status != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp: Cannot clear eye tracker license(s)", status);

    // refresh eye tracker info, e.g. capabilities may have changed after licenses removed
    _eyeTracker.refreshInfo();
}

//// calibration
void Titta::calibrationThread()
{
    using namespace TobiiTypes;
    auto result = tobii_research_screen_based_calibration_enter_calibration_mode(_eyeTracker.et);
    {
        std::lock_guard lock(_entryMutex);
        _calibrationState = result == TOBII_RESEARCH_STATUS_OK ? CalibrationState::AwaitingCalPoint : CalibrationState::Left;
    }
    _entered.notify_all();
    _calibrationWorkResultQueue.enqueue({{CalibrationAction::Enter}, result});
    if (result != TOBII_RESEARCH_STATUS_OK)
        return;

    bool keepRunning = true;
    while (keepRunning)
    {
        CalibrationWorkItem workItem;
        _calibrationWorkQueue.wait_dequeue(workItem);
        switch (workItem.action)
        {
        case CalibrationAction::Enter:
        case CalibrationAction::Nothing:
            break;
        case CalibrationAction::CollectData:
        {
            // Start a data collection
            _calibrationState = CalibrationState::CollectingData;
            auto& coords = *workItem.coordinates;
            if (_calibrationIsMonocular)
            {
                TobiiResearchSelectedEye collectEye=TOBII_RESEARCH_SELECTED_EYE_LEFT, ignore;
                if (workItem.eye == "right")
                    collectEye = TOBII_RESEARCH_SELECTED_EYE_RIGHT;

                result = tobii_research_screen_based_monocular_calibration_collect_data(_eyeTracker.et, static_cast<float>(coords[0]), static_cast<float>(coords[1]), collectEye, &ignore);
            }
            else
                result = tobii_research_screen_based_calibration_collect_data(_eyeTracker.et, static_cast<float>(coords[0]), static_cast<float>(coords[1]));

            _calibrationWorkResultQueue.enqueue({std::move(workItem), result});

            _calibrationState = CalibrationState::AwaitingCalPoint;
            break;
        }
        case CalibrationAction::DiscardData:
        {
            // discard calibration data for a specific point
            _calibrationState = CalibrationState::DiscardingData;
            auto& coords = *workItem.coordinates;
            if (_calibrationIsMonocular)
            {
                TobiiResearchSelectedEye discardEye = TOBII_RESEARCH_SELECTED_EYE_LEFT;
                if (workItem.eye == "right")
                    discardEye = TOBII_RESEARCH_SELECTED_EYE_RIGHT;
                result = tobii_research_screen_based_monocular_calibration_discard_data(_eyeTracker.et, static_cast<float>(coords[0]), static_cast<float>(coords[1]), discardEye);
            }
            else
                result = tobii_research_screen_based_calibration_discard_data(_eyeTracker.et, static_cast<float>(coords[0]), static_cast<float>(coords[1]));

            _calibrationWorkResultQueue.enqueue({std::move(workItem), result});

            _calibrationState = CalibrationState::AwaitingCalPoint;
            break;
        }
        case CalibrationAction::Compute:
        {
            _calibrationState = CalibrationState::Computing;
            TobiiResearchCalibrationResult* computeResult = nullptr;
            if (_calibrationIsMonocular)
                result = tobii_research_screen_based_monocular_calibration_compute_and_apply(_eyeTracker.et, &computeResult);
            else
                result = tobii_research_screen_based_calibration_compute_and_apply(_eyeTracker.et, &computeResult);

            const std::unique_ptr<TobiiResearchCalibrationResult, decltype(&tobii_research_free_screen_based_calibration_result)>
                owner(computeResult, tobii_research_free_screen_based_calibration_result);
            CalibrationWorkResult workResult{std::move(workItem), result};
            if (result == TOBII_RESEARCH_STATUS_OK && computeResult)
                workResult.calibrationResult.emplace(computeResult);
            _calibrationWorkResultQueue.enqueue(std::move(workResult));

            _calibrationState = CalibrationState::AwaitingCalPoint;
            break;
        }
        case CalibrationAction::GetCalibrationData:
        {
            _calibrationState = CalibrationState::GettingCalibrationData;
            TobiiResearchCalibrationData* calData = nullptr;
            result = tobii_research_retrieve_calibration_data(_eyeTracker.et, &calData);
            const std::unique_ptr<TobiiResearchCalibrationData, decltype(&tobii_research_free_calibration_data)>
                owner(calData, tobii_research_free_calibration_data);
            CalibrationWorkResult workResult{std::move(workItem), result};
            if (result == TOBII_RESEARCH_STATUS_OK && calData && calData->data && calData->size)
            {
                const auto* bytes = static_cast<const uint8_t*>(calData->data);
                workResult.calibrationData.emplace(bytes, bytes + calData->size);
            }
            _calibrationWorkResultQueue.enqueue(std::move(workResult));

            _calibrationState = CalibrationState::AwaitingCalPoint;
            break;
        }
        case CalibrationAction::ApplyCalibrationData:
        {
            _calibrationState = CalibrationState::ApplyingCalibrationData;
            auto& bytes = *workItem.calibrationData;
            TobiiResearchCalibrationData calData{};
            calData.data = bytes.data();
            calData.size = bytes.size();
            result = tobii_research_apply_calibration_data(_eyeTracker.et, &calData);
            _calibrationWorkResultQueue.enqueue({std::move(workItem), result});
            _calibrationState = CalibrationState::AwaitingCalPoint;
            break;
        }
        case CalibrationAction::Exit:
            // leave calibration mode and exit
            result = tobii_research_screen_based_calibration_leave_calibration_mode(_eyeTracker.et);
            _calibrationWorkResultQueue.enqueue({std::move(workItem), result});
            keepRunning = false;
            break;
        }
    }

    _calibrationState = CalibrationState::Left;
}
bool Titta::enterCalibrationMode(const bool doMonocular_)
{
    std::lock_guard control(_calibrationControl);
    if (_calibrationThread.joinable())
    {
        if (_calibrationState != TobiiTypes::CalibrationState::Left)
            return false;
        _calibrationThread.join();
    }
    _calibrationError.check();

    // The previous worker has joined. No work or result from a cancelled
    // session should be interpreted as belonging to this one.
    while (_calibrationWorkQueue.pop()) {}
    while (_calibrationWorkResultQueue.pop()) {}
    _calibrationIsMonocular = doMonocular_;

    // start new calibration worker
    // this calls tobii_research_screen_based_calibration_enter_calibration_mode() in the thread function
    _calibrationState   = TobiiTypes::CalibrationState::NotYetEntered;
    _calibrationThread = std::thread([this] {
        try { calibrationThread(); }
        catch (...)
        {
            _calibrationError.capture();
            {
                std::lock_guard lock(_entryMutex);
                _calibrationState = TobiiTypes::CalibrationState::Left;
            }
            _entered.notify_all();
        }
    });

    return true;
}
bool Titta::isInCalibrationMode(std::optional<bool> issueErrorIfNot_) const
{
    std::lock_guard control(_calibrationControl);
    return checkCalibration(issueErrorIfNot_.value_or(defaults::doErrorWhenCheckCallMode));
}

bool Titta::checkCalibration(bool doError) const
{
    std::unique_lock lock(_entryMutex);
    if (doError && _calibrationThread.joinable())
        _entered.wait(lock, [this] { return _calibrationState != TobiiTypes::CalibrationState::NotYetEntered; });
    _calibrationError.check();
    const auto state = _calibrationState.load();
    const bool isInCal = state != TobiiTypes::CalibrationState::NotYetEntered && state != TobiiTypes::CalibrationState::Left;
    if (!isInCal && doError)
        throw std::runtime_error("Titta::cpp::isInCalibrationMode: you have not entered calibration mode, call enterCalibrationMode first");

    return isInCal;
}
bool Titta::leaveCalibrationMode(std::optional<bool> force_)
{
    std::lock_guard control(_calibrationControl);
    const bool forceIt = force_.value_or(defaults::forceExitCalibrationMode);
    bool issuedLeave   = false;
    if (_calibrationThread.joinable())
    {
        {
            std::unique_lock lock(_entryMutex);
            _entered.wait(lock, [this] { return _calibrationState != TobiiTypes::CalibrationState::NotYetEntered; });
            if (_calibrationState != TobiiTypes::CalibrationState::Left)
            {
                _calibrationWorkQueue.enqueue({TobiiTypes::CalibrationAction::Exit});
                issuedLeave = true;
            }
        }
        _calibrationThread.join();
    }

    if (forceIt && !issuedLeave)
        tobii_research_screen_based_calibration_leave_calibration_mode(_eyeTracker.et);
    _calibrationState = TobiiTypes::CalibrationState::NotYetEntered;
    return issuedLeave; // we indicate if a leave action had been enqueued. direct force-leave above thus does not lead us to return true
}
void addCoordsEyeToWorkItem(TobiiTypes::CalibrationWorkItem& workItem, std::array<float, 2> coordinates_, std::optional<std::string> eye_, const bool isMonocular_, const char* caller_)
{
    workItem.coordinates = coordinates_;
    if (isMonocular_ && !eye_)
        throw std::runtime_error(std::string("Titta::cpp::") + caller_ + ": A monocular calibration is in progress, you must specify for which eye. Expected left or right.");
    if (eye_)
    {
        workItem.eye = *eye_;
        if (workItem.eye != "left" && workItem.eye != "right")
            throw std::runtime_error(
                std::string("Titta::cpp::") + caller_ + ": Eye " + workItem.eye.value() + ", unknown. Expected left or right."
            );
    }
}
void Titta::calibrationCollectData(std::array<float, 2> coordinates_, std::optional<std::string> eye_)
{
    std::lock_guard control(_calibrationControl);
    checkCalibration(true);
    TobiiTypes::CalibrationWorkItem workItem{TobiiTypes::CalibrationAction::CollectData};
    addCoordsEyeToWorkItem(workItem, coordinates_, std::move(eye_), _calibrationIsMonocular, "calibrationCollectData");
    _calibrationWorkQueue.enqueue(std::move(workItem));
}
void Titta::calibrationDiscardData(std::array<float, 2> coordinates_, std::optional<std::string> eye_)
{
    std::lock_guard control(_calibrationControl);
    checkCalibration(true);
    TobiiTypes::CalibrationWorkItem workItem{TobiiTypes::CalibrationAction::DiscardData};
    addCoordsEyeToWorkItem(workItem, coordinates_, std::move(eye_), _calibrationIsMonocular, "calibrationDiscardData");
    _calibrationWorkQueue.enqueue(std::move(workItem));
}
void Titta::calibrationComputeAndApply()
{
    std::lock_guard control(_calibrationControl);
    checkCalibration(true);
    _calibrationWorkQueue.enqueue({TobiiTypes::CalibrationAction::Compute});
}
void Titta::calibrationGetData()
{
    std::lock_guard control(_calibrationControl);
    checkCalibration(true);
    _calibrationWorkQueue.enqueue({TobiiTypes::CalibrationAction::GetCalibrationData});
}
void Titta::calibrationApplyData(std::vector<uint8_t> calibrationData_)
{
    if (calibrationData_.empty())
        throw std::invalid_argument("Calibration data cannot be empty");
    std::lock_guard control(_calibrationControl);
    checkCalibration(true);
    TobiiTypes::CalibrationWorkItem workItem{TobiiTypes::CalibrationAction::ApplyCalibrationData};
    workItem.calibrationData = std::move(calibrationData_);
    _calibrationWorkQueue.enqueue(std::move(workItem));
}
TobiiTypes::CalibrationState Titta::calibrationGetStatus()
{
    return _calibrationState;
}
std::optional<TobiiTypes::CalibrationWorkResult> Titta::calibrationRetrieveResult(bool makeStatusString_ /*= false*/)
{
    std::lock_guard control(_calibrationControl);
    _calibrationError.check();
    TobiiTypes::CalibrationWorkResult out;
    if (_calibrationWorkResultQueue.try_dequeue(out))
    {
        if (makeStatusString_)
            out.statusString = string_format("Tobii SDK code: %d: %s (%s)", static_cast<int>(out.status), TobiiResearchStatusToString(out.status).c_str(), TobiiResearchStatusToExplanation(out.status).c_str());
        return out;
    }
    else
        return std::nullopt;
}


// helpers to make the below generic
template <typename T>
mutex_type& Titta::getMutex()
{
    if constexpr (std::is_same_v<T, Titta::gaze>)
        return _gazeMutex;
    if constexpr (std::is_same_v<T, Titta::eyeImage>)
        return _eyeImagesMutex;
    if constexpr (std::is_same_v<T, Titta::extSignal>)
        return _extSignalMutex;
    if constexpr (std::is_same_v<T, Titta::timeSync>)
        return _timeSyncMutex;
    if constexpr (std::is_same_v<T, Titta::positioning>)
        return _positioningMutex;
    if constexpr (std::is_same_v<T, Titta::logMessage>)
        return _logsMutex;
    if constexpr (std::is_same_v<T, Titta::streamError>)
        return _logsMutex;
    if constexpr (std::is_same_v<T, Titta::notification>)
        return _notificationMutex;
}

template <typename T>
read_lock  Titta::lockForReading() { return  read_lock(getMutex<T>()); }
template <typename T>
write_lock Titta::lockForWriting() { return write_lock(getMutex<T>()); }

template <typename T>
std::vector<T>& Titta::getBuffer()
{
    if constexpr (std::is_same_v<T, gaze>)
        return _gaze;
    if constexpr (std::is_same_v<T, eyeImage>)
        return _eyeImages;
    if constexpr (std::is_same_v<T, extSignal>)
        return _extSignal;
    if constexpr (std::is_same_v<T, timeSync>)
        return _timeSync;
    if constexpr (std::is_same_v<T, positioning>)
        return _positioning;
    if constexpr (std::is_same_v<T, notification>)
        return _notification;
}
namespace
{
    template <class T>
    auto sampleRange(std::vector<T>& buf, int64_t start, int64_t end)
    {
        if constexpr (std::is_same_v<T, Titta::timeSync>)
            return titta_buffer::timeRange(buf, start, end, &T::system_request_time_stamp);
        else
            return titta_buffer::timeRange(buf, start, end, &T::system_time_stamp);
    }
}


bool Titta::hasStream(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/) const
{
    return hasStream(stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}
bool Titta::hasStream(const Stream stream_) const
{
    switch (stream_)
    {
        case Stream::Gaze:
            return _eyeTracker.capabilities & TOBII_RESEARCH_CAPABILITIES_HAS_GAZE_DATA;
        case Stream::EyeOpenness:
            return _eyeTracker.capabilities & TOBII_RESEARCH_CAPABILITIES_HAS_EYE_OPENNESS_DATA;
        case Stream::EyeImage:
            return _eyeTracker.capabilities & TOBII_RESEARCH_CAPABILITIES_HAS_EYE_IMAGES;
        case Stream::ExtSignal:
            return _eyeTracker.capabilities & TOBII_RESEARCH_CAPABILITIES_HAS_EXTERNAL_SIGNAL;
        case Stream::TimeSync:
            return true;    // no capability that can be checked for this one
        case Stream::Positioning:
            return true;    // no capability that can be checked for this one
        case Stream::Notification:
            return true;    // no capability that can be checked for this one
    }

    return false;
}

bool Titta::setIncludeEyeOpennessInGaze(const bool include_)
{
    std::lock_guard control(_streamControl);
    if (include_ && !hasStream(Stream::EyeOpenness))
        throw std::runtime_error(
            "Titta::cpp::setIncludeEyeOpennessInGaze: Cannot request to record the " + streamToString(Stream::EyeOpenness) + " stream, this eye tracker does not provide it"
        );

    if (include_ && _eyeTracker.model == "Tobii Pro Fusion")
    {
        // The Fusion advertises eye openness at all frequencies, but doesn't deliver it at 250 Hz
        _eyeTracker.refreshInfo("frequency");
        if (_eyeTracker.frequency == 250.f)
            throw std::runtime_error(
                "Titta::cpp::setIncludeEyeOpennessInGaze: Cannot request to record the " + streamToString(Stream::EyeOpenness) + " stream, the Tobii Pro Fusion does not provide it at 250 Hz"
            );
    }

    const auto previous = _includeEyeOpennessInGaze;
    // start/stop eye openness stream if needed. Don't stop it if the user started it separately
    if (_recordingGaze && !include_ && _recordingEyeOpenness && _eyeOpennessStartedForGaze)
    {
        if (!stopOne(Stream::EyeOpenness, false))
            throw std::runtime_error("Cannot stop eye openness");
    }
    else if (_recordingGaze && include_ && !_recordingEyeOpenness)
    {
        startOne(Stream::EyeOpenness, {}, {});
        _eyeOpennessStartedForGaze = true;
    }
    _includeEyeOpennessInGaze = include_;

    return previous;
}

bool Titta::start(std::string stream_, std::optional<size_t> initialBufferSize_, std::optional<bool> asGif_, const bool snake_case_on_stream_not_found /*= false*/)
{
    return start(stringToStream(std::move(stream_), snake_case_on_stream_not_found), initialBufferSize_, asGif_);
}
bool Titta::start(const Stream stream_, std::optional<size_t> initialBufferSize_, std::optional<bool> asGif_)
{
    std::lock_guard control(_streamControl);
    const bool alreadyRunning = isRecording(stream_);
    if (!startOne(stream_, initialBufferSize_, asGif_))
        return false;
    if (stream_ == Stream::EyeOpenness)
        _eyeOpennessStartedForGaze = false;
    if (_includeEyeOpennessInGaze && (stream_ == Stream::Gaze || stream_ == Stream::EyeOpenness))
    {
        try
        {
            const bool startsOpenness = stream_ == Stream::Gaze && !_recordingEyeOpenness;
            const bool success = startOne(stream_ == Stream::Gaze ? Stream::EyeOpenness : Stream::Gaze, initialBufferSize_, {});
            if (startsOpenness)
                _eyeOpennessStartedForGaze = success;
            return success;
        }
        catch (...)
        {
            if (!alreadyRunning)
                stopOne(stream_, false);
            throw;
        }
    }
    return true;
}

bool Titta::startOne(Stream stream_, std::optional<size_t> initialBufferSize_, std::optional<bool> asGif_)
{
    TobiiResearchStatus result=TOBII_RESEARCH_STATUS_OK;
    std::atomic<bool>* stateVar = nullptr;
    switch (stream_)
    {
        case Stream::Gaze:
        {
            if (_recordingGaze)
                result = TOBII_RESEARCH_STATUS_OK;
            else
            {
                // deal with default arguments
                const auto initialBufferSize = initialBufferSize_.value_or(defaults::sampleBufSize);
                // prepare buffer
                {
                    auto l = lockForWriting<gaze>();
                    _gaze.reserve(initialBufferSize);   // NB: if already reserved when starting eye openness, this will not shrink
                }
                // start buffer
                result = TittaSubscription::add(this, Kind::Gaze, [](auto* et, void* data) { return tobii_research_subscribe_to_gaze_data(et, TittaGazeCallback, data); });
                stateVar = &_recordingGaze;
            }
            break;
        }
        case Stream::EyeOpenness:
        {
            if (_recordingEyeOpenness)
                result = TOBII_RESEARCH_STATUS_OK;
            else
            {
                // deal with default arguments
                const auto initialBufferSize = initialBufferSize_.value_or(defaults::sampleBufSize);
                // prepare buffer
                {
                    auto l = lockForWriting<gaze>();
                    _gaze.reserve(initialBufferSize);   // NB: if already reserved when starting gaze, this will not shrink
                }
                // start buffer
                result = TittaSubscription::add(this, Kind::EyeOpenness, [](auto* et, void* data) { return tobii_research_subscribe_to_eye_openness(et, TittaEyeOpennessCallback, data); });
                stateVar = &_recordingEyeOpenness;
            }
            break;
        }
        case Stream::EyeImage:
        {
            const auto asGif = asGif_.value_or(defaults::eyeImageAsGIF);
            if (_recordingEyeImages && asGif == _eyeImIsGif)
                result = TOBII_RESEARCH_STATUS_OK;
            else
            {
                // deal with default arguments
                const auto initialBufferSize = initialBufferSize_.value_or(defaults::eyeImageBufSize);

                // prepare and start buffer
                {
                    auto l = lockForWriting<eyeImage>();
                    _eyeImages.reserve(initialBufferSize);
                }

                if (_recordingEyeImages && !stopOne(Stream::EyeImage, false))
                    return false;
                // subscribe to new stream
                result = doSubscribeEyeImage(this, asGif);
                stateVar = &_recordingEyeImages;
                if (result==TOBII_RESEARCH_STATUS_OK)
                    // update type being recorded if subscription to stream was successful
                    _eyeImIsGif = asGif;
            }
            break;
        }
        case Stream::ExtSignal:
        {
            if (_recordingExtSignal)
                result = TOBII_RESEARCH_STATUS_OK;
            else
            {
                // deal with default arguments
                const auto initialBufferSize = initialBufferSize_.value_or(defaults::extSignalBufSize);
                // prepare and start buffer
                {
                    auto l = lockForWriting<extSignal>();
                    _extSignal.reserve(initialBufferSize);
                }
                result = TittaSubscription::add(this, Kind::ExtSignal, [](auto* et, void* data) { return tobii_research_subscribe_to_external_signal_data(et, TittaExtSignalCallback, data); });
                stateVar = &_recordingExtSignal;
            }
            break;
        }
        case Stream::TimeSync:
        {
            if (_recordingTimeSync)
                result = TOBII_RESEARCH_STATUS_OK;
            else
            {
                // deal with default arguments
                const auto initialBufferSize = initialBufferSize_.value_or(defaults::timeSyncBufSize);
                // prepare and start buffer
                {
                    auto l = lockForWriting<timeSync>();
                    _timeSync.reserve(initialBufferSize);
                }
                result = TittaSubscription::add(this, Kind::TimeSync, [](auto* et, void* data) { return tobii_research_subscribe_to_time_synchronization_data(et, TittaTimeSyncCallback, data); });
                stateVar = &_recordingTimeSync;
            }
            break;
        }
        case Stream::Positioning:
        {
            if (_recordingPositioning)
                result = TOBII_RESEARCH_STATUS_OK;
            else
            {
                // deal with default arguments
                const auto initialBufferSize = initialBufferSize_.value_or(defaults::positioningBufSize);
                // prepare and start buffer
                {
                    auto l = lockForWriting<positioning>();
                    _positioning.reserve(initialBufferSize);
                }
                result = TittaSubscription::add(this, Kind::Positioning, [](auto* et, void* data) { return tobii_research_subscribe_to_user_position_guide(et, TittaPositioningCallback, data); });
                stateVar = &_recordingPositioning;
            }
            break;
        }
        case Stream::Notification:
        {
            if (_recordingNotification)
                result = TOBII_RESEARCH_STATUS_OK;
            else
            {
                // deal with default arguments
                const auto initialBufferSize = initialBufferSize_.value_or(defaults::notificationBufSize);
                // prepare and start buffer
                {
                    auto l = lockForWriting<notification>();
                    _notification.reserve(initialBufferSize);
                }
                result = TittaSubscription::add(this, Kind::Notification, [](auto* et, void* data) { return tobii_research_subscribe_to_notifications(et, TittaNotificationCallback, data); });
                stateVar = &_recordingNotification;
            }
            break;
        }
    }

    if (stateVar)
        *stateVar = result==TOBII_RESEARCH_STATUS_OK;

    if (result != TOBII_RESEARCH_STATUS_OK)
        ErrorExit("Titta::cpp::start: Cannot start recording " + streamToString(stream_) + " stream", result);
    return true;
}

void Titta::receiveSample(const TobiiResearchGazeData* gaze_data_, const TobiiResearchEyeOpennessData* openness_data_)
{
    auto lock = lockForWriting<gaze>();
    titta_buffer::assemble(_gazeStaging, _recordingGaze && _recordingEyeOpenness, gaze_data_, openness_data_,
        [this](gaze&& sample) { titta_buffer::insertGaze(_gaze, std::move(sample)); });
}

bool Titta::isRecording(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/) const
{
    return isRecording(stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}
bool Titta::isRecording(const Stream stream_) const
{
    switch (stream_)
    {
        case Stream::Gaze:
            return _recordingGaze;
        case Stream::EyeOpenness:
            return _recordingEyeOpenness;
        case Stream::EyeImage:
            return _recordingEyeImages;
        case Stream::ExtSignal:
            return _recordingExtSignal;
        case Stream::TimeSync:
            return _recordingTimeSync;
        case Stream::Positioning:
            return _recordingPositioning;
        case Stream::Notification:
            return _recordingNotification;
    }

    return false;
}

template <typename T>
std::vector<T> Titta::consumeN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_)
{
    _callbackError.check();
    // deal with default arguments
    const auto N    = NSamp_.value_or(defaults::consumeNSamp);
    const auto side = side_.value_or(defaults::consumeSide);

    auto l          = lockForWriting<T>();  // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
    auto& buf       = getBuffer<T>();

    return titta_buffer::consume(buf, titta_buffer::countRange(buf, N, side));
}
template <typename T>
std::vector<T> Titta::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_)
{
    _callbackError.check();
    // deal with default arguments
    const auto timeStart= timeStart_.value_or(defaults::consumeTimeRangeStart);
    const auto timeEnd  = timeEnd_  .value_or(defaults::consumeTimeRangeEnd);

    auto l              = lockForWriting<T>();  // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
    auto& buf           = getBuffer<T>();

    return titta_buffer::consume(buf, sampleRange(buf, timeStart, timeEnd));
}

template <typename T>
std::vector<T> Titta::peekN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_)
{
    _callbackError.check();
    // deal with default arguments
    const auto N    = NSamp_.value_or(defaults::peekNSamp);
    const auto side = side_.value_or(defaults::peekSide);

    auto l          = lockForReading<T>();
    auto& buf       = getBuffer<T>();

    return titta_buffer::peek(titta_buffer::countRange(buf, N, side));
}
template <typename T>
std::vector<T> Titta::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_)
{
    _callbackError.check();
    // deal with default arguments
    const auto timeStart= timeStart_.value_or(defaults::peekTimeRangeStart);
    const auto timeEnd  = timeEnd_  .value_or(defaults::peekTimeRangeEnd);

    auto l              = lockForReading<T>();
    auto& buf           = getBuffer<T>();

    return titta_buffer::peek(sampleRange(buf, timeStart, timeEnd));
}

template <typename T>
void Titta::clearImpl(const int64_t timeStart_, const int64_t timeEnd_)
{
    auto l      = lockForWriting<T>();  // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
    auto& buf   = getBuffer<T>();
    if constexpr (std::is_same_v<T, gaze>)
        std::erase_if(_gazeStaging, [=](const gaze& sample) {
            return sample.system_time_stamp >= timeStart_ && sample.system_time_stamp <= timeEnd_;
        });
    titta_buffer::clear(buf, sampleRange(buf, timeStart_, timeEnd_));
}
void Titta::clear(std::string stream_, const bool snake_case_on_stream_not_found /*= false*/)
{
    clear(stringToStream(std::move(stream_), snake_case_on_stream_not_found));
}
void Titta::clear(const Stream stream_)
{
    if (stream_ == Stream::Positioning)
    {
        auto l      = lockForWriting<positioning>();    // NB: if C++ std gains upgrade_lock, replace this with upgrade lock that is converted to unique lock only after range is determined
        auto& buf   = getBuffer<positioning>();
        if (std::empty(buf))
            return;
        buf.clear();
    }
    else
        clearTimeRange(stream_);
}
void Titta::clearTimeRange(std::string stream_, std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_, const bool snake_case_on_stream_not_found /*= false*/)
{
    clearTimeRange(stringToStream(std::move(stream_), snake_case_on_stream_not_found), timeStart_, timeEnd_);
}
void Titta::clearTimeRange(const Stream stream_, std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_)
{
    // deal with default arguments
    const auto timeStart = timeStart_.value_or(defaults::clearTimeRangeStart);
    const auto timeEnd   = timeEnd_  .value_or(defaults::clearTimeRangeEnd);

    switch (stream_)
    {
        case Stream::Gaze:
        case Stream::EyeOpenness:
            clearImpl<gaze>(timeStart, timeEnd);
            break;
        case Stream::EyeImage:
            clearImpl<eyeImage>(timeStart, timeEnd);
            break;
        case Stream::ExtSignal:
            clearImpl<extSignal>(timeStart, timeEnd);
            break;
        case Stream::TimeSync:
            clearImpl<timeSync>(timeStart, timeEnd);
            break;
        case Stream::Positioning:
            throw std::runtime_error("Titta::cpp::clearTimeRange: not supported for the positioning stream.");
            break;
        case Stream::Notification:
            clearImpl<notification>(timeStart, timeEnd);
            break;
    }
}

bool Titta::stop(std::string stream_, std::optional<bool> clearBuffer_, const bool snake_case_on_stream_not_found /*= false*/)
{
    return stop(stringToStream(std::move(stream_), snake_case_on_stream_not_found), clearBuffer_);
}

bool Titta::stop(const Stream stream_, std::optional<bool> clearBuffer_)
{
    std::lock_guard control(_streamControl);
    const auto clearBuffer = clearBuffer_.value_or(defaults::stopBufferEmpties);
    const bool success = stopOne(stream_, clearBuffer);
    if (_includeEyeOpennessInGaze && (stream_ == Stream::Gaze || stream_ == Stream::EyeOpenness))
        return stopOne(stream_ == Stream::Gaze ? Stream::EyeOpenness : Stream::Gaze, clearBuffer) && success;
    return success;
}

bool Titta::stopOne(Stream stream_, bool clearBuffer)
{
    TobiiResearchStatus result=TOBII_RESEARCH_STATUS_OK;
    std::atomic<bool>* stateVar = nullptr;
    switch (stream_)
    {
        case Stream::Gaze:
            result = !_recordingGaze ? TOBII_RESEARCH_STATUS_OK : TittaSubscription::remove(this, Kind::Gaze, [](auto* et) { return tobii_research_unsubscribe_from_gaze_data(et, TittaGazeCallback); });
            stateVar = &_recordingGaze;
            break;
        case Stream::EyeOpenness:
            result = !_recordingEyeOpenness ? TOBII_RESEARCH_STATUS_OK : TittaSubscription::remove(this, Kind::EyeOpenness, [](auto* et) { return tobii_research_unsubscribe_from_eye_openness(et, TittaEyeOpennessCallback); });
            stateVar = &_recordingEyeOpenness;
            break;
        case Stream::EyeImage:
            result = !_recordingEyeImages ? TOBII_RESEARCH_STATUS_OK : doUnsubscribeEyeImage(this, _eyeImIsGif);
            stateVar = &_recordingEyeImages;
            break;
        case Stream::ExtSignal:
            result = !_recordingExtSignal ? TOBII_RESEARCH_STATUS_OK : TittaSubscription::remove(this, Kind::ExtSignal, [](auto* et) { return tobii_research_unsubscribe_from_external_signal_data(et, TittaExtSignalCallback); });
            stateVar = &_recordingExtSignal;
            break;
        case Stream::TimeSync:
            result = !_recordingTimeSync ? TOBII_RESEARCH_STATUS_OK : TittaSubscription::remove(this, Kind::TimeSync, [](auto* et) { return tobii_research_unsubscribe_from_time_synchronization_data(et, TittaTimeSyncCallback); });
            stateVar = &_recordingTimeSync;
            break;
        case Stream::Positioning:
            result = !_recordingPositioning ? TOBII_RESEARCH_STATUS_OK : TittaSubscription::remove(this, Kind::Positioning, [](auto* et) { return tobii_research_unsubscribe_from_user_position_guide(et, TittaPositioningCallback); });
            stateVar = &_recordingPositioning;
            break;
        case Stream::Notification:
            result = !_recordingNotification ? TOBII_RESEARCH_STATUS_OK : TittaSubscription::remove(this, Kind::Notification, [](auto* et) { return tobii_research_unsubscribe_from_notifications(et, TittaNotificationCallback); });
            stateVar = &_recordingNotification;
            break;
    }

    if (result != TOBII_RESEARCH_STATUS_OK || !stateVar)
        return false;
    if (stream_ == Stream::Gaze || stream_ == Stream::EyeOpenness)
    {
        auto lock = lockForWriting<gaze>();
        *stateVar = false;
        for (auto& sample : _gazeStaging)
            titta_buffer::insertGaze(_gaze, std::move(sample));
        _gazeStaging.clear();
        if (clearBuffer)
        {
            // gaze and eye openness share a buffer. If the other stream is
            // still recording, its data should not be removed
            if (_recordingGaze || _recordingEyeOpenness)
                titta_buffer::removeStream(_gaze, stream_ == Stream::Gaze);
            else
                _gaze.clear();
        }
    }
    else
    {
        *stateVar = false;
        if (clearBuffer)
            clear(stream_);
    }
    return true;
}

// gaze data (including eye openness), instantiate templated functions
template std::vector<Titta::gaze> Titta::consumeN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::gaze> Titta::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
template std::vector<Titta::gaze> Titta::peekN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::gaze> Titta::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);

// eye images, instantiate templated functions
template std::vector<Titta::eyeImage> Titta::consumeN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::eyeImage> Titta::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
template std::vector<Titta::eyeImage> Titta::peekN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::eyeImage> Titta::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);

// external signals, instantiate templated functions
template std::vector<Titta::extSignal> Titta::consumeN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::extSignal> Titta::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
template std::vector<Titta::extSignal> Titta::peekN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::extSignal> Titta::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);

// time sync data, instantiate templated functions
template std::vector<Titta::timeSync> Titta::consumeN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::timeSync> Titta::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
template std::vector<Titta::timeSync> Titta::peekN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::timeSync> Titta::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);

// positioning data, instantiate templated functions
// NB: positioning data does not have timestamps, so the Time Range version of the below functions are not defined for the positioning stream
template std::vector<Titta::positioning> Titta::consumeN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
//template std::vector<Titta::positioning> Titta::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
template std::vector<Titta::positioning> Titta::peekN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
//template std::vector<Titta::positioning> Titta::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);

// notifications, instantiate templated functions
template std::vector<Titta::notification> Titta::consumeN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::notification> Titta::consumeTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
template std::vector<Titta::notification> Titta::peekN(std::optional<size_t> NSamp_, std::optional<BufferSide> side_);
template std::vector<Titta::notification> Titta::peekTimeRange(std::optional<int64_t> timeStart_, std::optional<int64_t> timeEnd_);
