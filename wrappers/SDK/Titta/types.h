#pragma once
#include <array>
#include <cstddef>
#include <cstdint>
#include <exception>
#include <limits>
#include <mutex>
#include <optional>
#include <shared_mutex>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

#include <tobii_research_streams.h>
#include <tobii_research_calibration.h>

using mutex_type = std::shared_mutex;
using read_lock  = std::shared_lock<mutex_type>;
using write_lock = std::unique_lock<mutex_type>;

namespace TobiiTypes
{
    // Keep exceptions inside C callbacks and worker threads until the next API read.
    class AsyncError
    {
    public:
        void capture() noexcept
        {
            std::lock_guard lock(mutex);
            if (!error)
                error = std::current_exception();
        }
        void check() const
        {
            std::lock_guard lock(mutex);
            if (error)
                std::rethrow_exception(std::exchange(error, nullptr));
        }
    private:
        mutable std::mutex mutex;
        mutable std::exception_ptr error;
    };

    class eyeTracker
    {
    public:
        eyeTracker() = default;
        eyeTracker(TobiiResearchEyeTracker* et_);
        eyeTracker(std::string deviceName_, std::string serialNumber_, std::string model_, std::string firmwareVersion_, std::string runtimeVersion_, std::string address_,
            float frequency_, std::string trackingMode_, TobiiResearchCapabilities capabilities_, std::vector<float> supportedFrequencies_, std::vector<std::string> supportedModes_);

        void refreshInfo(std::optional<std::string> paramToRefresh_ = std::nullopt);

    public:
        TobiiResearchEyeTracker*    et = nullptr;
        std::string                 deviceName, serialNumber, model, firmwareVersion, runtimeVersion, address;
        float                       frequency = 0.f;
        std::string                 trackingMode;
        TobiiResearchCapabilities   capabilities = TOBII_RESEARCH_CAPABILITIES_NONE;
        std::vector<float>          supportedFrequencies;
        std::vector<std::string>    supportedModes;
    };

    // extended gaze data (for merging gaze and eye openness)
    struct gazeOrigin
    {
        // The gaze origin position in 3D in the user coordinate system.
        TobiiResearchPoint3D position_in_user_coordinates = { std::numeric_limits<float>::quiet_NaN(), std::numeric_limits<float>::quiet_NaN(), std::numeric_limits<float>::quiet_NaN() };

        // The validity of the gaze origin data.
        TobiiResearchValidity validity = TOBII_RESEARCH_VALIDITY_INVALID;

        bool available = false;
    };

    struct pupilData
    {
        // The diameter of the pupil in millimeters.
        float diameter = std::numeric_limits<float>::quiet_NaN();

        // The validity of the pupil data.
        TobiiResearchValidity validity = TOBII_RESEARCH_VALIDITY_INVALID;

        bool available = false;
    };

    struct gazePoint
    {
        // The gaze point position in 2D on the active display area.
        TobiiResearchNormalizedPoint2D position_on_display_area = { std::numeric_limits<float>::quiet_NaN(), std::numeric_limits<float>::quiet_NaN() };

        // The gaze point position in 3D in the user coordinate system.
        TobiiResearchPoint3D position_in_user_coordinates = { std::numeric_limits<float>::quiet_NaN(), std::numeric_limits<float>::quiet_NaN(), std::numeric_limits<float>::quiet_NaN() };

        // The validity of the gaze point data.
        TobiiResearchValidity validity = TOBII_RESEARCH_VALIDITY_INVALID;

        bool available = false;
    };

    struct eyeOpenness
    {
        // The value of the right absolute eye openness.
        float diameter = std::numeric_limits<float>::quiet_NaN();

        // The validity of the eye openness data.
        TobiiResearchValidity validity = TOBII_RESEARCH_VALIDITY_INVALID;

        bool available = false;
    };

    struct eyeData
    {
        // The gaze point data.
        gazePoint   gaze_point;

        // The pupil data.
        pupilData   pupil;

        // The gaze origin data.
        gazeOrigin  gaze_origin;

        // The eye openness data.
        eyeOpenness eye_openness;
    };

    struct gazeData
    {
        // The gaze data for the left eye.
        eyeData left_eye;

        // The gaze data for the right eye.
        eyeData right_eye;

        // The time stamp according to the eye tracker's internal clock.
        int64_t device_time_stamp;

        // The time stamp according to the computer's internal clock.
        int64_t system_time_stamp;
    };

