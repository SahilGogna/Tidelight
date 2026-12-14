// Tidelight. The offline stills, previews, and desktop share these passes.
// Shared.h is prepended when loading the library, so no Xcode install is needed.
constexpr sampler skySampler(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
constexpr sampler seaSampler(coord::normalized,address::repeat,filter::linear,mip_filter::linear);

float sq(float x) {return x*x;}
float bell(float x) {return exp2(-x*x);}
float hash21(float2 p) {
    float3 q=fract(float3(p.xyx)*float3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.x+q.y)*q.z);
}
float2 hash22(float2 p){
    float3 q=fract(p.xyx*float3(.1031,.1030,.0973));
    q+=dot(q,q.yzx+33.33);
    return fract((q.xx+q.yz)*q.zy);
}
float grain(float2 p){
    return fract(52.982f*fract(dot(p,float2(0.06711056f,0.00583715f))))-.5;
}
float noise(float2 p) {
    float2 i=floor(p),s=fract(p);
    s=s*s*(3.-2.*s);
    return mix(mix(hash21(i),hash21(i+float2(1,0)),s.x),
               mix(hash21(i+float2(0,1)),hash21(i+1.),s.x),s.y);
}
float2 skyUV(float2 uv,constant TLFrame &f) {
    return float2((uv.x-.5)*f.camera.y+f.camera.z, TL_SKY_LINE+(uv.y-f.camera.x)*f.camera.y*TL_SKY_ASPECT/f.view.z);
}
float3 paintedSky(float2 p, float lod, constant TLFrame &f,
                  texture2d<float> day, texture2d<float> dusk, texture2d<float> moon) {
    float3 c=0;
    if(f.light.x>.0001) c+=day.sample(skySampler,p,level(lod)).rgb*f.light.x;
    if(f.light.y>.0001) c+=dusk.sample(skySampler,p,level(lod)).rgb*f.light.y;
    if(f.light.z>.0001) c+=moon.sample(skySampler,p,level(lod)).rgb*f.light.z;
    return c;
}
// Catmull-Rom reconstruction in the original panorama's texel space. Nine
// bilinear lookups provide the sixteen taps of a separable cubic filter.
float3 skyDetail(float2 p, constant TLFrame &f,
                 texture2d<float> day,texture2d<float> dusk,texture2d<float> moon) {
    float2 size=float2(day.get_width(),day.get_height());
    if(f.view.x<=size.x*f.camera.y*1.08) return paintedSky(p,0.,f,day,dusk,moon);
    float2 at=p*size-.5;
    float2 q=floor(at);
    float2 r=at-q;
    float2 a=r*(-.5+r*(1.-.5*r));
    float2 b=1.+r*r*(-2.5+1.5*r);
    float2 c=r*(.5+r*(2.-1.5*r));
    float2 d=r*r*(-.5+.5*r);
    float2 loc[3]={(q-.5)/size,(q+.5+c/(b+c))/size,(q+2.5)/size};
    float2 weights[3]={a,b+c,d};
    float3 value=0;
    for(int j=0;j<3;++j)for(int i=0;i<3;++i){
        float2 pos=float2(loc[i].x,loc[j].y);
        value+=paintedSky(pos,0.,f,day,dusk,moon)*(weights[i].x*weights[j].y);
    }
    return value;
}
float lampPhase(float time) {return time*(266.*TL_PI/1800.)+.93f;}
float lantern(constant TLFrame &f) {
    float l=pow(saturate(cos(lampPhase(f.view.w))),65.);
    return (.20+.80*l)*(.02*f.light.x+.64*f.light.y+f.light.z)+f.pointer.w*(.69+f.light.z*.44);
}

