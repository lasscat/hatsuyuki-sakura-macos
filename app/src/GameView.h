#pragma once

#import <Cocoa/Cocoa.h>

namespace hs {
class EngineHost;
}

NS_ASSUME_NONNULL_BEGIN

@interface HSGameView : NSOpenGLView

- (instancetype)initWithFrame:(NSRect)frameRect
                  pixelFormat:(NSOpenGLPixelFormat *)format
                       engine:(hs::EngineHost *)engine;

- (void)startDisplayLoop;
- (void)stopDisplayLoop;
- (void)updateDisplayForWindowScreen;
- (void)requestRedraw;
- (void)makeGLContextCurrent;

@property(nonatomic, copy, nullable) void (^onExitRequested)(void);

@end

NS_ASSUME_NONNULL_END
