#pragma once
#include <array>
#include <atomic>
#include <condition_variable>
#include <cstddef>
#include <cstdint>
#include <deque>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <variant>
#include <vector>
#include <tobii_research.h>
#include <tobii_research_eyetracker.h>
#include <tobii_research_streams.h>
#if TOBII_SDK_MAJOR_VERSION==1
#   pragma comment(lib, "tobii_research_v1.lib")
#elif TOBII_SDK_MAJOR_VERSION==2
#   pragma comment(lib, "tobii_research_v2.lib")
#endif
#ifndef BUILD_FROM_SCRIPT
#   ifdef _DEBUG
#       pragma comment(lib, "Titta_d.lib")
#   else
#       pragma comment(lib, "Titta.lib")
#   endif
#endif
#include <readerwriterqueue/readerwriterqueue.h>

#include "types.h"


class Titta
{
public:
    using gaze          = TobiiTypes::gazeData;
    using eyeImage      = TobiiTypes::eyeImage;
    using extSignal     = TobiiResearchExternalSignalData;
    using timeSync      = TobiiResearchTimeSynchronizationData;
    using positioning   = TobiiResearchUserPositionGuide;
    using logMessage    = TobiiTypes::logMessage;
    using streamError   = TobiiTypes::streamErrorMessage;
    using notification  = TobiiTypes::notification;
    using allLogTypes   = std::variant<logMessage, streamError>;

    // data stream type (NB: not log, as that isn't a class member)
    enum class Stream
    {
        Unknown,
        Gaze,
        EyeOpenness,
        EyeImage,
        ExtSignal,
        TimeSync,
        Positioning,
        Notification,
        Last            // fake value for iteration
    };
    // "gaze", "eyeOpenness", "eyeImage", "externalSignal", "timeSync", "positioning", or "notification"
    static Titta::Stream stringToStream(std::string stream_, bool snake_case_on_stream_not_found = false);
    static std::string streamToString(Titta::Stream stream_, bool snakeCase_ = false);      // by default output camelCase, if true, output snake_case
    static std::vector<std::string> getAllStreams(bool snakeCase_ = false);
    static std::string getAllStreamsString(const char* quoteChar_ = "\"", bool snakeCase_ = false);

    // side of buffer to get samples from
    enum class BufferSide
    {
        Unknown,
        Start,
        End,
        Last            // fake value for iteration
    };
    // "start", or "end"
    static Titta::BufferSide stringToBufferSide(std::string bufferSide_);
    static std::string bufferSideToString(Titta::BufferSide bufferSide_);
    static std::vector<std::string> getAllBufferSides();
    static std::string getAllBufferSidesString(const char* quoteChar_ = "\"");

public:
    Titta(std::string address_);
    Titta(TobiiResearchEyeTracker* et_);
    ~Titta();

    //// global SDK functions
    static TobiiResearchSDKVersion getSDKVersion();
    static int64_t getSystemTimestamp();
    static std::vector<TobiiTypes::eyeTracker> findAllEyeTrackers();
    static TobiiTypes::eyeTracker getEyeTrackerFromAddress(std::string address_);
    // Global across trackers. getLog consumes by default. stopLogging leaves pending messages available.
    static bool isLogging();
    static bool startLogging(std::optional<size_t> initialBufferSize_ = std::nullopt);
    static std::vector<Titta::allLogTypes> getLog(std::optional<bool> clearLog_ = std::nullopt);
    static bool stopLogging();

    //// eye-tracker specific getters and setters
    // getters
    TobiiTypes::eyeTracker getEyeTrackerInfo(std::optional<std::string> paramToRefresh_ = std::nullopt);
    TobiiResearchDisplayArea getDisplayArea() const;
#if TOBII_SDK_MAJOR_VERSION == 1
    TobiiResearchTrackBox getTrackBox() const;
#endif
    bool eyeImagesAsGif();
    // setters. NB: these trigger a refresh of eye tracker info
    void setDeviceName(std::string deviceName_);
    void setFrequency(float frequency_);
    void setTrackingMode(std::string trackingMode_);
    void setDisplayArea(const TobiiResearchDisplayArea& displayArea_);
    // modifiers. NB: these trigger a refresh of eye tracker info
    std::vector<TobiiResearchLicenseValidationResult> applyLicenses(std::vector<std::vector<uint8_t>> licenses_);
    void clearLicenses();

