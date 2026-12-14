#pragma once
#include "Shared.h"
#include <vector>
#include <cmath>
#include <algorithm>
#include <array>

namespace tidelight {
using V2 = simd_float2;
using V3 = simd_float3;
using V4 = simd_float4;
inline float clamp(float v, float a=0, float b=1) { return std::clamp(v,a,b); }
inline float step(float a, float b, float x) { float t=clamp((x-a)/(b-a));return t*t*(3-2*t); }
inline float fract(float x) { return x-floorf(x); }
inline float rand01(int n) {
    uint32_t h=uint32_t(n)*747796405u+2891336453u;
    h=((h>>((h>>28u)+4u))^h)*277803737u;
    return float((h>>22u)^h)/4294967296.f;
}
inline V3 colorFor(int which) {
    return V3{float(which==0),float(which==1),float(which==2)};
}
inline V3 lightAtHour(double hour) {
    float day=step(6.25,8.0,hour)*(1-step(16.0,18.25,hour));
    float night=(1-step(4.75,6.25,hour))+step(18.25,20.25,hour);
    return {day,1-day-night,night};
}

// The inverse of skyUV in Ocean.metal. Use the camera of the frame actually
// drawn, including parallax, and normalized coordinates for Retina and 8K.
struct SkyDisc {
    V2 center;
    float radius; // fraction of the width of the display
};
inline int visibleScene(V3 weights) {
    if(weights.z>=std::max(weights.x,weights.y))return 2;
    return weights.x>=weights.y ? 0 : 1;
}
inline SkyDisc skyDisc(const TLFrame &frame) {
    const auto disc=tlDisc(frame.light);
    auto cam=frame.camera;
    return {{.5f+(disc.x-cam.z)/cam.y,
             cam.x+(disc.y-TL_SKY_LINE)*frame.view.z/(cam.y*TL_SKY_ASPECT)},disc.z/cam.y};
}

struct Settings {
    V3 sky = colorFor(1);
    float waves=0.63f;
    bool birds=true;
    bool reactive=true;
    bool atmosphere=true;
};

class Interaction {
    struct Drop { V2 uv; double at=-10; float strength=0; };
    std::array<Drop,TL_RIPPLES> drops{};
    int index=0;
    V2 pointer{0.5f,0.5f}, camera{0,0}, lastUV{-2,-2};
    float proximity=0, focus=0;
    double lastTime=-1, lastDrop=-1;
    bool tracking=false;
public:
    void disturb(V2 uv,double now,float power);
    void assemble(TLFrame &f, int w,int h,double t,const Settings &options,V2 cursor);
};

struct Wildlife {
    std::vector<TLFeather> plumage;
    std::vector<TLPoint> lights;
    void update(const TLFrame &f, double time, const Settings &options);
};
}
