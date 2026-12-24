#define _CRT_SECURE_NO_WARNINGS
#include "Titta/Titta.h"
#include "Titta/utils.h"
#include "TittaLSL/TittaLSL.h"

#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <utility>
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

py::dict StructVectorToDict(std::vector<TittaLSL::Receiver::notification>&& data_)
{
    using Notification = TittaLSL::Receiver::notification;
    py::dict out;
    FieldToNpArray<true>(out, data_, "remote_system_time_stamp", &Notification::remoteSystemTimeStamp);
    FieldToNpArray<true>(out, data_, "local_system_time_stamp", &Notification::localSystemTimeStamp);
    titta_python::notificationsToDict(out, data_, &Notification::notificationData);
    return out;
}
py::dict StructVectorToDict(std::vector<TittaLSL::Receiver::eyeImage>&& data_)
{
    using Image = TittaLSL::Receiver::eyeImage;
    py::dict out;
    FieldToNpArray<true>(out, data_, "remote_system_time_stamp", &Image::remoteSystemTimeStamp);
    FieldToNpArray<true>(out, data_, "local_system_time_stamp", &Image::localSystemTimeStamp);
    titta_python::eyeImagesToDict(out, data_, &Image::eyeImageData);
    return out;
}
py::dict StructVectorToDict(std::vector<TittaLSL::Receiver::gaze>&& data_)
{
    py::dict out;

    // 1. remote system timestamps
    FieldToNpArray<true>(out, data_, "remote_system_time_stamp", &TittaLSL::Receiver::gaze::remoteSystemTimeStamp);
    // 2. local system timestamps
    FieldToNpArray<true>(out, data_, "local_system_time_stamp" , &TittaLSL::Receiver::gaze::localSystemTimeStamp);
    // 3. device timestamps
    FieldToNpArray<true>(out, data_, "device_time_stamp", &TittaLSL::Receiver::gaze::gazeData, &Titta::gaze::device_time_stamp);
    // 4. system timestamps
    FieldToNpArray<true>(out, data_, "system_time_stamp", &TittaLSL::Receiver::gaze::gazeData, &Titta::gaze::system_time_stamp);
    // 5. left  eye data
    titta_python::eyeDataToNumpyArrays(out, data_, "left", &TittaLSL::Receiver::gaze::gazeData, &Titta::gaze::left_eye);
    // 6. right eye data
    titta_python::eyeDataToNumpyArrays(out, data_, "right", &TittaLSL::Receiver::gaze::gazeData, &Titta::gaze::right_eye);

    return out;
}

py::dict StructVectorToDict(std::vector<TittaLSL::Receiver::extSignal>&& data_)
{
    py::dict out;

    FieldToNpArray<true>(out, data_, "remote_system_time_stamp", &TittaLSL::Receiver::extSignal::remoteSystemTimeStamp);
    FieldToNpArray<true>(out, data_, "local_system_time_stamp" , &TittaLSL::Receiver::extSignal::localSystemTimeStamp);
    FieldToNpArray<true>(out, data_, "device_time_stamp", &TittaLSL::Receiver::extSignal::extSignalData, &Titta::extSignal::device_time_stamp);
    FieldToNpArray<true>(out, data_, "system_time_stamp", &TittaLSL::Receiver::extSignal::extSignalData, &Titta::extSignal::system_time_stamp);
    FieldToNpArray<true>(out, data_, "value"            , &TittaLSL::Receiver::extSignal::extSignalData, &Titta::extSignal::value);
    FieldToNpArray<false>(out, data_, "change_type"     , &TittaLSL::Receiver::extSignal::extSignalData, &Titta::extSignal::change_type);

    return out;
}

