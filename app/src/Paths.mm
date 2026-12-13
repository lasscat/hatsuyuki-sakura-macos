#import "Paths.h"

#import <AppKit/AppKit.h>
#include <sys/stat.h>

namespace {
NSString *const kGameDataBookmarkKey = @"GameDataBookmark";
NSString *const kGameDataPathKey = @"GameDataPath";
NSString *const kSaveDirFolderName = @"HatsuyukiSakura";

BOOL DirectoryContainsPfs(NSString *dirPath) {
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:dirPath isDirectory:&isDir] || !isDir) return NO;
    NSError *err = nil;
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dirPath error:&err];
    if (err || !items) return NO;
    for (NSString *item in items) {
        if ([[item lowercaseString] hasSuffix:@".pfs"]) {
            NSString *full = [dirPath stringByAppendingPathComponent:item];
            BOOL itemIsDir = NO;
            if ([fm fileExistsAtPath:full isDirectory:&itemIsDir] && !itemIsDir) {
                return YES;
            }
        }
    }
    return NO;
}

void SaveBookmarkForURL(NSURL *url) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:url.path forKey:kGameDataPathKey];

    NSError *err = nil;
    NSData *bookmark = [url bookmarkDataWithOptions:NSURLBookmarkCreationWithSecurityScope |
                                                    NSURLBookmarkCreationSecurityScopeAllowOnlyReadAccess
                     includingResourceValuesForKeys:nil
                                      relativeToURL:nil
                                              error:&err];
    if (!bookmark) {
        err = nil;
        bookmark = [url bookmarkDataWithOptions:0
                 includingResourceValuesForKeys:nil
                                  relativeToURL:nil
                                          error:&err];
    }
    if (bookmark) {
        [defaults setObject:bookmark forKey:kGameDataBookmarkKey];
    }
    [defaults synchronize];
}

HSGameLocation * _Nullable RestoreSavedBookmark(void) {
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSData *bookmark = [defaults dataForKey:kGameDataBookmarkKey];
    if (bookmark) {
        BOOL stale = NO;
        NSError *err = nil;
        NSURL *url = [NSURL URLByResolvingBookmarkData:bookmark
                                               options:NSURLBookmarkResolutionWithSecurityScope
                                         relativeToURL:nil
                                   bookmarkDataIsStale:&stale
                                                 error:&err];
        BOOL scoped = (url != nil);
        if (!url) {
            stale = NO;
            err = nil;
            url = [NSURL URLByResolvingBookmarkData:bookmark
                                            options:0
                                      relativeToURL:nil
                                bookmarkDataIsStale:&stale
                                              error:&err];
        }
        if (url) {
            BOOL accessed = scoped ? [url startAccessingSecurityScopedResource] : NO;
            NSString *resolvedPath = url.path;
            if (resolvedPath && HSIsValidGameDataPath(resolvedPath)) {
                if (stale) SaveBookmarkForURL(url);
                return [[HSGameLocation alloc] initWithPath:resolvedPath
                                                  scopedURL:accessed ? url : nil];
            }
            if (accessed) [url stopAccessingSecurityScopedResource];
        }
    }

    NSString *fallbackPath = [defaults stringForKey:kGameDataPathKey];
    if (fallbackPath.length > 0 && HSIsValidGameDataPath(fallbackPath)) {
        return [[HSGameLocation alloc] initWithPath:fallbackPath scopedURL:nil];
    }
    return nil;
}
} // namespace

@interface HSGameLocation ()
@property(nonatomic, assign) BOOL accessing;
@end

@implementation HSGameLocation

- (instancetype)initWithPath:(NSString *)path scopedURL:(nullable NSURL *)scopedURL {
    self = [super init];
    if (self) {
        _path = [path copy];
        _scopedURL = scopedURL;
        _accessing = (scopedURL != nil);
    }
    return self;
}

- (void)stopAccessing {
    if (self.accessing && self.scopedURL) {
        [self.scopedURL stopAccessingSecurityScopedResource];
        self.accessing = NO;
    }
}

- (void)dealloc {
    [self stopAccessing];
}

@end

BOOL HSIsValidGameDataPath(NSString *path) {
    if (path.length == 0) return NO;
    NSString *resolved = [path stringByResolvingSymlinksInPath];
    NSFileManager *fm = [NSFileManager defaultManager];
    BOOL isDir = NO;
    if (![fm fileExistsAtPath:resolved isDirectory:&isDir]) return NO;
    if (!isDir) {
        return [[resolved lowercaseString] hasSuffix:@".pfs"];
    }
    return DirectoryContainsPfs(resolved);
}

