#import <QuartzCore/QuartzCore.h>
#import "Display.h"

@interface TLDesktopWindow : NSWindow
@end
@implementation TLDesktopWindow
- (BOOL)canBecomeKeyWindow { return NO; }
- (BOOL)canBecomeMainWindow { return NO; }
- (BOOL)acceptsFirstResponder { return NO; }
@end

// A small nonactivating surface sits on the visible disc. Ordinary windows,
// including Finder windows, remain above it. The full desktop stays click-through.
@interface TLDiscPanel : NSPanel
@end
@implementation TLDiscPanel
- (BOOL)canBecomeKeyWindow {return NO;}
- (BOOL)canBecomeMainWindow {return NO;}
@end

@interface TLDiscButton : NSControl
@end
@implementation TLDiscButton {
    NSTrackingArea *_tracking;
    BOOL _hovered,_armed;
    NSPoint _start;
}
- (instancetype)initWithFrame:(NSRect)frame {
    self=[super initWithFrame:frame]; if(!self)return nil;
    [self setAccessibilityElement:YES];
    [self setAccessibilityRole:NSAccessibilityButtonRole];
    return self;
}
- (BOOL)acceptsFirstMouse:(NSEvent *)event {return YES;}
- (BOOL)mouseDownCanMoveWindow {return NO;}
- (BOOL)acceptsFirstResponder {return NO;}
- (BOOL)containsPoint:(NSPoint)p {
    return hypot(p.x-NSMidX(self.bounds),p.y-NSMidY(self.bounds))<=NSWidth(self.bounds)*.5;
}
- (NSView *)hitTest:(NSPoint)p {
    return [self containsPoint:[self convertPoint:p fromView:self.superview]]?[super hitTest:p]:nil;
}
- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if(_tracking)[self removeTrackingArea:_tracking];
    _tracking=[[NSTrackingArea alloc] initWithRect:NSZeroRect
        options:NSTrackingActiveAlways|NSTrackingInVisibleRect|NSTrackingMouseEnteredAndExited|NSTrackingMouseMoved|NSTrackingCursorUpdate
        owner:self userInfo:nil];
    [self addTrackingArea:_tracking];
}
- (void)setHover:(BOOL)value {
    if(value!=_hovered){_hovered=value;self.needsDisplay=YES;}
}
- (BOOL)inside:(NSEvent *)e {
    return [self containsPoint:[self convertPoint:e.locationInWindow fromView:nil]];
}
- (void)mouseEntered:(NSEvent *)e { [self setHover:[self inside:e]]; }
- (void)mouseExited:(NSEvent *)e { [self setHover:NO]; }
- (void)mouseMoved:(NSEvent *)e { [self setHover:[self inside:e]]; }
- (void)cursorUpdate:(NSEvent *)e { if([self inside:e])[NSCursor.pointingHandCursor set]; }
- (void)mouseDown:(NSEvent *)e {
    _armed=[self inside:e] && e.clickCount==1 && !(e.modifierFlags&NSEventModifierFlagControl);
    _start=[self.window convertPointToScreen:e.locationInWindow];
    self.needsDisplay=YES;
}
- (void)mouseDragged:(NSEvent *)e {
    NSPoint p=[self.window convertPointToScreen:e.locationInWindow];
    if(hypot(p.x-_start.x,p.y-_start.y)>6){_armed=NO;self.needsDisplay=YES;}
}
- (void)mouseUp:(NSEvent *)e {
    [self mouseDragged:e];
    BOOL clicked=_armed && [self inside:e];
    _armed=NO;
    self.needsDisplay=YES;
    if(clicked)[self sendAction:self.action to:self.target];
}
- (BOOL)accessibilityPerformPress {
    return [self sendAction:self.action to:self.target];
}
- (void)drawRect:(NSRect)rect {
    // Non-zero coverage lets WindowServer route clicks on the disc. Transparent
    // corners leave the surrounding desktop alone. No system-wide event taps.
    [NSColor.clearColor setFill]; NSRectFillUsingOperation(self.bounds,NSCompositingOperationCopy);
    NSBezierPath *circle=[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(self.bounds,.5,.5)];
    [[NSColor colorWithWhite:1 alpha:_armed?.19:_hovered?.09:.018] setFill]; [circle fill];
    if(_hovered||_armed){
        [[NSColor colorWithWhite:1 alpha:_armed?.88:.64]setStroke];
        circle.lineWidth=_armed?2.:1.;
        [circle stroke];
    }
}
@end

