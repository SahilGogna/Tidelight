#pragma once
#import "Display.h"
typedef NS_ENUM(NSInteger,TLAction){
    TLChangeSky=1,TLChangeWaves,TLChangeSwitch,TLChangeScreens,TLChangeQuality,
    TLTogglePlayback,TLShowPreview,TLSave,TLQuit
};

@interface TLControls : NSViewController
@property(copy) void (^onChange)(TLAction);
@property(copy) NSArray<NSImage *> *art;
@property NSInteger sky;
@property BOOL clockMode;
@property(copy) NSDate *resumeAt;
@property BOOL seabirds;
@property BOOL atmosphere;
@property BOOL reactive;
@property BOOL mainOnly;
@property BOOL paused;
@property BOOL saving;
@property CGFloat waves;
@property TLQuality quality;
@property NSInteger frameRate;
- (void)refresh;
- (void)store;
- (void)loadPreferences;
@end
NSImage *TLWaveGlyph(void);