// The lantern is a focal point on a Retina or 8K screen. Render its glazed
// panes, gallery, weathered plaster and flash at the current pixel pitch.
float panelMask(float2 q,float2 size,float px){
    float2 edge=abs(q)-size;
    return 1.-smoothstep(-px,px,max(edge.x,edge.y));
}
float3 lanternTower(float2 loc,float3 base,constant TLFrame &f) {
    float day=f.light.x,dusk=f.light.y,night=f.light.z;
    float2 q=loc*float2(2079.,756.)-float2(441.52+.99*dusk,475.37+2.11*dusk);
    if(max(abs(q.x)/21.,abs(q.y-32.)/60.)>1.)return base;
    float px=clamp(2079.*f.camera.y/f.view.x*.53,.118,2.6);
    float x=q.x,y=q.y;
    float width=11.61+.086*(y-17.);
    float radial=clamp(x/width,-1.,1.);
    float lit=smoothstep(.25,.448,radial);
    float3 dark=float3(.038,.065,.108)*day+float3(.090,.064,.118)*dusk+float3(.019,.032,.075)*night;
    float3 light=float3(1.,.995,.906)*day+float3(1.,.72,.44)*dusk+float3(.75,.794,.902)*night;
    float3 side=float3(.314,.54,.752)*day+float3(.301,.384,.56)*dusk+float3(.126,.209,.353)*night;
    float3 iron=dark*1.14+float3(.032,.028,.024);
    float3 accent=float3(.98,.49,.22)*day+float3(1.,.61,.19)*dusk+float3(.764,.423,.243)*night;
    float3 c=base;
    if(y>15.){
        float3 wall=mix(side*(.76+.28*sqrt(max(.0,1.-radial*radial))),light,lit);
        wall+=float3(.13,.13,.145)*bell((radial-.78)/.28);
        wall+=float3(.094,.105,.116)*bell((radial+.8)/.20);
        float3 surface=mix(wall,base,.57);
        float texture=noise(q*float2(1.37,1.72))-.5;
        float render=noise(q*float2(.29,.62))-.5;
        float patina=.069*texture+.084*render;
        surface+=patina*(1.-.46*night);
        float shadow=bell((y-17.35)/4.7);
        surface=mix(surface,iron,(.48+.16*radial)*shadow);
        float2 pts[5]={float2(-6.6,26.),float2(7.65,27.),float2(-8.,41.5),float2(10.8,71.),float2(-9.1,76.)};
        for(int i=0;i<5;i++){
            float2 window=q-pts[i];
            float radius=i>=3?1.21:1.02;
            float halfH=i>=3?3.51:1.88;
            float2 size=float2(radius,halfH);
            float2 arch=float2(window.x,max(0.,-window.y-halfH));
            float frame=panelMask(window,size+float2(.52,.79),px);
            float glass=(1.-smoothstep(radius-px,radius+px,length(arch)))*(1.-smoothstep(halfH-px,halfH+px,window.y));
            float glow=(i==1 || i==3)?night:0.;
            surface=mix(surface,wall*1.18,frame*.65);
            surface=mix(surface,mix(iron*.8+base*.18,float3(.97,.64,.28),glow),glass*.95);
            surface=mix(surface,iron,panelMask(window-float2(0,halfH+.52),float2(radius+.65,.22),px)*.67);
            surface=mix(surface,iron,panelMask(window,float2(radius,.19),px)*.67);
            surface+=float3(.55,.30,.12)*bell(length(window)/3.5)*glow*.31;
        }
        float body=panelMask(q-float2(0,54.),float2(width,37.),px);
        body*=1.-smoothstep(78.-3.*saturate(-x),91.,y);
        body*=smoothstep(-17.,-12.,x+.02*(80.-y));
        c=mix(c,surface,body);
    }
    if(y<23.){
        float3 red=mix(float3(.27,.058,.099),float3(.9,.178,.071),smoothstep(2.1,4.5,x));
        red*=1.-.41*night;
        red=mix(red,base,.31);
        float2 cylinder=q-float2(0,10.7);
        c=mix(c,red,panelMask(cylinder,float2(9.45,5.95),px));
        c=mix(c,iron,panelMask(cylinder-float2(-2.6,.25),float2(1.27,2.24),px)*.84);
        float3 globe=mix(float3(.215,.289,.43),float3(.90,.81,.64),smoothstep(-10.,9.,x));
        float3 glass=mix(globe,base,.64);
        c=mix(c,glass,panelMask(q,float2(9.,5.66),px));
        float3 metal=mix(iron,accent,smoothstep(5.,13.,x));
        for(int j=-2;j<=2;j++){
            float column=8.84*sin(float(j)*.737);
            c=mix(c,metal,panelMask(q-float2(column,0),float2(.276,.0+5.7),px)*.81);
        }
        float3 lens=float3(1,.85,.38);
        c+=lens*bell(length(q)/3.66)*(.63+.54*dusk+.44*night);
        c=mix(c,float3(1.,.98,.739),(1.-smoothstep(.65-px,2.1+px,length(q))));
        c=mix(c,mix(iron,red,.58),panelMask(q-float2(0,5.79),float2(11.64,.66),px));
        // Painted sheet-metal roof and lightning rod.
        float roofHeight=abs(x)*.692-13.86;
        float roof=smoothstep(roofHeight-px,roofHeight+px,y)*(1.-smoothstep(-6.17-px,-6.17+px,y));
        c=mix(c,mix(red,iron,.22),roof);
        c=mix(c,mix(iron,red,.23),panelMask(q+float2(0,6.07),float2(11.28,.6),px));
        c=mix(c,iron,panelMask(q+float2(0,16.55),float2(.44,5.92),px));
        c=mix(c,red,(1.-smoothstep(1.36-px,1.36+px,length(q+float2(0,16.75)))));
        // Gallery balusters are evenly spaced in angle around the cylinder.
        for(int j=-6;j<=6;j++){
            float k=float(j)*.249;
            float2 post=q-float2(14.67*sin(k),12.13+.62*cos(k));
            c=mix(c,metal,panelMask(post,float2(.20,3.82),px)*.90);
        }
        float arc=sqrt(saturate(1.-sq(x/14.85)));
        c=mix(c,metal,panelMask(q-float2(0,8.4+.68*arc),float2(14.82,.205),px));
        c=mix(c,metal,panelMask(q-float2(0,12.65+.67*arc),float2(14.82,.14),px)*.75);
        c=mix(c,iron,panelMask(q-float2(0,17.06+.74*arc),float2(14.99,.83),px));
        c=mix(c,mix(metal,light,.29),panelMask(q-float2(0,16.40+.73*arc),float2(15.12,.25),px));
    }
    return mix(base,c,smoothstep(.68,1.94,f.view.x/(2079.*f.camera.y))*.97);
}

