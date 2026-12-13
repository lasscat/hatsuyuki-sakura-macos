#pragma once

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface HSGameLocation : NSObject
@property(nonatomic, copy, readonly) NSString *path;
@property(nonatomic, strong, readonly, nullable) NSURL *scopedURL;

- (instancetype)initWithPath:(NSString *)path scopedURL:(nullable NSURL *)scopedURL;
- (void)stopAccessing;
@end

// Validates that `path` is either a `.pfs` file or a directory containing at least one `.pfs`.
BOOL HSIsValidGameDataPath(NSString *path);

// Resolves read-only game data in precedence order:
//   (a) CLI arg or HATSUYUKI_DATA_DIR environment variable
//   (b) Contents/Resources/game inside the .app bundle
//   (c) Saved user bookmark in NSUserDefaults, or NSOpenPanel prompt if promptIfMissing is YES
HSGameLocation * _Nullable HSResolveGameDataDirectory(NSString * _Nullable cliPath,
                                                      BOOL promptIfMissing);

// Prompts the user via NSOpenPanel to select a game data folder and saves a bookmark.
HSGameLocation * _Nullable HSPromptForGameDataDirectory(void);

// Returns ~/Library/Application Support/HatsuyukiSakura (or cliSaveDir if given),
// creating it with 0700 permissions if it does not yet exist.
NSString * _Nullable HSEnsureSaveDirectory(NSString * _Nullable cliSaveDir);

NS_ASSUME_NONNULL_END
