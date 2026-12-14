#include "Scene.h"
#include <cassert>
#include <cstdio>
using namespace tidelight;
static bool finite4(V4 a){
    return std::isfinite(a.x)&&std::isfinite(a.y)&&std::isfinite(a.z)&&std::isfinite(a.w);
}
int main() {
    for(int i=0;i<86400;i+=10) {
        auto s=lightAtHour(i/3600.);
        assert(s.x>=-1e-5&&s.y>=-1e-5&&s.z>=-1e-5);
        assert(fabsf(s.x+s.y+s.z-1)<.00001);
    }
    assert(lightAtHour(12).x==1 && lightAtHour(0).z==1 && lightAtHour(6.25).y==1);
    puts("PASS  Local lighting weights across 24 hours");
    Settings options; TLFrame f={};Interaction input;
    input.assemble(f,1920,1080,0,options,{.3f,.76f});
    assert(f.mesh.z==0);
    for(int i=1;i<140;++i) {
        input.assemble(f,1920,1080,i/30.,options,{.30f+.53f*i/140,.76f});
        assert(f.mesh.z<=TL_RIPPLES);
        if(i>5)assert(f.mesh.z>0);
    }
    assert(f.mesh.z>=9);
    input.assemble(f,1920,1080,8,options,{.83f,.76f});
    assert(f.mesh.z==0);
    options.reactive=false;
    input.assemble(f,1920,1080,8.3,options,{.43f,.88f});
    assert(f.mesh.z==0);
    puts("PASS  Pointer wake generation, bounds, decay and disable");
    input=Interaction();
    options.reactive=true;
    input.assemble(f,1920,1080,0,options,{0,0});
    for(int i=1;i<=70;i++){
        V2 torch={.5f+(TL_BEACON_X-f.camera.z)/f.camera.y,
                     f.camera.x+(TL_BEACON_Y-TL_SKY_LINE)*f.view.z/(TL_SKY_ASPECT*f.camera.y)};
        input.assemble(f,1920,1080,i/30.,options,torch);
    }
    assert(f.pointer.w>.99&&f.mesh.z==0);
    puts("PASS  Lighthouse focus without spurious water drops");
    Wildlife flock;
    for(int w: {1024,1728,3440,3456,7680}){
        int h=w==1024?1366:w==1728?1117:w==3440?1440:w==3456?2234:4320;
        for(int i=0;i<480;i++){
            double t=i*137.117;
            options.sky=lightAtHour(fmod(t/3600.,24.));
            input.assemble(f,w,h,t,options,{float(i%11)/10,float(i%9)/8});
            assert(f.camera.x>0 && f.camera.x<1);
            assert(f.camera.z-f.camera.y*.5f>0 && f.camera.z+f.camera.y*.5f<1);
            assert(TL_SKY_LINE-f.camera.x*f.camera.y*TL_SKY_ASPECT/f.view.z>=0);
            assert(f.mesh.z<=TL_RIPPLES);
            for(int scene=0;scene<4;++scene){
                TLFrame test=f;
                if(scene<3){
                    assert(visibleScene(colorFor(scene))==scene);
                    test.light.xyz=colorFor(scene);
                }
                const SkyDisc disc=skyDisc(test);
                const float x=(disc.center.x-.5f)*f.camera.y+f.camera.z;
                const float y=TL_SKY_LINE+(disc.center.y-f.camera.x)*f.camera.y*TL_SKY_ASPECT/f.view.z;
                assert(fabsf(x-(TL_DAY_X*test.light.x+TL_SUN_X*(test.light.y+test.light.z)))<1.e-6f);
                assert(fabsf(y-(TL_DAY_Y*test.light.x+TL_SUN_Y*test.light.y+TL_MOON_Y*test.light.z))<1.e-6f);
                assert(disc.radius>0 && disc.center.y>disc.radius*f.view.z && disc.center.y<f.camera.x);
                if(f.view.z>1.3f)assert(disc.center.x>disc.radius&&disc.center.x<1.f-disc.radius);
            }
            for(const auto &v:f.waves)assert(finite4(v));
            flock.update(f,t,options);
            assert(flock.plumage.size()%3==0);
            for(const auto &v:flock.plumage)assert(finite4(v.point)&&finite4(v.tint));
            for(const auto &v:flock.lights)assert(finite4(v.xySize)&&finite4(v.color));
        }
    }
    puts("PASS  2400 sampled frames, portrait through ultrawide and 8K");
    puts("PASS  Sun and moon hit targets agree with the sky after parallax and scaling");
    input=Interaction();options.sky=colorFor(1);
    input.assemble(f,1920,1080,3599.99999,options,{-1,-1});
    Wildlife before,after;before.update(f,3599.99999,options);
    TLFrame g;
    input.assemble(g,1920,1080,3600.00001,options,{-1,-1});
    after.update(g,3600.00001,options);
    assert(!before.plumage.empty()&&before.plumage.size()==after.plumage.size());
    for(size_t i=0;i<after.plumage.size();i++)assert(simd_length(before.plumage[i].point.xy-after.plumage[i].point.xy)<.0001);
    options.birds=false;options.atmosphere=false;
    after.update(g,3600.00001,options);assert(after.plumage.empty()&&after.lights.empty());
    puts("PASS  Flight continuity at an hour and hiding wildlife");
}
