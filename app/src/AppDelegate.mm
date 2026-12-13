#define GL_SILENCE_DEPRECATION 1
#import "AppDelegate.h"
#import "GameView.h"
#import "Paths.h"

#include <algorithm>
#include <cmath>
#include <memory>

@interface HSAppDelegate () {
    hs::LaunchOptions _options;
    std::unique_ptr<hs::EngineHost> _engine;
    NSWindow *_window;
    HSGameView *_view;
    HSGameLocation *_gameLocation;
    NSString *_saveDir;
    BOOL _occluded;
    BOOL _minimized;
    BOOL _hidden;
    BOOL _sleeping;
    int _exitCode;
}
@end

@implementation HSAppDelegate

- (instancetype)initWithOptions:(const hs::LaunchOptions &)options {
    self = [super init];
    if (self) {
        _options = options;
        _engine = std::make_unique<hs::EngineHost>();
        _engine->ConfigureAutomation(_options);
        _occluded = NO;
        _minimized = NO;
        _hidden = NO;
        _sleeping = NO;
        _exitCode = 0;
    }
    return self;
}

- (int)exitCode {
    return _exitCode;
}

- (void)buildMenuBar {
    NSMenu *mainMenu = [[NSMenu alloc] initWithTitle:@""];

    // 1. Application Menu
    NSMenuItem *appMenuItem = [[NSMenuItem alloc] init];
    NSMenu *appMenu = [[NSMenu alloc] initWithTitle:@"Hatsuyuki Sakura"];
    [appMenu addItemWithTitle:@"About Hatsuyuki Sakura"
                       action:@selector(showAbout:)
                keyEquivalent:@""];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Hide Hatsuyuki Sakura"
                       action:@selector(hide:)
                keyEquivalent:@"h"];
    NSMenuItem *hideOthers = [appMenu addItemWithTitle:@"Hide Others"
                                                action:@selector(hideOtherApplications:)
                                         keyEquivalent:@"h"];
    hideOthers.keyEquivalentModifierMask =
        NSEventModifierFlagCommand | NSEventModifierFlagOption;
    [appMenu addItemWithTitle:@"Show All"
                       action:@selector(unhideAllApplications:)
                keyEquivalent:@""];
    [appMenu addItem:[NSMenuItem separatorItem]];
    [appMenu addItemWithTitle:@"Quit Hatsuyuki Sakura"
                       action:@selector(terminate:)
                keyEquivalent:@"q"];
    appMenuItem.submenu = appMenu;
    [mainMenu addItem:appMenuItem];

    // 2. File Menu
    NSMenuItem *fileMenuItem = [[NSMenuItem alloc] init];
    NSMenu *fileMenu = [[NSMenu alloc] initWithTitle:@"File"];
    NSMenuItem *openSaveItem = [fileMenu addItemWithTitle:@"Open Save Folder in Finder"
                                                   action:@selector(openSaveFolder:)
                                            keyEquivalent:@""];
    openSaveItem.target = self;
    NSMenuItem *selectGameItem = [fileMenu addItemWithTitle:@"Select Game Data Folder…"
                                                     action:@selector(selectGameDataFolder:)
                                              keyEquivalent:@"o"];
    selectGameItem.target = self;
    fileMenuItem.submenu = fileMenu;
    [mainMenu addItem:fileMenuItem];

    // 3. View Menu
    NSMenuItem *viewMenuItem = [[NSMenuItem alloc] init];
    NSMenu *viewMenu = [[NSMenu alloc] initWithTitle:@"View"];
    NSMenuItem *fsItem = [viewMenu addItemWithTitle:@"Toggle Full Screen"
                                             action:@selector(toggleFullScreen:)
                                      keyEquivalent:@"f"];
    fsItem.keyEquivalentModifierMask =
        NSEventModifierFlagControl | NSEventModifierFlagCommand;
    [viewMenu addItem:[NSMenuItem separatorItem]];
    NSMenuItem *preset720 = [viewMenu addItemWithTitle:@"720p (1280×720)"
                                                action:@selector(resizeTo720p:)
                                         keyEquivalent:@"1"];
    preset720.target = self;
    NSMenuItem *preset1080 = [viewMenu addItemWithTitle:@"1080p (1920×1080)"
                                                 action:@selector(resizeTo1080p:)
                                          keyEquivalent:@"2"];
    preset1080.target = self;
    viewMenuItem.submenu = viewMenu;
    [mainMenu addItem:viewMenuItem];

    // 4. Window Menu
    NSMenuItem *windowMenuItem = [[NSMenuItem alloc] init];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"Window"];
    [windowMenu addItemWithTitle:@"Minimize"
                          action:@selector(performMiniaturize:)
                   keyEquivalent:@"m"];
    [windowMenu addItemWithTitle:@"Zoom"
                          action:@selector(performZoom:)
                   keyEquivalent:@""];
    windowMenuItem.submenu = windowMenu;
    [mainMenu addItem:windowMenuItem];
    NSApp.windowsMenu = windowMenu;

    // 5. Help Menu
    NSMenuItem *helpMenuItem = [[NSMenuItem alloc] init];
    NSMenu *helpMenu = [[NSMenu alloc] initWithTitle:@"Help"];
    NSMenuItem *controlsItem = [helpMenu addItemWithTitle:@"Controls & Shortcuts…"
                                                   action:@selector(showControlsHelp:)
                                            keyEquivalent:@"?"];
    controlsItem.target = self;
    helpMenuItem.submenu = helpMenu;
    [mainMenu addItem:helpMenuItem];
    NSApp.helpMenu = helpMenu;

    NSApp.mainMenu = mainMenu;
}

