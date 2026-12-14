#import "Controls.h"

static NSColor *aqua(void) {
    return [NSColor colorWithSRGBRed:.36 green:.84 blue:.95 alpha:1.];
}
NSImage *TLWaveGlyph(void) {
    NSImage *glyph=[NSImage imageWithSize:NSMakeSize(22,18) flipped:NO drawingHandler:^BOOL(NSRect bounds) {
        NSBezierPath *p=[NSBezierPath bezierPath];
        p.lineWidth=1.56;
        p.lineCapStyle=NSLineCapStyleRound;
        p.lineJoinStyle=NSLineJoinStyleRound;
        [p moveToPoint:NSMakePoint(3.4,14.1)];
        [p curveToPoint:NSMakePoint(9.65,10.4) controlPoint1:NSMakePoint(6.4,14.1) controlPoint2:NSMakePoint(8.3,12.4)];
        [p curveToPoint:NSMakePoint(18.2,15.5) controlPoint1:NSMakePoint(11.8,14.1) controlPoint2:NSMakePoint(14.2,15.5)];
        for (int i=0;i<=1;i++){
            CGFloat h=6.6-3.9*i;
            [p moveToPoint:NSMakePoint(1.7,h)];
            [p curveToPoint:NSMakePoint(11,h) controlPoint1:NSMakePoint(5.5,h+2.3) controlPoint2:NSMakePoint(7.6,h+1.7)];
            [p curveToPoint:NSMakePoint(20.3,h) controlPoint1:NSMakePoint(14.4,h-1.7) controlPoint2:NSMakePoint(16.7,h-1.9)];
        }
        [NSColor.blackColor setStroke];[p stroke];
        return YES;
    }];
    [glyph setTemplate:YES];
    return glyph;
}
static NSImage *symbol(NSString *name, CGFloat size, NSFontWeight weight=NSFontWeightMedium) {
    NSImage *icon=[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    return [icon imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPointSize:size weight:weight]];
}
@interface TLPanel : NSView
@end
@implementation TLPanel
- (BOOL)isFlipped{return YES;}
- (void)drawRect:(NSRect)dirtyRect{
    [[NSColor colorWithSRGBRed:.036 green:.082 blue:.132 alpha:.55]setFill];NSRectFillUsingOperation(self.bounds,NSCompositingOperationSourceOver);
    [[NSColor colorWithWhite:1 alpha:.125]setFill];
    for(int y:{204,376,459}) NSRectFillUsingOperation(NSMakeRect(19,y,316,.5),NSCompositingOperationSourceOver);
}
@end

@interface TLSceneButton : NSButton
@property NSImage *thumb;
@property BOOL chosen;
@end
@implementation TLSceneButton
- (BOOL)isFlipped {return YES;}
- (void)drawRect:(NSRect)dirtyRect {
    NSRect r=NSMakeRect(3,3,NSWidth(self.bounds)-6,59);
    NSBezierPath *path=[NSBezierPath bezierPathWithRoundedRect:r xRadius:9 yRadius:9];
    if(self.chosen) {
        NSBezierPath *outer=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r,-2.55,-2.55) xRadius:11 yRadius:11];
        outer.lineWidth=2;
        [aqua() setStroke];[outer stroke];
    }
    [NSGraphicsContext saveGraphicsState];[path addClip];
    [self.thumb drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
                  fraction:self.highlighted?.63:1. respectFlipped:YES hints:@{NSImageHintInterpolation:@(NSImageInterpolationHigh)}];
    [NSGraphicsContext restoreGraphicsState];
    NSFont *font=[NSFont systemFontOfSize:12 weight:self.chosen?NSFontWeightSemibold:NSFontWeightMedium];
    NSDictionary *attr=@{NSFontAttributeName:font,NSForegroundColorAttributeName:self.chosen?aqua():NSColor.labelColor};
    NSSize labelSize=[self.title sizeWithAttributes:attr];
    [self.title drawAtPoint:NSMakePoint(round((NSWidth(self.bounds)-labelSize.width)*.5),70) withAttributes:attr];
}
@end