    //// calibration
    bool enterCalibrationMode(bool doMonocular_);
    bool isInCalibrationMode(std::optional<bool> issueErrorIfNot_) const;
    bool leaveCalibrationMode(std::optional<bool> force_);
    void calibrationCollectData(std::array<float, 2> coordinates_, std::optional<std::string> eye_);
    void calibrationDiscardData(std::array<float, 2> coordinates_, std::optional<std::string> eye_);
    void calibrationComputeAndApply();
    void calibrationGetData();
    void calibrationApplyData(std::vector<uint8_t> calibrationData_);
    TobiiTypes::CalibrationState calibrationGetStatus();
    std::optional<TobiiTypes::CalibrationWorkResult> calibrationRetrieveResult(bool makeStatusString_ = false);

    //// data streams
    // query if stream is supported
    bool hasStream(std::string stream_, bool snake_case_on_stream_not_found = false) const;
    bool hasStream(Stream      stream_) const;

    // deal with eyeOpenness stream
    bool setIncludeEyeOpennessInGaze(bool include_);    // returns previous state

    // start stream
    bool start(std::string stream_, std::optional<size_t> initialBufferSize_ = std::nullopt, std::optional<bool> asGif_ = std::nullopt, bool snake_case_on_stream_not_found = false);
    bool start(Stream      stream_, std::optional<size_t> initialBufferSize_ = std::nullopt, std::optional<bool> asGif_ = std::nullopt);

    // request stream state
    bool isRecording(std::string stream_, bool snake_case_on_stream_not_found = false) const;
    bool isRecording(Stream      stream_) const;

    // consume samples (by default all)
    template <typename T>
    std::vector<T> consumeN(std::optional<size_t> NSamp_ = std::nullopt, std::optional<BufferSide> side_ = std::nullopt);
    // consume samples within given timestamps (inclusive, by default whole buffer)
    template <typename T>
    std::vector<T> consumeTimeRange(std::optional<int64_t> timeStart_ = std::nullopt, std::optional<int64_t> timeEnd_ = std::nullopt);

    // peek samples (by default only last one, can specify how many to peek, and from which side of buffer)
    template <typename T>
    std::vector<T> peekN(std::optional<size_t> NSamp_ = std::nullopt, std::optional<BufferSide> side_ = std::nullopt);
    // peek samples within given timestamps (inclusive, by default whole buffer)
    template <typename T>
    std::vector<T> peekTimeRange(std::optional<int64_t> timeStart_ = std::nullopt, std::optional<int64_t> timeEnd_ = std::nullopt);

    // clear all buffer contents
    void clear(std::string stream_, bool snake_case_on_stream_not_found = false);
    void clear(Stream      stream_);
    // clear contents buffer within given timestamps (inclusive, by default whole buffer)
    void clearTimeRange(std::string stream_, std::optional<int64_t> timeStart_ = std::nullopt, std::optional<int64_t> timeEnd_ = std::nullopt, bool snake_case_on_stream_not_found = false);
    void clearTimeRange(Stream      stream_, std::optional<int64_t> timeStart_ = std::nullopt, std::optional<int64_t> timeEnd_ = std::nullopt);

