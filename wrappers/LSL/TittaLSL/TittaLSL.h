#pragma once
#include <array>
#include <atomic>
#include <cstddef>
#include <cstdint>
#include <deque>
#include <memory>
#include <mutex>
#include <optional>
#include <shared_mutex>
#include <string>
#include <thread>
#include <type_traits>
#include <variant>
#include <vector>
#include <tobii_research.h>
#include <tobii_research_streams.h>
#pragma comment(lib, "lsl.lib")
#ifndef BUILD_FROM_SCRIPT
#   ifdef _DEBUG
#       pragma comment(lib, "TittaLSL_d.lib")
#   else
#       pragma comment(lib, "TittaLSL.lib")
#   endif
#endif

#include "Titta/types.h"
#include "Titta/Titta.h"
#include "TittaLSL/types.h"

#include "lsl_cpp.h"


namespace TittaLSL
{
    inline constexpr int imageBufferSamples = 32;

    //// global SDK functions
    TobiiResearchSDKVersion getTobiiSDKVersion();
    int32_t getLSLVersion();

    class Sender
    {
    public:
        Sender(std::string address_);
        Sender(TobiiResearchEyeTracker* et_);
        Sender(const TobiiTypes::eyeTracker& et_);
        ~Sender();

        TobiiTypes::eyeTracker getEyeTracker();
        std::string getStreamSourceID(std::string   stream_, bool snake_case_on_stream_not_found = false) const;
        std::string getStreamSourceID(Titta::Stream stream_) const;

        bool create(std::string   stream_, std::optional<bool> doStartSending_ = std::nullopt, std::optional<bool> asGif_ = std::nullopt, bool snake_case_on_stream_not_found = false);
        bool create(Titta::Stream stream_, std::optional<bool> doStartSending_ = std::nullopt, std::optional<bool> asGif_ = std::nullopt);
        bool hasStream(std::string   stream_, bool snake_case_on_stream_not_found = false) const;
        bool hasStream(Titta::Stream stream_) const;
        void start(std::string   stream_, bool snake_case_on_stream_not_found = false);
        void start(Titta::Stream stream_);
        void setIncludeEyeOpennessInGaze(bool include_);    // can be set before or after creating stream
        bool isStreaming(std::string   stream_, bool snake_case_on_stream_not_found = false) const;
        bool isStreaming(Titta::Stream stream_) const;
        void stop(std::string    stream_, bool snake_case_on_stream_not_found = false);
        void stop(Titta::Stream  stream_);
        void destroy(std::string    stream_, bool snake_case_on_stream_not_found = false);
        void destroy(Titta::Stream  stream_);

    private:
        void connect(std::string address_);
        void connect(TobiiResearchEyeTracker* et_);
        static void CheckClocks();
        // Tobii callbacks need to be friends
        friend void GazeCallback(TobiiResearchGazeData* gaze_data_, void* user_data);
        friend void EyeOpennessCallback(TobiiResearchEyeOpennessData* openness_data_, void* user_data);
        friend void ExtSignalCallback(TobiiResearchExternalSignalData* ext_signal_, void* user_data);
        friend void TimeSyncCallback(TobiiResearchTimeSynchronizationData* time_sync_data_, void* user_data);
        friend void PositioningCallback(TobiiResearchUserPositionGuide* position_data_, void* user_data);
        // What the Tobii callbacks get as user data. Outlives the sender if unsubscribing failed.
        struct CallbackLink
        {
            std::shared_mutex mutex;    // guards sender
            Sender* sender = nullptr;
        };
        template <class F>
        static void dispatch(void* user_data, F&& deliver) noexcept;
        // gaze + eye openness receiver
        void receiveSample(const TobiiResearchGazeData* gaze_data_, const TobiiResearchEyeOpennessData* openness_data_);
        // data pushers
        void pushSample(const Titta::gaze& sample_);
        void pushSample(const Titta::extSignal& sample_);
        void pushSample(const Titta::timeSync& sample_);
        void pushSample(const Titta::positioning& sample_);
        template<class Frame>
        static void imageCallback(Frame* frame, void* userData) noexcept;
        static void notificationCallback(TobiiResearchNotification* event, void* userData) noexcept;
        // callback registration and deregistration
        void subscribe(Titta::Stream stream_);
        bool unsubscribe(Titta::Stream stream_);
        void flushGaze() noexcept;
        void stopOutlet(Titta::Stream stream_);

        struct Outlet
        {
            std::mutex mutex;
            std::unique_ptr<lsl::stream_outlet> stream;
            bool sending = false;
            bool merge = false;
        };
        Outlet& outlet(Titta::Stream stream_) const;

        TobiiTypes::eyeTracker _localEyeTracker;
        // Only control methods take this lock. Never hold an outlet lock while
        // subscribing or waiting for the SDK to finish a callback.
        mutable std::mutex _control;
        mutable std::array<Outlet, static_cast<size_t>(Titta::Stream::Last)> _outlets;
        std::array<bool, static_cast<size_t>(Titta::Stream::Last)> _registered{};
        std::deque<Titta::gaze> _gazeStaging;
        // Device time of the last gaze that was sent or skipped without waiting
        // for its eye openness. Protected by the gaze outlet's lock.
        std::optional<int64_t> _unpairedGaze;
        bool _imageAsGif = false;
        std::vector<uint8_t> _imageBuffer;
        bool _includeEyeOpennessInGaze = false;
        TobiiTypes::AsyncError _callbackError;
        std::unique_ptr<CallbackLink> _callbackLink{new CallbackLink{.sender = this}};
    };

