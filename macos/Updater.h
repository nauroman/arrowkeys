#import <Cocoa/Cocoa.h>
#import <Sparkle/Sparkle.h>

// Updates of the ArrowKeys downloaded from GitHub, by Sparkle. Once a day it reads the list of
// versions published with the newest release (SUFeedURL in Info.plist), which must carry the
// update key's signature (SURequireSignedFeed). A newer version is downloaded in the background,
// checked against the update key (SUPublicEDKey) before it is unpacked
// (SUVerifyUpdateBeforeExtraction), then for an intact Developer ID signature, and installed once
// nobody has used the computer for a while, or at quit. Nothing about the user or what they type
// is sent: only the request for that list and the download.
//
// Only a release build has a feed (packaging/build-mac.sh adds it to Developer ID builds). Ad hoc
// builds and the Mac App Store edition never update themselves.
@interface Updater : NSObject <SPUUpdaterDelegate>
// The build updates itself, and the menu offers "Check for Updates…".
@property(readonly) BOOL available;
- (void)start;
- (void)checkForUpdates:(id)sender;
@end

@implementation Updater {
    SPUStandardUpdaterController *_controller;
    void (^_installNow)(void);
    NSTimer *_idleTimer;
}

// Nobody typed or moved the mouse for this long: restarting ArrowKeys for an update can't cut into
// a key that is held down.
static const CFTimeInterval idleBeforeInstall = 5 * 60;

- (BOOL)available {
    return _controller != nil;
}

- (void)start {
    if (_controller || ![NSBundle.mainBundle objectForInfoDictionaryKey:@"SUFeedURL"]) return;
    _controller = [[SPUStandardUpdaterController alloc] initWithStartingUpdater:YES updaterDelegate:self userDriverDelegate:nil];
}

// Sparkle's own windows answer, so ArrowKeys comes forward first (it has no Dock icon).
- (void)checkForUpdates:(id)sender {
    [NSApp activateIgnoringOtherApps:YES];
    [_controller checkForUpdates:sender];
}

// A downloaded update would wait for ArrowKeys to quit, which it rarely does: install it as soon
// as the user is away instead. Sparkle quits ArrowKeys (which restores Caps Lock), installs the
// update and starts the new version.
- (BOOL)updater:(SPUUpdater *)updater willInstallUpdateOnQuit:(SUAppcastItem *)item
    immediateInstallationBlock:(void (^)(void))immediateInstallHandler {
    _installNow = [immediateInstallHandler copy];
    [_idleTimer invalidate];
    __weak Updater *weakSelf = self;
    _idleTimer = [NSTimer scheduledTimerWithTimeInterval:60 repeats:YES block:^(NSTimer *timer) {
        [weakSelf installIfIdle];
    }];
    return YES;
}

- (void)installIfIdle {
    CFTimeInterval idle = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState, kCGAnyInputEventType);
    if (idle < idleBeforeInstall || !_installNow) return;
    [_idleTimer invalidate];
    _idleTimer = nil;
    void (^install)(void) = _installNow;
    _installNow = nil;
    install();
}
@end
