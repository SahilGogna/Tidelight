#import "Renderer.h"
#import <MetalKit/MetalKit.h>
#import <ImageIO/ImageIO.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSError *TLRenderError(NSString *message) {
    return [NSError errorWithDomain:@"Tidelight" code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}
static id<MTLRenderPipelineState> pipeline(id<MTLDevice> gpu,id<MTLLibrary> library,
                           NSString *v, NSString *p, bool blend, NSError **error){
    MTLRenderPipelineDescriptor *desc=[[MTLRenderPipelineDescriptor alloc] init];
    desc.label=v;
    desc.vertexFunction=[library newFunctionWithName:v];
    desc.fragmentFunction=[library newFunctionWithName:p];
    auto a=desc.colorAttachments[0];
    a.pixelFormat=MTLPixelFormatBGRA8Unorm;
    if (blend) {
        a.blendingEnabled=YES;
        a.sourceRGBBlendFactor=MTLBlendFactorOne;
        a.destinationRGBBlendFactor=MTLBlendFactorOneMinusSourceAlpha;
        a.sourceAlphaBlendFactor=MTLBlendFactorOne;
        a.destinationAlphaBlendFactor=MTLBlendFactorOneMinusSourceAlpha;
    }
    return [gpu newRenderPipelineStateWithDescriptor:desc error:error];
}
static id<MTLTexture> target(id<MTLDevice> gpu,int n,MTLPixelFormat format,NSString *label){
    MTLTextureDescriptor *d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:n height:n mipmapped:YES];
    d.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
    d.storageMode=MTLStorageModePrivate;
    id<MTLTexture> im=[gpu newTextureWithDescriptor:d];
    im.label=label;
    return im;
}
static void compute(id<MTLCommandBuffer> commands,id<MTLComputePipelineState> kernel,id<MTLTexture> map, const TLFrame *frame) {
    id<MTLComputeCommandEncoder> enc=[commands computeCommandEncoder];
    enc.label=map.label;
    [enc setComputePipelineState:kernel];
    [enc setTexture:map atIndex:0];
    if(frame) [enc setBytes:frame length:sizeof(*frame) atIndex:0];
    [enc dispatchThreadgroups:MTLSizeMake((map.width+15)/16,(map.height+15)/16,1)
        threadsPerThreadgroup:MTLSizeMake(16,16,1)];
    [enc endEncoding];
    id<MTLBlitCommandEncoder> blit=[commands blitCommandEncoder];
    [blit generateMipmapsForTexture:map];
    [blit endEncoding];
}
struct TLGrid {
    int x=0,y=0,count=0;
    id<MTLBuffer> strip;
    void build(id<MTLDevice> gpu,int cols,int rows){
        x=cols;y=rows;
        std::vector<uint32_t> idx;
        idx.reserve((cols+1)*2*rows+rows);
        for(int i=0;i<rows;++i) {
            for(int j=0;j<=cols;++j){
                idx.push_back(i*(cols+1)+j);
                idx.push_back((i+1)*(cols+1)+j);
            }
            idx.push_back(UINT32_MAX); // restart the strip after each row
        }
        count=(int)idx.size();
        strip=[gpu newBufferWithBytes:idx.data() length:count*sizeof(uint32_t)
                              options:MTLResourceStorageModeShared|MTLResourceCPUCacheModeWriteCombined];
        strip.label=@"Projected water grid";
    }
};

