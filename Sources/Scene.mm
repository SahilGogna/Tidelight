#include "Scene.h"

namespace tidelight {

void Interaction::disturb(V2 uv, double now, float power) {
    drops[index]={uv,now,power};
    lastDrop=now;
    index=(index+1)%TL_RIPPLES;
}

void Interaction::assemble(TLFrame &f,int w,int h,double t,const Settings &options,V2 uv) {
    f={};
    const float aspect=float(w)/h;
    const float dt=lastTime<0 ? 0 : clamp(t-lastTime,0,0.25f);
    // A previously covered screen may be joining the animation mid-flight.
    // Do not treat the pointer's entire journey while hidden as one splash.
    if(t-lastTime>.3 || t<lastTime)tracking=false;
    lastTime=t;
    // Preserve the painting's proportions on a 16:9 or laptop display.
    // Extra-wide screens get more sea. Taller ones centre on the open channel.
    const float span=std::min(0.979f,0.560f*aspect);
    const float horizon=std::min(TL_HORIZON, (TL_SKY_LINE-0.014f)*aspect/(TL_SKY_ASPECT*span));
    const float focal=std::max(0.80f, TL_FOCAL*aspect/span);
    const bool active=options.reactive && uv.x>=0 && uv.x<=1 && uv.y>=0 && uv.y<=1;
    float targetFocus=0;
    if (active) {
        pointer+=(uv-pointer)*(tracking ? 1-expf(-dt*12) : 1);
        const V2 beacon={0.5f+(TL_BEACON_X-0.5f-camera.x)/span,
                         horizon+(TL_BEACON_Y-TL_SKY_LINE)*aspect/(span*TL_SKY_ASPECT)};
        targetFocus=1-step(0.01f,0.095f,simd_length((uv-beacon)*V2{aspect,1}));
        if(tracking && dt>0 && t-lastDrop>0.135 && uv.y>horizon+0.014f) {
            float speed=simd_length((uv-lastUV)*V2{aspect,1})/dt;
            if (speed>0.023f) disturb(uv,t,0.43f+0.62f*step(0.01f,1.4f,speed));
        }
        lastUV=uv;
    }
    tracking=active;
    const V2 shift=active ? (pointer-0.5f)*V2{0.013f,0.009f} : V2{0,0};
    camera+=(shift-camera)*(1-expf(-dt*2.65f));
    focus+=(targetFocus-focus)*(1-expf(-dt*3.2f));
    proximity+=((active?1.0f:0.0f)-proximity)*(1-expf(-dt*5));
    f.view={float(w),float(h),aspect,float(fmod(t,3600.0))};
    f.camera={horizon+camera.y,span,0.5f+camera.x,focal};
    f.light={options.sky.x,options.sky.y,options.sky.z,clamp(options.waves)};
    f.pointer={pointer.x,pointer.y,proximity,focus};
    int count=0;
    if (options.reactive) {
        for(const Drop &d:drops) {
            float age=t-d.at;
            if(age>=0 && age<1.85f && d.strength>0)
                f.ripples[count++]={d.uv.x,d.uv.y,age,d.strength};
        }
    }
    f.mesh={0,0,float(count),float(options.atmosphere)};
    // Wind sea and long crossing swells. Each component's phase velocity follows
    // the deep water dispersion relation. Use double precision before wrapping.
    static const float spectrum[TL_WAVES][3]={
        {28.7f,0.295f,-0.43f},{19.1f,0.225f,0.16f},{13.7f,0.166f,-0.24f},
        {10.2f,0.143f,0.65f},{8.7f,0.132f,-0.55f},{7.1f,0.098f,0.08f},
        {6.2f,0.073f,0.90f},{5.4f,0.079f,0.35f},{4.95f,0.063f,-0.10f},
        {4.15f,0.052f,-1.08f},{3.8f,0.051f,-0.39f},{3.29f,0.045f,0.56f},
        {2.81f,0.043f,0.20f},{2.66f,0.023f,-0.69f},{2.35f,0.024f,-0.08f},
        {2.04f,0.021f,-0.50f},{1.92f,0.020f,0.43f},{1.68f,0.018f,-0.79f},
        {1.51f,0.016f,0.09f},{1.34f,0.014f,0.61f},{1.23f,0.010f,-0.16f},
        {1.055f,0.009f,0.71f}
    };
    for(int i=0;i<TL_WAVES;++i){
        auto s=spectrum[i];
        double k=2*M_PI/s[0], speed=sqrt(9.81*k);
        float a=s[2],amp=s[1]*(0.27f+options.waves*1.03f);
        f.waves[i]={float(k*sin(a)),float(-k*cos(a)),amp,
                    float(remainder(2*M_PI*rand01(i+147)-t*speed*0.66,2*M_PI))};
    }
}
}