py::dict StructVectorToDict(std::vector<TittaLSL::Receiver::timeSync>&& data_)
{
    py::dict out;

    FieldToNpArray<true>(out, data_, "remote_system_time_stamp", &TittaLSL::Receiver::timeSync::remoteSystemTimeStamp);
    FieldToNpArray<true>(out, data_, "local_system_time_stamp" , &TittaLSL::Receiver::timeSync::localSystemTimeStamp);
    FieldToNpArray<true>(out, data_, "system_request_time_stamp" , &TittaLSL::Receiver::timeSync::timeSyncData, &Titta::timeSync::system_request_time_stamp);
    FieldToNpArray<true>(out, data_, "device_time_stamp"         , &TittaLSL::Receiver::timeSync::timeSyncData, &Titta::timeSync::device_time_stamp);
    FieldToNpArray<true>(out, data_, "system_response_time_stamp", &TittaLSL::Receiver::timeSync::timeSyncData, &Titta::timeSync::system_response_time_stamp);

    return out;
}

py::dict StructVectorToDict(std::vector<TittaLSL::Receiver::positioning>&& data_)
{
    py::dict out;

    FieldToNpArray<true>(out, data_, "remote_system_time_stamp" , &TittaLSL::Receiver::positioning::remoteSystemTimeStamp);
    FieldToNpArray<true>(out, data_, "local_system_time_stamp"  , &TittaLSL::Receiver::positioning::localSystemTimeStamp);
    TobiiFieldToNpArray(out, data_, "left_user_position"        , &TittaLSL::Receiver::positioning::positioningData, &Titta::positioning::left_eye, &TobiiResearchEyeUserPositionGuide::user_position);
    FieldToNpArray<true>(out, data_, "left_user_position_valid" , &TittaLSL::Receiver::positioning::positioningData, &Titta::positioning::left_eye , &TobiiResearchEyeUserPositionGuide::validity, TOBII_RESEARCH_VALIDITY_VALID);
    TobiiFieldToNpArray(out, data_, "right_user_position"       , &TittaLSL::Receiver::positioning::positioningData, &Titta::positioning::right_eye, &TobiiResearchEyeUserPositionGuide::user_position);
    FieldToNpArray<true>(out, data_, "right_user_position_valid", &TittaLSL::Receiver::positioning::positioningData, &Titta::positioning::right_eye, &TobiiResearchEyeUserPositionGuide::validity, TOBII_RESEARCH_VALIDITY_VALID);

    return out;
}

py::dict StructToDict(const lsl::stream_info& data_)
{
    py::dict d;
    d["name"] = data_.name();
    d["type"] = data_.type();
    d["channel_count"] = data_.channel_count();
    d["nominal_srate"] = data_.nominal_srate();
    d["channel_format"] = data_.channel_format();
    d["source_id"] = data_.source_id();
    d["version"] = data_.version();
    d["created_at"] = data_.created_at();
    d["uid"] = data_.uid();
    d["session_id"] = data_.session_id();
    d["hostname"] = data_.hostname();
    d["xml"] = data_.as_xml();
    d["channel_bytes"] = data_.channel_bytes();
    d["sample_bytes"] = data_.sample_bytes();
    return d;
}

py::list StructVectorToList(std::vector<lsl::stream_info>&& data_)
{
    py::list out;

    for (auto&& i : data_)
        out.append(StructToDict(i));

    return out;
}

}


