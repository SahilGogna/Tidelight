#import "Renderer.h"
#include "Demonstration.h"
#include <cstdio>
#include <cstdlib>
#include <string>
using namespace tidelight;

int main(int argc,const char **argv) {
  @autoreleasepool {
    if(argc<5){
        fprintf(stderr,"Usage: frame OUTPUT.png|OUTPUT.jpg|movie|bench|verify W H SCENE [SECONDS [FRAMES [WAVES [POINTER]]]]\n");
        return 2;
    }
    int w=atoi(argv[2]), h=atoi(argv[3]), scene=atoi(argv[4]);
    double start=argc>5?atof(argv[5]):0.;
    int frames=argc>6?std::max(1,atoi(argv[6])):1;
    if(w<128||w>12000||h<128||h>12000||scene<0||scene>3)return 2;
    NSString *path=[NSString stringWithUTF8String:argv[1]];
    const bool movie=[path isEqualToString:@"movie"],bench=[path isEqualToString:@"bench"],verify=[path isEqualToString:@"verify"];
    NSError *error=nil;
    NSURL *bin=[NSURL fileURLWithPath:NSProcessInfo.processInfo.arguments.firstObject];
    NSURL *assets=[bin.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"Resources"];
    TLRenderer *renderer=[[TLRenderer alloc] initWithResources:assets error:&error];
    if(!renderer){fprintf(stderr,"%s\n",error.localizedDescription.UTF8String);return 1;}
    id<MTLTexture> target=[renderer surfaceWidth:w height:h];
    if(!target)return 1;
    Settings opt;
    if(argc>7)opt.waves=clamp(atof(argv[7]));
    int pointer=argc>8?atoi(argv[8]):0;
    Interaction interact;
    Wildlife wildlife;
    TLFrame frame;
    auto sourcePosition=[&](int preset){
        Interaction still; TLFrame ref; Settings light; light.sky=colorFor(preset);
        still.assemble(ref,w,h,0,light,{-1,-1});
        return skyDisc(ref).center;
    };
    V2 sun=sourcePosition(1),moon=sourcePosition(2);
    double elapsed=0,maximum=0;
    int measured=0;
    NSData *previous=nil;
    double maxChange=0, minChange=1e6;
    for(int i=0;i<frames;i++) @autoreleasepool {
        double t=start+i/30.;
        double secs=i/30.;
        opt.sky=scene<3? colorFor(scene) : Demo::lighting(t);
        V2 cursor={-1.f,-1.f};
        if(pointer==1) {
            interact.disturb({.45f,.77f},t-.64,1.2f);
            interact.disturb({.57f,.85f},t-.24,1.f);
        }
        if(pointer==2&&secs>2.0&&secs<5.3) {
            float progress=(secs-2.0)/3.3;
            cursor={.14f+.72f*progress,.752f-.052f*cosf(progress*7.2f)};
        }
        if(pointer==3) cursor={.28f,.31f};
        Demo::Stroke stroke={{-1,-1},0};
        if(pointer==4){stroke=Demo::path(t,sun,moon);cursor=stroke.position;}
        interact.assemble(frame,w,h,t,opt,cursor);
        wildlife.update(frame,t,opt);
        if(pointer==4){
            Demo::clickCue(wildlife.plumage,frame,stroke,t);
            Demo::arrow(wildlife.plumage,stroke,w,h);
        }
        id<MTLCommandBuffer> cb=[renderer renderOnce:target frame:frame wildlife:wildlife];
        if(cb.error){fprintf(stderr,"%s\n",cb.error.localizedDescription.UTF8String);return 1;}
        double ms=1000.*(cb.GPUEndTime-cb.GPUStartTime);
        if(frames<5||i>=3){elapsed+=ms;measured++;maximum=std::max(maximum,ms);}
        if(verify) {
            NSData *data=TLPixels(target);
            auto p=static_cast<const uint8_t*>(data.bytes);
            auto prior=static_cast<const uint8_t*>(previous.bytes);
            size_t ops=data.length,change=0;
            for(size_t j=0;j<ops;j+=4){
                if(p[j+3]<253){fprintf(stderr,"Uncovered pixel at frame %d (%zu,%zu)\n",i,j/4%w,j/4/w);return 1;}
                if(prior)change+=std::abs(int(p[j+1])-int(prior[j+1]));
            }
            if(previous){
                double delta=4.*change/data.length;
                maxChange=std::max(maxChange,delta);
                minChange=std::min(minChange,delta);
                if(delta<.003||delta>12.){fprintf(stderr,"Unexpected temporal change %.4f at %.3fs\n",delta,t);return 1;}
            }
            previous=data;
        } else if(movie){
            NSData *data=TLPixels(target);
            if(fwrite(data.bytes,1,data.length,stdout)<data.length)return 1;
        } else if(!bench && i==frames-1) {
            if(!TLWriteImage(target,[NSURL fileURLWithPath:path])) return 1;
        }
    }
    if(verify)fprintf(stderr,"Full coverage, frame changes %.4f to %.4f levels\n",minChange,maxChange);
    fprintf(stderr,"%s | %d x %d | %d frames | %.2f ms mean GPU | %.2f ms slowest\n",
               renderer.device.name.UTF8String,w,h,frames,elapsed/std::max(measured,1),maximum);
    return 0;
  }
}
