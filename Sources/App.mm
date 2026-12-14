#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Controls.h"
#include <atomic>
using namespace tidelight;

static V3 clockLighting(NSDate *date) {
    NSDateComponents *now=[NSCalendar.currentCalendar components:(NSCalendarUnitHour|NSCalendarUnitMinute|NSCalendarUnitSecond)
                                                        fromDate:date];
    return lightAtHour(now.hour+now.minute/60.+now.second/3600.);
}

// A click is a temporary override when following the clock. The next start
// of dawn, full day, evening or night hands control back to the local schedule.
static NSDate *nextLightChange(NSDate *date) {
    NSCalendar *calendar=NSCalendar.currentCalendar;
    NSDate *first=nil;
    for(int m:{285,480,960,1215}){
        NSDate *candidate=[calendar nextDateAfterDate:date matchingHour:m/60 minute:m%60 second:0 options:NSCalendarMatchNextTime];
        if(candidate && (!first || [candidate compare:first]==NSOrderedAscending))first=candidate;
    }
    return first;
}
static void errorMessage(NSString *title, NSString *reason) {
    [NSApp activateIgnoringOtherApps:YES];
    NSAlert *alert=[NSAlert new];
    alert.messageText=title;
    alert.informativeText=reason?:@"Please try again.";
    [alert runModal];
}

@interface TLApp : NSObject<NSApplicationDelegate, NSWindowDelegate>
@end
@implementation TLApp {
    TLRenderer *_engine;
    TLControls *_controls;
    NSStatusItem *_item;
    NSPopover *_popover;
    NSMutableArray<TLDisplay *> *_surfaces;
    TLDisplay *_preview;
    NSTimer *_timer;
    dispatch_semaphore_t _framesInFlight;
    BOOL _sleeping, _switchingUser, _resetting, _forceFrame, _closing, _testing;
    double _elapsed,_lastTick,_blendStart,_clockSample;
    double _lastDiscChange;
    NSInteger _sunlitScene;
    V3 _currentLight,_previousLight,_clockColors;
    NSUInteger _frameCount;
    std::atomic_uint _consecutiveFailures;
#ifdef TL_TESTING
    NSUInteger _pausedCount;
    int _testFailed;
#endif
}