// start module scope
#define TEXTIFY(A) #A
#define STR(A) TEXTIFY(A)
NB_MODULE(TITTA_PY_MODULE(TittaLSLPy), m)
{
    // Import TittaPy, as it defines some of the enums and other data types we use here.
    py::module_::import_(STR(TITTA_PY_MODULE(TittaPy)));

    py::enum_<lsl::channel_format_t>(m, "channel_format")
        .value("float32", lsl::cf_float32)
        .value("double64", lsl::cf_double64)
        .value("string", lsl::cf_string)
        .value("int32", lsl::cf_int32)
        .value("int16", lsl::cf_int16)
        .value("int8", lsl::cf_int8)
        .value("int64", lsl::cf_int64)
        .value("undefined", lsl::cf_undefined)
        ;
    // NB: stream type is already exported by TittaPy, no need for us to also create it (actually not possible, would clash on import)

    //// global SDK functions
    m.def("get_Tobii_SDK_version", []() { const auto v = TittaLSL::getTobiiSDKVersion(); return string_format("%d.%d.%d.%d", v.major, v.minor, v.revision, v.build); });
    m.def("get_LSL_version", &TittaLSL::getLSLVersion);

    // outlets
    auto cStreamer = py::class_<TittaLSL::Sender>(m, "Sender")
        .def(py::init<std::string>(), "address"_a, py::call_guard<py::gil_scoped_release>())

        .def("__repr__",
            [](TittaLSL::Sender& instance_)
            {
                const auto et = instance_.getEyeTracker();
                return string_format("<TittaLSL.Sender (%s (%s) @ %.0f)>",
                    et.model.c_str(),
                    et.serialNumber.c_str(),
                    et.frequency
                    );
            })

        .def("get_eye_tracker", [](TittaLSL::Sender& instance_) { return titta_python::eyeTrackerToDict(titta_python::withoutGIL([&] { return instance_.getEyeTracker(); })); })
        .def("get_stream_source_id", [](const TittaLSL::Sender& instance_, std::string stream_) -> std::string { return instance_.getStreamSourceID(std::move(stream_), true); },
            "stream"_a)
        .def("get_stream_source_id", py::overload_cast<Titta::Stream>(&TittaLSL::Sender::getStreamSourceID, py::const_),
            "stream"_a)

        // outlets
        .def("create", [](TittaLSL::Sender& instance_, std::string stream_, std::optional<bool> doStartSending_, std::optional<bool> asGif_) { return instance_.create(std::move(stream_), doStartSending_, asGif_, true); },
            "stream"_a, py::arg("do_start_sending") = std::nullopt, py::arg("as_gif") = std::nullopt, py::call_guard<py::gil_scoped_release>())
        .def("create", py::overload_cast<Titta::Stream, std::optional<bool>, std::optional<bool>>(&TittaLSL::Sender::create),
            "stream"_a, py::arg("do_start_sending") = std::nullopt, py::arg("as_gif") = std::nullopt, py::call_guard<py::gil_scoped_release>())

        .def("has_stream", [](const TittaLSL::Sender& instance_, std::string stream_) -> bool { return instance_.hasStream(std::move(stream_), true); },
            "stream"_a)
        .def("has_stream", py::overload_cast<Titta::Stream>(&TittaLSL::Sender::hasStream, py::const_),
            "stream"_a)

        .def("start", [](TittaLSL::Sender& instance_, std::string stream_) { instance_.start(std::move(stream_), true); },
            "stream"_a, py::call_guard<py::gil_scoped_release>())
        .def("start", py::overload_cast<Titta::Stream>(&TittaLSL::Sender::start),
            "stream"_a, py::call_guard<py::gil_scoped_release>())

        .def("is_streaming", [](const TittaLSL::Sender& instance_, std::string stream_) -> bool { return instance_.isStreaming(std::move(stream_), true); },
            "stream"_a)
        .def("is_streaming", py::overload_cast<Titta::Stream>(&TittaLSL::Sender::isStreaming, py::const_),
            "stream"_a)

        .def("set_include_eye_openness_in_gaze", &TittaLSL::Sender::setIncludeEyeOpennessInGaze,
            "include"_a, py::call_guard<py::gil_scoped_release>())

        .def("stop", [](TittaLSL::Sender& instance_, std::string stream_) { instance_.stop(std::move(stream_), true); },
            "stream"_a, py::call_guard<py::gil_scoped_release>())
        .def("stop", py::overload_cast<Titta::Stream>(&TittaLSL::Sender::stop),
            "stream"_a, py::call_guard<py::gil_scoped_release>())

        .def("destroy", [](TittaLSL::Sender& instance_, std::string stream_) { instance_.destroy(std::move(stream_), true); },
            "stream"_a, py::call_guard<py::gil_scoped_release>())
        .def("destroy", py::overload_cast<Titta::Stream>(&TittaLSL::Sender::destroy),
            "stream"_a, py::call_guard<py::gil_scoped_release>())
    ;

        // inlets
    auto cReceiver = py::class_<TittaLSL::Receiver>(m, "Receiver")
        .def(py::init<std::string, std::optional<size_t>, std::optional<bool>>(),
            "stream_source_ID"_a, py::arg("initial_buffer_size") = std::nullopt, py::arg("start_recording") = std::nullopt, py::call_guard<py::gil_scoped_release>())

        .def("__repr__",
            [](const TittaLSL::Receiver& instance_)
            {
                return string_format("<TittaLSL.Receiver (%s)>",Titta::streamToString(instance_.getType()).c_str());
            })

        .def_static("get_streams", [](std::optional<std::string> stream, std::optional<double> timeout) {
            return StructVectorToList(titta_python::withoutGIL([&] {
                return TittaLSL::Receiver::GetStreams(stream.value_or(""), timeout, true);
            }));
        },
            py::arg("stream_type") = std::nullopt, py::arg("timeout") = std::nullopt)

        .def("get_info", [](const TittaLSL::Receiver& receiver) {
            return StructToDict(titta_python::withoutGIL([&] { return receiver.getInfo(); }));
        })
        .def("get_type", py::overload_cast<>(&TittaLSL::Receiver::getType, py::const_))

        .def("start", &TittaLSL::Receiver::start, py::call_guard<py::gil_scoped_release>())

        .def("is_recording", py::overload_cast<>(&TittaLSL::Receiver::isRecording, py::const_), py::call_guard<py::gil_scoped_release>())

        .def("consume_N", [](TittaLSL::Receiver& instance, std::optional<size_t> count, const titta_python::Side& side) {
            return titta_buffer::dispatch<TittaLSL::Receiver, false>(instance.getType(), [&]<class T>() {
                const auto bufSide = titta_python::bufferSide(side);
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.consumeN<T>(count, bufSide); }));
            });
        },
            py::arg("N_samples") = std::nullopt, py::arg("side") = std::nullopt)
        .def("consume_time_range", [](TittaLSL::Receiver& instance, std::optional<int64_t> start, std::optional<int64_t> end, std::optional<bool> local) {
            return titta_buffer::dispatch<TittaLSL::Receiver, true>(instance.getType(), [&]<class T>() {
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.consumeTimeRange<T>(start, end, local); }));
            });
        },
            py::arg("time_start") = std::nullopt, py::arg("time_end") = std::nullopt, py::arg("time_is_local_time") = std::nullopt)
        .def("peek_N", [](TittaLSL::Receiver& instance, std::optional<size_t> count, const titta_python::Side& side) {
            return titta_buffer::dispatch<TittaLSL::Receiver, false>(instance.getType(), [&]<class T>() {
                const auto bufSide = titta_python::bufferSide(side);
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.peekN<T>(count, bufSide); }));
            });
        },
            py::arg("N_samples") = std::nullopt, py::arg("side") = std::nullopt)
        .def("peek_time_range", [](TittaLSL::Receiver& instance, std::optional<int64_t> start, std::optional<int64_t> end, std::optional<bool> local) {
            return titta_buffer::dispatch<TittaLSL::Receiver, true>(instance.getType(), [&]<class T>() {
                return StructVectorToDict(titta_python::withoutGIL([&] { return instance.peekTimeRange<T>(start, end, local); }));
            });
        },
            py::arg("time_start") = std::nullopt, py::arg("time_end") = std::nullopt, py::arg("time_is_local_time") = std::nullopt)

        .def("clear", &TittaLSL::Receiver::clear, py::call_guard<py::gil_scoped_release>())
        .def("clear_time_range", &TittaLSL::Receiver::clearTimeRange,
            py::arg("time_start") = std::nullopt, py::arg("time_end") = std::nullopt, py::arg("time_is_local_time") = std::nullopt, py::call_guard<py::gil_scoped_release>())

        .def("stop", &TittaLSL::Receiver::stop,
            py::arg("clear_buffer") = std::nullopt, py::call_guard<py::gil_scoped_release>())
    ;


// set module version info
#ifdef VERSION_INFO
        m.attr("__version__") = VERSION_INFO;
#else
        m.attr("__version__") = "dev";
#endif
}
