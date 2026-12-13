#define GL_SILENCE_DEPRECATION 1
#import "GameView.h"
#import "EngineHost.h"
#import "InputMap.h"

#import <CoreVideo/CoreVideo.h>
#include <atomic>
#include <cmath>

@interface HSGameView () {
@public
    std::atomic<bool> _frameScheduled;
@private
    hs::EngineHost *_engine;
    CVDisplayLinkRef _displayLink;
    NSTimer *_fallbackTimer;
    BOOL _loopRunning;
    BOOL _ctrlDown;
    CGFloat _scrollAccumY;
    NSTrackingArea *_trackingArea;
}
- (void)tickOnMainThread;
@end

static CVReturn DisplayLinkCallback(CVDisplayLinkRef, const CVTimeStamp *,
                                    const CVTimeStamp *, CVOptionFlags,
                                    CVOptionFlags *, void *displayLinkContext) {
    HSGameView *view = (__bridge HSGameView *)displayLinkContext;
    if (!view) return kCVReturnSuccess;
    bool expected = false;
    if (view->_frameScheduled.compare_exchange_strong(expected, true,
                                                      std::memory_order_acq_rel)) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [view tickOnMainThread];
        });
    }
    return kCVReturnSuccess;
}

@implementation HSGameView

- (instancetype)initWithFrame:(NSRect)frameRect
                  pixelFormat:(NSOpenGLPixelFormat *)format
                       engine:(hs::EngineHost *)engine {
    self = [super initWithFrame:frameRect pixelFormat:format];
    if (self) {
        _engine = engine;
        _displayLink = nullptr;
        _fallbackTimer = nil;
        _frameScheduled.store(false, std::memory_order_relaxed);
        _loopRunning = NO;
        _ctrlDown = NO;
        _scrollAccumY = 0.0;
        self.wantsBestResolutionOpenGLSurface = YES;
    }
    return self;
}

- (void)dealloc {
    [self stopDisplayLoop];
    if (_displayLink) {
        CVDisplayLinkRelease(_displayLink);
        _displayLink = nullptr;
    }
}

- (BOOL)isFlipped { return YES; }
- (BOOL)isOpaque { return YES; }
- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)becomeFirstResponder { return YES; }

- (void)updateTrackingAreas {
    [super updateTrackingAreas];
    if (_trackingArea) {
        [self removeTrackingArea:_trackingArea];
        _trackingArea = nil;
    }
    NSTrackingAreaOptions opts = NSTrackingMouseMoved | NSTrackingActiveInKeyWindow |
                                 NSTrackingInVisibleRect;
    _trackingArea = [[NSTrackingArea alloc] initWithRect:NSZeroRect
                                                 options:opts
                                                   owner:self
                                                userInfo:nil];
    [self addTrackingArea:_trackingArea];
}

- (void)prepareOpenGL {
    [super prepareOpenGL];
    GLint swapInterval = 1;
    [[self openGLContext] setValues:&swapInterval
                       forParameter:NSOpenGLContextParameterSwapInterval];
    [self updateDisplayForWindowScreen];
}

- (void)makeGLContextCurrent {
    [[self openGLContext] makeCurrentContext];
}

- (void)reshape {
    [super reshape];
    [[self openGLContext] update];
    [self requestRedraw];
}

- (void)viewDidChangeBackingProperties {
    [super viewDidChangeBackingProperties];
    [[self openGLContext] update];
    [self requestRedraw];
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    if (_engine) {
        _engine->ForceRedraw();
        if (!_loopRunning) {
            [self tickOnMainThread];
        }
    }
}

- (void)requestRedraw {
    if (_engine) _engine->ForceRedraw();
}

- (void)updateDisplayForWindowScreen {
    if (!_displayLink) return;
    NSScreen *screen = self.window.screen ?: [NSScreen mainScreen];
    NSNumber *screenNumber = screen.deviceDescription[@"NSScreenNumber"];
    if (screenNumber) {
        CGDirectDisplayID displayID = static_cast<CGDirectDisplayID>(screenNumber.unsignedIntValue);
        CVDisplayLinkSetCurrentCGDisplay(_displayLink, displayID);
    }
}

- (void)startDisplayLoop {
    if (_loopRunning) return;
    _loopRunning = YES;
    _frameScheduled.store(false, std::memory_order_relaxed);

    if (!_displayLink) {
        if (CVDisplayLinkCreateWithActiveCGDisplays(&_displayLink) == kCVReturnSuccess &&
            _displayLink) {
            CVDisplayLinkSetOutputCallback(_displayLink, DisplayLinkCallback,
                                           (__bridge void *)self);
            [self updateDisplayForWindowScreen];
        } else {
            _displayLink = nullptr;
        }
    }

    if (_displayLink && CVDisplayLinkStart(_displayLink) == kCVReturnSuccess) {
        return;
    }

    // Fallback 60 Hz timer if CVDisplayLink is unavailable (e.g. virtual/headless display)
    _fallbackTimer = [NSTimer timerWithTimeInterval:(1.0 / 60.0)
                                             target:self
                                           selector:@selector(tickOnMainThread)
                                           userInfo:nil
                                            repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:_fallbackTimer forMode:NSRunLoopCommonModes];
}