@implementation TLRenderer {
    id<MTLRenderPipelineState> _sky,_water,_gulls,_glows;
    id<MTLComputePipelineState> _windPass;
    id<MTLTexture> _images[3],_foam,_wind;
    TLGrid _grids[3];
}
- (instancetype)initWithResources:(NSURL *)root error:(NSError **)error {
    self=[super init]; if(!self) return nil;
    _device=MTLCreateSystemDefaultDevice();
    if(!_device) {
        if(error) *error=TLRenderError(@"Tidelight needs access to a Metal-capable Mac graphics device.");
        return nil;
    }
    _queue=[_device newCommandQueue];
    _queue.label=@"Tidelight";
    NSString *code=[NSString stringWithContentsOfURL:[root URLByAppendingPathComponent:@"Shared.h"]
                                          encoding:NSUTF8StringEncoding error:error];
    if(!code)return nil;
    NSString *water=[NSString stringWithContentsOfURL:[root URLByAppendingPathComponent:@"Ocean.metal"]
                                           encoding:NSUTF8StringEncoding error:error];
    if(!water)return nil;
    MTLCompileOptions *options=[MTLCompileOptions new];
    options.languageVersion=MTLLanguageVersion2_4;
    id<MTLLibrary> library=[_device newLibraryWithSource:[code stringByAppendingString:water] options:options error:error];
    if(!library) return nil;
    _sky=pipeline(_device,library,@"skyVertex",@"skyFragment",false,error); if(!_sky) return nil;
    _water=pipeline(_device,library,@"waterVertex",@"waterFragment",false,error);if(!_water)return nil;
    _gulls=pipeline(_device,library,@"plumageVertex",@"plumageFragment",true,error);if(!_gulls)return nil;
    _glows=pipeline(_device,library,@"glowVertex",@"glowFragment",true,error);if(!_glows)return nil;
    _windPass=[_device newComputePipelineStateWithFunction:[library newFunctionWithName:@"windSurface"] error:error];
    if(!_windPass)return nil;
    id<MTLComputePipelineState> foamPass=[_device newComputePipelineStateWithFunction:[library newFunctionWithName:@"makeSpindrift"] error:error];
    if(!foamPass)return nil;
    MTKTextureLoader *loader=[[MTKTextureLoader alloc] initWithDevice:_device];
    NSDictionary *opts=@{MTKTextureLoaderOptionOrigin:MTKTextureLoaderOriginTopLeft,
        MTKTextureLoaderOptionSRGB:@NO,MTKTextureLoaderOptionGenerateMipmaps:@YES,
        MTKTextureLoaderOptionTextureUsage:@(MTLTextureUsageShaderRead),
        MTKTextureLoaderOptionTextureStorageMode:@(MTLStorageModePrivate)};
    NSArray<NSString *> *names=@[@"Daylight.png",@"Sunset.png",@"Moonrise.png"];
    for(int i=0;i<3;++i) {
        _images[i]=[loader newTextureWithContentsOfURL:[root URLByAppendingPathComponent:names[i]] options:opts error:error];
        if(!_images[i])return nil;
        _images[i].label=names[i];
    }
    _wind=target(_device,512,MTLPixelFormatRGBA16Float,@"Wind ripples");
    _foam=target(_device,1024,MTLPixelFormatRGBA8Unorm,@"Sea foam");
    if(!_wind||!_foam){ if(error)*error=TLRenderError(@"Unable to allocate wave textures.");return nil;}
    id<MTLCommandBuffer> cb=[_queue commandBuffer];
    compute(cb,foamPass,_foam,nullptr);
    [cb commit];
    _grids[0].build(_device,300,196);
    _grids[1].build(_device,448,288);
    _grids[2].build(_device,704,440);
    [cb waitUntilCompleted];
    if(cb.error) {if(error)*error=cb.error; return nil;}
    return self;
}
- (id<MTLTexture>)surfaceWidth:(NSUInteger)width height:(NSUInteger)height {
    MTLTextureDescriptor *tex=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                width:width height:height mipmapped:NO];
    tex.usage=MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead;
    tex.storageMode=_device.hasUnifiedMemory ? MTLStorageModeShared : MTLStorageModeManaged;
    return [_device newTextureWithDescriptor:tex];
}
- (void)prepareWind:(id<MTLCommandBuffer>)commands frame:(const TLFrame &)frame{
    compute(commands,_windPass,_wind,&frame);
}
- (void)encode:(id<MTLCommandBuffer>)commands surface:(id<MTLTexture>)surface
         frame:(TLFrame)f wildlife:(const tidelight::Wildlife &)wildlife {
    MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    auto attachment=pass.colorAttachments[0];
    attachment.texture=surface;
    attachment.loadAction=MTLLoadActionDontCare;
    attachment.storeAction=MTLStoreActionStore;
    id<MTLRenderCommandEncoder> enc=[commands renderCommandEncoderWithDescriptor:pass];
    enc.label=@"Cape, surface, starlight and birds";
    auto &grid=_grids[surface.width<2500 ? 0 : surface.width<=4500 ? 1 : 2];
    f.mesh.x=grid.x; f.mesh.y=grid.y;
    [enc setVertexBytes:&f length:sizeof(f) atIndex:0];
    [enc setFragmentBytes:&f length:sizeof(f) atIndex:0];
    for(int i=0;i<3;i++) [enc setFragmentTexture:_images[i] atIndex:i];
    [enc setRenderPipelineState:_sky];
    [enc setScissorRect:MTLScissorRect{0,0,surface.width,NSUInteger(ceil(surface.height*(f.camera.x+.012f)))}];
    [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [enc setScissorRect:MTLScissorRect{0,0,surface.width,surface.height}];
    [enc setRenderPipelineState:_water];
    [enc setFragmentTexture:_wind atIndex:3];
    [enc setFragmentTexture:_foam atIndex:4];
    [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangleStrip indexCount:grid.count
                     indexType:MTLIndexTypeUInt32 indexBuffer:grid.strip indexBufferOffset:0];
    if(!wildlife.lights.empty()) {
        [enc setRenderPipelineState:_glows];
        id<MTLBuffer> buf=[_device newBufferWithBytes:wildlife.lights.data()
                      length:wildlife.lights.size()*sizeof(TLPoint) options:MTLResourceStorageModeShared];
        [enc setVertexBuffer:buf offset:0 atIndex:1];
        [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4 instanceCount:wildlife.lights.size()];
    }
    if(!wildlife.plumage.empty()){
        [enc setRenderPipelineState:_gulls];
        id<MTLBuffer> buf=[_device newBufferWithBytes:wildlife.plumage.data()
                      length:wildlife.plumage.size()*sizeof(TLFeather) options:MTLResourceStorageModeShared];
        [enc setVertexBuffer:buf offset:0 atIndex:1];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:wildlife.plumage.size()];
    }
    [enc endEncoding];
}
- (id<MTLCommandBuffer>)renderOnce:(id<MTLTexture>)surface frame:(TLFrame)f
                         wildlife:(const tidelight::Wildlife &)wildlife {
    id<MTLCommandBuffer> cmd=[_queue commandBuffer];
    [self prepareWind:cmd frame:f];
    [self encode:cmd surface:surface frame:f wildlife:wildlife];
    if(surface.storageMode==MTLStorageModeManaged) {
        id<MTLBlitCommandEncoder> blit=[cmd blitCommandEncoder];
        [blit synchronizeResource:surface]; [blit endEncoding];
    }
    [cmd commit];
    [cmd waitUntilCompleted];
    return cmd;
}
@end