// Recover the horizontal bands of cloud behind a painted light, only when
// it moves away from the original position. This keeps twilight to one disc.
float3 cloudBand(float2 p,float x,texture2d<float> sky) {
    const float dx=.022;
    float3 a=sky.sample(skySampler,float2(x-dx,p.y),level(.45)).rgb;
    float3 b=sky.sample(skySampler,float2(x+dx,p.y),level(.45)).rgb;
    return mix(a,b,saturate(.5+.5*(p.x-x)/dx));
}
struct SkyOut {float4 pos [[position]];float2 uv;};
vertex SkyOut skyVertex(uint id [[vertex_id]]) {
    float2 p=float2((id<<1)&2,id&2);
    return {float4(p*float2(2,-2)+float2(-1,1),1,1),p};
}

fragment float4 skyFragment(SkyOut in [[stage_in]],constant TLFrame &f [[buffer(0)]],
                       texture2d<float> day [[texture(0)]],texture2d<float> dusk [[texture(1)]],
                       texture2d<float> moon [[texture(2)]]) {
    const float2 uv=in.uv;
    float2 p=skyUV(uv,f);
    float t=f.view.w;
    float3 c=skyDetail(p,f,day,dusk,moon);
    float3 soft=paintedSky(p,1.45,f,day,dusk,moon);
    c+=clamp((c-soft)*.34,-.044,.044);
    c=lanternTower(p,c,f);
    float3 disc=tlDisc(f.light).xyz;
    float2 unit=float2(1.,1./TL_SKY_ASPECT);
    float2 low=float2(TL_SUN_X,TL_SUN_Y);
    float2 lunar=float2(TL_SUN_X,TL_MOON_Y);
    float awaySun=smoothstep(.0,.006,length((disc.xy-low)*unit));
    float awayMoon=smoothstep(.0,.006,length((disc.xy-lunar)*unit));
    float alpha=f.light.x+f.light.y*awaySun+f.light.z*awayMoon;
    if (alpha>.0001) {
        float ds=length((p-low)*unit),dm=length((p-lunar)*unit);
        if(ds<.025 && f.light.y>.0001) {
            float3 base=paintedSky(p,0.,f,day,dusk,moon);
            base+=f.light.y*(cloudBand(p,low.x,dusk)-dusk.sample(skySampler,p,level(0.)).rgb);
            c=mix(c,base,(1.-smoothstep(.0179,.025,ds))*awaySun);
        }
        if(dm<.025 && f.light.z>.0001) {
            float3 base=paintedSky(p,0.,f,day,dusk,moon);
            base+=f.light.z*(cloudBand(p,lunar.x,moon)-moon.sample(skySampler,p,level(0.)).rgb);
            c=mix(c,base,(1.-smoothstep(.0178,.025,dm))*awayMoon);
        }
        float2 ray=(p-disc.xy)*unit;
        float d=length(ray);
        float pixel=f.camera.y/f.view.x;
        float disk=1.-smoothstep(disc.z-pixel,disc.z+pixel,d);
        float aerial=.23*bell(d/.118)+.42*bell(d/.049)+.46*bell(d/.021);
        float angle=atan2(ray.y,ray.x+.000001);
        float beams=pow(saturate(.5+.5*cos(angle*18.+sin(angle*7.))),6.);
        aerial+=beams*.086*bell(d/.072)*f.light.x;
        float3 tint=float3(1.,.96,.85)*f.light.x+float3(1.,.73,.28)*f.light.y+float3(.27,.44,.82)*f.light.z;
        c+=alpha*(1.-c)*tint*aerial;
        if(disk>0.) {
            float3 source=float3(1.,1.,.969)*f.light.x+float3(1.,.985,.86)*f.light.y;
            if(f.light.z>.0001) {
                float2 uvMoon=lunar+(p-disc.xy)*(.96*TL_MOON_RADIUS/disc.z);
                source+=moon.sample(skySampler,uvMoon,level(0.)).rgb*f.light.z;
            }
            c=mix(c,source,disk*alpha);
        }
    }
    // A thin, drifting bank of salt spray at the waterline of the cape.
    if(p.x<.51 && p.y>.743 && f.mesh.w>0){
        float2 q=p*float2(58,54)+float2(-t*.17,t*.33);
        float wisps=noise(q)*.54+noise(q*2.64)*.29+noise(q*5.1)*.17;
        if(t>3590.) {
            float2 next=q-float2(-612,1188);
            float wrap=noise(next)*.54+noise(next*2.64)*.29+noise(next*5.1)*.17;
            wisps=mix(wisps,wrap,smoothstep(3590.,3600.,t));
        }
        float mist=bell((p.y-.90+(.1-p.x)*.058)/.069)*(1.-smoothstep(.15,.475,p.x));
        float3 tone=float3(.92,.978,1)*f.light.x+float3(1,.81,.77)*f.light.y+float3(.36,.58,1)*f.light.z;
        c=mix(c,tone,mist*smoothstep(.32,.77,wisps)*.22);
    }
    // The lantern room is fixed in panorama space, as is the distant sun.
    float2 b=(p-float2(TL_BEACON_X,TL_BEACON_Y))*float2(1.,1./TL_SKY_ASPECT);
    float r=length(b);
    float phase=lampPhase(t),sweep=sin(phase),facing=cos(phase);
    float flare=lantern(f);
    float warm=(.36*f.light.y+f.light.z);
    if (f.mesh.w>0 && warm+f.pointer.w>.001) {
        float dist=b.x*sign(sweep);
        float slope=.048*facing;
        float beam=bell((b.y-dist*slope)/(.00045+max(dist,0.)*(.080+.030*facing)));
        beam*=smoothstep(0.,.002,dist)*bell(dist/(.026+.195*abs(sweep)));
        beam*=.5+.5*facing;
        c+=float3(1,.81,.52)*beam*(warm*.19+f.pointer.w*.20);
        float halo=bell(r/.0039)*1.16+bell(r/.015)*.47+bell(r/.049)*.13;
        halo+=bell(b.y/.00056)*bell(b.x/.045)*.27;
        c+=float3(1,.67,.29)*halo*flare;
    }
    if(f.mesh.w>0 && f.light.z>.001 && p.y<.75) {
        // Slow green emission at the lower edge of an auroral curtain.
        float crop=skyUV(float2(.5,.0),f).y;
        float hour=t*TL_PI/1800.;
        float x=p.x*11.;
        float a=x+hour*22.;
        float y=.235+.73*max(0.,crop-.086)+.092*sin(a)+.052*sin(1.8*x-hour*2.)+.017*sin(5.*a+80.*hour);
        float d=y-p.y;
        float grainy=.56+noise(float2(p.x*220.-p.y*17.+2.*sin(hour*23.),1.3*sin(hour*26.)))*.44;
        float curtain=bell(d/(d>0?.215:.029))*.62+bell(d/.034)*.33;
        curtain*=bell((p.x-.54)/.32)*grainy*(.72+.28*sin(hour*83.));
        curtain*=smoothstep(.015,.078,length((p-float2(TL_SUN_X,TL_MOON_Y))*float2(1.,1./TL_SKY_ASPECT)));
        float3 aurora=mix(float3(.035,.46,.38),float3(.23,.1,.44),smoothstep(.028,.28,d));
        c+=(1.-c)*aurora*curtain*f.light.z*.7;
        // Short shooting star, with a tapered tail and no jump on reset.
        float epoch=floor((t+13.)/18.);
        float u=fract((t+13.)/18.)*18./1.16;
        if(u<1.) {
            float2 origin=float2(.4+.44*hash21(float2(epoch,47)),crop+.017+.068*hash21(float2(8,epoch)));
            float2 ray=float2(-.174,.215);
            float2 offset=(p-origin)/float2(1.,TL_SKY_ASPECT);
            ray.y/=TL_SKY_ASPECT;
            float along=dot(offset,ray)/dot(ray,ray);
            float ortho=abs(dot(offset,normalize(float2(ray.y,-ray.x))));
            float fade=smoothstep(0.,.13,u)*(1.-smoothstep(.55,1.,u));
            float tail=bell((u-along)/.29)*(1.-smoothstep(u,u+.006,along))*smoothstep(0.,.2,along);
            c+=float3(.66,.91,1)*f.light.z*fade*(tail*(bell(ortho/.00036)+bell(ortho/.0026)*.18)+bell(length(offset-ray*u)/.0018));
        }
    }
    c+=float3(1.,.67,.35)*f.light.y*(.012+.009*sin(t*(413.*TL_PI/1800.)))*bell(length((p-float2(TL_SUN_X,TL_SUN_Y))*float2(1,.3636))/.112);
    c*=1.-.074*dot(uv-.5,uv-.5);
    c+=grain(in.pos.xy)*(.010+.005*f.light.y);
    return float4(c,1.);
}

