#pragma once
#include "Scene.h"

namespace tidelight {
// Only used by the offline preview. The installed wallpaper leaves the real
// pointer entirely to macOS. These samples go through the same input model.
struct Demo {
    static constexpr float sunClick=13.8f, moonClick=22.95f;
    static V3 lighting(float t) {
        float a=step(5.0f,6.40f,t), b=step(sunClick,sunClick+.89f,t)-step(moonClick,moonClick+.89f,t);
        return V3{1-a,a-b,b};
    }
    struct Stroke {V2 position;float alpha;};
    static Stroke path(float t,V2 sun,V2 moon) {
        if(t>1.13 && t<4.27){
            float u=step(1.13f,4.27f,t);
            return {{.733f-.449f*u,.358f-.218f*sinf(u*TL_PI)+.035f*sinf(2*TL_PI*u)},
                step(1.13f,1.5f,t)*(1-step(3.94f,4.27f,t))};
        }
        if(t>7.05 && t<14.63){
            float a=step(7.05f,10.60f,t);
            float b=step(10.19f,11.43f,t);
            float c=step(12.05f,13.44f,t);
            V2 p={.802f-.556f*a-.042f*b,.776f+.072f*sinf(6.14f*a)-.437f*b};
            p+=(sun-p)*c;
            p.y-=.053f*sinf(c*TL_PI);
            return {p,step(7.05f,7.42f,t)*(1-step(14.14f,14.63f,t))};
        }
        if(t>16.6&&t<23.78){
            float a=step(16.6f,21.65f,t);
            float c=step(21.32f,22.55f,t);
            V2 p={.15f+.659f*a,.795f-.086f*sinf(2.43f*TL_PI*a)-.064f*a};
            p+=(moon-p)*c;
            p.x+=.035f*sinf(c*TL_PI);
            return {p,step(16.60f,16.94f,t)*(1-step(23.28f,23.78f,t))};
        }
        return {{-1,-1},0};
    }
    static void clickCue(std::vector<TLFeather> &vertices,const TLFrame &frame,Stroke mouse,float t) {
        auto disc=skyDisc(frame);
        const float click=t<18.f?sunClick:moonClick, age=t-click;
        if(age<-.7f || age>.39f || mouse.alpha==0)return;
        const V2 scale={1,frame.view.z};
        const float radius=disc.radius+3.5f/frame.view.x;
        if(age<0 && simd_length((mouse.position-disc.center)/scale)>radius)return;
        V2 center=age>0?mouse.position:disc.center;
        float r=radius+step(0,.39f,age)*.014f;
        float width=(age>-.16f?2.f:1.f)/frame.view.x;
        float opacity=(age>-.16f?.94f:.64f)*(1-step(.06f,.39f,age));
        auto sample=[&](int n,float radial) {
            float a=n*TL_PI/40.f;
            V2 p=center+V2{cosf(a),sinf(a)}*radial*scale;
            return TLFeather{{p.x,p.y,opacity,0},{1,1,1,1}};
        };
        for(int i=0;i<80;++i) {
            auto a=sample(i,r),b=sample(i+1,r),c=sample(i,r+width),d=sample(i+1,r+width);
            vertices.insert(vertices.end(),{a,b,c,c,b,d});
        }
    }
    static void arrow(std::vector<TLFeather> &vertices,Stroke mouse,int width,int height) {
        if(mouse.alpha<=.001f)return;
        V2 scale={float(height)/width/990.f,1./990.f};
        auto point=[&](V2 p,float brightness,float opacity){
            V2 pos=mouse.position+p*scale;
            return TLFeather{{pos.x,pos.y,mouse.alpha*opacity,0},{brightness,brightness,brightness,1}};
        };
        const V2 outside[7]={{0,0},{0,21.8f},{5.4f,16.8f},{9.1f,24.3f},{13.9f,21.95f},{10.3f,14.7f},{17.45f,14.7f}};
        const V2 inside[7]={{1.35f,2.9f},{1.35f,18.7f},{5.92f,14.4f},{9.8f,22.49f},{12.03f,21.45f},{8.13f,13.42f},{13.94f,13.42f}};
        for(int idx:{0,1,2,0,2,5,0,5,6,2,3,4,2,4,5}){
            vertices.push_back(point(outside[idx]+V2{0,1.45f},.02f,.43f));
        }
        for(int i=0;i<7;i++){
            int j=(i+1)%7;
            for(V2 v:{outside[i],outside[j],inside[i],inside[i],outside[j],inside[j]})
                vertices.push_back(point(v,1.f,1.f));
        }
        for(int idx:{0,1,2,0,2,5,0,5,6,2,3,4,2,4,5})vertices.push_back(point(inside[idx],.043f,1.f));
    }
};
}
