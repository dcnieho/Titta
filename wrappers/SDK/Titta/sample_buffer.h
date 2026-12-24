#pragma once
#include "Titta.h"
#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <deque>
#include <iterator>
#include <stdexcept>
#include <utility>
#include <vector>

namespace titta_buffer
{
inline void convert(TobiiTypes::gazePoint& out_, const TobiiResearchGazePoint& in_)
{
    out_.position_in_user_coordinates   = in_.position_in_user_coordinates;
    out_.position_on_display_area       = in_.position_on_display_area;
    out_.validity                       = in_.validity;
    out_.available                      = true;
}
inline void convert(TobiiTypes::pupilData& out_, const TobiiResearchPupilData& in_)
{
    out_.diameter                       = in_.diameter;
    out_.validity                       = in_.validity;
    out_.available                      = true;
}
inline void convert(TobiiTypes::gazeOrigin& out_, const TobiiResearchGazeOrigin& in_)
{
    out_.position_in_user_coordinates   = in_.position_in_user_coordinates;
    out_.validity                       = in_.validity;
    out_.available                      = true;
}
inline void convert(TobiiTypes::eyeOpenness& out_, const TobiiResearchEyeOpennessData* in_, const bool leftEye_)
{
    if (leftEye_)
    {
        out_.diameter = in_->left_eye_openness_value;
        out_.validity = in_->left_eye_validity;
    }
    else
    {
        out_.diameter = in_->right_eye_openness_value;
        out_.validity = in_->right_eye_validity;
    }
    out_.available = true;
}
inline void convert(TobiiTypes::eyeData& out_, const TobiiResearchEyeData& in_)
{
    convert(out_.gaze_point , in_.gaze_point);
    convert(out_.pupil      , in_.pupil_data);
    convert(out_.gaze_origin, in_.gaze_origin);
}

// The caller should hold the destination lock throughout assembly and emission.
// Each input stream arrives in timestamp order, a later counterpart therefore
// proves that an earlier incomplete sample can no longer be paired and should
// be emitted.
template <class Emit>
void assemble(std::deque<Titta::gaze>& pending, bool merge, const TobiiResearchGazeData* gaze, const TobiiResearchEyeOpennessData* openness, Emit emit)
{
    const auto timestamp = gaze ? gaze->device_time_stamp : openness->device_time_stamp;
    Titta::gaze sample{};
    bool matched = false;
    if (merge)
    {
        for (auto it = pending.begin(); it != pending.end(); )
        {
            if (it->device_time_stamp == timestamp)
            {
                sample = std::move(*it);
                pending.erase(it);
                matched = true;
                break;
            }
            if (it->device_time_stamp < timestamp && (gaze ? it->left_eye.eye_openness.available : it->left_eye.gaze_origin.available))
            {
                emit(std::move(*it));
                it = pending.erase(it);
            }
            else
                ++it;
        }
    }
    if (!matched)
    {
        sample.device_time_stamp = timestamp;
        sample.system_time_stamp = gaze ? gaze->system_time_stamp : openness->system_time_stamp;
    }
    if (gaze)
    {
        convert(sample.left_eye , gaze->left_eye);
        convert(sample.right_eye, gaze->right_eye);
    }
    else
    {
        convert(sample.left_eye.eye_openness , openness, true);
        convert(sample.right_eye.eye_openness, openness, false);
    }
    if (merge && !matched)
        pending.push_back(std::move(sample));
    else
        emit(std::move(sample));
}

// Add a gaze sample to the buffer, keeping it sorted. Normally that is simply
// appending. But when one of the gaze and eye openness streams is started while
// the other is already running, its first samples can belong to samples that are
// already in the buffer. Add the data to these instead of creating a second
// sample with the same timestamp.
inline void insertGaze(std::vector<Titta::gaze>& buf, Titta::gaze&& sample)
{
    constexpr int64_t maxLag = 1'000'000;   // us. If timestamps jumped back further than this, the eye tracker's clock was reset
    const auto stamp = sample.device_time_stamp;
    if (buf.empty() || buf.back().device_time_stamp < stamp || buf.back().device_time_stamp - stamp > maxLag)
    {
        buf.push_back(std::move(sample));
        return;
    }
    auto it = buf.end();
    while (it != buf.begin() && std::prev(it)->device_time_stamp >= stamp)
    {
        --it;
        if (it->device_time_stamp > stamp)
            continue;
        const bool gazeMissing     = !it->left_eye.gaze_origin .available && sample.left_eye.gaze_origin .available;
        const bool opennessMissing = !it->left_eye.eye_openness.available && sample.left_eye.eye_openness.available;
        if (gazeMissing && !sample.left_eye.eye_openness.available)
        {
            sample.left_eye .eye_openness = it->left_eye .eye_openness;
            sample.right_eye.eye_openness = it->right_eye.eye_openness;
            *it = std::move(sample);
            return;
        }
        if (opennessMissing && !sample.left_eye.gaze_origin.available)
        {
            it->left_eye .eye_openness = sample.left_eye .eye_openness;
            it->right_eye.eye_openness = sample.right_eye.eye_openness;
            return;
        }
    }
    // sample not in buffer yet, insert at correct place
    while (it != buf.end() && it->device_time_stamp <= stamp)
        ++it;
    buf.insert(it, std::move(sample));
}

// Remove data of either the gaze or the eye openness stream from the buffer
inline void removeStream(std::vector<Titta::gaze>& buf, const bool removeGaze)
{
    std::erase_if(buf, [removeGaze](Titta::gaze& sample)
    {
        for (auto* eye : {&sample.left_eye, &sample.right_eye})
        {
            if (removeGaze)
            {
                eye->gaze_point  = {};
                eye->pupil       = {};
                eye->gaze_origin = {};
            }
            else
                eye->eye_openness = {};
        }
        return !(removeGaze ? sample.left_eye.eye_openness.available : sample.left_eye.gaze_origin.available);
    });
}

template <class T>
auto countRange(std::vector<T>& buf, size_t count, Titta::BufferSide side)
{
    const auto n = std::min(count, buf.size());
    if (side == Titta::BufferSide::Start)
        return std::pair{buf.begin(), buf.begin() + n};
    if (side == Titta::BufferSide::End)
        return std::pair{buf.end() - n, buf.end()};
    throw std::invalid_argument("Unknown buffer side");
}

template <class T>
auto timeRange(std::vector<T>& buf, int64_t start, int64_t end, int64_t T::* stamp)
{
    auto first = buf.begin();
    auto last = buf.end();
    if (!buf.empty())
    {
        if (start > buf.front().*stamp)
            first = std::lower_bound(first, last, start, [stamp](const T& v, int64_t t) { return v.*stamp < t; });
        if (end < buf.back().*stamp)
            last  = std::upper_bound(first, last, end  , [stamp](int64_t t, const T& v) { return t < v.*stamp; });
    }
    return std::pair{first, last};
}

template <class T, class Range>
void clear(std::vector<T>& buf, Range range)
{
    buf.erase(range.first, range.second);
}

template <class T, class Range>
std::vector<T> consume(std::vector<T>& buf, Range range)
{
    if (range.first == range.second)
        return {};
    if (range.first == buf.begin() && range.second == buf.end())
        return std::move(buf);
    std::vector<T> out(std::make_move_iterator(range.first), std::make_move_iterator(range.second));
    clear(buf, range);
    return out;
}

template <class Range>
auto peek(Range range)
{
    using T = typename std::iterator_traits<decltype(range.first)>::value_type;
    return std::vector<T>(range.first, range.second);
}
}