// Discrete modes on a periodic 10 m patch. Integer wave vectors close exactly
// across the texture seam. Mip levels integrate the small ripples into the distance.
constant float4 wavelets[]={
    float4(-7.,-5.,0.032901,4.8066368),
    float4(6.,-8.,0.021539,5.1818825),
    float4(-2.,-10.,0.024507,5.2324971),
    float4(-4.,-10.,0.033101,5.3773594),
    float4(2.,-11.,0.035623,5.4785885),
    float4(7.,-11.,0.022309,5.9166662),
    float4(-6.,-12.,0.032721,6.0021873),
    float4(-2.,-14.,0.019888,6.1627576),
    float4(-14.,-6.,0.029302,6.3948864),
    float4(-11.,-12.,0.026625,6.6113072),
    float4(-13.,-12.,0.027373,6.8923052),
    float4(-10.,-15.,0.022637,6.9568824),
    float4(16.,-11.,0.024410,7.2204271),
    float4(8.,-19.,0.026591,7.4403386),
    float4(-16.,-16.,0.021832,7.7946404),
    float4(2.,-24.,0.015155,8.0407319),
    float4(-18.,-18.,0.022037,8.2676247),
    float4(26.,-7.,0.022293,8.5032441),
    float4(-22.,-19.,0.023658,8.8348567),
    float4(30.,-8.,0.018448,9.1298173),
    float4(-31.,-10.,0.019767,9.3514741),
    float4(24.,-26.,0.016235,9.7476639),
    float4(-25.,-28.,0.016362,10.0391339),
    float4(14.,-38.,0.020174,10.4283423),
    float4(24.,-36.,0.019792,10.7774081),
    float4(-8.,-45.,0.013690,11.0776048),
    float4(43.,-23.,0.013021,11.4423786),
    float4(22.,-48.,0.016388,11.9066362),
    float4(51.,-22.,0.012347,12.2120688),
    float4(17.,-57.,0.013142,12.6379291),
    float4(59.,-22.,0.009584,13.0027029),
    float4(37.,-56.,0.013108,13.4250726),
    float4(29.,-66.,0.015028,13.9120195),
    float4(-20.,-75.,0.013981,14.4356182),
    float4(77.,-30.,0.008675,14.8963852),
    float4(-56.,-68.,0.014337,15.3798414),
    float4(-37.,-86.,0.013189,15.8545709),
    float4(78.,-63.,0.011333,16.4078403),
    float4(95.,-49.,0.008671,16.9419110),
    float4(-83.,-78.,0.012810,17.4881991),
    float4(1.,-122.,0.009378,18.0990643),
    float4(122.,-45.,0.011760,18.6854950)
};