    // stop, optionally deletes the buffer
    bool stop(std::string stream_, std::optional<bool> clearBuffer_ = std::nullopt, bool snake_case_on_stream_not_found = false);
    bool stop(Stream      stream_, std::optional<bool> clearBuffer_ = std::nullopt);

private:
    void Init();
    // Tobii callbacks, and the subscription bookkeeping they use, need to be friends
    friend struct TittaSubscription;
    friend void TittaGazeCallback       (TobiiResearchGazeData*                     gaze_data_, void* user_data_);
    friend void TittaEyeOpennessCallback(TobiiResearchEyeOpennessData*          openness_data_, void* user_data_);
    friend void TittaEyeImageCallback   (TobiiResearchEyeImage*                     eye_image_, void* user_data_);
    friend void TittaEyeImageGifCallback(TobiiResearchEyeImageGif*                  eye_image_, void* user_data_);
    friend void TittaExtSignalCallback  (TobiiResearchExternalSignalData*          ext_signal_, void* user_data_);
    friend void TittaTimeSyncCallback   (TobiiResearchTimeSynchronizationData* time_sync_data_, void* user_data_);
    friend void TittaPositioningCallback(TobiiResearchUserPositionGuide*        position_data_, void* user_data_);
    friend void TittaLogCallback        (int64_t system_time_stamp_, TobiiResearchLogSource source_, TobiiResearchLogLevel level_, const char* message_);
    friend void TittaStreamErrorCallback(TobiiResearchStreamErrorData*              errorData_, void* user_data_);
    friend void TittaNotificationCallback(TobiiResearchNotification*             notification_, void* user_data_);
    // calibration
    void calibrationThread();
    bool checkCalibration(bool doError) const;
    // gaze + eye openness receiver
    void receiveSample(const TobiiResearchGazeData* gaze_data_, const TobiiResearchEyeOpennessData* openness_data_);
    //// generic functions for internal use
    // helpers
    template <typename T>  mutex_type&      getMutex();
    template <typename T>  read_lock        lockForReading();
    template <typename T>  write_lock       lockForWriting();
    template <typename T>  std::vector<T>&  getBuffer();
    std::mutex _streamControl;
    bool startOne(Stream stream_, std::optional<size_t> initialBufferSize_, std::optional<bool> asGif_);
    bool stopOne(Stream stream_, bool clearBuffer);
    TobiiTypes::AsyncError _callbackError;
    TobiiTypes::AsyncError _calibrationError;
    mutable std::mutex _calibrationControl;
    mutable std::mutex _entryMutex;
    mutable std::condition_variable _entered;
    // generic implementations
    template <typename T>  void             clearImpl(int64_t timeStart_, int64_t timeEnd_);

private:
    TobiiTypes::eyeTracker      _eyeTracker;
    std::string                 _logSerial; // immutable, so can be used without locking

    std::atomic<bool>           _recordingGaze          = false;
    std::atomic<bool>           _recordingEyeOpenness   = false;
    bool                        _includeEyeOpennessInGaze = false;
    bool                        _eyeOpennessStartedForGaze = false; // eye openness is recording only because of the above
    std::vector<gaze>           _gaze;
    mutex_type                  _gazeMutex;
    // staging area to merge gaze and eye openness
    std::deque<gaze>            _gazeStaging;

    std::atomic<bool>           _recordingEyeImages     = false;
    std::vector<eyeImage>       _eyeImages;
    bool                        _eyeImIsGif             = false;
    mutex_type                  _eyeImagesMutex;

    std::atomic<bool>           _recordingExtSignal     = false;
    std::vector<extSignal>      _extSignal;
    mutex_type                  _extSignalMutex;

    std::atomic<bool>           _recordingTimeSync      = false;
    std::vector<timeSync>       _timeSync;
    mutex_type                  _timeSyncMutex;

    std::atomic<bool>           _recordingPositioning   = false;
    std::vector<positioning>    _positioning;
    mutex_type                  _positioningMutex;

    std::atomic<bool>           _recordingNotification  = false;
    std::vector<notification>   _notification;
    mutex_type                  _notificationMutex;

    static inline bool          _isLogging = false;
    static inline std::vector<allLogTypes> _logMessages;
    static inline TobiiTypes::AsyncError _logError;
    static inline mutex_type    _logsMutex;

    // calibration
    bool                                        _calibrationIsMonocular = false;
    std::thread                                 _calibrationThread;
    moodycamel::BlockingReaderWriterQueue<TobiiTypes::CalibrationWorkItem>   _calibrationWorkQueue;
    moodycamel::BlockingReaderWriterQueue<TobiiTypes::CalibrationWorkResult> _calibrationWorkResultQueue;
    std::atomic<TobiiTypes::CalibrationState> _calibrationState{TobiiTypes::CalibrationState::NotYetEntered};
};
