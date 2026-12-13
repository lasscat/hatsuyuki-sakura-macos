#pragma once

#import <Cocoa/Cocoa.h>
#include "EngineHost.h"

NS_ASSUME_NONNULL_BEGIN

@interface HSAppDelegate : NSObject <NSApplicationDelegate, NSWindowDelegate>

- (instancetype)initWithOptions:(const hs::LaunchOptions &)options;
@property(nonatomic, readonly) int exitCode;

@end

NS_ASSUME_NONNULL_END