HSGameLocation * _Nullable HSPromptForGameDataDirectory(void) {
    for (;;) {
        NSOpenPanel *panel = [NSOpenPanel openPanel];
        panel.title = @"Select Hatsuyuki Sakura Game Folder";
        panel.message = @"Choose your read-only Hatsuyuki Sakura (2024 FHD) folder containing hatsuyuki.pfs.";
        panel.prompt = @"Select Game Folder";
        panel.canChooseFiles = NO;
        panel.canChooseDirectories = YES;
        panel.allowsMultipleSelection = NO;
        panel.canCreateDirectories = NO;

        const NSModalResponse response = [panel runModal];
        if (response != NSModalResponseOK || !panel.URL) {
            return nil;
        }

        NSURL *selected = panel.URL;
        if (HSIsValidGameDataPath(selected.path)) {
            SaveBookmarkForURL(selected);
            return [[HSGameLocation alloc] initWithPath:selected.path scopedURL:nil];
        }

        NSAlert *alert = [[NSAlert alloc] init];
        alert.alertStyle = NSAlertStyleWarning;
        alert.messageText = @"Game Data Not Found";
        alert.informativeText =
            @"The selected folder does not contain hatsuyuki.pfs (or another .pfs archive). "
            @"Please choose the folder containing your DRM-free copy of Hatsuyuki Sakura.";
        [alert addButtonWithTitle:@"Choose Again"];
        [alert addButtonWithTitle:@"Cancel"];
        if ([alert runModal] != NSAlertFirstButtonReturn) {
            return nil;
        }
    }
}

HSGameLocation * _Nullable HSResolveGameDataDirectory(NSString * _Nullable cliPath,
                                                      BOOL promptIfMissing) {
    // (a) CLI argument or HATSUYUKI_DATA_DIR environment variable
    if (cliPath.length > 0 && HSIsValidGameDataPath(cliPath)) {
        return [[HSGameLocation alloc] initWithPath:[cliPath stringByResolvingSymlinksInPath]
                                          scopedURL:nil];
    }
    NSString *envPath = NSProcessInfo.processInfo.environment[@"HATSUYUKI_DATA_DIR"];
    if (envPath.length > 0 && HSIsValidGameDataPath(envPath)) {
        return [[HSGameLocation alloc] initWithPath:[envPath stringByResolvingSymlinksInPath]
                                          scopedURL:nil];
    }

    // (b) Contents/Resources/game symlink or directory inside the .app bundle
    NSString *resourcePath = [NSBundle mainBundle].resourcePath;
    if (resourcePath.length > 0) {
        NSString *bundledGame = [resourcePath stringByAppendingPathComponent:@"game"];
        if (HSIsValidGameDataPath(bundledGame)) {
            return [[HSGameLocation alloc]
                initWithPath:[bundledGame stringByResolvingSymlinksInPath]
                   scopedURL:nil];
        }
    }

    // (c) Saved user bookmark in NSUserDefaults
    HSGameLocation *bookmarked = RestoreSavedBookmark();
    if (bookmarked) {
        return bookmarked;
    }

    // (d) First-launch NSOpenPanel prompt
    if (promptIfMissing) {
        return HSPromptForGameDataDirectory();
    }
    return nil;
}

NSString * _Nullable HSEnsureSaveDirectory(NSString * _Nullable cliSaveDir) {
    NSString *target = nil;
    if (cliSaveDir.length > 0) {
        target = [cliSaveDir stringByExpandingTildeInPath];
    } else {
        NSArray<NSString *> *dirs = NSSearchPathForDirectoriesInDomains(
            NSApplicationSupportDirectory, NSUserDomainMask, YES);
        if (dirs.count == 0) return nil;
        target = [dirs.firstObject stringByAppendingPathComponent:kSaveDirFolderName];
    }

    NSFileManager *fm = [NSFileManager defaultManager];
    NSError *err = nil;
    NSDictionary *attrs = @{NSFilePosixPermissions: @(0700)};
    if (![fm createDirectoryAtPath:target
            withIntermediateDirectories:YES
                             attributes:attrs
                                  error:&err]) {
        NSLog(@"HatsuyukiSakura: failed to create save directory %@: %@", target, err);
        return nil;
    }
    // Enforce 0700 even if the directory already existed with looser mode.
    ::chmod(target.fileSystemRepresentation, 0700);
    return target;
}