NSData *TLPixels(id<MTLTexture> surface){
    NSUInteger row=4*surface.width;
    NSMutableData *data=[NSMutableData dataWithLength:row*surface.height];
    [surface getBytes:data.mutableBytes bytesPerRow:row fromRegion:MTLRegionMake2D(0,0,surface.width,surface.height) mipmapLevel:0];
    return data;
}
CGImageRef TLImage(id<MTLTexture> surface){
    NSData *data=TLPixels(surface);
    CGDataProviderRef source=CGDataProviderCreateWithCFData((__bridge CFDataRef)data);
    CGColorSpaceRef space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    CGImageRef image=CGImageCreate(surface.width,surface.height,8,32,surface.width*4,space,
                 (CGBitmapInfo)kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little,source,nullptr,false,kCGRenderingIntentDefault);
    CGColorSpaceRelease(space);
    CGDataProviderRelease(source);
    return image;
}
bool TLWriteImage(id<MTLTexture> surface,NSURL *url) {
    bool jpeg=[url.pathExtension.lowercaseString hasPrefix:@"jp"];
    CGImageRef image=TLImage(surface);
    if(!image)return false;
    CGImageDestinationRef dest=CGImageDestinationCreateWithURL((__bridge CFURLRef)url,jpeg?CFSTR("public.jpeg"):CFSTR("public.png"),1,nil);
    if(!dest){CGImageRelease(image);return false;}
    NSDictionary *settings=jpeg?@{(__bridge NSString *)kCGImageDestinationLossyCompressionQuality:@(.975)}:nil;
    CGImageDestinationAddImage(dest,image,(__bridge CFDictionaryRef)settings);
    bool ok=CGImageDestinationFinalize(dest);
    CFRelease(dest);
    CGImageRelease(image);
    return ok;
}
