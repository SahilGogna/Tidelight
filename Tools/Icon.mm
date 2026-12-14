// A separate vector design for the Finder icon. All sizes use the same paths.
#import <AppKit/AppKit.h>
#include <cmath>
#include <initializer_list>
static NSColor *rgba(uint32_t rgb,CGFloat a=1.) {
    return [NSColor colorWithSRGBRed:((rgb>>16)&255)/255. green:((rgb>>8)&255)/255. blue:(rgb&255)/255. alpha:a];
}
static NSPoint p(double x,double y){return NSMakePoint(x,1024-y);}
static void curve(NSBezierPath *b, double x1,double y1,double x2,double y2,double x,double y) {
    [b curveToPoint:p(x,y) controlPoint1:p(x1,y1) controlPoint2:p(x2,y2)];
}
static void fill(NSBezierPath *shape, NSArray *colors,double angle){
    NSGradient *gradient=[[NSGradient alloc]initWithColors:colors];
    [gradient drawInBezierPath:shape angle:angle];
}
static void icon() {
    NSBezierPath *box=[NSBezierPath bezierPath];
    [box moveToPoint:p(398,104)]; [box lineToPoint:p(626,104)];
    curve(box,766,104,823,120,866,164); curve(box,907,207,920,259,920,398);
    [box lineToPoint:p(920,626)];
    curve(box,920,765,904,823,861,866); curve(box,818,907,765,920,626,920);
    [box lineToPoint:p(398,920)];
    curve(box,258,920,201,904,158,860); curve(box,117,817,104,765,104,626);
    [box lineToPoint:p(104,398)];
    curve(box,104,259,120,201,163,158);curve(box,206,117,259,104,398,104);
    [box closePath];
    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow=[NSShadow new];shadow.shadowOffset=NSMakeSize(0,-16);shadow.shadowBlurRadius=22;
    shadow.shadowColor=rgba(0x091634,.32);[shadow set];
    [rgba(0x193966) setFill];[box fill];
    [NSGraphicsContext restoreGraphicsState];
    [box addClip];
    fill(box,@[rgba(0x112d70),rgba(0x184888),rgba(0x6ca8e3),rgba(0xe1c2c5),rgba(0xffac6b),rgba(0xffbd78)],-90);
    NSPoint sun=p(617,470);
    NSGradient *halo=[[NSGradient alloc] initWithColors:@[rgba(0xfffb94,.98),rgba(0xffaf54,.5),rgba(0xff9561,0)]];
    [halo drawFromCenter:sun radius:10 toCenter:sun radius:350 options:0];
    NSBezierPath *orb=[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(sun.x-112,sun.y-112,224,224)];
    fill(orb,@[rgba(0xffface),rgba(0xffed99)],-90);
    NSBezierPath *distant=[NSBezierPath bezierPath];
    [distant moveToPoint:p(15,435)];
    curve(distant,172,464,267,548,431,559);
    curve(distant,629,575,788,433,1055,532);
    [distant lineToPoint:p(1015,1040)];[distant lineToPoint:p(15,1040)];[distant closePath];
    fill(distant,@[rgba(0x97edff),rgba(0x409ccc),rgba(0x22428e)],-85);
    NSBezierPath *wave=[NSBezierPath bezierPath];
    [wave moveToPoint:p(12,645)];
    curve(wave,233,426,357,455,580,579);
    curve(wave,722,657,831,639,1002,561);
    [wave lineToPoint:p(1030,1100)];[wave lineToPoint:p(0,1100)];[wave closePath];
    fill(wave,@[rgba(0x8dfaff),rgba(0x068ccd),rgba(0x012977)],-70);
    [rgba(0xdcffff,.8)setStroke];wave.lineWidth=6;[wave stroke];
    NSBezierPath *foam=[NSBezierPath bezierPath];
    [foam moveToPoint:p(237,529)];curve(foam,486,440,545,744,913,608);
    curve(foam,648,734,425,497,237,529);[rgba(0xe7ffff,.91)setFill];[foam fill];
    NSBezierPath *front=[NSBezierPath bezierPath];
    [front moveToPoint:p(11,747)];curve(front,318,402,578,986,1028,593);
    [front lineToPoint:p(1035,1024)];[front lineToPoint:p(0,1024)];[front closePath];
    fill(front,@[rgba(0x1279c0),rgba(0x00509b),rgba(0x06265e)],-38);
    NSBezierPath *shine=[NSBezierPath bezierPath];
    [shine moveToPoint:p(35,741)];curve(shine,351,374,612,937,1012,601);
    curve(shine,636,982,339,432,35,741);[rgba(0x5ddff8,.9)setFill];[shine fill];
    NSBezierPath *bird=[NSBezierPath bezierPath];
    [bird moveToPoint:p(199,283)];
    curve(bird,263,271,335,288,381,328);
    curve(bird,413,278,508,234,599,247);
    curve(bird,497,263,448,317,393,393);
    curve(bird,380,403,368,392,355,377);
    curve(bird,309,320,264,298,199,283);
    [rgba(0xfffdf0)setFill];[bird fill];
    [rgba(0xffffff,.32)setStroke];box.lineWidth=7;[box stroke];
}
int main(int argc,const char **argv) {
    @autoreleasepool {
        if(argc!=2)return 1;
        NSString *path=[NSString stringWithUTF8String:argv[1]];
        for(int size:{16,32,128,256,512})for(int scale:{1,2}) {
            int n=scale*size;
            NSBitmapImageRep *img=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nullptr pixelsWide:n pixelsHigh:n bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
            NSGraphicsContext *ctx=[NSGraphicsContext graphicsContextWithBitmapImageRep:img];
            [NSGraphicsContext saveGraphicsState];
            NSGraphicsContext.currentContext=ctx;
            NSAffineTransform *tx=[NSAffineTransform transform];[tx scaleBy:n/1024.];[tx concat];
            icon();
            [NSGraphicsContext restoreGraphicsState];
            NSString *name=[NSString stringWithFormat:@"icon_%dx%d%@.png",size,size,scale>1?@"@2x":@""];
            if(![[img representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
                    writeToFile:[path stringByAppendingPathComponent:name] atomically:YES]) return 1;
        }
    }return 0;
}