@implementation TLControls {
    NSButton *_play, *_save;
    NSTextField *_status,*_amount;
    TLSceneButton *_scenes[3];
    NSSwitch *_clock,*_birds,*_react,*_effects;
    NSSlider *_height;
    NSPopUpButton *_screenMenu,*_qualityMenu;
}
- (void)loadPreferences {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    [d registerDefaults:@{@"Scene":@1,@"FollowClock":@YES,@"Seabirds":@YES,@"SkyEffects":@YES,
                          @"Pointer":@YES,@"MainDisplayOnly":@NO,@"SeaState":@.63,@"Quality":@1}];
    _sky=std::clamp<NSInteger>([d integerForKey:@"Scene"],0,2);
    _clockMode=[d boolForKey:@"FollowClock"];
    _seabirds=[d boolForKey:@"Seabirds"];
    _atmosphere=[d boolForKey:@"SkyEffects"];
    _reactive=[d boolForKey:@"Pointer"];
    _mainOnly=[d boolForKey:@"MainDisplayOnly"];
    _waves=std::clamp([d doubleForKey:@"SeaState"],0.,1.);
    _quality=(TLQuality)std::clamp<NSInteger>([d integerForKey:@"Quality"],0,2);
    _paused=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
    _frameRate=30;
}
- (void)store {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    [d setInteger:_sky forKey:@"Scene"]; [d setBool:_clockMode forKey:@"FollowClock"];
    [d setBool:_seabirds forKey:@"Seabirds"]; [d setBool:_atmosphere forKey:@"SkyEffects"];
    [d setBool:_reactive forKey:@"Pointer"]; [d setBool:_mainOnly forKey:@"MainDisplayOnly"];
    [d setDouble:_waves forKey:@"SeaState"];[d setInteger:_quality forKey:@"Quality"];
}
- (NSTextField *)text:(NSString*)string rect:(NSRect)rect size:(CGFloat)size
                 weight:(NSFontWeight)weight secondary:(BOOL)secondary {
    NSTextField *label=[NSTextField labelWithString:string];
    label.frame=rect;
    label.font=[NSFont systemFontOfSize:size weight:weight];
    label.textColor=secondary ? NSColor.secondaryLabelColor : NSColor.labelColor;
    [self.view addSubview:label];
    return label;
}
- (void)row:(NSString *)name symbol:(NSString *)nameIcon y:(int)y {
    NSImageView *image=[NSImageView imageViewWithImage:symbol(nameIcon,14)];
    image.contentTintColor=[NSColor colorWithSRGBRed:.73 green:.83 blue:.92 alpha:1];
    image.frame=NSMakeRect(18,y,21,20);
    [self.view addSubview:image];
    [self text:name rect:NSMakeRect(49,y+1,215,20) size:13 weight:NSFontWeightRegular secondary:NO];
}
- (NSSwitch*)toggle:(NSString*)name symbol:(NSString*)icon y:(int)y tooltip:(NSString*)tip {
    [self row:name symbol:icon y:y];
    NSSwitch *control=[[NSSwitch alloc] initWithFrame:NSMakeRect(293,y-2,44,24)];
    control.controlSize=NSControlSizeSmall;
    control.target=self;control.action=@selector(changed:);
    control.toolTip=tip;
    [control setAccessibilityLabel:name];
    [self.view addSubview:control];
    return control;
}
- (NSPopUpButton *)popup:(NSString*)name symbol:(NSString*)icon y:(int)y items:(NSArray<NSString*>*)items {
    [self row:name symbol:icon y:y];
    NSPopUpButton *menu=[[NSPopUpButton alloc]initWithFrame:NSMakeRect(174,y-4,165,28) pullsDown:NO];
    menu.bordered=YES;
    menu.font=[NSFont systemFontOfSize:12];
    [menu addItemsWithTitles:items];
    menu.target=self;menu.action=@selector(changed:);
    [menu setAccessibilityLabel:name];
    [self.view addSubview:menu];
    return menu;
}
- (NSButton*)button:(NSString*)label symbol:(NSString*)icon action:(TLAction)action
               rect:(NSRect)rect tip:(NSString *)tip {
    NSButton *b=[NSButton buttonWithTitle:label target:self action:@selector(clicked:)];
    if(icon)b.image=symbol(icon,label.length?13:14);
    b.imagePosition=icon?(label.length?NSImageLeading:NSImageOnly):NSNoImage;
    b.frame=rect;b.tag=action;b.bordered=NO;
    b.font=[NSFont systemFontOfSize:13 weight:NSFontWeightMedium];
    b.toolTip=tip;
    [b setAccessibilityLabel:tip];
    if(label.length==0) {
        b.wantsLayer=YES;
        b.layer.cornerRadius=rect.size.height/2;
        b.layer.backgroundColor=[NSColor colorWithWhite:1. alpha:.105].CGColor;
    }
    [self.view addSubview:b];
    return b;
}
- (void)loadView {
    self.view=[[TLPanel alloc]initWithFrame:NSMakeRect(0,0,354,511)];
    self.view.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    NSImage *appIcon=[[NSImage alloc] initWithContentsOfURL:[NSBundle.mainBundle URLForResource:@"Tidelight" withExtension:@"icns"]];
    NSImageView *mark=[NSImageView imageViewWithImage:appIcon?:NSApp.applicationIconImage];
    mark.frame=NSMakeRect(13,8,52,52);mark.imageScaling=NSImageScaleProportionallyUpOrDown;[self.view addSubview:mark];
    [self text:@"Tidelight" rect:NSMakeRect(70,13,156,23) size:18 weight:NSFontWeightSemibold secondary:NO];
    _status=[self text:@"" rect:NSMakeRect(70,37,174,17) size:11.5 weight:NSFontWeightRegular secondary:YES];
    [self button:@"" symbol:@"arrow.up.left.and.arrow.down.right" action:TLShowPreview
            rect:NSMakeRect(260,17,32,32) tip:@"Open interactive preview"];
    _play=[self button:@"" symbol:@"pause.fill" action:TLTogglePlayback rect:NSMakeRect(303,17,32,32) tip:@"Pause"];
    NSArray *names=@[@"Daylight",@"Sunset",@"Moonrise"];
    for(int i=0;i<3;i++){
        TLSceneButton *b=[[TLSceneButton alloc]initWithFrame:NSMakeRect(18+i*109,70,100,88)];
        b.title=names[i]; b.tag=i; b.bordered=NO; b.thumb=_art.count>(NSUInteger)i?_art[i]:nil;
        b.action=@selector(selectScene:);b.target=self;
        b.toolTip=[NSString stringWithFormat:@"Switch to %@",names[i]];
        [b setAccessibilityLabel:names[i]];
        _scenes[i]=b;[self.view addSubview:b];
    }
    _clock=[self toggle:@"Follow local time" symbol:@"clock" y:170 tooltip:@"Your Mac’s clock sets the sky. Click the sun or moon for a temporary change on every display."];
    [self row:@"Wave height" symbol:@"water.waves" y:217];
    _amount=[self text:@"" rect:NSMakeRect(270,218,63,18) size:12 weight:NSFontWeightMedium secondary:YES];
    _amount.alignment=NSTextAlignmentRight;
    _height=[NSSlider sliderWithValue:_waves minValue:0 maxValue:1 target:self action:@selector(changed:)];
    _height.frame=NSMakeRect(17,239,320,26);_height.trackFillColor=aqua();_height.continuous=YES;
    [_height setAccessibilityLabel:@"Wave height"];[self.view addSubview:_height];
    _react=[self toggle:@"Pointer effects" symbol:@"cursorarrow.rays" y:276 tooltip:@"Move over water to leave ripples. Approach the gulls or the lighthouse to see them react."];
    _birds=[self toggle:@"Seabirds" symbol:@"bird" y:310 tooltip:@"Show or hide the flock."];
    _effects=[self toggle:@"Sky effects" symbol:@"sparkles" y:344 tooltip:@"Sea mist, lighthouse beam, northern lights, meteors and glowing wave crests."];
    _screenMenu=[self popup:@"Displays" symbol:@"display" y:389 items:@[@"All displays",@"Main display only"]];
    _qualityMenu=[self popup:@"Quality" symbol:@"slider.horizontal.3" y:425 items:@[@"Energy saver",@"Native resolution",@"8K supersampling"]];
    _qualityMenu.toolTip=@"Energy saver limits animation to 15 fps and 1920 pixels. Native uses Retina pixels. 8K renders the desktop at 7680 pixels across its longer side.";
    _save=[self button:@" Save 8K still…" symbol:@"camera" action:TLSave rect:NSMakeRect(11,470,137,29) tip:@"Export a 7680 × 4320 PNG"];
    _save.contentTintColor=aqua();
    [self button:@"Quit Tidelight" symbol:nil action:TLQuit rect:NSMakeRect(226,470,118,29) tip:@"Quit and reveal the original wallpaper"];
    [self refresh];
}
- (void)clicked:(NSButton*)b {
    if(b.tag==TLTogglePlayback)self.paused=!self.paused;
    if(self.onChange)self.onChange((TLAction)b.tag);
    [self refresh];
}
- (void)selectScene:(NSButton*)sender {
    self.sky=sender.tag;self.clockMode=NO;self.resumeAt=nil;
    if(self.onChange)self.onChange(TLChangeSky);
    [self refresh];
}
- (void)changed:(NSControl*)sender {
    TLAction action=TLChangeSwitch;
    if(sender==_height){_waves=_height.doubleValue;action=TLChangeWaves;}
    else if(sender==_clock){_clockMode=(_clock.state==NSControlStateValueOn);_resumeAt=nil;action=TLChangeSky;}
    else if(sender==_birds)_seabirds=(_birds.state==NSControlStateValueOn);
    else if(sender==_effects)_atmosphere=(_effects.state==NSControlStateValueOn);
    else if(sender==_react)_reactive=(_react.state==NSControlStateValueOn);
    else if(sender==_qualityMenu){_quality=(TLQuality)_qualityMenu.indexOfSelectedItem;action=TLChangeQuality;}
    else if(sender==_screenMenu){_mainOnly=(_screenMenu.indexOfSelectedItem==1);action=TLChangeScreens;}
    if(self.onChange)self.onChange(action);
    [self refresh];
}
- (void)refresh {
    if(!self.isViewLoaded)return;
    _play.image=symbol(self.paused?@"play.fill":@"pause.fill",14);
    _play.toolTip=self.paused?@"Resume animation":@"Pause animation";[_play setAccessibilityLabel:_play.toolTip];
    _status.stringValue=self.paused?@"Paused":[NSString stringWithFormat:@"%@  ·  %ld fps",_clockMode?@"Local time":@"Live wallpaper",(long)_frameRate];
    if(!self.paused && _clockMode && _resumeAt){
        NSString *until=[NSDateFormatter localizedStringFromDate:_resumeAt dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle];
        _status.stringValue=[NSString stringWithFormat:@"Auto resumes at %@",until];
    }
    for(int i=0;i<3;i++){
        _scenes[i].chosen=(i==_sky);
        [_scenes[i] setAccessibilityValue:@(_scenes[i].chosen)];
        [_scenes[i] setNeedsDisplay:YES];
    }
    _clock.state=_clockMode;
    _birds.state=_seabirds;
    _react.state=_reactive;
    _effects.state=_atmosphere;
    _height.doubleValue=_waves;
    _amount.stringValue=[NSString stringWithFormat:@"%.0f%%",_waves*100];
    [_qualityMenu selectItemAtIndex:_quality];
    [_screenMenu selectItemAtIndex:_mainOnly?1:0];
    _save.title=_saving?@" Saving…":@" Save 8K still…";_save.enabled=!_saving;
}
@end
