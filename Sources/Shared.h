// The CPU and GPU share the same tightly specified frame layout.
#pragma once
#ifdef __METAL_VERSION__
#include <metal_stdlib>
using namespace metal;
typedef float4 TLVec4;
#else
#include <simd/simd.h>
typedef simd_float4 TLVec4;
#endif

#define TL_WAVES 22
#define TL_RIPPLES 12
#define TL_SKY_ASPECT 2.75f
#define TL_HORIZON 0.525f
#define TL_SKY_LINE 0.912f
#define TL_EYE 2.85f
#define TL_FOCAL 0.655f
#define TL_SUN_X 0.637f
#define TL_SUN_Y 0.824f
#define TL_SUN_RADIUS 0.0164f
#define TL_DAY_X 0.724f
#define TL_DAY_Y 0.446f
#define TL_DAY_RADIUS 0.0147f
#define TL_MOON_Y 0.508f
#define TL_MOON_RADIUS 0.0156f
#define TL_BEACON_X 0.2128f
#define TL_BEACON_Y 0.630f
#define TL_PI 3.14159265359f

// One light follows a continuous path in panorama space. The shader, water
// reflection and the desktop button all read exactly the same coordinates.
inline TLVec4 tlDisc(TLVec4 light) {
    return TLVec4{
        TL_SUN_X + light.x * (TL_DAY_X - TL_SUN_X),
        TL_SUN_Y + light.x * (TL_DAY_Y - TL_SUN_Y) + light.z * (TL_MOON_Y - TL_SUN_Y),
        light.x * TL_DAY_RADIUS + light.y * TL_SUN_RADIUS + light.z * TL_MOON_RADIUS,
        0.f
    };
}

struct TLFrame {
    TLVec4 view;         // dimensions in pixels, aspect, elapsed time
    TLVec4 camera;       // horizon, panorama span, panorama centre, focal length in screen heights
    TLVec4 light;        // daylight, sunset, moonrise, sea state
    TLVec4 pointer;      // x, y, reaction amount, beacon focus
    TLVec4 mesh;         // grid subdivisions, live ripple count, atmospheric effects
    TLVec4 ripples[TL_RIPPLES]; // centre, age and impulse strength
    TLVec4 waves[TL_WAVES];     // frequency vector, amplitude, phase at this instant
};

struct TLFeather {
    TLVec4 point;        // screen coordinates, edge coverage and depth
    TLVec4 tint;         // premultiplied sRGB
};

struct TLPoint {
    TLVec4 xySize;       // screen coordinates, diameter in pixels and light type
    TLVec4 color;
};