    class Receiver
    {
    public:
        template <class DataType>
        class Inlet
        {
        public:
            Inlet(const lsl::stream_info& streamInfo_) :
                _streamInfo(streamInfo_),
                _lsl_inlet(connect())
            {}

            lsl::stream_inlet connect() const
            {
                return std::is_same_v<DataType, LSLTypes::eyeImage>
                    ? lsl::stream_inlet(_streamInfo, imageBufferSamples, 0, true, transp_bufsize_samples)
                    : lsl::stream_inlet(_streamInfo);
            }

            lsl::stream_info                _streamInfo;
            lsl::stream_inlet               _lsl_inlet;
            double                          _correction{};
            std::vector<DataType>           _buffer;
            mutex_type                      _mutex;
        };

        // short names for very long Tobii data types
        using gaze          = LSLTypes::gaze;       // getType() -> Titta::Stream::Gaze
        using notification  = LSLTypes::notification;   // getType() -> Titta::Stream::Notification
        using eyeImage      = LSLTypes::eyeImage;   // getType() -> Titta::Stream::EyeImage
        using extSignal     = LSLTypes::extSignal;  // getType() -> Titta::Stream::ExtSignal
        using timeSync      = LSLTypes::timeSync;   // getType() -> Titta::Stream::TimeSync
        using positioning   = LSLTypes::positioning;// getType() -> Titta::Stream::Positioning
        using AllInlets = std::variant<
            Inlet<gaze>,
            Inlet<notification>,
            Inlet<eyeImage>,
            Inlet<extSignal>,
            Inlet<timeSync>,
            Inlet<positioning>
        >;

        // subscribe to stream, allocate buffer resources
        Receiver(lsl::stream_info streamInfo_, std::optional<size_t> initialBufferSize_ = std::nullopt, std::optional<bool> doStartRecording_ = std::nullopt);
        Receiver(std::string streamSourceID_, std::optional<size_t> initialBufferSize_ = std::nullopt, std::optional<bool> doStartRecording_ = std::nullopt);
        ~Receiver();

        // query what streams are available (optionally filter by type, empty string means no filter)
        static std::vector<lsl::stream_info> GetStreams(std::string stream_ = "", const std::optional<double> timeout_ = {}, bool snake_case_on_stream_not_found = false);
        static std::vector<lsl::stream_info> GetStreams(std::optional<Titta::Stream> stream_ = {}, const std::optional<double> timeout_ = {});

        // info about inlet (desc is set now)
        lsl::stream_info getInfo() const;
        Titta::Stream    getType() const;

        // actually start pulling samples from it
        void start();

        bool isRecording() const;

        // consume samples (by default all)
        template <typename DataType>    // e.g. TittaLSL::Receiver::gaze
        std::vector<DataType> consumeN(std::optional<size_t> NSamp_ = std::nullopt, std::optional<Titta::BufferSide> side_ = std::nullopt);
        // consume samples within given timestamps (inclusive, by default whole buffer)
        template <typename DataType>
        std::vector<DataType> consumeTimeRange(std::optional<int64_t> timeStart_ = std::nullopt, std::optional<int64_t> timeEnd_ = std::nullopt, std::optional<bool> timeIsLocalTime_ = std::nullopt);

        // peek samples (by default only last one, can specify how many to peek, and from which side of buffer)
        template <typename DataType>
        std::vector<DataType> peekN(std::optional<size_t> NSamp_ = std::nullopt, std::optional<Titta::BufferSide> side_ = std::nullopt);
        // peek samples within given timestamps (inclusive, by default whole buffer)
        template <typename DataType>
        std::vector<DataType> peekTimeRange(std::optional<int64_t> timeStart_ = std::nullopt, std::optional<int64_t> timeEnd_ = std::nullopt, std::optional<bool> timeIsLocalTime_ = std::nullopt);

        // clear all buffer contents
        void clear();
        // clear contents buffer within given timestamps (inclusive, by default whole buffer)
        void clearTimeRange(std::optional<int64_t> timeStart_ = std::nullopt, std::optional<int64_t> timeEnd_ = std::nullopt, std::optional<bool> timeIsLocalTime_ = std::nullopt);

        // stop, optionally deletes the buffer. Can be continued with start()
        void stop(std::optional<bool> clearBuffer_ = std::nullopt);

    private:
        void create(lsl::stream_info streamInfo_, std::optional<size_t> initialBufferSize_ = std::nullopt, std::optional<bool> doStartListening_ = std::nullopt);

        template <typename DataType>
        void checkInletType() const;
        void stopWorker(); // caller holds _control
        template <typename DataType>
        Inlet<DataType>& getInlet() const;
        // worker function
        template <typename DataType>
        void recorderThreadFunc();

    private:
        std::unique_ptr<AllInlets>  _inlet;
        mutable std::mutex _control;
        std::thread _recorder;
        std::atomic<bool> _stopped{true};
        bool _needNewInlet = false;
        TobiiTypes::AsyncError _workerError;
    };
}