    // C++ wrapper to copy the callback payload into
    class eyeImage
    {
    public:
        eyeImage() :
            is_gif(false),
            device_time_stamp(0),
            system_time_stamp(0),
            bits_per_pixel(0),
            padding_per_pixel(0),
            width(0),
            height(0),
            region_id(0),
            region_top(0),
            region_left(0),
            type(TOBII_RESEARCH_EYE_IMAGE_TYPE_UNKNOWN),
            camera_id(0),
            data_size(0)
        {}
        eyeImage(const TobiiResearchEyeImage* e_) :
            is_gif(false),
            device_time_stamp(e_->device_time_stamp),
            system_time_stamp(e_->system_time_stamp),
            bits_per_pixel(e_->bits_per_pixel),
            padding_per_pixel(e_->padding_per_pixel),
            width(e_->width),
            height(e_->height),
            region_id(e_->region_id),
            region_top(e_->top),
            region_left(e_->left),
            type(e_->type),
            camera_id(e_->camera_id)
        {
            setData(static_cast<const uint8_t*>(e_->data), e_->data_size);
        }
        eyeImage(const TobiiResearchEyeImageGif* e_) :
            is_gif(true),
            device_time_stamp(e_->device_time_stamp),
            system_time_stamp(e_->system_time_stamp),
            bits_per_pixel(0),
            padding_per_pixel(0),
            width(0),
            height(0),
            region_id(e_->region_id),
            region_top(e_->top),
            region_left(e_->left),
            type(e_->type),
            camera_id(e_->camera_id)
        {
            setData(static_cast<const uint8_t*>(e_->image_data), e_->image_size);
        }

        const uint8_t* data() const { return _eyeIm.data(); }
        uint8_t* data() { return _eyeIm.data(); }
        void setData(const uint8_t* data_, size_t bytes)
        {
            if (bytes)
                _eyeIm.assign(data_, data_ + bytes);
            else
                _eyeIm.clear();
            data_size = _eyeIm.size();
        }
        void validateLayout() const
        {
            if (data_size != _eyeIm.size() || (!is_gif &&
                (width <= 0 || height <= 0 || bits_per_pixel + padding_per_pixel != 8 ||
                 static_cast<uint64_t>(width) * height != data_size)))
                throw std::runtime_error("Invalid eye image size or unsupported pixel format");
        }

        bool						is_gif;
        int64_t                     device_time_stamp;
        int64_t                     system_time_stamp;
        int                         bits_per_pixel;
        int                         padding_per_pixel;
        int                         width;
        int                         height;
        int                         region_id;
        int                         region_top;
        int                         region_left;
        TobiiResearchEyeImageType   type;
        int                         camera_id;
        size_t                      data_size;
    private:
        std::vector<uint8_t> _eyeIm;
    };

    // My own almost POD class for Tobii log messages, for safe resource management
    // of the message heap array member
    class logMessage
    {
    public:
        logMessage() = default;
        logMessage(const int64_t system_time_stamp_, const TobiiResearchLogSource source_, const TobiiResearchLogLevel level_, std::string message_) :
            system_time_stamp(system_time_stamp_),
            source(source_),
            level(level_),
            message(std::move(message_))
        {}

    public:
        int64_t                system_time_stamp = 0;
        TobiiResearchLogSource source = TOBII_RESEARCH_LOG_SOURCE_STREAM_ENGINE;
        TobiiResearchLogLevel  level  = TOBII_RESEARCH_LOG_LEVEL_ERROR;
        std::string            message;
    };

    // My own almost POD class for Tobii stream error messages, for safe resource management
    // of the message heap array member
    class streamErrorMessage
    {
    public:
        streamErrorMessage() = default;
        streamErrorMessage(std::string serial_, const int64_t system_time_stamp_, const TobiiResearchStreamError error_, const TobiiResearchStreamErrorSource source_, std::string message_) :
            machine_serial(std::move(serial_)),
            system_time_stamp(system_time_stamp_),
            error(error_),
            source(source_),
            message(std::move(message_))
        {}

    public:
        std::string                     machine_serial;
        int64_t                         system_time_stamp = 0;
        TobiiResearchStreamError        error  = TOBII_RESEARCH_STREAM_ERROR_CONNECTION_LOST;
        TobiiResearchStreamErrorSource  source = TOBII_RESEARCH_STREAM_ERROR_SOURCE_USER;
        std::string                     message;
    };

