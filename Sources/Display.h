#pragma once
#import <Cocoa/Cocoa.h>
#import "Renderer.h"

typedef NS_ENUM(NSInteger, TLQuality) { TLQualitySaver, TLQualityNative, TLQualityEightK };

@interface TLDisplay : NSObject {
@public
    tidelight::Interaction input;
    tidelight::Wildlife fauna;
}
@property(readonly) NSWindow *window;
@property(readonly) CAMetalLayer *metal;
@property(readonly) BOOL preview;
@property(readonly) NSControl *skyButton;
@property(copy) void (^onDiscClick)(NSInteger scene);
+ (instancetype)desktopForScreen:(NSScreen *)screen gpu:(id<MTLDevice>)gpu;
+ (instancetype)previewForDevice:(id<MTLDevice>)gpu;
- (void)resize:(TLQuality)quality;
- (void)positionDisc:(const TLFrame &)frame;
- (void)close;
- (tidelight::V2)cursorAt:(NSPoint)where;
@end