- (NSSize)fitted16x9SizeForTarget:(NSSize)target {
    NSScreen *screen = _window.screen ?: [NSScreen mainScreen];
    NSRect visible = screen ? screen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    // Reserve modest chrome allowance for the window title bar.
    const CGFloat maxW = std::max<CGFloat>(640.0, visible.size.width - 32.0);
    const CGFloat maxH = std::max<CGFloat>(360.0, visible.size.height - 64.0);
    const CGFloat scale = std::min<CGFloat>(1.0, std::min(maxW / target.width, maxH / target.height));
    return NSMakeSize(std::floor(target.width * scale), std::floor(target.height * scale));
}

- (void)applyPauseState {
    if (!_engine || !_view) return;
    if (_engine->HasScriptedRun()) return;

    const BOOL pauseLoop = _occluded || _minimized || _hidden || _sleeping;
    const BOOL pauseAudio = _minimized || _hidden || _sleeping;

    _engine->SetAudioPaused(pauseAudio == YES);
    _engine->SetClockPaused(pauseLoop == YES);
    if (pauseLoop) {
        [_view stopDisplayLoop];
    } else {
        [_view requestRedraw];
        [_view startDisplayLoop];
    }
}

- (void)stopRunLoopForAutomation {
    _engine->FinishAutomation();
    _exitCode = _engine->ExitCode();
    [NSApp stop:nil];
    [NSApp postEvent:[NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                        location:NSZeroPoint
                                   modifierFlags:0
                                       timestamp:0
                                    windowNumber:0
                                         context:nil
                                         subtype:0
                                           data1:0
                                           data2:0]
             atStart:NO];
}