kernel void windSurface(texture2d<half,access::write> out [[texture(0)]],
                        constant TLFrame &f [[buffer(0)]],uint2 id [[thread_position_in_grid]]) {
    if(id.x>=out.get_width() || id.y>=out.get_height()) return;
    float2 uv=(float2(id)+.5)/out.get_width();
    float2 n=0.;
    float crest=0.,height=0.;
    for (uint i=0;i<42;i++){
        const float4 v=wavelets[i];
        float phase=dot(v.xy,uv)*(2.*TL_PI)-v.w*f.view.w+i*84.2428;
        float invLen=rsqrt(dot(v.xy,v.xy));
        float c; float s=sincos(phase,c);
        n+=v.xy*(invLen*v.z*c);
        crest+=s*v.z;
        height+=s*v.z*invLen;
    }
    out.write(half4(half2(n),half(crest),half(height)),id);
}

float2 lattice(float2 v,float divisions) {
    return v-divisions*floor(v/divisions);
}
float tileNoise(float2 p,float divisions) {
    float2 i=floor(p),r=fract(p);
    r=r*r*(3.-2.*r);
    return mix(mix(hash21(lattice(i,divisions)),hash21(lattice(i+float2(1,0),divisions)),r.x),
               mix(hash21(lattice(i+float2(0,1),divisions)),hash21(lattice(i+1.,divisions)),r.x),r.y);
}
float cells(float2 p,float count) {
    float2 cell=floor(p),off=fract(p);
    float first=20.,second=20.;
    for (int j=-1;j<=1;j++) for (int i=-1;i<=1;i++) {
        float2 d=float2(i,j);
        float2 feature=d+hash22(lattice(cell+d,count))*.86+.07;
        float dist=dot(feature-off,feature-off);
        second=min(second,max(first,dist));
        first=min(first,dist);
    }
    return sqrt(second)-sqrt(first);
}
kernel void makeSpindrift(texture2d<half,access::write> out [[texture(0)]],
                          uint2 id [[thread_position_in_grid]]) {
    if(id.x>=out.get_width() || id.y>=out.get_height()) return;
    float2 p=(float2(id)+.5)/out.get_width();
    float2 warp=float2(tileNoise(p*8.,8.),tileNoise(p*8.+41.,8.))*.086;
    warp+=float2(tileNoise(p*22.,22.),tileNoise(p*22.+9.,22.))*.019;
    warp+=float2(tileNoise(p*56.,56.),tileNoise(p*56.+17.,56.))*.007;
    float2 q=p+warp;
    float fbm=tileNoise(q*6.,6.)*.42+tileNoise(q*14.,14.)*.24+tileNoise(q*31.,31.)*.19
             +tileNoise(q*68.,68.)*.10+tileNoise(q*151.,151.)*.05;
    float lacy=1.-smoothstep(.015,.21,cells(q*21.,21.));
    float suds=1.-smoothstep(.016,.18,cells(q*74.,74.));
    out.write(half4(fbm,lacy,suds,hash21(float2(id))),id);
}