@implementation TLDisplay {
    TLDiscPanel *_discPanel;
}
+ (instancetype)desktopForScreen:(NSScreen *)screen gpu:(id<MTLDevice>)gpu {
    TLDisplay *surface=[TLDisplay new];
    NSWindow *win=[[TLDesktopWindow alloc] initWithContentRect:screen.frame styleMask:NSWindowStyleMaskBorderless
                                                   backing:NSBackingStoreBuffered defer:NO];
    win.title=@"Tidelight Desktop";
    win.releasedWhenClosed=NO;
    win.opaque=YES;
    win.hasShadow=NO;
    win.ignoresMouseEvents=YES;
    win.hidesOnDeactivate=NO;
    win.movable=NO;
    win.excludedFromWindowsMenu=YES;
    win.animationBehavior=NSWindowAnimationBehaviorNone;
    win.restorable=NO;
    win.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorStationary|
                           NSWindowCollectionBehaviorIgnoresCycle|NSWindowCollectionBehaviorFullScreenNone;
    win.level=CGWindowLevelForKey(kCGDesktopWindowLevelKey)+1;
    [win setFrame:screen.frame display:NO];
    [surface configure:win gpu:gpu];
    return surface;
}
+ (instancetype)previewForDevice:(id<MTLDevice>)gpu {
    TLDisplay *surface=[TLDisplay new];
    surface->_preview=YES;
    NSScreen *screen=NSScreen.mainScreen;
    CGFloat w=std::min<CGFloat>(1088, std::min<CGFloat>(screen.visibleFrame.size.width*.79,screen.visibleFrame.size.height*1.30));
    NSWindow *win=[[NSWindow alloc]initWithContentRect:NSMakeRect(0,0,w,round(w*9/16))
                    styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskFullSizeContentView|
                        NSWindowStyleMaskResizable|NSWindowStyleMaskMiniaturizable
                    backing:NSBackingStoreBuffered defer:NO];
    win.title=@"Tidelight Preview";
    win.titlebarAppearsTransparent=YES;
    win.titleVisibility=NSWindowTitleHidden;
    win.releasedWhenClosed=NO;
    win.movableByWindowBackground=YES;
    win.contentMinSize=NSMakeSize(480,270);
    win.restorable=NO;
    win.collectionBehavior=NSWindowCollectionBehaviorFullScreenPrimary;
    [win center];
    [surface configure:win gpu:gpu];
    return surface;
}
- (void)configure:(NSWindow *)window gpu:(id<MTLDevice>)device{
    _window=window;
    window.backgroundColor=[NSColor colorWithSRGBRed:.02 green:.069 blue:.153 alpha:1];
    _metal=[CAMetalLayer layer];
    _metal.device=device;
    _metal.pixelFormat=MTLPixelFormatBGRA8Unorm;
    _metal.framebufferOnly=YES;
    _metal.displaySyncEnabled=YES;
    _metal.presentsWithTransaction=NO;
    _metal.maximumDrawableCount=3;
    _metal.opaque=YES;
    _metal.magnificationFilter=kCAFilterLinear;
    _metal.minificationFilter=kCAFilterTrilinear;
    CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    _metal.colorspace=cs;
    CGColorSpaceRelease(cs);
    NSView *view=[[NSView alloc]initWithFrame:window.contentView.bounds];
    view.layer=_metal;
    view.wantsLayer=YES;
    view.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
    window.contentView=view;
    NSRect rect=NSMakeRect(0,0,36,36);
    _skyButton=[[TLDiscButton alloc]initWithFrame:rect];
    _skyButton.target=self;_skyButton.action=@selector(discPressed:);
    _skyButton.tag=-1;
    if(_preview) {
        _skyButton.hidden=YES;
        [view addSubview:_skyButton];
    } else {
        _discPanel=[[TLDiscPanel alloc] initWithContentRect:rect
            styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel
            backing:NSBackingStoreBuffered defer:NO];
        _discPanel.title=@"Tidelight sky";
        _discPanel.releasedWhenClosed=NO;
        _discPanel.opaque=NO;_discPanel.hasShadow=NO;
        _discPanel.backgroundColor=NSColor.clearColor;
        _discPanel.hidesOnDeactivate=NO;
        _discPanel.movable=NO;_discPanel.restorable=NO;
        _discPanel.excludedFromWindowsMenu=YES;
        _discPanel.animationBehavior=NSWindowAnimationBehaviorNone;
        _discPanel.collectionBehavior=window.collectionBehavior;
        _discPanel.level=CGWindowLevelForKey(kCGDesktopIconWindowLevelKey)+1;
        _discPanel.contentView=_skyButton;
    }
}
- (void)discPressed:(NSControl*)sender {
    if(sender.tag>=0 && _onDiscClick)_onDiscClick(sender.tag);
}
- (void)positionDisc:(const TLFrame &)f {
    NSRect bounds=_window.contentView.bounds;
    const int scene=tidelight::visibleScene(f.light.xyz);
    const auto disc=tidelight::skyDisc(f);
    CGFloat d=round(std::max<CGFloat>(32.,2.*disc.radius*NSWidth(bounds)+7.));
    NSRect rect=NSMakeRect(round(disc.center.x*NSWidth(bounds)-d*.5),
        round((1.-disc.center.y)*NSHeight(bounds)-d*.5),d,d);
    if(!NSContainsRect(bounds,rect)){
        [_discPanel orderOut:nil]; _skyButton.hidden=YES;return;
    }
    if(_skyButton.tag!=scene) {
        [(TLDiscButton *)_skyButton setHover:NO];
        _skyButton.tag=scene;
        [_skyButton setAccessibilityLabel:scene==2?@"Moon. Switch to sunlight":@"Sun. Switch to moonrise"];
    }
    _skyButton.hidden=NO;
    if(_preview) {
        if(!NSEqualRects(rect,_skyButton.frame))_skyButton.frame=rect;
    } else {
        NSRect global=[_window convertRectToScreen:rect];
        if(!NSEqualRects(global,_discPanel.frame))[_discPanel setFrame:global display:YES];
        if(!_discPanel.isVisible)[_discPanel orderFrontRegardless];
    }
}
- (void)close {
    [_discPanel close];[_window close];
}
- (void)resize:(TLQuality)quality{
    NSSize points=_window.contentView.bounds.size;
    CGFloat scale=_window.backingScaleFactor;
    if(points.width<2 || points.height<2)return;
    CGFloat maxSide=std::max(points.width,points.height);
    if (quality==TLQualityEightK && !_preview) scale=std::max(scale,7680./maxSide);
    if (quality==TLQualitySaver) scale=std::min(scale,1920./maxSide);
    scale=std::min(scale,8192./maxSide);
    CGSize pixels=CGSizeMake(std::round(points.width*scale),std::round(points.height*scale));
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _metal.contentsScale=_window.backingScaleFactor;
    _metal.drawableSize=pixels;
    [CATransaction commit];
}
- (tidelight::V2)cursorAt:(NSPoint)p {
    NSRect rect=[_window convertRectToScreen:_window.contentView.bounds];
    if(!NSPointInRect(p,rect)||rect.size.width<1||rect.size.height<1)return {-1,-1};
    return {float((p.x-NSMinX(rect))/rect.size.width),float((NSMaxY(rect)-p.y)/rect.size.height)};
}
@end
