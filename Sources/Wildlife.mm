#include "Scene.h"
namespace tidelight {
namespace {

V3 blend(V3 a,V3 b,float s){return a+(b-a)*s;}
V2 norm(V2 p){return p/std::max(.00001f,simd_length(p));}
V2 perp(V2 v){return V2{-v.y,v.x};}
struct Section {
    V2 leading, trailing;
    V3 rim, shade, edge;
};

// Each wing is an articulated surface in three dimensions. The strips are
// projected in pixels. A one-pixel coverage fringe keeps distant birds intact
// without a multisampled 8K framebuffer.
struct Gull {
    std::vector<TLFeather> &out;
    explicit Gull(std::vector<TLFeather> &buffer):out(buffer) {}
    V2 viewport,position;
    V3 forward,up,along;
    V3 rim,shade,primary,white,beak,eye;
    float span,opacity,arm,hand,flex,detail;
    V2 project(V3 v) const {
        V3 q=v.x*along+v.y*up+v.z*forward;
        return position+V2{q.x,-q.y}*(span/(1.f-q.z*.047f));
    }
    TLFeather vertex(V2 p,V3 color,float alpha) const {
        V2 q=p/viewport;
        float a=opacity*alpha;
        return TLFeather{{q.x,q.y,a,0},{color.x,color.y,color.z,1}};
    }
    void surface(const Section *s,int n,bool shoulder=false) {
        TLFeather prev[6],row[6];
        for(int i=0;i<n;++i) {
            const auto &a=s[i];
            auto &first=s[std::max(0,i-1)], &last=s[std::min(n-1,i+1)];
            V2 tangent=(last.leading+last.trailing)-(first.leading+first.trailing);
            V2 side=norm(perp(tangent));
            V2 width=a.trailing-a.leading;
            if(simd_dot(width,side)<0)side=-side;
            float thickness=std::abs(simd_dot(width,side));
            float alpha=clamp(.32f+thickness*.83f,.12f,1.f);
            if(shoulder)alpha*=step(.0f,.089f,float(i)/(n-1));
            float edge=std::min(.43f,thickness*.31f);
            V2 start=a.leading+side*edge,end=a.trailing-side*edge;
            row[0]=vertex(a.leading-side*.77f,a.rim,0);
            row[1]=vertex(start,a.rim,alpha);
            row[2]=vertex(start+(end-start)*.17f,blend(a.rim,a.shade,.72f),alpha);
            row[3]=vertex(start+(end-start)*.63f,a.shade,alpha);
            row[4]=vertex(end,a.edge,alpha);
            row[5]=vertex(a.trailing+side*.77f,a.edge,0);
            if(i>0){
                for(int j=0;j<5;j++){
                    out.push_back(prev[j]);out.push_back(row[j]);out.push_back(prev[j+1]);
                    out.push_back(prev[j+1]);out.push_back(row[j]);out.push_back(row[j+1]);
                }
            }
            std::copy(row,row+6,prev);
        }
    }
    void wing(float sign) {
        Section sections[124];
        int count=span>135?120:span>66?65:span>27?45:span>13?25:15;
        V2 wrist{.0f,.018f};
        for(int i=0;i<=count;i++){
            float s=float(i)/count;
            // The leading edge lifts through the elbow, then sweeps down
            // and back toward the long outer primary feathers.
            float outer=step(.39f,.62f,s);
            float angle=arm+(hand-arm)*outer+.195f*(1-s)-.20f*s;
            if(i)wrist+=V2{cosf(angle),sinf(angle)}/float(count);
            float chord=(.225f+.093f*sinf(TL_PI*s))*(1.f-powf(s,3.5f));
            float sweep=.08f+.108f*sinf(4.18f*s)-.236f*powf(s,4.6f);
            float fringes=fract(s*19.f+.14f);
            float cuts=chord*(.04f+step(.5f,.94f,s)*(.26f+.17f*flex))*powf(fringes,3.7f);
            float spanX=sign*(.012f+wrist.x);
            float back=wrist.y+chord*(-.204f-.133f*sinf(TL_PI*s)+flex*.183f*s);
            V2 leading=project({spanX,wrist.y,sweep});
            V2 trailing=project({spanX,back,sweep-chord+cuts});
            float tip=step(.67f,.84f,s+.08f*(fringes-.5f));
            float halfLight=step(-.36f,.32f,sign*along.y)*.16f;
            V3 mid=blend(shade,white,halfLight+.13f*fringes+.03f*cosf(s*118.f));
            V3 contour=blend(rim,primary,tip*.74f);
            V3 upper=blend(mid,primary,tip*(.78f+.22f*fringes));
            V3 lower=blend(blend(mid,primary,.37f+.31f*fringes),primary,step(.62f,.88f,s));
            if(s>.75f&&s<.93f)lower=blend(lower,rim,.73f*step(.66f,.82f,fringes));
            sections[i]={leading,trailing,contour,upper,lower};
        }
        surface(sections,count+1,true);
    }
    void ellipse(V2 p,V2 axis,float rx,float ry,V3 top,V3 bottom){
        Section parts[21];
        V2 normal=perp(axis);
        if(normal.y>0)normal=-normal;
        int n=span>30?16:9;
        for(int i=0;i<=n;++i){
            float phase=TL_PI*float(i)/n;
            V2 c=p-axis*(rx*cosf(phase)),side=normal*(ry*sinf(phase));
            parts[i]={c+side,c-side,top,blend(top,bottom,.59f),bottom};
        }
        surface(parts,n+1);
    }
    void torso() {
        V2 dir=norm(V2{forward.x,-forward.y});
        V2 crown=perp(dir);
        if(crown.y>0)crown=-crown;
        float extent=.17f+.83f*std::abs(forward.x);
        // One continuous profile, from the tail coverts through the nape to
        // the forehead. The rounded skull and chest stay level during a bank.
        static const V3 profile[]={
            {-.411f,-.003f,-.004f},{-.375f,.006f,-.018f},
            {-.316f,.012f,-.022f},{-.257f,.021f,-.030f},
            {-.191f,.036f,-.045f},{-.129f,.047f,-.063f},
            {-.058f,.048f,-.079f},{ .013f,.038f,-.084f},
            { .087f,.035f,-.079f},{ .143f,.045f,-.063f},
            { .180f,.066f,-.035f},{ .214f,.076f,-.016f},
            { .245f,.070f,-.009f},{ .266f,.055f,.002f},
            { .280f,.034f,.015f},{ .280f,.034f,.015f}
        };
        constexpr int m=sizeof(profile)/sizeof(profile[0]);
        Section body[64];
        int n=span>30?4:1;
        int count=0;
        for(int i=0;i<m-2;++i) for(int j=0;j<n;++j) {
            V3 a=profile[std::max(0,i-1)],b=profile[i],c=profile[i+1],d=profile[i+2];
            float u=float(j)/n;
            V3 p=b+.5f*u*((c-a)+u*((2*a-5*b+4*c-d)+u*(3*(b-c)+d-a)));
            V2 x=position+dir*span*(p.x*extent);
            float neck=step(.085f,.245f,p.x), tail=1-step(-.35f,-.17f,p.x);
            V3 back=blend(shade,rim,.39f+.61f*neck);
            V3 middle=blend(white,shade,.29f+.37f*tail-.2f*neck);
            V3 belly=blend(shade*.71f,shade,.68f*neck);
            body[count++]={x+crown*span*p.y,x+crown*span*p.z,back,middle,belly};
        }
        V2 forehead=position+dir*span*.280f*extent;
        body[count++]={forehead+crown*span*.034f,forehead+crown*span*.015f,rim,white,shade};
        surface(body,count);
        if(span>13){
            const float width=.25f+.75f*extent;
            auto point=[&](float x,float y){return forehead+span*(dir*(x*width)+crown*y);};
            V3 gold=blend(beak,rim,.36f);
            Section bill[]={
                {point(-.026f,.035f),point(-.026f,.016f),gold,beak,beak*.64f},
                {point(.00f,.036f),point(.00f,.011f),gold,beak,beak*.64f},
                {point(.047f,.031f),point(.047f,.007f),beak,beak*.87f,beak*.53f},
                {point(.068f,.029f),point(.068f,.006f),gold,beak,beak*.46f},
                {point(.084f,.021f),point(.084f,.008f),gold,beak*.83f,beak*.33f},
                {point(.091f,.008f),point(.091f,.006f),beak,beak*.60f,primary}
            };
            surface(bill,6);
            if(span>52) {
                Section line[]={
                  {point(-.015f,.021f),point(-.015f,.019f),beak*.62f,beak*.52f,beak*.77f},
                  {point(.034f,.017f),point(.034f,.014f),beak*.54f,beak*.51f,beak*.54f},
                  {point(.082f,.013f),point(.082f,.011f),beak*.87f,beak*.39f,beak*.58f}
                };
                surface(line,3);
            }
        }
        if(span>22){
            V2 p=position+dir*(span*.223f*extent)+crown*(span*.039f);
            if(span>50)ellipse(p,dir,span*.011f,span*.010f,blend(shade,primary,.54f),rim);
            ellipse(p,dir,span*.0075f,span*.0067f,eye,primary);
            if(span>129)ellipse(p+(dir+crown)*span*.0018f,dir,span*.0019f,span*.0019f,rim,white);
        }
    }
    void draw(const TLFrame &f,V2 center,float halfspan,float heading,float bank,
              float pitch,float phase,float beating,float opacityScale) {
        viewport=f.view.xy;
        position=center*viewport;span=halfspan*f.view.y;
        detail=step(.011f,.060f,halfspan);
        forward={cosf(heading)*cosf(pitch),sinf(pitch),sinf(heading)*cosf(pitch)};
        V3 across={-sinf(heading),0,cosf(heading)};
        V3 vertical=simd_cross(across,forward);
        up=vertical*cosf(bank)-across*sinf(bank);
        along=across*cosf(bank)+vertical*sinf(bank);
        const float day=f.light.x,dusk=f.light.y,lunar=f.light.z;
        float lit=day*.8f+dusk*.24f+lunar*.13f;
        V3 outline=V3{.053f,.125f,.206f}*day+V3{.074f,.074f,.139f}*dusk+V3{.024f,.049f,.126f}*lunar;
        V3 warm=V3{1.f,.999f,.971f}*day+V3{1.f,.818f,.606f}*dusk+V3{.59f,.793f,1.f}*lunar;
        V3 blue=V3{.47f,.64f,.78f}*day+V3{.271f,.295f,.425f}*dusk+V3{.111f,.215f,.374f}*lunar;
        opacity=opacityScale*(.84f+.16f*detail);
        primary=outline;
        shade=blend(outline,blue,.02f+.94f*detail);
        white=blend(outline,warm,detail*(.35f+lit*.73f));
        rim=blend(outline,warm,step(.016f,.054f,halfspan)*.98f);
        eye=outline*.29f;
        beak=blend(outline,V3{1.f,.60f,.19f},detail*(1-.81f*lunar));
        arm=.321f+beating*(.67f*sinf(phase)+.05f);
        hand=-.193f+beating*(.78f*sinf(phase-.91f)-.085f);
        flex=beating*.5f*(1+cosf(phase));
        float near=along.z>=0?1.f:-1.f;
        wing(-near);
        torso();
        wing(near);
    }
};

struct Flight {
    float x,y,span,speed,bank,heading;int group;
};
// x,y are the initial in-frame formation. Speed is in view widths per second.
// Each group is cohesive, but the birds do not flap or surf the wind in unison.
constexpr Flight flights[]={
    {.302f,.348f,.0118f,.014f,.10f,.71f,1},
    {.334f,.335f,.0129f,.014f,-.12f,.83f,1},
    {.352f,.354f,.0095f,.014f,.16f,.98f,1},
    {.370f,.318f,.0131f,.014f,.01f,.95f,1},
    {.395f,.339f,.0092f,.014f,-.09f,.87f,1},
    {.414f,.310f,.0116f,.014f,.05f,.83f,1},
    {.483f,.386f,.0187f,-.022f,.12f,1.01f,2},
    {.512f,.414f,.0144f,-.022f,-.17f,.70f,2},
    {.557f,.375f,.0157f,-.022f,.07f,.93f,2},
    {.624f,.350f,.0229f,-.022f,.21f,.88f,2},
    {.061f,.211f,.0265f,.035f,.22f,.97f,3},
    {-.039f,.255f,.024f,.035f,-.04f,.78f,3},
    {.947f,.374f,.025f,-.040f,-.20f,.63f,4},
    {.835f,.228f,.038f,-.051f,.17f,.92f,5},
    {.720f,.167f,.074f,-.074f,-.42f,.85f,6},
    {-.25f,.257f,.062f,.068f,.35f,.93f,7}
};
} // namespace

void Wildlife::update(const TLFrame &f,double time,const Settings &options) {
    plumage.clear(); lights.clear();
    // Keep long-running sessions smooth. Wrap trigonometric arguments rather
    // than resetting bird posture at the end of the shader's hourly phase.
    auto phaseAt=[time](double omega, double origin=0.){
        return float(remainder(time*omega+origin,2.*M_PI));
    };
    if(options.atmosphere && f.light.z>.001f){
        for(int i=0;i<550;++i){
            float x=rand01(i*13+19);
            float y=rand01(i*13+20)*.672f;
            float a=rand01(i*13+21);
            float bright=.62f+.38f*sinf(phaseAt(1.45f+rand01(i*13+22),i*119.));
            float mask=step(.025f,.206f,x)*(1-step(.78f,1.f,x))*(1-step(.54f,.68f,y));
            float u=.5f+(x-f.camera.z)/f.camera.y;
            float v=f.camera.x+(y-TL_SKY_LINE)*f.view.z/(TL_SKY_ASPECT*f.camera.y);
            if(u<0||u>1||v<0||v>1||mask<.04f)continue;
            float size=std::max(3.f,(.0035f+.008f*a*a*a*a)*f.view.y);
            lights.push_back({{u,v,size,a>.963f?1.f:0.f},
                              {.78f,.89f,1,mask*f.light.z*bright*(.34f+.63f*a)}});
        }
    }
    if(options.reactive){
        for(int i=0;i<int(f.mesh.z);++i){
            auto d=f.ripples[i];
            float age=d.z,depth=clamp((d.y-f.camera.x)*2.15f);
            for(int j=0;j<28;++j){
                int seed=j*5+int(d.x*1243);
                float a=rand01(seed)*6.283f;
                float radius=(.096f+.095f*depth)*age*(.83f+rand01(seed+1)*.25f);
                float alpha=d.w*step(.0f,.17f,age)*(1-step(.27f,1.37f,age))*(.22f+.72f*f.light.z);
                if(alpha<.01f)continue;
                float x=d.x+cosf(a)*radius/f.view.z;
                float y=d.y+sinf(a)*radius*(.30f+depth*.34f);
                float size=f.view.y*(.003f+.011f*rand01(seed+2));
                lights.push_back({{x,y,size,0},{1-.87f*f.light.z,.92f,1,alpha*rand01(seed+3)}});
            }
        }
    }
    if(!options.birds)return;
    int i=-1;
    for (Flight b:flights) {
        ++i;
        float scale=step(.012f,.075f,b.span);
        float period=b.group>=6?2.11f:1.37f;
        float speed=b.speed*clamp(1.7778f/f.view.z,.74f,1.4f);
        float u=float(fmod(b.x+.32+time*speed,period));
        if(u<0)u+=period;
        u-=.32f;
        float p=rand01(i+192)*2*TL_PI;
        auto cycle=[&](double multiplier){return phaseAt((.66+.054*i)*multiplier,p*multiplier);};
        float group=phaseAt(.34,b.group*7.);
        u+=.005f*sinf(cycle(.47));
        if(u<-.21f||u>1.21f)continue;
        float y=f.camera.x*(b.y/TL_HORIZON)+(.014f+.023f*scale)*sinf(group)+(.008f+.024f*scale)*sinf(cycle(.64));
        float span=b.span*(1.f+.115f*sinf(cycle(.38)));
        float heading=b.heading+.24f*sinf(cycle(.42));
        float bank=b.bank+.23f*sinf(cycle(.77))+.12f*cosf(cycle(.27));
        V2 uv={u,y},delta=(uv-f.pointer.xy)*V2{f.view.z,1};
        float approach=f.pointer.z*(1-step(.007f,.25f,simd_length(delta)));
        // The nearest bird lifts away and banks around the moving pointer.
        float side=delta.x<0?-1.f:1.f;
        if (options.reactive){
            uv+=V2{.024f*tanhf(delta.x*22.f),-.077f}*approach;
            bank+=.46f*side*approach*step(.0f,.05f,fabsf(delta.x));
        }
        float beat=step(.265f,.66f,sinf(phaseAt(.82+.08*rand01(i),p*1.2)));
        beat=std::max(beat,approach*.9f);
        float phase=phaseAt(10.85+rand01(i+19)*2.3,p);
        uv.y+=.0029f*beat*sinf(phase+.24f);
        float pitch=.094f+.052f*sinf(cycle(1.07))+.123f*approach;
        if(b.speed<0)heading=TL_PI-heading;
        float opacity=1.-f.light.z*(b.group<4?.84f:.30f);
        Gull gull{plumage};
        gull.draw(f,uv,span,heading,bank,pitch,phase,beat,opacity);
    }
}
}
