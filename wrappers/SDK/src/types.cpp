#include "Titta/types.h"

#include "Titta/utils.h"
#include <optional>
#include <memory>
#include <stdexcept>
#include <string>
#include <utility>
#include <vector>

namespace TobiiTypes
{
    eyeTracker::eyeTracker(TobiiResearchEyeTracker* et_) :
        et(et_)
    {
        if (et)
        {
            refreshInfo();
        }
    };

    eyeTracker::eyeTracker(std::string deviceName_, std::string serialNumber_, std::string model_, std::string firmwareVersion_, std::string runtimeVersion_, std::string address_,
        const float frequency_, std::string trackingMode_, const TobiiResearchCapabilities capabilities_, std::vector<float> supportedFrequencies_, std::vector<std::string> supportedModes_) :
        deviceName(std::move(deviceName_)),
        serialNumber(std::move(serialNumber_)),
        model(std::move(model_)),
        firmwareVersion(std::move(firmwareVersion_)),
        runtimeVersion(std::move(runtimeVersion_)),
        address(std::move(address_)),
        frequency(frequency_),
        trackingMode(std::move(trackingMode_)),
        capabilities(capabilities_),
        supportedFrequencies(std::move(supportedFrequencies_)),
        supportedModes(std::move(supportedModes_))
    {}

    void eyeTracker::refreshInfo(std::optional<std::string> paramToRefresh_ /*= std::nullopt*/)
    {
        const bool singleOpt = paramToRefresh_.has_value();
        // get all info about the eye tracker
        TobiiResearchStatus status;
        // first bunch of strings
        if (!singleOpt || paramToRefresh_ == "deviceName")
        {
            char* device_name;
            status = tobii_research_get_device_name(et, &device_name);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker device name", status);
            const std::unique_ptr<char, decltype(&tobii_research_free_string)> owner(device_name, tobii_research_free_string);
            deviceName = owner.get();
            if (singleOpt) return;
        }
        if (!singleOpt || paramToRefresh_ == "serialNumber")
        {
            char* serial_number;
            status = tobii_research_get_serial_number(et, &serial_number);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker serial number", status);
            const std::unique_ptr<char, decltype(&tobii_research_free_string)> owner(serial_number, tobii_research_free_string);
            serialNumber = owner.get();
            if (singleOpt) return;
        }
        if (!singleOpt || paramToRefresh_ == "model")
        {
            char* modelT;
            status = tobii_research_get_model(et, &modelT);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker model", status);
            const std::unique_ptr<char, decltype(&tobii_research_free_string)> owner(modelT, tobii_research_free_string);
            model = owner.get();
            if (singleOpt) return;
        }
        if (!singleOpt || paramToRefresh_ == "firmwareVersion")
        {
            char* firmware_version;
            status = tobii_research_get_firmware_version(et, &firmware_version);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker firmware version", status);
            const std::unique_ptr<char, decltype(&tobii_research_free_string)> owner(firmware_version, tobii_research_free_string);
            firmwareVersion = owner.get();
            if (singleOpt) return;
        }
        if (!singleOpt || paramToRefresh_ == "runtimeVersion")
        {
            char* runtime_version;
            status = tobii_research_get_runtime_version(et, &runtime_version);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker runtime version", status);
            const std::unique_ptr<char, decltype(&tobii_research_free_string)> owner(runtime_version, tobii_research_free_string);
            runtimeVersion = owner.get();
            if (singleOpt) return;
        }
        if (!singleOpt || paramToRefresh_ == "address")
        {
            char* addressT;
            status = tobii_research_get_address(et, &addressT);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker address", status);
            const std::unique_ptr<char, decltype(&tobii_research_free_string)> owner(addressT, tobii_research_free_string);
            address = owner.get();
            if (singleOpt) return;
        }

        // Only setters and explicit full refreshes need all dependent properties.
        // frequency and tracking mode
        if (!singleOpt || paramToRefresh_ == "frequency")
        {
            float gaze_frequency;
            status = tobii_research_get_gaze_output_frequency(et, &gaze_frequency);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker current frequency", status);
            frequency = gaze_frequency;
            if (singleOpt) return;
        }

        if (!singleOpt || paramToRefresh_ == "trackingMode")
        {
            char* tracking_mode;
            status = tobii_research_get_eye_tracking_mode(et, &tracking_mode);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker current tracking mode", status);
            const std::unique_ptr<char, decltype(&tobii_research_free_string)> owner(tracking_mode, tobii_research_free_string);
            trackingMode = owner.get();
            if (singleOpt) return;
        }

        // its capabilities
        if (!singleOpt || paramToRefresh_ == "capabilities")
        {
            status = tobii_research_get_capabilities(et, &capabilities);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker capabilities", status);
            if (singleOpt) return;
        }

        // get supported sampling frequencies
        if (!singleOpt || paramToRefresh_ == "supportedFrequencies")
        {
            TobiiResearchGazeOutputFrequencies* tobiiFreqs = nullptr;
            status = tobii_research_get_all_gaze_output_frequencies(et, &tobiiFreqs);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker output frequencies", status);
            const std::unique_ptr<TobiiResearchGazeOutputFrequencies, decltype(&tobii_research_free_gaze_output_frequencies)> owner(tobiiFreqs, tobii_research_free_gaze_output_frequencies);
            if (owner->frequency_count)
                supportedFrequencies.assign(owner->frequencies, owner->frequencies + owner->frequency_count);
            else
                supportedFrequencies.clear();
            if (singleOpt) return;
        }

        // get supported eye tracking modes
        if (!singleOpt || paramToRefresh_ == "supportedModes")
        {
            TobiiResearchEyeTrackingModes* tobiiModes = nullptr;
            status = tobii_research_get_all_eye_tracking_modes(et, &tobiiModes);
            if (status != TOBII_RESEARCH_STATUS_OK)
                ErrorExit("Titta::cpp::eyeTracker::refreshInfo: Cannot get eye tracker's tracking modes", status);
            const std::unique_ptr<TobiiResearchEyeTrackingModes, decltype(&tobii_research_free_eye_tracking_modes)> owner(tobiiModes, tobii_research_free_eye_tracking_modes);
            if (owner->mode_count)
                supportedModes.assign(owner->modes, owner->modes + owner->mode_count);
            else
                supportedModes.clear();
            if (singleOpt) return;
        }

        if (singleOpt)
            // a single option is specified but unknown, emit error
            throw std::runtime_error(string_format("Titta::cpp::eyeTracker::refreshInfo: Option %s unknown.", paramToRefresh_->c_str()));
    }
}