- (void)stopDisplayLoop {
    _loopRunning = NO;
    if (_displayLink && CVDisplayLinkIsRunning(_displayLink)) {
        CVDisplayLinkStop(_displayLink);
    }
    if (_fallbackTimer) {
        [_fallbackTimer invalidate];
        _fallbackTimer = nil;
    }
    _frameScheduled.store(false, std::memory_order_relaxed);
}

- (void)tickOnMainThread {
    _frameScheduled.store(false, std::memory_order_release);
    if (!_engine || !_loopRunning || _engine->DialogOpen()) return;

    NSOpenGLContext *glCtx = [self openGLContext];
    if (!glCtx) return;
    [glCtx makeCurrentContext];

    const NSRect bounds = [self bounds];
    const NSRect backing = [self convertRectToBacking:bounds];
    if (bounds.size.width <= 0.0 || bounds.size.height <= 0.0 ||
        backing.size.width <= 0.0 || backing.size.height <= 0.0) {
        return;
    }

    const bool presented =
        _engine->Tick(static_cast<float>(backing.size.width),
                      static_cast<float>(backing.size.height),
                      static_cast<float>(bounds.size.width),
                      static_cast<float>(bounds.size.height));
    if (presented) {
        [glCtx flushBuffer];
    }

    if (_engine->ExitRequested()) {
        [self stopDisplayLoop];
        if (self.onExitRequested) {
            self.onExitRequested();
        }
    }
}

// ---- Pointer & Mouse Input ----

- (void)sendPointerEvent:(NSEvent *)event down:(BOOL)down move:(BOOL)move {
    if (!_engine) return;
    const NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    _engine->Pointer(static_cast<float>(p.x), static_cast<float>(p.y), move, down);
}

- (void)mouseDown:(NSEvent *)event { [self sendPointerEvent:event down:YES move:NO]; }
- (void)mouseUp:(NSEvent *)event { [self sendPointerEvent:event down:NO move:NO]; }
- (void)mouseDragged:(NSEvent *)event { [self sendPointerEvent:event down:YES move:YES]; }
- (void)mouseMoved:(NSEvent *)event { [self sendPointerEvent:event down:NO move:YES]; }

- (void)rightMouseDown:(NSEvent *)event {
    if (!_engine) return;
    const NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    _engine->MovePointer(static_cast<float>(p.x), static_cast<float>(p.y));
    _engine->Key(hs::kKeyRightClick, true);
}

- (void)rightMouseUp:(NSEvent *)event {
    (void)event;
    if (_engine) _engine->Key(hs::kKeyRightClick, false);
}

- (void)otherMouseDown:(NSEvent *)event {
    if (!_engine) return;
    const NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
    _engine->MovePointer(static_cast<float>(p.x), static_cast<float>(p.y));
    _engine->Key(hs::kKeyMiddleClick, true);
}

- (void)otherMouseUp:(NSEvent *)event {
    (void)event;
    if (_engine) _engine->Key(hs::kKeyMiddleClick, false);
}

- (void)scrollWheel:(NSEvent *)event {
    if (!_engine) return;
    if (event.hasPreciseScrollingDeltas) {
        // Trackpad: ignore post-release momentum and emit discrete notches every 24 pt.
        if (event.momentumPhase != NSEventPhaseNone) return;
        if (event.phase == NSEventPhaseBegan ||
            event.phase == NSEventPhaseEnded ||
            event.phase == NSEventPhaseCancelled) {
            _scrollAccumY = 0.0;
        }
        _scrollAccumY += event.scrollingDeltaY;
        constexpr CGFloat kThreshold = 24.0;
        while (_scrollAccumY >= kThreshold) {
            _engine->KeyPulse(hs::kKeyWheelUp);
            _scrollAccumY -= kThreshold;
        }
        while (_scrollAccumY <= -kThreshold) {
            _engine->KeyPulse(hs::kKeyWheelDown);
            _scrollAccumY += kThreshold;
        }
    } else {
        const CGFloat dy = event.scrollingDeltaY != 0.0 ? event.scrollingDeltaY : event.deltaY;
        if (dy > 0.0) {
            _engine->KeyPulse(hs::kKeyWheelUp);
        } else if (dy < 0.0) {
            _engine->KeyPulse(hs::kKeyWheelDown);
        }
    }
}

// ---- Keyboard Input ----

- (void)keyDown:(NSEvent *)event {
    if (!_engine) return;
    if (event.modifierFlags & NSEventModifierFlagCommand) {
        [super keyDown:event];
        return;
    }
    const int key = hs::MapMacKeyCodeToArtemisKey(event.keyCode);
    if (key > 0) {
        _engine->Key(key, true);
    }
}

- (void)keyUp:(NSEvent *)event {
    if (!_engine) return;
    const int key = hs::MapMacKeyCodeToArtemisKey(event.keyCode);
    if (key > 0) {
        _engine->Key(key, false);
    }
}

- (void)flagsChanged:(NSEvent *)event {
    if (!_engine) return;
    const BOOL nowCtrl = (event.modifierFlags & NSEventModifierFlagControl) != 0;
    if (nowCtrl != _ctrlDown) {
        _ctrlDown = nowCtrl;
        _engine->Key(hs::kKeyCtrl, nowCtrl == YES);
    }
}

@end
