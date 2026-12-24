#define _CRT_SECURE_NO_WARNINGS
#include "Titta/Titta.h"
#include "Titta/utils.h"

#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <stdexcept>
#include <string>
#include <utility>
#include <variant>
#include <vector>

#include <nanobind/nanobind.h>
#include <nanobind/stl/optional.h>
#include <nanobind/stl/string.h>
#include <nanobind/stl/variant.h>
#include <nanobind/stl/vector.h>
namespace py = nanobind;
using namespace nanobind::literals;

#include "TittaPy/titta_python_helpers.h"


namespace
{
using titta_python::FieldToNpArray;
using titta_python::TobiiFieldToNpArray;

py::dict StructVectorToDict(std::vector<Titta::gaze>&& data_)
{
    py::dict out;

    // 1. device timestamps
    titta_python::FieldToNpArray<true>(out, data_, "device_time_stamp", &Titta::gaze::device_time_stamp);
    // 2. system timestamps
    titta_python::FieldToNpArray<true>(out, data_, "system_time_stamp", &Titta::gaze::system_time_stamp);
    // 3. left  eye data
    titta_python::eyeDataToNumpyArrays(out, data_, "left", &Titta::gaze::left_eye);
    // 4. right eye data
    titta_python::eyeDataToNumpyArrays(out, data_, "right", &Titta::gaze::right_eye);

    return out;
}

py::dict StructVectorToDict(std::vector<Titta::eyeImage>&& data_)
{
    py::dict out;
    titta_python::eyeImagesToDict(out, data_);
    return out;
}

py::dict StructVectorToDict(std::vector<Titta::extSignal>&& data_)
{
    py::dict out;

    FieldToNpArray<true>(out, data_, "device_time_stamp", &Titta::extSignal::device_time_stamp);
    FieldToNpArray<true>(out, data_, "system_time_stamp", &Titta::extSignal::system_time_stamp);
    FieldToNpArray<true>(out, data_, "value"            , &Titta::extSignal::value);
    FieldToNpArray<false>(out, data_, "change_type"     , &Titta::extSignal::change_type);

    return out;
}

py::dict StructVectorToDict(std::vector<Titta::timeSync>&& data_)
{
    py::dict out;

    FieldToNpArray<true>(out, data_, "system_request_time_stamp" , &Titta::timeSync::system_request_time_stamp);
    FieldToNpArray<true>(out, data_, "device_time_stamp"         , &Titta::timeSync::device_time_stamp);
    FieldToNpArray<true>(out, data_, "system_response_time_stamp", &Titta::timeSync::system_response_time_stamp);

    return out;
}

py::dict StructVectorToDict(std::vector<Titta::positioning>&& data_)
{
    py::dict out;

    TobiiFieldToNpArray(out, data_, "left_user_position"        , &Titta::positioning::left_eye , &TobiiResearchEyeUserPositionGuide::user_position);
    FieldToNpArray<true>(out, data_, "left_user_position_valid" , &Titta::positioning::left_eye , &TobiiResearchEyeUserPositionGuide::validity, TOBII_RESEARCH_VALIDITY_VALID);
    TobiiFieldToNpArray(out, data_, "right_user_position"       , &Titta::positioning::right_eye, &TobiiResearchEyeUserPositionGuide::user_position);
    FieldToNpArray<true>(out, data_, "right_user_position_valid", &Titta::positioning::right_eye, &TobiiResearchEyeUserPositionGuide::validity, TOBII_RESEARCH_VALIDITY_VALID);

    return out;
}

py::dict StructVectorToDict(std::vector<Titta::notification>&& data_)
{
    py::dict out;
    titta_python::notificationsToDict(out, data_);
    return out;
}

py::dict StructToDict(const Titta::logMessage& data_)
{
    py::dict d;

    // NB: same keys as for a stream error
    d["type"]                   = "log message";
    d["machine_serial_number"]  = "";
    d["system_time_stamp"]      = data_.system_time_stamp;
    d["source"]                 = data_.source;
    d["level_or_error"]         = data_.level;
    d["message"]                = data_.message;

    return d;
}

py::dict StructToDict(const Titta::streamError& data_)
{
    py::dict d;

    // NB: same keys as for a log message
    d["type"]                   = "stream error";
    d["machine_serial_number"]  = data_.machine_serial;
    d["system_time_stamp"]      = data_.system_time_stamp;
    d["source"]                 = data_.source;
    d["level_or_error"]         = data_.error;
    d["message"]                = data_.message;

    return d;
}

py::list StructVectorToList(std::vector<std::variant<TobiiTypes::logMessage, TobiiTypes::streamErrorMessage>>&& data_)
{
    py::list out;

    for (auto&& item : data_)
        out.append(std::visit([](auto& a_) {return StructToDict(a_); }, item));

    return out;
}

void FieldToNpArray(py::dict& out_, const std::vector<TobiiResearchCalibrationSample>& data_, const std::string& name_, TobiiResearchCalibrationEyeData TobiiResearchCalibrationSample::* field_)
{
    TobiiFieldToNpArray  (out_, data_, name_ + "_position_on_display_area", field_, &TobiiResearchCalibrationEyeData::position_on_display_area);
    FieldToNpArray<false>(out_, data_, name_ + "_validity"                , field_, &TobiiResearchCalibrationEyeData::validity);
}

py::list StructVectorToList(const std::vector<TobiiTypes::CalibrationPoint>& data_)
{
    py::list out;

    for (auto&& i : data_)
    {
        py::dict d;

        d["position_on_display_area_x"] = i.position_on_display_area.x;
        d["position_on_display_area_y"] = i.position_on_display_area.y;

        FieldToNpArray(d, i.calibration_samples, "samples_left",  &TobiiResearchCalibrationSample::left_eye);
        FieldToNpArray(d, i.calibration_samples, "samples_right", &TobiiResearchCalibrationSample::right_eye);

        out.append(d);
    }

    return out;
}

py::dict StructToDict(const TobiiTypes::CalibrationResult& data_)
{
    py::dict d;

    d["points"] = StructVectorToList(data_.calibration_points);
    d["status"] = data_.status;

    return d;
}

py::dict StructToDict(const TobiiTypes::CalibrationWorkItem& data_)
{
    py::dict d;

    d["action"] = data_.action;
    if (data_.coordinates.has_value())
        d["coordinates"] = *data_.coordinates;
    if (data_.eye.has_value())
        d["eye"] = *data_.eye;
    if (data_.calibrationData.has_value())
        d["calibration_data"] = titta_python::toBytes(*data_.calibrationData);

    return d;
}

py::dict StructToDict(const TobiiTypes::CalibrationWorkResult& data_)
{
    py::dict d;

    d["work_item"] = StructToDict(data_.workItem);
    d["status"] = static_cast<int>(data_.status);
    d["status_string"] = data_.statusString;
    if (data_.calibrationResult.has_value())
        d["calibration_result"] = StructToDict(*data_.calibrationResult);
    if (data_.calibrationData.has_value())
        d["calibration_data"] = titta_python::toBytes(*data_.calibrationData);

    return d;
}

py::list StructVectorToList(const std::vector<TobiiTypes::eyeTracker>& data_)
{
    py::list out;

    for (auto&& i : data_)
        out.append(titta_python::eyeTrackerToDict(i));

    return out;
}

}