struct WaterOut {
    float4 pos [[position]];
    float3 world;
    float4 slope;             // dY/dX, dY/dZ, convergence, spray
    float2 undisturbed;
    float rippleArea;
};

vertex WaterOut waterVertex(uint id [[vertex_id]],constant TLFrame &f [[buffer(0)]]) {
    uint cols=uint(f.mesh.x)+1;
    float2 grid=float2(id%cols,id/cols)/f.mesh.xy;
    float aspect=f.view.z,coast=f.camera.x,fl=f.camera.w;
    // Project a grid from the horizon to just below the bottom of the frame.
    // View-space depth is also clip W, so interpolation remains perspective correct.
    float v=.00048+grid.y*grid.y*.89;
    float z=TL_EYE*fl/v;
    float2 plane=float2((grid.x-.5)*1.29*aspect*z/fl,z);
    float2 displacement=0.;
    float h=0.,converge=0.,spray=0.;
    float2 gradient=0.;
    float3 jac=float3(1.,1.,0.);    // xx, zz, xz
    float resolve=2.4*z*aspect/(fl*f.mesh.x);
    for(uint i=0;i<TL_WAVES;i++) {
        float4 wave=f.waves[i];
        float k=length(wave.xy);
        float a=wave.z*(1.-smoothstep(.9,3.65,resolve*k));
        float s,c;
        s=sincos(dot(wave.xy,plane)+wave.w,c);
        float2 dir=wave.xy/k;
        float steep=.84;
        h+=a*s;
        displacement+=steep*a*c*dir;
        gradient+=a*c*wave.xy;
        float crush=steep*k*a*s;
        jac-=crush*float3(dir*dir,dir.x*dir.y);
        converge+=crush;
        spray+=crush-.56*steep*k*a*c;
    }
    float det=jac.x*jac.y-jac.z*jac.z;
    float2 slope=(jac.yx*gradient-jac.z*gradient.yx)/max(.24,det);
    // Taper displacement only in the invisible guard band. Even the steepest
    // allowed swell cannot uncover a pixel at an edge of the drawable.
    float border=1.-smoothstep(.91,1.,max(grid.y,abs(2.*grid.x-1.)));
    float2 p=plane+displacement*border;
    h*=border;
    float area=0.;
    if(f.mesh.z>.5) {
        float2 uv=float2(.5+p.x*fl/(p.y*aspect),coast+(TL_EYE-h)*fl/p.y);
        for(uint j=0;j<uint(f.mesh.z);j++) {
            float4 drop=f.ripples[j];
            float age=drop.z;
            float perspective=saturate((drop.y-coast)*2.15);
            float squash=.30+.34*perspective;
            float2 delta=(uv-drop.xy)*float2(aspect,1./squash);
            float radius=length(delta);
            float speed=.096+.095*perspective;
            float distance=radius-speed*age;
            float width=.030+.026*age;
            if (abs(distance)<width*2.0) {
                float angle=distance*209.-age*7.;
                float fade=drop.w*smoothstep(.0,.085,age)*(1.-smoothstep(.21,1.85,age));
                float strength=fade*bell(distance/width*1.85)*smoothstep(.0,.015,radius);
                h+=.014*strength*sin(angle);
                area+=1.;
            }
        }
    }
    float3 world=float3(p.x,h,p.y);
    float4 clip=float4(2.*fl*p.x/aspect,(1.-2.*coast)*p.y-2.*(TL_EYE-h)*fl,.12,p.y);
    return {clip,world,float4(slope,converge,spray),plane,area};
}