- (void)showFatalError:(NSString *)title message:(NSString *)message {
    if (_engine && _engine->HasScriptedRun()) {
        NSLog(@"HatsuyukiSakura ERROR [%@]: %@", title, message);
        _exitCode = 1;
        return;
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.alertStyle = NSAlertStyleCritical;
    alert.messageText = title;
    alert.informativeText = message;
    [alert addButtonWithTitle:@"Quit"];
    [alert runModal];
}

- (BOOL)openEngineWithLocation:(HSGameLocation *)location {
    if (!location || !location.path.length) return NO;
    const std::string gamePath = location.path.fileSystemRepresentation;
    const std::string savePath = _saveDir.fileSystemRepresentation;
    if (!_engine->Open(gamePath, _options.os_id, savePath)) {
        return NO;
    }
    if (_gameLocation && _gameLocation != location) {
        [_gameLocation stopAccessing];
    }
    _gameLocation = location;
    return YES;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    (void)notification;
    [self buildMenuBar];

    NSString *cliSave = _options.save_dir.empty()
                            ? nil
                            : [NSString stringWithUTF8String:_options.save_dir.c_str()];
    _saveDir = HSEnsureSaveDirectory(cliSave);
    if (!_saveDir) {
        [self showFatalError:@"Save Directory Error"
                     message:@"Could not create ~/Library/Application Support/HatsuyukiSakura/."];
        [NSApp terminate:nil];
        return;
    }

    NSString *cliGame = _options.game_path.empty()
                            ? nil
                            : [NSString stringWithUTF8String:_options.game_path.c_str()];
    HSGameLocation *loc = HSResolveGameDataDirectory(cliGame, !_engine->HasScriptedRun());
    if (!loc) {
        if (_engine->HasScriptedRun()) {
            _exitCode = 1;
            [self stopRunLoopForAutomation];
        } else {
            [NSApp terminate:nil];
        }
        return;
    }

    if (![self openEngineWithLocation:loc]) {
        [self showFatalError:@"Failed to Open Game Data"
                     message:[NSString stringWithFormat:
                                           @"Could not open Artemis pack chain in:\n%@",
                                           loc.path]];
        if (_engine->HasScriptedRun()) {
            _exitCode = 1;
            [self stopRunLoopForAutomation];
        } else {
            [NSApp terminate:nil];
        }
        return;
    }

    const NSSize initialSize = [self fitted16x9SizeForTarget:NSMakeSize(1280.0, 720.0)];
    const NSRect contentRect = NSMakeRect(0.0, 0.0, initialSize.width, initialSize.height);
    const NSWindowStyleMask style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                    NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable;

    _window = [[NSWindow alloc] initWithContentRect:contentRect
                                          styleMask:style
                                            backing:NSBackingStoreBuffered
                                              defer:NO];
    _window.title = @"Hatsuyuki Sakura";
    _window.backgroundColor = [NSColor blackColor];
    _window.delegate = self;
    _window.contentAspectRatio = NSMakeSize(16.0, 9.0);
    _window.contentMinSize = NSMakeSize(640.0, 360.0);
    _window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    _window.acceptsMouseMovedEvents = YES;

    NSOpenGLPixelFormatAttribute attrs[] = {
        NSOpenGLPFADoubleBuffer,
        NSOpenGLPFAAccelerated,
        NSOpenGLPFAColorSize, 24,
        NSOpenGLPFAAlphaSize, 8,
        NSOpenGLPFAOpenGLProfile, NSOpenGLProfileVersionLegacy,
        0
    };
    NSOpenGLPixelFormat *pixelFormat = [[NSOpenGLPixelFormat alloc] initWithAttributes:attrs];
    if (!pixelFormat) {
        [self showFatalError:@"OpenGL Error"
                     message:@"Failed to create hardware-accelerated OpenGL pixel format."];
        [NSApp terminate:nil];
        return;
    }

    _view = [[HSGameView alloc] initWithFrame:contentRect
                                  pixelFormat:pixelFormat
                                       engine:_engine.get()];
    __weak HSAppDelegate *weakSelf = self;
    _view.onExitRequested = ^{
        HSAppDelegate *strongSelf = weakSelf;
        if (!strongSelf) return;
        if (strongSelf->_engine->HasScriptedRun() || strongSelf->_engine->ExitCode() != 0) {
            [strongSelf stopRunLoopForAutomation];
        } else {
            [NSApp terminate:nil];
        }
    };

    _window.contentView = _view;
    [_window makeFirstResponder:_view];
    [_window center];
    [_window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];

    NSNotificationCenter *wsCenter = [NSWorkspace sharedWorkspace].notificationCenter;
    [wsCenter addObserver:self
                 selector:@selector(workspaceWillSleep:)
                     name:NSWorkspaceWillSleepNotification
                   object:nil];
    [wsCenter addObserver:self
                 selector:@selector(workspaceDidWake:)
                     name:NSWorkspaceDidWakeNotification
                   object:nil];

    [_view startDisplayLoop];
}

// ---- Menu Actions ----

- (void)showAbout:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Hatsuyuki Sakura";
    alert.informativeText =
        @"Native Apple Silicon (arm64) macOS port powered by SIRENA-Core/artemis-compat.\n\n"
        @"Save files are stored in:\n~/Library/Application Support/HatsuyukiSakura/";
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
}

- (void)openSaveFolder:(id)sender {
    (void)sender;
    if (!_saveDir) return;
    NSURL *url = [NSURL fileURLWithPath:_saveDir isDirectory:YES];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)selectGameDataFolder:(id)sender {
    (void)sender;
    const BOOL wasPaused = _minimized || _hidden || _sleeping;
    [_view stopDisplayLoop];
    _engine->SetClockPaused(true);
    _engine->SetAudioPaused(true);

    HSGameLocation *newLoc = HSPromptForGameDataDirectory();
    if (newLoc) {
        [_view makeGLContextCurrent];
        if (![self openEngineWithLocation:newLoc]) {
            [self showFatalError:@"Failed to Open Game Data"
                         message:[NSString stringWithFormat:
                                               @"Could not open Artemis pack chain in:\n%@",
                                               newLoc.path]];
        }
    }

    if (!wasPaused) {
        _engine->SetAudioPaused(false);
        _engine->SetClockPaused(false);
        [_view requestRedraw];
        [_view startDisplayLoop];
    }
}