// start module scope
NB_MODULE(TITTA_PY_MODULE(TittaPy), m)
{
    // capabilities
    py::enum_<TobiiResearchCapabilities>(m, "capability")
        .value("can_set_display_area", TOBII_RESEARCH_CAPABILITIES_CAN_SET_DISPLAY_AREA)
        .value("has_external_signal", TOBII_RESEARCH_CAPABILITIES_HAS_EXTERNAL_SIGNAL)
        .value("has_eye_images", TOBII_RESEARCH_CAPABILITIES_HAS_EYE_IMAGES)
        .value("has_gaze_data", TOBII_RESEARCH_CAPABILITIES_HAS_GAZE_DATA)
        .value("can_do_screen_based_calibration", TOBII_RESEARCH_CAPABILITIES_CAN_DO_SCREEN_BASED_CALIBRATION)
        .value("can_do_monocular_calibration", TOBII_RESEARCH_CAPABILITIES_CAN_DO_MONOCULAR_CALIBRATION)
        .value("has_eye_openness_data", TOBII_RESEARCH_CAPABILITIES_HAS_EYE_OPENNESS_DATA)
        ;
    // logging
    py::enum_<TobiiResearchLogSource>(m, "log_source")
        .value("stream_engine", TobiiResearchLogSource::TOBII_RESEARCH_LOG_SOURCE_STREAM_ENGINE)
        .value("SDK", TobiiResearchLogSource::TOBII_RESEARCH_LOG_SOURCE_SDK)
        .value("firmware_upgrade", TobiiResearchLogSource::TOBII_RESEARCH_LOG_SOURCE_FIRMWARE_UPGRADE)
        ;
    py::enum_<TobiiResearchLogLevel>(m, "log_level")
        .value("error", TobiiResearchLogLevel::TOBII_RESEARCH_LOG_LEVEL_ERROR)
        .value("warning", TobiiResearchLogLevel::TOBII_RESEARCH_LOG_LEVEL_WARNING)
        .value("information", TobiiResearchLogLevel::TOBII_RESEARCH_LOG_LEVEL_INFORMATION)
        .value("debug", TobiiResearchLogLevel::TOBII_RESEARCH_LOG_LEVEL_DEBUG)
        .value("trace", TobiiResearchLogLevel::TOBII_RESEARCH_LOG_LEVEL_TRACE)
        ;
    py::enum_<TobiiResearchStreamError>(m, "stream_error")
        .value("connection_lost", TobiiResearchStreamError::TOBII_RESEARCH_STREAM_ERROR_CONNECTION_LOST)
        .value("insufficient_license", TobiiResearchStreamError::TOBII_RESEARCH_STREAM_ERROR_INSUFFICIENT_LICENSE)
        .value("not_supported", TobiiResearchStreamError::TOBII_RESEARCH_STREAM_ERROR_NOT_SUPPORTED)
        .value("too_many_subscribers", TobiiResearchStreamError::TOBII_RESEARCH_STREAM_ERROR_TOO_MANY_SUBSCRIBERS)
        .value("internal_error", TobiiResearchStreamError::TOBII_RESEARCH_STREAM_ERROR_INTERNAL_ERROR)
        .value("user_error", TobiiResearchStreamError::TOBII_RESEARCH_STREAM_ERROR_USER_ERROR)
        ;
    py::enum_<TobiiResearchStreamErrorSource>(m, "stream_error_source")
        .value("user", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_USER)
        .value("stream_pump", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_STREAM_PUMP)
        .value("subscription_gaze_data", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_SUBSCRIPTION_GAZE_DATA)
        .value("subscription_external_signal", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_SUBSCRIPTION_EXTERNAL_SIGNAL)
        .value("subscription_time_synchronization_data", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_SUBSCRIPTION_TIME_SYNCHRONIZATION_DATA)
        .value("subscription_eye_image", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_SUBSCRIPTION_EYE_IMAGE)
        .value("subscription_notification", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_SUBSCRIPTION_NOTIFICATION)
        .value("subscription_user_position_guide", TobiiResearchStreamErrorSource::TOBII_RESEARCH_STREAM_ERROR_SOURCE_SUBSCRIPTION_USER_POSITION_GUIDE)
        ;
    // license
    py::enum_<TobiiResearchLicenseValidationResult>(m, "license_validation_result")
        .value("ok", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_OK)
        .value("tampered", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_TAMPERED)
        .value("invalid_application_signature", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_INVALID_APPLICATION_SIGNATURE)
        .value("nonsigned_application", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_NONSIGNED_APPLICATION)
        .value("expired", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_EXPIRED)
        .value("premature", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_PREMATURE)
        .value("invalid_process_name", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_INVALID_PROCESS_NAME)
        .value("invalid_serial_number", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_INVALID_SERIAL_NUMBER)
        .value("invalid_model", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_INVALID_MODEL)
        .value("unknown", TobiiResearchLicenseValidationResult::TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_UNKNOWN)
        ;
    // calibration
    py::enum_<TobiiTypes::CalibrationState>(m, "calibration_state")
        .value("not_yet_entered", TobiiTypes::CalibrationState::NotYetEntered)
        .value("awaiting_cal_point", TobiiTypes::CalibrationState::AwaitingCalPoint)
        .value("collecting_data", TobiiTypes::CalibrationState::CollectingData)
        .value("discarding_data", TobiiTypes::CalibrationState::DiscardingData)
        .value("computing", TobiiTypes::CalibrationState::Computing)
        .value("getting_calibration_data", TobiiTypes::CalibrationState::GettingCalibrationData)
        .value("applying_calibration_data", TobiiTypes::CalibrationState::ApplyingCalibrationData)
        .value("left", TobiiTypes::CalibrationState::Left)
        ;
    py::enum_<TobiiTypes::CalibrationAction>(m, "calibration_action")
        .value("nothing", TobiiTypes::CalibrationAction::Nothing)
        .value("enter", TobiiTypes::CalibrationAction::Enter)
        .value("collect_data", TobiiTypes::CalibrationAction::CollectData)
        .value("discard_data", TobiiTypes::CalibrationAction::DiscardData)
        .value("compute", TobiiTypes::CalibrationAction::Compute)
        .value("get_calibration_data", TobiiTypes::CalibrationAction::GetCalibrationData)
        .value("apply_calibration_data", TobiiTypes::CalibrationAction::ApplyCalibrationData)
        .value("exit", TobiiTypes::CalibrationAction::Exit)
        ;
    py::enum_<TobiiResearchCalibrationStatus>(m, "calibration_status")
        .value("failure", TobiiResearchCalibrationStatus::TOBII_RESEARCH_CALIBRATION_FAILURE)
        .value("success", TobiiResearchCalibrationStatus::TOBII_RESEARCH_CALIBRATION_SUCCESS)
        .value("success_left_eye", TobiiResearchCalibrationStatus::TOBII_RESEARCH_CALIBRATION_SUCCESS_LEFT_EYE)
        .value("success_right_eye", TobiiResearchCalibrationStatus::TOBII_RESEARCH_CALIBRATION_SUCCESS_RIGHT_EYE)
        ;
    py::enum_<TobiiResearchSelectedEye>(m, "selected_eye")
        .value("left", TobiiResearchSelectedEye::TOBII_RESEARCH_SELECTED_EYE_LEFT)
        .value("right", TobiiResearchSelectedEye::TOBII_RESEARCH_SELECTED_EYE_RIGHT)
        .value("both", TobiiResearchSelectedEye::TOBII_RESEARCH_SELECTED_EYE_BOTH)
        ;
    py::enum_<TobiiResearchCalibrationEyeValidity>(m, "calibration_eye_validity")
        .value("invalid_and_not_used", TobiiResearchCalibrationEyeValidity::TOBII_RESEARCH_CALIBRATION_EYE_VALIDITY_INVALID_AND_NOT_USED)
        .value("valid_but_not_used", TobiiResearchCalibrationEyeValidity::TOBII_RESEARCH_CALIBRATION_EYE_VALIDITY_VALID_BUT_NOT_USED)
        .value("valid_and_used", TobiiResearchCalibrationEyeValidity::TOBII_RESEARCH_CALIBRATION_EYE_VALIDITY_VALID_AND_USED)
        .value("unknown", TobiiResearchCalibrationEyeValidity::TOBII_RESEARCH_CALIBRATION_EYE_VALIDITY_UNKNOWN)
        ;
    // streams
    py::enum_<TobiiResearchEyeImageType>(m, "eye_image_type")
        .value("full_image", TobiiResearchEyeImageType::TOBII_RESEARCH_EYE_IMAGE_TYPE_FULL)
        .value("cropped_image", TobiiResearchEyeImageType::TOBII_RESEARCH_EYE_IMAGE_TYPE_CROPPED)
        .value("multi_roi_image", TobiiResearchEyeImageType::TOBII_RESEARCH_EYE_IMAGE_TYPE_MULTI_ROI)
        .value("unknown", TobiiResearchEyeImageType::TOBII_RESEARCH_EYE_IMAGE_TYPE_UNKNOWN)
        ;
    py::enum_<TobiiResearchExternalSignalChangeType>(m, "external_signal_change_type")
        .value("value_changed", TobiiResearchExternalSignalChangeType::TOBII_RESEARCH_EXTERNAL_SIGNAL_VALUE_CHANGED)
        .value("initial_value", TobiiResearchExternalSignalChangeType::TOBII_RESEARCH_EXTERNAL_SIGNAL_INITIAL_VALUE)
        .value("connection_restored", TobiiResearchExternalSignalChangeType::TOBII_RESEARCH_EXTERNAL_SIGNAL_CONNECTION_RESTORED)
        ;
    py::enum_<TobiiResearchNotificationType>(m, "notification_type")
        .value("connection_lost", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_CONNECTION_LOST)
        .value("connection_restored", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_CONNECTION_RESTORED)
        .value("calibration_mode_entered", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_CALIBRATION_MODE_ENTERED)
        .value("calibration_mode_left", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_CALIBRATION_MODE_LEFT)
        .value("calibration_changed", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_CALIBRATION_CHANGED)
        .value("display_area_changed", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_DISPLAY_AREA_CHANGED)
        .value("gaze_output_frequency_changed", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_GAZE_OUTPUT_FREQUENCY_CHANGED)
        .value("eye_tracking_mode_changed", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_EYE_TRACKING_MODE_CHANGED)
        .value("device_faults", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_DEVICE_FAULTS)
        .value("device_warnings", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_DEVICE_WARNINGS)
#if TOBII_SDK_MAJOR_VERSION==2
        .value("stream_buffer_overflow", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_STREAM_BUFFER_OVERFLOW)
#else
        .value("track_box_changed", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_TRACK_BOX_CHANGED)
#endif
        .value("notification_unknown", TobiiResearchNotificationType::TOBII_RESEARCH_NOTIFICATION_UNKNOWN)
        ;

    //// global SDK functions
    m.def("get_SDK_version", []() { const auto v = Titta::getSDKVersion(); return string_format("%d.%d.%d.%d", v.major, v.minor, v.revision, v.build); });
    m.def("get_system_timestamp", &Titta::getSystemTimestamp);
    m.def("find_all_eye_trackers", []() {
        return StructVectorToList(titta_python::withoutGIL([] { return Titta::findAllEyeTrackers(); }));
    });
    m.def("get_eye_tracker_from_address", [](std::string address) {
        return titta_python::eyeTrackerToDict(titta_python::withoutGIL([&] { return Titta::getEyeTrackerFromAddress(std::move(address)); }));
    });
    // logging
    m.def("start_logging", &Titta::startLogging,
        py::arg("initial_buffer_size") = std::nullopt, py::call_guard<py::gil_scoped_release>());
    m.def("get_log", [](std::optional<bool> clearLog_) -> py::list { return StructVectorToList(titta_python::withoutGIL([&] { return Titta::getLog(clearLog_); })); },
        py::arg("clear_log") = std::nullopt);
    m.def("stop_logging", &Titta::stopLogging, py::call_guard<py::gil_scoped_release>());
    m.def("is_logging", &Titta::isLogging, py::call_guard<py::gil_scoped_release>());
    py::module_::import_("atexit").attr("register")(m.attr("stop_logging"));

    // stream and buffer side info. The check functions raise an exception if the input is not valid
    m.def("check_stream", [](std::string stream_) { Titta::stringToStream(std::move(stream_), true); return true; }, "stream"_a);
    m.def("check_buffer_side", [](std::string side_) { Titta::stringToBufferSide(std::move(side_)); return true; }, "side"_a);
    m.def("get_all_streams", []() { return Titta::getAllStreams(true); });
    m.def("get_all_buffer_sides", &Titta::getAllBufferSides);

    // main class
    // NB: the GIL is released for calls that may take long or wait for a lock.
    // It is not released for calls that refresh or read the stored eye tracker
    // info (such as the properties below), as that info has no lock of its own.
    auto cET = py::class_<Titta>(m, "EyeTracker")
        .def(py::init<std::string>(),"address"_a, py::call_guard<py::gil_scoped_release>())

        .def("__repr__",
            [](Titta& instance_)
            {
                const auto info = instance_.getEyeTrackerInfo();
                return string_format(
#ifdef NDEBUG
                    "<%s (%s, %s) @%.0f Hz at '%s'>",
#else
                    "<TittaPy.EyeTracker connected to '%s' (%s, %s) @%.0f Hz at '%s'>",
#endif
                    info.model.c_str(),
                    info.serialNumber.c_str(),
                    info.deviceName.c_str(),
                    info.frequency,
                    info.address.c_str()
                );
            })

        //// eye-tracker specific getters and setters
        .def_prop_ro("info", [](Titta& instance) {
            return titta_python::eyeTrackerToDict(instance.getEyeTrackerInfo());
        })
        .def_prop_rw("device_name",           [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("deviceName").deviceName; }, &Titta::setDeviceName)
        .def_prop_ro("serial_number",         [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("serialNumber").serialNumber; })
        .def_prop_ro("model",                 [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("model").model; })
        .def_prop_ro("firmware_version",      [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("firmwareVersion").firmwareVersion; })
        .def_prop_ro("runtime_version",       [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("runtimeVersion").runtimeVersion; })
        .def_prop_ro("address",               [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("address").address; })
        .def_prop_ro("capabilities",          [](Titta& instance_) { return titta_python::capabilitiesToList(instance_.getEyeTrackerInfo("capabilities").capabilities); })
        .def_prop_ro("supported_frequencies", [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("supportedFrequencies").supportedFrequencies; })
        .def_prop_ro("supported_modes",       [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("supportedModes").supportedModes; })
        .def_prop_rw("frequency",             [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("frequency").frequency; }, &Titta::setFrequency)
        .def_prop_rw("tracking_mode",         [](Titta& instance_) { return                    instance_.getEyeTrackerInfo("trackingMode").trackingMode; }, &Titta::setTrackingMode)
        .def_prop_rw("display_area",
            [](const Titta& instance_) { return titta_python::displayAreaToDict(titta_python::withoutGIL([&] { return instance_.getDisplayArea(); })); },
            [](Titta& instance_, const py::dict& displayArea_)
            {
                const auto getValue = [&displayArea_](const char* key)
                {
                    const py::str pyKey(key);
                    if (!displayArea_.contains(pyKey))
                        throw std::invalid_argument(std::string("display_area is missing required key '") + key + "'");
                    return displayArea_[pyKey];
                };
                const auto getPoint = [&getValue](const char* key, TobiiResearchPoint3D& point)
                {
                    const auto coordinates = py::cast<std::array<float, 3>>(getValue(key));
                    point.x = coordinates[0];
                    point.y = coordinates[1];
                    point.z = coordinates[2];
                };

                TobiiResearchDisplayArea area{};
                area.height = py::cast<float>(getValue("height"));
                area.width = py::cast<float>(getValue("width"));
                getPoint("bottom_left", area.bottom_left);
                getPoint("bottom_right", area.bottom_right);
                getPoint("top_left", area.top_left);
                getPoint("top_right", area.top_right);
                titta_python::withoutGIL([&] { instance_.setDisplayArea(area); });
            })
        // modifiers
#if TOBII_SDK_MAJOR_VERSION == 1
        .def("get_track_box", [](const Titta& instance) {
            const auto box = titta_python::withoutGIL([&] { return instance.getTrackBox(); });
            py::dict out;
            out["back_lower_left"] = titta_python::pointToList(box.back_lower_left);
            out["back_lower_right"] = titta_python::pointToList(box.back_lower_right);
            out["back_upper_left"] = titta_python::pointToList(box.back_upper_left);
            out["back_upper_right"] = titta_python::pointToList(box.back_upper_right);
            out["front_lower_left"] = titta_python::pointToList(box.front_lower_left);
            out["front_lower_right"] = titta_python::pointToList(box.front_lower_right);
            out["front_upper_left"] = titta_python::pointToList(box.front_upper_left);
            out["front_upper_right"] = titta_python::pointToList(box.front_upper_right);
            return out;
        })
#endif
        .def("apply_licenses", [](Titta& instance_, const std::vector<titta_python::Bytes>& licenses_)
            {
                std::vector<std::vector<uint8_t>> licenses;
                for (const auto& license : licenses_)
                    licenses.push_back(titta_python::toVector(license));
                return instance_.applyLicenses(std::move(licenses));
            },
            "licenses"_a)
        .def("clear_licenses", &Titta::clearLicenses)

        //// calibration
        .def("enter_calibration_mode", &Titta::enterCalibrationMode,
            "do_monocular"_a, py::call_guard<py::gil_scoped_release>())
        .def("is_in_calibration_mode", &Titta::isInCalibrationMode,
            py::arg("issue_error_if_not") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("leave_calibration_mode", &Titta::leaveCalibrationMode,
            py::arg("force") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("calibration_collect_data", &Titta::calibrationCollectData,
            "coordinates"_a, py::arg("eye") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("calibration_discard_data", &Titta::calibrationDiscardData,
            "coordinates"_a, py::arg("eye") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("calibration_compute_and_apply", &Titta::calibrationComputeAndApply, py::call_guard<py::gil_scoped_release>())
        .def("calibration_get_data", &Titta::calibrationGetData, py::call_guard<py::gil_scoped_release>())
        .def("calibration_apply_data", [](Titta& instance_, const titta_python::Bytes& calData_)
            {
                auto calData = titta_python::toVector(calData_);
                titta_python::withoutGIL([&] { instance_.calibrationApplyData(std::move(calData)); });
            },
            "cal_data"_a)
        .def("calibration_get_status", &Titta::calibrationGetStatus)
        .def("calibration_retrieve_result", [](Titta& instance_) -> std::optional<py::dict>
            {
                const auto res = instance_.calibrationRetrieveResult(true);
                if (!res.has_value())
                    return {};

                return StructToDict(*res);
            })

        //// data streams
        // query if stream is supported
        .def("has_stream", [](const Titta& instance_, std::string stream_) -> bool { return instance_.hasStream(std::move(stream_), true); },
            "stream"_a)
        .def("has_stream", py::overload_cast<Titta::Stream>(&Titta::hasStream, py::const_),
            "stream"_a)

        // deal with eyeOpenness stream
        .def("set_include_eye_openness_in_gaze", &Titta::setIncludeEyeOpennessInGaze,
            "include"_a)

        // start stream
        .def("start", [](Titta& instance_, std::string stream_, const std::optional<size_t> init_buf_, const std::optional<bool> as_gif_) { return instance_.start(std::move(stream_), init_buf_, as_gif_, true); },
            "stream"_a, py::arg("initial_buffer_size") = std::nullopt, py::arg("as_gif") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("start", py::overload_cast<Titta::Stream, std::optional<size_t>, std::optional<bool>>(&Titta::start),
            "stream"_a, py::arg("initial_buffer_size") = std::nullopt, py::arg("as_gif") = std::nullopt, py::call_guard<py::gil_scoped_release>())

        // whether eye images are currently being recorded as GIFs
        .def("eye_images_as_gif", &Titta::eyeImagesAsGif, py::call_guard<py::gil_scoped_release>())

        // request stream state
        .def("is_recording", [](const Titta& instance_, std::string stream_) -> bool { return instance_.isRecording(std::move(stream_), true); },
            "stream"_a)
        .def("is_recording", py::overload_cast<Titta::Stream>(&Titta::isRecording, py::const_),
            "stream"_a)

        .def("consume_N", [](Titta& instance, const titta_python::Stream& stream, std::optional<size_t> count, const titta_python::Side& side) {
            return titta_buffer::dispatch<Titta, false>(titta_python::streamType(stream), [&]<class T>() {
                const auto bufSide = titta_python::bufferSide(side);
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.consumeN<T>(count, bufSide); }));
            });
        },
            "stream"_a, py::arg("N_samples") = std::nullopt, py::arg("side") = std::nullopt)
        .def("consume_time_range", [](Titta& instance, const titta_python::Stream& stream, std::optional<int64_t> start, std::optional<int64_t> end) {
            return titta_buffer::dispatch<Titta, true>(titta_python::streamType(stream), [&]<class T>() {
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.consumeTimeRange<T>(start, end); }));
            });
        },
            "stream"_a, py::arg("time_start") = std::nullopt, py::arg("time_end") = std::nullopt)
        .def("peek_N", [](Titta& instance, const titta_python::Stream& stream, std::optional<size_t> count, const titta_python::Side& side) {
            return titta_buffer::dispatch<Titta, false>(titta_python::streamType(stream), [&]<class T>() {
                const auto bufSide = titta_python::bufferSide(side);
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.peekN<T>(count, bufSide); }));
            });
        },
            "stream"_a, py::arg("N_samples") = std::nullopt, py::arg("side") = std::nullopt)
        .def("peek_time_range", [](Titta& instance, const titta_python::Stream& stream, std::optional<int64_t> start, std::optional<int64_t> end) {
            return titta_buffer::dispatch<Titta, true>(titta_python::streamType(stream), [&]<class T>() {
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.peekTimeRange<T>(start, end); }));
            });
        },
            "stream"_a, py::arg("time_start") = std::nullopt, py::arg("time_end") = std::nullopt)
        // clear all buffer contents
        .def("clear", [](Titta& instance_, std::string stream_) { return instance_.clear(std::move(stream_), true); },
            "stream"_a, py::call_guard<py::gil_scoped_release>())
        .def("clear", py::overload_cast<Titta::Stream>(&Titta::clear),
            "stream"_a, py::call_guard<py::gil_scoped_release>())

        // clear contents buffer within given timestamps (inclusive, by default whole buffer)
        .def("clear_time_range", [](Titta& instance_, std::string stream_, const std::optional<int64_t> ts_, const std::optional<int64_t> te_) { return instance_.clearTimeRange(std::move(stream_), ts_, te_, true); },
            "stream"_a, py::arg("time_start") = std::nullopt, py::arg("time_end") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("clear_time_range", py::overload_cast<Titta::Stream, std::optional<int64_t>, std::optional<int64_t>>(&Titta::clearTimeRange),
            "stream"_a, py::arg("time_start") = std::nullopt, py::arg("time_end") = std::nullopt, py::call_guard<py::gil_scoped_release>())

        // stop, optionally deletes the buffer
        .def("stop", [](Titta& instance_, std::string stream_, const std::optional<bool> clearBuf_) { return instance_.stop(std::move(stream_), clearBuf_, true); },
            "stream"_a, py::arg("clear_buffer") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("stop", py::overload_cast<Titta::Stream, std::optional<bool>>(&Titta::stop),
            "stream"_a, py::arg("clear_buffer") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        ;

    // nested enums
    py::enum_<Titta::Stream>(cET, "stream")
        .value(Titta::streamToString(Titta::Stream::Gaze, true).c_str(), Titta::Stream::Gaze)
        .value(Titta::streamToString(Titta::Stream::EyeOpenness, true).c_str(), Titta::Stream::EyeOpenness)
        .value(Titta::streamToString(Titta::Stream::EyeImage, true).c_str(), Titta::Stream::EyeImage)
        .value(Titta::streamToString(Titta::Stream::ExtSignal, true).c_str(), Titta::Stream::ExtSignal)
        .value(Titta::streamToString(Titta::Stream::TimeSync, true).c_str(), Titta::Stream::TimeSync)
        .value(Titta::streamToString(Titta::Stream::Positioning, true).c_str(), Titta::Stream::Positioning)
        .value(Titta::streamToString(Titta::Stream::Notification, true).c_str(), Titta::Stream::Notification)
        ;

    py::enum_<Titta::BufferSide>(cET, "buffer_side")
        .value(Titta::bufferSideToString(Titta::BufferSide::Start).c_str(), Titta::BufferSide::Start)
        .value(Titta::bufferSideToString(Titta::BufferSide::End).c_str(), Titta::BufferSide::End)
        ;

// set module version info
#ifdef VERSION_INFO
        m.attr("__version__") = VERSION_INFO;
#else
        m.attr("__version__") = "dev";
#endif
}