fragment float4 waterFragment(WaterOut in [[stage_in]],constant TLFrame &f [[buffer(0)]],
                      texture2d<float> day [[texture(0)]],texture2d<float> dusk [[texture(1)]],
                      texture2d<float> moon [[texture(2)]],texture2d<half> wind [[texture(3)]],
                      texture2d<half> foam [[texture(4)]]) {
    const float2 uv=in.pos.xy/f.view.xy;
    const float t=f.view.w, aspect=f.view.z, coast=f.camera.x,fl=f.camera.w;
    const float light=f.light.x, sunset=f.light.y,night=f.light.z,energy=f.light.w;
    const float3 world=in.world;
    float depth=uv.y-coast;
    float far=1.-smoothstep(.0,.115,depth);
    float2 wp=in.undisturbed;
    float2 a=wp*.1;
    float4 shortSea=float4(wind.sample(seaSampler,a));
    float2 b=float2(.867*wp.x-.498*wp.y,.498*wp.x+.867*wp.y)*.205;
    float normalizedTime=t/3600.;
    float4 capillary=float4(wind.sample(seaSampler,b+float2(25,194)*normalizedTime));
    float2 slope=in.slope.xy;
    float2 wavelet=shortSea.xy+.45*float2(.867*capillary.x+.498*capillary.y,-.498*capillary.x+.867*capillary.y);
    float4 catspaw=float4(wind.sample(seaSampler,wp*.51+float2(126,785)*normalizedTime));
    slope+=(wavelet+catspaw.xy*.197)*(.45+.64*energy);
    float2 wake=0.;
    if(in.rippleArea>.001) {
        for(uint j=0;j<uint(f.mesh.z);++j) {
            float4 drop=f.ripples[j];
            float age=drop.z;
            float perspective=saturate((drop.y-coast)*2.15);
            float squash=.30+.34*perspective;
            float2 q=(uv-drop.xy)*float2(aspect,1./squash);
            float radius=length(q);
            float distance=radius-age*(.096+.095*perspective)+shortSea.w*.44+capillary.w*.15;
            float width=.030+.026*age;
            if(abs(distance)>width*1.8)continue;
            float angle=distance*209.-age*7.;
            float fade=drop.w*smoothstep(.0,.085,age)*(1.-smoothstep(.19,1.70,age));
            float amount=fade*bell(distance/width*1.82)*smoothstep(.0,.017,radius);
            float2 axis=q/max(.0001,radius);
            slope+=float2(axis.x,-axis.y)*cos(angle)*amount*.14;
            wake+=float2(1.,.5+.5*sin(angle))*amount;
        }
    }
    float3 N=normalize(float3(-slope.x,1.,-slope.y));
    float3 V=normalize(float3(0.,TL_EYE,0.)-world);
    float3 R=reflect(-V,N);
    float nv=saturate(dot(N,V));
    float fresnel=.025+.975*pow(1.-nv,4.5);
    float2 sky=skyUV(uv,f);
    float2 reflected=float2(.5+fl/aspect*R.x/max(.22,R.z), coast-fl*max(.0,R.y)/max(.35,R.z));
    float2 hit=skyUV(reflected,f);
    hit.y=min(TL_SKY_LINE-.002,hit.y);
    float3 horizon=paintedSky(float2(sky.x,TL_SKY_LINE+.009),1.2,f,day,dusk,moon);
    // A pixel can cover a good part of the headland at a grazing angle.
    // Integrating that footprint keeps distant reflected ridges from flashing.
    float2 footprint=fwidth(hit)*float2(2079,756);
    float levelSky=clamp(log2(1.+.71*max(footprint.x,footprint.y)),3.55+1.35*far,7.25);
    float3 env=paintedSky(hit,levelSky,f,day,dusk,moon);
    float below=1.-smoothstep(-.079,.143,R.y);
    float crest=in.slope.z+shortSea.z*.42;
    float lit=saturate(.30+world.y*.48+crest*.72-.43*slope.x+.22*slope.y);
    // Backlit crests scatter a changing mix of cyan and sky light.
    float3 deep=float3(.009,.146,.251)*light+float3(.010,.059,.143)*sunset+float3(.004,.017,.055)*night;
    float3 shallow=float3(.005,.65,.668)*light+float3(.021,.348,.406)*sunset+float3(.005,.126,.227)*night;
    float scatter=lit*lit*(.52+.48*smoothstep(.005,.19,depth));
    float3 body=mix(deep,shallow,.12+scatter);
    body+=shallow*pow(saturate(crest*1.92),2.)*.26;
    float3 reflection=mix(env,body*.95+env*.12,below);
    reflection=mix(reflection,horizon,.20*far);
    float3 color=mix(body,reflection,saturate(.085+fresnel*.86+.055*far));
    color+=body*.12;
    // Broad, broken light path and sharp individual glints.
    float2 disc=tlDisc(f.light).xy;
    float2 sun=float2(disc.x-.5,(TL_SKY_LINE-disc.y)/TL_SKY_ASPECT);
    float3 L=normalize(float3((sun.x+.5-f.camera.z)*aspect/(fl*f.camera.y),
                               sun.y*aspect/(fl*f.camera.y),1.));
    float3 H=normalize(V+L);
    float2 error=H.xz-N.xz;
    float rough=.036+.055*far+.008*energy;
    float2 delta=error*float2(1.,.85);
    float angular=dot(delta,delta);
    float glint=exp2(-angular/sq(rough));
    float gleam=exp2(-angular/.049);
    float along=sky.x-disc.x;
    float path=bell(along/(.044+.21*depth));
    float central=bell(along/(.012+.116*depth));
    float pathWidth=bell(along/(.138+.84*depth));
    float3 hot=float3(1.,.985,.883)*light+float3(1.,.81,.4)*sunset+float3(.56,.86,1)*night;
    float3 mood=float3(.54,.91,1)*light+float3(1.,.35,.088)*sunset+float3(.14,.48,1)*night;
    float spec=(glint*2.55+max(.0,glint-.53)*3.)*(.66+fresnel*.67)*(.82+.18*path);
    color+=hot*spec*(1.-.57*night);
    color+=mood*gleam*(.09+fresnel*.54)*(.13+.87*pathWidth)*(.34+.66*sunset);
    color+=mood*path*(.030+.32*far+.28*gleam)*(.17+.83*sunset);
    color+=hot*central*path*(.021+.16*far)*(.72+.28*sunset);
    color+=mood*pathWidth*.038*(sunset+.4*night);
    color+=float3(1,.54,.14)*lantern(f)*bell((sky.x-TL_BEACON_X)/(.014+depth*.116))*
          (.56*far+.25)*saturate(.55+.67*slope.x+shortSea.z*3.3);
    // Filaments of spindrift along converging waves. Foam drifts with the wind.
    float2 flow=wp*float2(.166,.29)+float2(-.014,0.);
    float4 lace=float4(foam.sample(seaSampler,flow+float2(0.,normalizedTime*333.)+shortSea.w*.52));
    float4 froth=float4(foam.sample(seaSampler,flow*2.42+float2(.07,normalizedTime*975.)+capillary.w*.35));
    float4 suds=float4(foam.sample(seaSampler,flow*5.13+float2(54.,2191.)*normalizedTime+catspaw.w*.52));
    float breakup=(lace.x-.50)*.64+(froth.x-.5)*.61+(suds.x-.5)*.58+(lace.y-.23)*.12+(lace.z-.32)*.074;
    float compress=.73*in.slope.z+.27*in.slope.w+shortSea.z*.64+capillary.z*.23+catspaw.z*.10;
    float foamMask=compress+breakup-.625+.105*energy;
    float lather=.4*lace.y+.22*lace.z+.24*froth.y+.14*suds.y;
    float coverage=smoothstep(-.11,.16,foamMask)*(.45+.55*suds.x);
    coverage+=smoothstep(-.34,.02,foamMask)*lather*1.16;
    coverage*=smoothstep(.009,.053,depth);
    float3 foamColor=float3(.83,.99,1.)*light+float3(.56,.73,.87)*sunset+float3(.135,.38,.56)*night;
    foamColor=mix(foamColor,hot,saturate(sunset*(.91*path+.17*lit)));
    foamColor+=float3(.81,.86,1.)*(suds.x+froth.x-1.)*(.49-.23*night);
    color=mix(color,foamColor,saturate(coverage));
    if (night>0. && f.mesh.w>0.) {
        float bio=smoothstep(.23,.77,compress+breakup*.76)*(.19+.54*lace.y+.39*froth.z);
        color+=float3(.005,.65,.78)*bio*night*smoothstep(.01,.21,depth);
    }
    if (wake.x>.001) {
        float3 wakeColor=mix(float3(.65,.91,1),float3(.08,.95,1),night);
        float rim=smoothstep(.16,.88,wake.y);
        float specks=smoothstep(.48,.78,froth.x+lace.y*.12+suds.z*.12);
        color+=wakeColor*(.067*wake.x+rim*(.27+night*.52))*(.34+.86*specks);
    }
    // Match the far field to the painted waterline rather than to the sky.
    float3 flat=paintedSky(sky,0.,f,day,dusk,moon);
    color=mix(flat,color,smoothstep(.002,.027,depth));
    color=mix(color,horizon,.104*far*(1.-path));
    color*=1.-.115*dot(uv-.5,uv-.5);
    color+=grain(in.pos.xy)*.009;
    return float4(color,1.);
}