    // My own almost class for Tobii notifications, for turning the union into something nicer to deal with
    class notification
    {
    public:
        notification() = default;
        notification(const TobiiResearchNotification notification_) :
            system_time_stamp(notification_.system_time_stamp),
            notification_type(notification_.notification_type)
        {
            // fill optional fields, depending on type of notification
            if (notification_type==TOBII_RESEARCH_NOTIFICATION_DEVICE_FAULTS || notification_type==TOBII_RESEARCH_NOTIFICATION_DEVICE_WARNINGS)
                errors_or_warnings = notification_.value.text;
            else if (notification_type==TOBII_RESEARCH_NOTIFICATION_DISPLAY_AREA_CHANGED)
                display_area = notification_.value.display_area;
            else if (notification_type==TOBII_RESEARCH_NOTIFICATION_GAZE_OUTPUT_FREQUENCY_CHANGED)
                output_frequency = notification_.value.output_frequency;
        }
        notification(const int64_t system_time_stamp_, const TobiiResearchNotificationType notification_type_, std::optional<float> output_frequency_, std::optional<TobiiResearchDisplayArea> display_area_, std::optional<std::string> errors_or_warnings_) :
            system_time_stamp(system_time_stamp_),
            notification_type(notification_type_),
            output_frequency(output_frequency_),
            display_area(display_area_),
            errors_or_warnings(errors_or_warnings_)
        {}

    public:
        int64_t                                 system_time_stamp = 0;
        TobiiResearchNotificationType           notification_type = TOBII_RESEARCH_NOTIFICATION_UNKNOWN;
        std::optional<float>                    output_frequency;
        std::optional<TobiiResearchDisplayArea> display_area;
        std::optional<std::string>              errors_or_warnings;
    };


    //// calibration
    // replacements for some Tobii classes, so we don't have to deal with their C-arrays
    struct CalibrationPoint
    {
        CalibrationPoint() = default;
        CalibrationPoint(const TobiiResearchNormalizedPoint2D pos_, std::vector<TobiiResearchCalibrationSample> samples_) :
            position_on_display_area(pos_),
            calibration_samples(std::move(samples_))
        {}
        CalibrationPoint(const TobiiResearchCalibrationPoint in_)
        {
            position_on_display_area = in_.position_on_display_area;
            if (in_.calibration_samples)
                calibration_samples = std::vector<TobiiResearchCalibrationSample>(in_.calibration_samples, in_.calibration_samples + in_.calibration_sample_count);
        }

        TobiiResearchNormalizedPoint2D position_on_display_area;
        std::vector<TobiiResearchCalibrationSample> calibration_samples;
    };

    struct CalibrationResult
    {
        CalibrationResult() = default;
        CalibrationResult(std::vector<CalibrationPoint> points_, const TobiiResearchCalibrationStatus status_) :
            calibration_points(std::move(points_)),
            status(status_)
        {}
        CalibrationResult(const TobiiResearchCalibrationResult* in_)
        {
            if (in_)
            {
                status = in_->status;
                if (in_->calibration_points)
                    calibration_points.insert(calibration_points.end(), &in_->calibration_points[0], &in_->calibration_points[in_->calibration_point_count]);
            }
        }

        std::vector<CalibrationPoint> calibration_points;
        TobiiResearchCalibrationStatus status = TOBII_RESEARCH_CALIBRATION_FAILURE;
    };

    // enums and classes for my calibration machinery
    enum class CalibrationState
    {
        NotYetEntered,
        AwaitingCalPoint,
        CollectingData,
        DiscardingData,
        Computing,
        GettingCalibrationData,
        ApplyingCalibrationData,
        Left
    };

    enum class CalibrationAction
    {
        Nothing,
        Enter,
        CollectData,
        DiscardData,
        Compute,
        GetCalibrationData,
        ApplyCalibrationData,
        Exit
    };

    struct CalibrationWorkItem
    {
        CalibrationAction	                action = CalibrationAction::Nothing;
        // some actions need one or multiple of the below
        std::optional<std::array<float,2>>  coordinates;
        std::optional<std::string>          eye;
        std::optional<std::vector<uint8_t>> calibrationData;
    };

    struct CalibrationWorkResult
    {
        CalibrationWorkItem                 workItem;
        TobiiResearchStatus                 status;
        std::string                         statusString;
        // some results may have one of the below attached
        std::optional<CalibrationResult>    calibrationResult;
        std::optional<std::vector<uint8_t>> calibrationData;
    };
}