- (void)applicationDidFinishLaunching:(NSNotification *)notice {
#ifdef TL_TESTING
    _testing=[NSProcessInfo.processInfo.arguments containsObject:@"--check"];
#endif
    NSError *err=nil;
    _engine=[[TLRenderer alloc] initWithResources:NSBundle.mainBundle.resourceURL error:&err];
    if(!_engine) {
        if(_testing){fprintf(stderr,"%s\n",err.localizedDescription.UTF8String);exit(1);}
        errorMessage(@"Tidelight couldn’t start",err.localizedDescription);
        [NSApp terminate:nil];return;
    }
    _framesInFlight=dispatch_semaphore_create(2);
    _consecutiveFailures=0;
    _surfaces=[NSMutableArray array];
    _controls=[TLControls new];[_controls loadPreferences];
    __weak TLApp *weakSelf=self;
    _controls.onChange=^(TLAction action){[weakSelf handleAction:action];};
    _clockColors=clockLighting(NSDate.date);
    if(_controls.clockMode)_controls.sky=visibleScene(_clockColors);
    _sunlitScene=_controls.sky==0?0:1;
    _lastDiscChange=-10;
    _currentLight=_controls.clockMode?_clockColors:colorFor((int)_controls.sky);
    _previousLight=_currentLight;_blendStart=-10;_clockSample=-5;
    [self makeStatusItem];
    [self observeSystem];
    [self rebuildDesktops];
#ifdef TL_TESTING
    if(_testing)[self beginTests];
#endif
}
- (void)makeStatusItem{
    _item=[NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    NSStatusBarButton *button=_item.button;
    button.image=TLWaveGlyph();
    button.target=self;button.action=@selector(showControls:);
    [button sendActionOn:NSEventMaskLeftMouseUp|NSEventMaskRightMouseUp];
    button.toolTip=@"Tidelight • Click the sun or moon on your desktop to switch skies";
    [button setAccessibilityLabel:@"Tidelight wallpaper controls"];
    _popover=[NSPopover new];_popover.behavior=NSPopoverBehaviorTransient;
    _popover.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    // Match the thumbnails to the actual scene instead of using separate art.
    NSMutableArray *images=[NSMutableArray array];
    for(int i=0;i<3;++i){
        id<MTLTexture> texture=[_engine surfaceWidth:420 height:264];
        if(!texture)continue;
        Settings s;s.sky=colorFor(i);
        Interaction input;TLFrame f;Wildlife life;
        input.assemble(f,420,264,0,s,{-1,-1});life.update(f,0,s);
        id<MTLCommandBuffer> command=[_engine renderOnce:texture frame:f wildlife:life];
        if(command.error)continue;
        CGImageRef cg=TLImage(texture);
        if(!cg)continue;
        NSImage *img=[[NSImage alloc]initWithCGImage:cg size:NSMakeSize(210,132)];
        [images addObject:img];CGImageRelease(cg);
    }
    _controls.art=[images copy];
    _popover.contentViewController=_controls;
    NSMenu *bar=[NSMenu new];NSMenuItem *main=[NSMenuItem new];[bar addItem:main];
    NSMenu *appMenu=[[NSMenu alloc]initWithTitle:@"Tidelight"];
    [appMenu addItemWithTitle:@"Quit Tidelight" action:@selector(terminate:) keyEquivalent:@"q"];
    main.submenu=appMenu;
    NSMenuItem *previewMenu=[NSMenuItem new];[bar addItem:previewMenu];
    NSMenu *windowMenu=[[NSMenu alloc]initWithTitle:@"Window"];
    [windowMenu addItemWithTitle:@"Close Preview" action:@selector(performClose:) keyEquivalent:@"w"];
    previewMenu.submenu=windowMenu;
    NSApp.mainMenu=bar;
}
- (void)showControls:(id)sender {
    if(_popover.isShown){[_popover performClose:nil];return;}
    [_controls refresh];
    NSStatusBarButton *anchor=_item.button;
    if(anchor.window && NSIntersectsRect(anchor.window.frame,anchor.window.screen.frame)){
        [_popover showRelativeToRect:anchor.bounds ofView:anchor preferredEdge:NSRectEdgeMinY];
        [_popover.contentViewController.view.window makeKeyWindow];
    } else {
        // A crowded or hidden menu bar can leave the status item offscreen.
        // Reopening from Finder still provides access through the preview.
        [self showPreview];
        NSView *view=_preview.window.contentView;
        [_popover showRelativeToRect:NSMakeRect(NSMidX(view.bounds),NSMaxY(view.bounds)-12,1,1)
                               ofView:view preferredEdge:NSRectEdgeMinY];
    }
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)visible{
    [self showControls:nil];return YES;
}
- (void)observeSystem{
    NSNotificationCenter *nc=NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(displayChange:) name:NSApplicationDidChangeScreenParametersNotification object:nil];
    [nc addObserver:self selector:@selector(occlusion:) name:NSWindowDidChangeOcclusionStateNotification object:nil];
    [nc addObserver:self selector:@selector(powerChange:) name:NSProcessInfoPowerStateDidChangeNotification object:nil];
    [nc addObserver:self selector:@selector(powerChange:) name:NSProcessInfoThermalStateDidChangeNotification object:nil];
    NSNotificationCenter *workspace=NSWorkspace.sharedWorkspace.notificationCenter;
    [workspace addObserver:self selector:@selector(sleep:) name:NSWorkspaceScreensDidSleepNotification object:nil];
    [workspace addObserver:self selector:@selector(sleep:) name:NSWorkspaceWillSleepNotification object:nil];
    [workspace addObserver:self selector:@selector(wake:) name:NSWorkspaceScreensDidWakeNotification object:nil];
    [workspace addObserver:self selector:@selector(wake:) name:NSWorkspaceDidWakeNotification object:nil];
    [workspace addObserver:self selector:@selector(session:) name:NSWorkspaceSessionDidResignActiveNotification object:nil];
    [workspace addObserver:self selector:@selector(session:) name:NSWorkspaceSessionDidBecomeActiveNotification object:nil];
    [workspace addObserver:self selector:@selector(occlusion:) name:NSWorkspaceActiveSpaceDidChangeNotification object:nil];
    [workspace addObserver:self selector:@selector(motion:) name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
}
- (void)motion:(NSNotification *)n{
    if(NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){_controls.paused=YES;[self resetTimer];}
}
- (void)sleep:(NSNotification *)n{_sleeping=YES;[self resetTimer];}
- (void)wake:(NSNotification *)n{_sleeping=NO;_clockSample=-5;[self resetTimer];}
- (void)session:(NSNotification *)n{
    _switchingUser=[n.name isEqualToString:NSWorkspaceSessionDidResignActiveNotification];[self resetTimer];
}
- (void)powerChange:(NSNotification *)n{
    dispatch_async(dispatch_get_main_queue(),^{[self resetTimer];});
}
- (void)occlusion:(NSNotification *)n {
    if(_resetting||_closing)return;
    if([n.object isKindOfClass:NSWindow.class]){
        BOOL ours=NO;
        for(TLDisplay *s in _surfaces) if(s.window==n.object) {ours=YES;break;}
        if(!ours)return;
    }
    [self resetTimer];
}
- (void)displayChange:(NSNotification *)n {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(rebuildDesktops) object:nil];
    [self performSelector:@selector(rebuildDesktops) withObject:nil afterDelay:.19];
}
- (void)rebuildDesktops {
    if(_closing)return;
    _resetting=YES;
    NSArray *old=[_surfaces copy];
    [_surfaces removeAllObjects];
    for(NSScreen *screen in NSScreen.screens){
        if(_controls.mainOnly && _surfaces.count)break;
        TLDisplay *d=[TLDisplay desktopForScreen:screen gpu:_engine.device];
        [self wireSkyButton:d];
        [_surfaces addObject:d];
        [d.window orderFrontRegardless];
        [d resize:_controls.quality];
    }
    if(_preview){[_surfaces addObject:_preview];[_preview resize:_controls.quality];}
    for(TLDisplay *item in old) if(!item.preview) [item close];
    _resetting=NO;
    [self resetTimer];
}
- (void)showPreview{
    if(!_preview){
        _preview=[TLDisplay previewForDevice:_engine.device];
        [self wireSkyButton:_preview];
        [_surfaces addObject:_preview];_preview.window.delegate=self;
    }
    [NSApp activateIgnoringOtherApps:YES];
    [_preview.window makeKeyAndOrderFront:nil];[_preview resize:_controls.quality];
    [self resetTimer];
}
- (void)wireSkyButton:(TLDisplay *)display {
    __weak TLApp *weakSelf=self;
    display.onDiscClick=^(NSInteger scene){[weakSelf clickDisc:scene];};
}
- (void)clickDisc:(NSInteger)scene {
    const double now=CACurrentMediaTime();
    if(_closing || _resetting || _sleeping || _switchingUser || now-_lastDiscChange<.42)return;
    _lastDiscChange=now;
    if(scene!=2)_sunlitScene=scene;
    const NSInteger desired=(scene==2)?_sunlitScene:2;
    _controls.sky=desired;
    if(_controls.clockMode){
        NSDate *date=NSDate.date;
        _clockColors=clockLighting(date);
        _controls.resumeAt=(visibleScene(_clockColors)==desired)?nil:nextLightChange(date);
    }
    [self handleAction:TLChangeSky];
    [_controls refresh];
}
- (void)windowDidResize:(NSNotification *)n{
    if(n.object==_preview.window){[_preview resize:_controls.quality];_forceFrame=YES;if(_controls.paused)[self render:nil];}
}
- (void)windowDidChangeBackingProperties:(NSNotification *)n{[self windowDidResize:n];}
- (void)windowWillClose:(NSNotification *)n{
    if(n.object==_preview.window){
        _preview.window.delegate=nil;
        [_surfaces removeObject:_preview];_preview=nil;
        [self resetTimer];
    }
}
- (void)resetTimer {
    if(_resetting||_closing)return;
    [_timer invalidate];_timer=nil;_lastTick=0;
    NSProcessInfo *process=NSProcessInfo.processInfo;
    BOOL slow=process.lowPowerModeEnabled||process.thermalState>=NSProcessInfoThermalStateSerious||
              _controls.quality==TLQualitySaver;
    _controls.frameRate=slow?15:30;
    [_controls refresh];
    if(_sleeping||_switchingUser)return;
    BOOL visible=NO;
    for(TLDisplay *d in _surfaces)visible|=!!(d.window.occlusionState&NSWindowOcclusionStateVisible);
    _forceFrame=YES;
    dispatch_async(dispatch_get_main_queue(),^{if(self->_forceFrame)[self render:nil];});
    if(!_controls.paused && visible){
        _timer=[NSTimer timerWithTimeInterval:1./_controls.frameRate target:self selector:@selector(render:) userInfo:nil repeats:YES];
        _timer.tolerance=slow?.005:.001;
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    }
}
- (Settings)options {
    Settings options;
    options.sky=_currentLight;
    options.waves=_controls.waves;
    options.birds=_controls.seabirds;
    options.reactive=_controls.reactive;
    options.atmosphere=_controls.atmosphere;
    return options;
}
- (void)handleAction:(TLAction)a{
    if(a==TLQuit){[NSApp terminate:nil];return;}
    if(a==TLShowPreview){[_popover performClose:nil];[self showPreview];return;}
    if(a==TLSave){[_popover performClose:nil];[self exportStill];return;}
    if(a==TLChangeSky) {
        if(_controls.clockMode&&!_controls.resumeAt)_controls.sky=visibleScene(clockLighting(NSDate.date));
        if(_controls.sky!=2)_sunlitScene=_controls.sky;
        _clockSample=-5;_previousLight=_currentLight;_blendStart=_controls.paused?-10:_elapsed;
    }
    if(!_testing)[_controls store];
    if(a==TLChangeScreens){[self rebuildDesktops];return;}
    if(a==TLChangeQuality)for(TLDisplay *s in _surfaces)[s resize:_controls.quality];
    if(a==TLTogglePlayback||a==TLChangeQuality){[self resetTimer];return;}
    _forceFrame=YES;
    if(!_timer)[self render:nil];
}
- (void)render:(NSTimer *)sender {
    if(_resetting||_sleeping||_switchingUser||_closing||(_controls.paused&&!_forceFrame))return;
    if(dispatch_semaphore_wait(_framesInFlight,DISPATCH_TIME_NOW)){
        if(_forceFrame && !_timer)[self performSelector:@selector(render:) withObject:nil afterDelay:.04];
        return;
    }
    const double now=CACurrentMediaTime();
    if(!_controls.paused && _lastTick!=0) _elapsed+=std::clamp(now-_lastTick,0.,.14);
    _lastTick=now;
    if(_controls.clockMode && now-_clockSample>=1){
        NSDate *date=NSDate.date;
        _clockColors=clockLighting(date);_clockSample=now;
        BOOL expired=_controls.resumeAt && [_controls.resumeAt compare:date]!=NSOrderedDescending;
        if(expired){
            _controls.resumeAt=nil;
            _previousLight=_currentLight;_blendStart=_controls.paused?-10:_elapsed;
        }
        if(!_controls.resumeAt && (expired || _controls.sky!=visibleScene(_clockColors))) {
            _controls.sky=visibleScene(_clockColors);
            if(_controls.sky!=2)_sunlitScene=_controls.sky;
            [_controls refresh];
        }
    }
    const V3 target=(_controls.clockMode&&!_controls.resumeAt)?_clockColors:colorFor((int)_controls.sky);
    const float blend=step(0,1,(_elapsed-_blendStart)/.89);
    _currentLight=_previousLight+(target-_previousLight)*blend;
    // Finish the transition even on a covered display, so its button and
    // image are already in sync when the user reveals the desktop.
    if(_blendStart>=0 && blend>=1){_forceFrame=YES; _blendStart=-10;}
    const Settings options=[self options];
    NSPoint cursor=options.reactive?NSEvent.mouseLocation:NSZeroPoint;
    id<MTLCommandBuffer> commands=nil;
    BOOL behindPreview=_preview && (_preview.window.occlusionState & NSWindowOcclusionStateVisible) &&
                       NSPointInRect(cursor,_preview.window.frame);
    for(TLDisplay *s in _surfaces){
        if(!s.window.isVisible||s.window.isMiniaturized)continue;
        if(!_forceFrame && !(s.window.occlusionState & NSWindowOcclusionStateVisible))continue;
        id<CAMetalDrawable> drawable=[s.metal nextDrawable];
        if(!drawable)continue;
        TLFrame frame;
        V2 pointer=(!s.preview&&behindPreview)?V2{-1,-1}:[s cursorAt:cursor];
        s->input.assemble(frame,(int)drawable.texture.width,(int)drawable.texture.height,_elapsed,options,pointer);
        [s positionDisc:frame];
        s->fauna.update(frame,_elapsed,options);
        if(!commands){
            commands=[_engine.queue commandBuffer];
            [_engine prepareWind:commands frame:frame];
        }
        [_engine encode:commands surface:drawable.texture frame:frame wildlife:s->fauna];
        [commands presentDrawable:drawable];
    }
    _forceFrame=NO;
    if(!commands){dispatch_semaphore_signal(_framesInFlight);return;}
    _frameCount++;
    dispatch_semaphore_t signal=_framesInFlight;
    [commands addCompletedHandler:^(id<MTLCommandBuffer> buffer) {
        dispatch_semaphore_signal(signal);
        if(!buffer.error)self->_consecutiveFailures=0;
        else if(++self->_consecutiveFailures>=3) {
            NSString *reason=buffer.error.localizedDescription;
            dispatch_async(dispatch_get_main_queue(),^{
                if(!self->_closing){
                    self->_closing=YES;
                    if(!self->_testing)errorMessage(@"Tidelight couldn’t draw the desktop",reason);
                    [NSApp terminate:nil];
                }
            });
        }
    }];
    [commands commit];
}
- (void)exportStill {
    if(_controls.saving)return;
    const Settings opt=[self options];
    const double instant=_elapsed;
    [NSApp activateIgnoringOtherApps:YES];
    NSSavePanel *panel=[NSSavePanel savePanel];
    panel.allowedContentTypes=@[UTTypePNG];
    panel.canCreateDirectories=YES;
    panel.title=@"Save an 8K still";
    panel.message=@"Save this moment as a 7680 × 4320 PNG.";
    panel.nameFieldStringValue=@"Tidelight 8K.png";
    [panel beginWithCompletionHandler:^(NSModalResponse answer){
        if(answer!=NSModalResponseOK)return;
        NSURL *url=panel.URL;
        self->_controls.saving=YES; [self->_controls refresh];
        TLRenderer *renderer=self->_engine;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
            @autoreleasepool {
                Interaction input;TLFrame f;Wildlife wildlife;
                input.assemble(f,7680,4320,instant,opt,{-1,-1});
                wildlife.update(f,instant,opt);
                id<MTLTexture> texture=[renderer surfaceWidth:7680 height:4320];
                BOOL success=NO;
                if(texture) {
                    auto cb=[renderer renderOnce:texture frame:f wildlife:wildlife];
                    if(cb.status==MTLCommandBufferStatusCompleted)success=TLWriteImage(texture,url);
                }
                dispatch_async(dispatch_get_main_queue(),^{
                    self->_controls.saving=NO;[self->_controls refresh];
                    if(!success)errorMessage(@"The 8K image couldn’t be saved",@"Check the destination and available storage, then try again.");
                });
            }
        });
    }];
}
- (void)applicationWillTerminate:(NSNotification *)notification{
    _closing=YES;
    [_timer invalidate];_timer=nil;
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:self];
    [NSStatusBar.systemStatusBar removeStatusItem:_item];
    for(TLDisplay *d in [_surfaces copy]){d.window.delegate=nil;[d close];}
}
#ifdef TL_TESTING
#include "../Tests/Desktop.inc"
#endif
@end

int main(int argc,const char *argv[]){
    @autoreleasepool{
        NSApplication *application=[NSApplication sharedApplication];
        [application setActivationPolicy:NSApplicationActivationPolicyAccessory];
        __attribute__((objc_precise_lifetime)) TLApp *delegate=[TLApp new];
        application.delegate=delegate;
        [application run];
    }
    return 0;
}
