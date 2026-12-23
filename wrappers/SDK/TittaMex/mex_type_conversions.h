#pragma once
#include <iterator>
#include <tobii_research_eyetracker.h>
#include "cpp_mex_helpers/mex_type_utils.h"

namespace mxTypes
{
    inline mxArray* ToMatlab(TobiiResearchPoint3D data_)
    {
        mxArray* out = mxCreateDoubleMatrix(3, 1, mxREAL);
        auto storage = static_cast<double*>(mxGetData(out));
        storage[0] = static_cast<double>(data_.x);
        storage[1] = static_cast<double>(data_.y);
        storage[2] = static_cast<double>(data_.z);
        return out;
    }

    inline mxArray* ToMatlab(TobiiResearchDisplayArea data_)
    {
        const char* fieldNames[] = {"height","width","bottomLeft","bottomRight","topLeft","topRight"};
        mxArray* out = mxCreateStructMatrix(1, 1, static_cast<int>(std::size(fieldNames)), fieldNames);

        mxSetFieldByNumber(out, 0, 0, ToMatlab(static_cast<double>(data_.height)));
        mxSetFieldByNumber(out, 0, 1, ToMatlab(static_cast<double>(data_.width)));
        mxSetFieldByNumber(out, 0, 2, ToMatlab(data_.bottom_left));
        mxSetFieldByNumber(out, 0, 3, ToMatlab(data_.bottom_right));
        mxSetFieldByNumber(out, 0, 4, ToMatlab(data_.top_left));
        mxSetFieldByNumber(out, 0, 5, ToMatlab(data_.top_right));

        return out;
    }
}
