// Build only with TL_TESTING. No desktop screenshots or persistent preferences.
- (void)check:(BOOL)condition label:(const char *)label {
    printf("%s  %s\n",condition?"PASS":"FAIL",label);
    if(!condition)_testFailed++;
    fflush(stdout);
}
- (void)beginTests{
    _controls.mainOnly=NO;_controls.paused=NO;_controls.quality=TLQualityNative;
    [self rebuildDesktops];
    [self performSelector:@selector(testDisplays) withObject:nil afterDelay:1.2];
}
- (void)testDisplays{
    printf("Frame count %ld, menu bar item %s\n",(long)_frameCount,NSStringFromRect(_item.button.window.frame).UTF8String);
    [self check:_item.button!=nil label:"Menu bar button created"];
    [self check:_surfaces.count==NSScreen.screens.count&&_surfaces.count>0 label:"A separate wallpaper for every display"];
    [self check:_controls.clockMode && visibleScene(_currentLight)==visibleScene(clockLighting(NSDate.date)) label:"Local time determines the default sky"];
    NSDate *midnight=[NSCalendar.currentCalendar startOfDayForDate:NSDate.date];
    NSDate *next=nextLightChange(midnight);
    [self check:visibleScene(clockLighting(midnight))==2 && [NSCalendar.currentCalendar component:NSCalendarUnitHour fromDate:next]==4 &&
                [NSCalendar.currentCalendar component:NSCalendarUnitMinute fromDate:next]==45 label:"Moonrise after dark and the next local dawn is 04:45"];
    BOOL any=NO;
    for(TLDisplay *d in _surfaces) {
        NSWindow *window=d.window;
        printf("Display %s -> %.0f x %.0f, visible %d, occlusion %lu, layer %ld\n",
              NSStringFromRect(window.frame).UTF8String,d.metal.drawableSize.width,d.metal.drawableSize.height,
              window.isVisible,(unsigned long)window.occlusionState,(long)window.level);
        any|=(window.occlusionState & NSWindowOcclusionStateVisible)!=0;
        [self check:window.ignoresMouseEvents&&!window.canBecomeKeyWindow&&!window.canBecomeMainWindow label:"Mouse input passes through and focus stays with other apps"];
        [self check:window.level>CGWindowLevelForKey(kCGDesktopWindowLevelKey)&&window.level<CGWindowLevelForKey(kCGDesktopIconWindowLevelKey)
               label:"Window sits between wallpaper and Finder icons"];
        [self check:NSEqualRects(window.screen.frame,window.frame) label:"Full screen coverage"];
        [self check:window.collectionBehavior&NSWindowCollectionBehaviorCanJoinAllSpaces label:"All Spaces enabled"];
        NSWindow *disc=d.skyButton.window;
        [self check:disc.isVisible && !disc.ignoresMouseEvents && !disc.canBecomeKeyWindow && disc.level<NSNormalWindowLevel &&
                    disc.level>CGWindowLevelForKey(kCGDesktopIconWindowLevelKey) && NSWidth(disc.frame)<.1*NSWidth(window.frame)
                    label:"Only a small, nonactivating sky button sits above the desktop and below apps"];
        NSPoint p=NSMakePoint(NSMidX(disc.frame),NSMidY(disc.frame));
        NSInteger above=0;
        for(int n=0;n<128;++n){
            NSInteger hit=[NSWindow windowNumberAtPoint:p belowWindowWithWindowNumber:above];
            if(!hit || hit==above) break;
            above=hit;
            if(hit==disc.windowNumber)break;
        }
        printf("Sky button %s, scene %ld, on active Space %d\n",NSStringFromRect(disc.frame).UTF8String,(long)d.skyButton.tag,disc.onActiveSpace);
        if(disc.onActiveSpace)[self check:above==disc.windowNumber label:"WindowServer routes desktop clicks at the disc center"];
    }
    [self check:any?(_frameCount>6):(_frameCount>0&&!_timer) label:"Rendering or automatic suspension while covered"];
    [self check:_controls.art.count==3 label:"All three thumbnails loaded"];
    _popover.animates=NO;
    [_item.button performClick:nil];
    [self performSelector:@selector(testPopover) withObject:nil afterDelay:.22];
}
- (void)testPopover {
    NSView *panel=_controls.view;
    [self check:_popover.isShown&&panel.window.isVisible label:"Menu bar button opens the control panel"];
    NSButton *selectDay=nil,*selectDusk=nil,*showPreview=nil;
    NSSlider *waves=nil;
    for(NSView *v in panel.subviews){
        if([v isKindOfClass:NSButton.class]) {
            NSButton *b=(NSButton*)v;
            if([b.title isEqualToString:@"Daylight"])selectDay=b;
            if([b.title isEqualToString:@"Sunset"])selectDusk=b;
            if(b.tag==TLShowPreview)showPreview=b;
        }
        if([v isKindOfClass:NSSlider.class])waves=(NSSlider*)v;
    }
    [selectDay performClick:nil];
    [self check:selectDay && _controls.sky==0&&!_controls.clockMode label:"Daylight button action"];
    [selectDusk performClick:nil];
    [self check:selectDusk && _controls.sky==1 label:"Sunset button action"];
    waves.doubleValue=.827;
    [waves sendAction:waves.action to:waves.target];
    [self check:waves && fabs(_controls.waves-.827)<.01 label:"Wave control drives the renderer"];
    waves.doubleValue=.63; [waves sendAction:waves.action to:waves.target];
    NSBitmapImageRep *image=[panel bitmapImageRepForCachingDisplayInRect:panel.bounds];
    [panel cacheDisplayInRect:panel.bounds toBitmapImageRep:image];
    NSData *png=[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    NSURL *build=NSBundle.mainBundle.bundleURL.URLByDeletingLastPathComponent;
    [self check:[png writeToURL:[build URLByAppendingPathComponent:@"controls.png"] atomically:YES] label:"Control panel rendered"];
    [showPreview performClick:nil];
    [self performSelector:@selector(testPreview) withObject:nil afterDelay:1.1];
}
// Route mouse down/drag/up through our own AppKit windows, never the system event queue.
- (void)pressSky:(TLDisplay*)d drag:(BOOL)drag {
    NSControl *b=d.skyButton;
    NSWindow *w=b.window;
    NSPoint pt=[b convertPoint:NSMakePoint(NSMidX(b.bounds),NSMidY(b.bounds)) toView:nil];
    [self check:b && [w.contentView hitTest:[w.contentView.superview convertPoint:pt fromView:nil]]==b label:"AppKit resolves the disc center to the sky button"];
    NSPoint corner=[b convertPoint:NSMakePoint(1,1) toView:w.contentView.superview];
    [self check:[w.contentView hitTest:corner]!=b label:"Transparent corners are outside the button"];
    _lastDiscChange=-10;
    for(NSEventType kind:{NSEventTypeLeftMouseDown,NSEventTypeLeftMouseDragged,NSEventTypeLeftMouseUp}){
        if(kind==NSEventTypeLeftMouseDragged && !drag)continue;
        NSEvent *event=[NSEvent mouseEventWithType:kind location:NSMakePoint(pt.x+(kind==NSEventTypeLeftMouseDragged?10:0),pt.y)
            modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:w.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
        [w sendEvent:event];
    }
}
- (BOOL)allScenes:(NSInteger)scene {
    if(visibleScene(_currentLight)!=scene||_controls.sky!=scene)return NO;
    for(TLDisplay *d in _surfaces)if(d.skyButton.tag!=scene||d.skyButton.hidden)return NO;
    return YES;
}
- (void)testPreview {
    [self check:_preview && _preview.window.visible && _preview.metal.drawableSize.width>400 label:"Interactive preview window opens"];
    [self check:[self allScenes:1] label:"Sunset rendered on the desktops and preview"];
    [self pressSky:_surfaces.firstObject drag:YES];
    [self check:_controls.sky==1 label:"Dragging across the sun leaves the sky unchanged"];
    [self pressSky:_surfaces.firstObject drag:NO];
    [self check:_controls.sky==2 && !_controls.clockMode label:"Clicking the sunset sun requests Moonrise"];
    [self performSelector:@selector(testMoon) withObject:nil afterDelay:1.2];
}
- (void)testMoon{
    [self check:[self allScenes:2] && _currentLight.z>.99 label:"The animated switch finishes on every screen"];
    _controls.paused=YES; [self handleAction:TLTogglePlayback];
    [self performSelector:@selector(testMoonPress) withObject:nil afterDelay:.2];
}
- (void)testMoonPress{
    [self pressSky:_surfaces[_surfaces.count-2] drag:NO];
    [self check:[self allScenes:1] label:"Moon on the other desktop restores Sunset everywhere while paused"];
    [self performSelector:@selector(testHighSun) withObject:nil afterDelay:.2];
}
- (void)testHighSun {
    _controls.sky=0;[self handleAction:TLChangeSky];
    [self check:[self allScenes:0] label:"Daylight sun on each desktop and preview"];
    [self performSelector:@selector(testPreviewPress) withObject:nil afterDelay:.2];
}
- (void)testPreviewPress {
    [self pressSky:_preview drag:NO];
    [self check:[self allScenes:2] label:"Clicking the high sun in the preview switches both desktops to Moonrise"];
    [self performSelector:@selector(testReturnDay) withObject:nil afterDelay:.2];
}
- (void)testReturnDay {
    [self pressSky:_preview drag:NO];
    [self check:[self allScenes:0] label:"The moon remembers Daylight as the previous sunny scene"];
    _controls.clockMode=YES; _controls.resumeAt=nil; [self handleAction:TLChangeSky];
    [self performSelector:@selector(testClockClick) withObject:nil afterDelay:.2];
}
- (void)testClockClick {
    const NSInteger original=visibleScene(clockLighting(NSDate.date));
    [self check:[self allScenes:original] label:"Turning on the clock restores local lighting"];
    [self pressSky:_surfaces.firstObject drag:NO];
    [self check:_controls.clockMode && _controls.sky!=original && _controls.resumeAt.timeIntervalSinceNow>0 label:"A click overrides the clock temporarily"];
    [self performSelector:@selector(testClockEnd) withObject:nil afterDelay:.2];
}
- (void)testClockEnd {
    _controls.resumeAt=NSDate.distantPast; _clockSample=-5; _forceFrame=YES; [self render:nil];
    [self check:!_controls.resumeAt&&[self allScenes:visibleScene(clockLighting(NSDate.date))] label:"The next scheduled change returns to the clock"];
    _controls.clockMode=NO; _controls.paused=NO; [self handleAction:TLTogglePlayback];
    [_preview.window close];
    [self check:!_preview && _surfaces.count==NSScreen.screens.count label:"Closing the preview leaves the wallpaper in place"];
    _controls.mainOnly=YES;[self handleAction:TLChangeScreens];
    [self check:_surfaces.count==1 label:"Main-display-only setting"];
    _controls.quality=TLQualityEightK;[self handleAction:TLChangeQuality];
    CGSize pixels=_surfaces.firstObject.metal.drawableSize;
    printf("8K desktop drawable %.0f x %.0f\n",pixels.width,pixels.height);
    [self check:std::max(pixels.width,pixels.height)>=7680 label:"8K supersampling"];
    [self performSelector:@selector(testPause) withObject:nil afterDelay:.48];
}
- (void)testPause {
    _controls.quality=TLQualitySaver;[self handleAction:TLChangeQuality];
    [self check:_controls.frameRate==15&&_surfaces.firstObject.metal.drawableSize.width<=1920 label:"Power-saving mode"];
    _controls.paused=YES;[self handleAction:TLTogglePlayback];
    [self performSelector:@selector(recordPause) withObject:nil afterDelay:.14];
}
- (void)recordPause {
    _pausedCount=_frameCount;
    [self performSelector:@selector(checkPause) withObject:nil afterDelay:.36];
}
- (void)checkPause{
    [self check:(_pausedCount==_frameCount&&!_timer) label:"Pause stops rendering"];
    _controls.sky=2;[self handleAction:TLChangeSky];
    [self check:_currentLight.z>.99 label:"Scene change works while paused"];
    _controls.paused=NO;[self handleAction:TLTogglePlayback];
    [self sleep:nil];
    [self check:!_timer label:"No timer while screens sleep"];
    [self wake:nil];[self performSelector:@selector(finishTests) withObject:nil afterDelay:.5];
}
- (void)finishTests{
    [self check:_frameCount>_pausedCount label:"Redraw after wake"];
    [self check:!_consecutiveFailures label:"No Metal errors"];
    printf("Desktop test complete. %u failures.\n",_testFailed);
    fflush(stdout);
    if(_testFailed)exit(1);
    [NSApp terminate:nil];
}