struct ColorOut {float4 position [[position]];float4 tint;};
vertex ColorOut plumageVertex(const device TLFeather *verts [[buffer(1)]],uint id [[vertex_id]]){
    TLFeather v=verts[id];
    float2 screen=v.point.xy*float2(2,-2)+float2(-1,1);
    return {float4(screen,0,1),v.tint*v.point.z};
}
fragment half4 plumageFragment(ColorOut p [[stage_in]]){return half4(p.tint);}

struct GlowOut {float4 position [[position]];float2 uv;float4 color;float kind;};
vertex GlowOut glowVertex(uint id [[vertex_id]],uint i [[instance_id]],constant TLFrame &f [[buffer(0)]],
                          const device TLPoint *points [[buffer(1)]]){
    TLPoint pt=points[i];
    float2 uv=float2(id&1,id>>1)*2.-1.;
    float2 screen=pt.xySize.xy*float2(2,-2)+float2(-1,1);
    screen+=uv*pt.xySize.z/f.view.xy;
    return {float4(screen,0,1),uv,pt.color,pt.xySize.w};
}
fragment half4 glowFragment(GlowOut p [[stage_in]]){
    float d=dot(p.uv,p.uv);
    float glow=exp2(-d*6.)*.21+exp2(-d*46.);
    if(p.kind>.5) glow+=exp2(-d*6.)*(bell(35.*p.uv.x)+bell(35.*p.uv.y))*.55;
    return half4(half3(p.color.rgb*(glow*p.color.a)),0.);
}