- (void)resizeWindowToPreset:(NSSize)target {
    if (!_window) return;
    if (_window.styleMask & NSWindowStyleMaskFullScreen) {
        [_window toggleFullScreen:nil];
    }
    const NSSize fitted = [self fitted16x9SizeForTarget:target];
    [_window setContentSize:fitted];
    [_window center];
    [_view requestRedraw];
}

- (void)resizeTo720p:(id)sender {
    (void)sender;
    [self resizeWindowToPreset:NSMakeSize(1280.0, 720.0)];
}

- (void)resizeTo1080p:(id)sender {
    (void)sender;
    [self resizeWindowToPreset:NSMakeSize(1920.0, 1080.0)];
}

- (void)showControlsHelp:(id)sender {
    (void)sender;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Controls & Shortcuts";
    alert.informativeText =
        @"Mouse:\n"
        @"  Left Click — Advance / Select\n"
        @"  Right Click — Menu / Cancel\n"
        @"  Scroll Up / Down — Backlog / Advance\n\n"
        @"Keyboard:\n"
        @"  Enter / Z — Advance / Confirm\n"
        @"  Esc — Menu / Back\n"
        @"  Space / Backspace / X — Hide Message Box / Back\n"
        @"  Hold Control — Fast Skip\n"
        @"  Arrow Keys / Page Up & Down — Navigation & Backlog\n"
        @"  F1–F12 — Voice, Auto, Skip, QSave/QLoad, Save/Load, Backlog, Config, Title\n\n"
        @"Window:\n"
        @"  ⌃⌘F — Toggle Full Screen   |   ⌘1 / ⌘2 — 720p / 1080p";
    [alert addButtonWithTitle:@"OK"];
    [alert runModal];
}

// ---- Lifecycle & Window Delegate ----

- (void)windowDidChangeOcclusionState:(NSNotification *)notification {
    (void)notification;
    if (!_window) return;
    _occluded = ((_window.occlusionState & NSWindowOcclusionStateVisible) == 0);
    [self applyPauseState];
}

- (void)windowWillMiniaturize:(NSNotification *)notification {
    (void)notification;
    _minimized = YES;
    [self applyPauseState];
}

- (void)windowDidDeminiaturize:(NSNotification *)notification {
    (void)notification;
    _minimized = NO;
    [self applyPauseState];
}

- (void)windowDidResignKey:(NSNotification *)notification {
    (void)notification;
    if (_engine) _engine->ReleaseModifierKeys();
}

- (void)windowDidChangeScreen:(NSNotification *)notification {
    (void)notification;
    [_view updateDisplayForWindowScreen];
    [_view requestRedraw];
}

- (void)windowDidEnterFullScreen:(NSNotification *)notification {
    (void)notification;
    [_view requestRedraw];
}

- (void)windowDidExitFullScreen:(NSNotification *)notification {
    (void)notification;
    [_view requestRedraw];
}

- (void)applicationDidHide:(NSNotification *)notification {
    (void)notification;
    _hidden = YES;
    [self applyPauseState];
}

- (void)applicationDidUnhide:(NSNotification *)notification {
    (void)notification;
    _hidden = NO;
    [self applyPauseState];
}

- (void)workspaceWillSleep:(NSNotification *)notification {
    (void)notification;
    _sleeping = YES;
    [self applyPauseState];
}

- (void)workspaceDidWake:(NSNotification *)notification {
    (void)notification;
    _sleeping = NO;
    [self applyPauseState];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    (void)sender;
    return YES;
}

- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)sender {
    (void)sender;
    if (_engine && _engine->HasScriptedRun()) {
        [self stopRunLoopForAutomation];
        return NSTerminateCancel;
    }
    return NSTerminateNow;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    (void)notification;
    [[NSWorkspace sharedWorkspace].notificationCenter removeObserver:self];
    [_view stopDisplayLoop];
    if (_view) {
        [_view makeGLContextCurrent];
    }
    if (_engine) {
        _engine->FinishAutomation();
        _exitCode = _engine->ExitCode();
        _engine->Shutdown();
    }
    [_gameLocation stopAccessing];
    _gameLocation = nil;
}

@end
