#pragma once
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <QuartzCore/CAMetalLayer.h>
#include "Scene.h"

@interface TLRenderer : NSObject
@property (readonly) id<MTLDevice> device;
@property (readonly) id<MTLCommandQueue> queue;
- (instancetype)initWithResources:(NSURL *)root error:(NSError **)error;
- (id<MTLTexture>)surfaceWidth:(NSUInteger)width height:(NSUInteger)height;
- (void)prepareWind:(id<MTLCommandBuffer>)commands frame:(const TLFrame &)frame;
- (void)encode:(id<MTLCommandBuffer>)commands surface:(id<MTLTexture>)surface
         frame:(TLFrame)frame wildlife:(const tidelight::Wildlife &)wildlife;
- (id<MTLCommandBuffer>)renderOnce:(id<MTLTexture>)surface frame:(TLFrame)frame
                        wildlife:(const tidelight::Wildlife &)wildlife;
@end

NSData *TLPixels(id<MTLTexture> surface);
CGImageRef TLImage(id<MTLTexture> surface) CF_RETURNS_RETAINED;
bool TLWriteImage(id<MTLTexture> surface,NSURL *url);
