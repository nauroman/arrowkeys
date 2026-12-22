#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import <ApplicationServices/ApplicationServices.h>
#import <ServiceManagement/ServiceManagement.h>
#include <signal.h>

#import "Navigation.h"
static bool held[bindingCount];
static CFMachPortRef tap;

static NSString *const loginSetupKey = @"OpenAtLoginConfigured";

static NSString *const setupShownKey = @"AccessibilitySetupShownForBuild";
static NSString *const trustedBuildKey = @"AccessibilityTrustedBuild";
static NSString *const trustedAdHocKey = @"AccessibilityTrustedBuildAdHoc";
static NSString *const projectPage = @"https://nauroman.github.io/arrowkeys/";

static void rememberAccess(NSUserDefaults *defaults, NSString *build, BOOL adHoc) {
    if ([[defaults stringForKey:trustedBuildKey] isEqualToString:build] && [defaults boolForKey:trustedAdHocKey] == adHoc) return;
    [defaults setObject:build forKey:trustedBuildKey];
    [defaults setBool:adHoc forKey:trustedAdHocKey];
}

// Offer setup once per build that never had access. A build that had access lost it on purpose
// or is only briefly unconfirmed, as right after login, so it never shows the guide by itself.
static BOOL offerAccessibilitySetup(NSUserDefaults *defaults, NSString *build, BOOL trusted) {
    if (trusted || [[defaults stringForKey:setupShownKey] isEqualToString:build] ||
        [[defaults stringForKey:trustedBuildKey] isEqualToString:build])
        return NO;
    [defaults setObject:build forKey:setupShownKey];
    return YES;
}

// macOS ties an ad hoc build's access to that exact build, yet keeps showing its switch as on
// after an update. On a new build's first launch, before any access check, clear that entry
// unless access came from a Developer ID build, whose access carries over to this one. The first
// check then lists ArrowKeys again, switched off, so the guide matches what users see.
static BOOL shouldClearAccessibilityEntry(NSUserDefaults *defaults, NSString *build, BOOL adHoc) {
    NSString *trustedBuild = [defaults stringForKey:trustedBuildKey];
    if ([[defaults stringForKey:setupShownKey] isEqualToString:build] || [trustedBuild isEqualToString:build]) return NO;
    return adHoc || !trustedBuild || [defaults boolForKey:trustedAdHocKey];
}

static BOOL clearAccessibilityEntry(NSString *bundleID) {
    NSTask *task = [NSTask new];
    task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/tccutil"];
    task.arguments = @[@"reset", @"Accessibility", bundleID];
    task.standardOutput = task.standardError = NSFileHandle.fileHandleWithNullDevice;
    if (![task launchAndReturnError:NULL]) return NO;
    [task waitUntilExit];
    return task.terminationStatus == 0;
}

static void configureLoginDefault(NSUserDefaults *defaults, SMAppServiceStatus status, BOOL (^registerItem)(void)) {
    if ([defaults boolForKey:loginSetupKey]) return;
    // Once configured, macOS owns the setting, including changes in System Settings.
    if (status == SMAppServiceStatusEnabled || status == SMAppServiceStatusRequiresApproval || registerItem())
        [defaults setBool:YES forKey:loginSetupKey];
}

// Why Caps Lock goes back to normal for now, or nil. Its assignment covers the whole Mac, so it
// would follow a fast user switch into the other user's session. And while a password field has
// the keyboard, macOS hides keys from event taps: Caps Lock + J would type an Option character.
static NSString *pauseReason(BOOL onConsole, BOOL secureInput) {
    if (!onConsole) return @"Paused while another user is active";
    return secureInput ? @"Paused during secure keyboard entry" : nil;
}

static BOOL sessionOnConsole(void) {
    NSDictionary *session = CFBridgingRelease(CGSessionCopyCurrentDictionary());
    return !session || [session[(__bridge NSString *)kCGSessionOnConsoleKey] boolValue];
}

static CGEventRef translate(CGEventTapProxy proxy, CGEventType type, CGEventRef event, void *context) {
    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        memset(held, 0, sizeof(held));
        if (tap) CGEventTapEnable(tap, true);
        return event;
    }
    if (type != kCGEventKeyDown && type != kCGEventKeyUp) return event;
    int64_t code = CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    CGEventFlags flags = CGEventGetFlags(event);
    const CGEventFlags modifiers = kCGEventFlagMaskAlternate | kCGEventFlagMaskCommand |
        kCGEventFlagMaskShift | kCGEventFlagMaskControl | kCGEventFlagMaskSecondaryFn;
    for (size_t i = 0; i < sizeof(bindings) / sizeof(bindings[0]); ++i) {
        if (bindings[i].input != code) continue;
        if (type == kCGEventKeyDown && !CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat))
            held[i] = (flags & modifiers) == kCGEventFlagMaskAlternate;
        if (!held[i]) break;
        if (type == kCGEventKeyUp) held[i] = false;
        setNavigationArrow(event, bindings[i], flags);
        break;
    }
    return event;
}

#ifndef ARROWKEYS_TEST
#import "KeyboardMapping.h"
#import "BundleRemoval.h"
#import "Updater.h"
#import <Security/Security.h>

static BOOL isAdHocSigned(void) {
    SecCodeRef code = NULL;
    CFDictionaryRef info = NULL;
    if (SecCodeCopySelf(kSecCSDefaultFlags, &code) != errSecSuccess) return NO;
    OSStatus status = SecCodeCopySigningInformation((SecStaticCodeRef)code, kSecCSSigningInformation, &info);
    CFRelease(code);
    if (status != errSecSuccess) return NO;
    NSDictionary *signing = CFBridgingRelease(info);
    return ([signing[(__bridge NSString *)kSecCodeInfoFlags] unsignedIntValue] & kSecCodeSignatureAdhoc) != 0;
}
@interface Controller : NSObject <NSApplicationDelegate, NSMenuDelegate>
@property(strong) KeyboardMapping *keyboards;
@property(strong) NSStatusItem *item;
@property(strong) NSMenuItem *status;
@property(strong) NSMenuItem *login;
@property(strong) NSAlert *accessibilityHelp;
@property(strong) Updater *updater;
@property(strong) dispatch_source_t bundleWatcher;
@property(strong) dispatch_source_t termination;
@property(copy) NSString *build;
@property BOOL adHoc;
@property BOOL staleEntryCleared;
@property NSInteger quickChecks;
@end
@implementation Controller
- (void)disconnect {
    if (tap) {
        CGEventTapEnable(tap, false);
        CFMachPortInvalidate(tap);
        CFRelease(tap);
        tap = NULL;
    }
    memset(held, 0, sizeof(held));
    [self.keyboards restore];
}
- (void)connect {
    if (!AXIsProcessTrusted()) {
        [self disconnect];
        self.status.title = @"Set Up Accessibility…";
        self.status.action = @selector(showAccessibilitySetup:);
        return;
    }
    self.status.action = nil;
    rememberAccess(NSUserDefaults.standardUserDefaults, self.build, self.adHoc);
    if (self.accessibilityHelp) [self dismissAccessibilitySetup:nil];
    if (tap && (!CFMachPortIsValid(tap) || !CGEventTapIsEnabled(tap))) {
        [self disconnect];
    }
    if (!tap) {
        CGEventMask keys = CGEventMaskBit(kCGEventKeyDown) | CGEventMaskBit(kCGEventKeyUp);
        tap = CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap, kCGEventTapOptionDefault,
                               keys, translate, NULL);
        if (tap) {
            CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(NULL, tap, 0);
            CFRunLoopAddSource(CFRunLoopGetMain(), source, kCFRunLoopCommonModes);
            CFRelease(source);
        }
    }
    if (!tap) {
        [self.keyboards restore];
        self.status.title = @"Keyboard connection unavailable — retrying";
        return;
    }
    NSString *paused = pauseReason(sessionOnConsole(), IsSecureEventInputEnabled());
    if (paused) {
        memset(held, 0, sizeof(held));
        [self.keyboards restore];
        self.status.title = paused;
        [self resumeAfterSecureInput];
        return;
    }
    self.quickChecks = 240;
    if ([self.keyboards refresh]) {
        self.status.title = self.keyboards.status;
        if (self.keyboards.changedKeyboards) self.status.action = @selector(reclaimCapsLock:);
        return;
    }
    self.status.title = self.keyboards.connectedKeyboards ? @"Could not configure a keyboard" : @"Waiting for a keyboard";
    [self.keyboards restore];
}
// macOS doesn't announce the end of secure entry. Look often for its first minute, so navigation is
// back right after a password. An app that keeps it on longer waits for the regular check.
- (void)resumeAfterSecureInput {
    SEL again = @selector(resumeAfterSecureInput);
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:again object:nil];
    if (!sessionOnConsole()) return;
    if (!IsSecureEventInputEnabled()) [self connect];
    else if (self.quickChecks > 0) {
        self.quickChecks--;
        [self performSelector:again withObject:nil afterDelay:0.25];
    }
}
- (void)reclaimCapsLock:(id)sender {
    [self.keyboards reclaim];
    [self connect];
}
- (void)applicationWillTerminate:(NSNotification *)notification {
    if (self.bundleWatcher) dispatch_source_cancel(self.bundleWatcher);
    if (self.termination) dispatch_source_cancel(self.termination);
    [self disconnect];
}
- (void)dismissAccessibilitySetup:(id)sender {
    [self.accessibilityHelp.window orderOut:nil];
    self.accessibilityHelp = nil;
}
- (void)showAccessibilitySetup:(id)sender {
    if (!self.accessibilityHelp) {
        NSAlert *help = [NSAlert new];
        help.icon = NSApp.applicationIconImage;
        help.messageText = @"Allow ArrowKeys to move the cursor";
        NSString *steps = @"In Accessibility Settings, turn on ArrowKeys. If it is missing, click + and choose ArrowKeys from Applications. "
                          @"This window closes by itself as soon as ArrowKeys has access.";
        // Without a cleared entry, an earlier version's switch may still look on.
        help.informativeText = self.staleEntryCleared ? steps : [steps stringByAppendingString:
            @"\n\nAlready looks on? It belongs to an earlier ArrowKeys. Select ArrowKeys and click −. "
            @"Then click +, add ArrowKeys from Applications again and turn it on. If macOS asks, choose Quit & Reopen."];
        NSButton *open = [help addButtonWithTitle:@"Open Accessibility Settings"];
        open.target = self;
        open.action = @selector(access:);
        NSButton *later = [help addButtonWithTitle:@"Later"];
        later.target = self;
        later.action = @selector(dismissAccessibilitySetup:);
        later.keyEquivalent = @"\e";
        [help layout];
        // Wait behind System Settings instead of hiding, so the steps are still there if access fails.
        help.window.hidesOnDeactivate = NO;
        [help.window center];
        self.accessibilityHelp = help;
    }
    [NSApp activateIgnoringOtherApps:YES];
    [self.accessibilityHelp.window makeKeyAndOrderFront:nil];
}
- (void)access:(id)sender {
    // Never pass kAXTrustedCheckOptionPrompt. Its system alert stays on screen after access is
    // granted. AXIsProcessTrusted already lists ArrowKeys in Settings, and the guide closes itself.
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"]];
}
- (void)showProjectPage:(id)sender {
    [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:projectPage]];
}
- (void)accessMayHaveChanged:(NSNotification *)notification {
    // macOS updates the trust check just after it announces a change, so check again shortly.
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(connect) object:nil];
    [self performSelector:@selector(connect) withObject:nil afterDelay:0.25];
}
- (void)toggleLogin:(id)sender {
    SMAppService *service = SMAppService.mainAppService;
    NSError *error = nil;
    if (service.status == SMAppServiceStatusEnabled) [service unregisterAndReturnError:&error];
    else if (service.status == SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
    else [service registerAndReturnError:&error];
    if (error) [NSApp presentError:error];
    else [NSUserDefaults.standardUserDefaults setBool:YES forKey:loginSetupKey];
    [self menuNeedsUpdate:self.item.menu];
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    SMAppServiceStatus status = SMAppService.mainAppService.status;
    self.login.title = status == SMAppServiceStatusRequiresApproval ? @"Open at Login (Approval Required…)" : @"Open at Login";
    self.login.state = status == SMAppServiceStatusRequiresApproval ? NSControlStateValueMixed :
                       status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
}
- (void)offerSetupIfNeeded {
    [self connect];
    if (!offerAccessibilitySetup(NSUserDefaults.standardUserDefaults, self.build, AXIsProcessTrusted())) return;
    [self showAccessibilitySetup:nil];
}
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    self.build = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleVersion"];
    self.adHoc = isAdHocSigned();
    // macOS lists ArrowKeys in Accessibility Settings only on a process's first access check.
    if (shouldClearAccessibilityEntry(NSUserDefaults.standardUserDefaults, self.build, self.adHoc))
        self.staleEntryCleared = clearAccessibilityEntry(NSBundle.mainBundle.bundleIdentifier);
    // The journal lets a relaunch restore Caps Lock after a crash or a forced quit, which leave
    // the assignment in place until restart.
    self.keyboards = [[KeyboardMapping alloc] initWithRecoveryDefaults:NSUserDefaults.standardUserDefaults];
    [self.keyboards restore];
    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.item.button.image = menuBarIcon();
    self.item.button.imagePosition = NSImageOnly;
    [self.item.button setAccessibilityLabel:@"ArrowKeys"];
    self.item.button.toolTip = @"ArrowKeys";
    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"ArrowKeys"];
    menu.delegate = self;
    self.status = [menu addItemWithTitle:@"ArrowKeys" action:nil keyEquivalent:@""];
    self.status.target = self;
    [menu addItemWithTitle:@"Accessibility Settings…" action:@selector(access:) keyEquivalent:@""].target = self;
    self.login = [menu addItemWithTitle:@"Open at Login" action:@selector(toggleLogin:) keyEquivalent:@""];
    self.login.target = self;
    // The Developer ID build updates itself from GitHub releases; see Updater.h.
    self.updater = [Updater new];
    [self.updater start];
    if (self.updater.available)
        [menu addItemWithTitle:@"Check for Updates…" action:@selector(checkForUpdates:) keyEquivalent:@""].target = self.updater;
    [menu addItemWithTitle:@"About ArrowKeys…" action:@selector(showProjectPage:) keyEquivalent:@""].target = self;
    [menu addItemWithTitle:@"Quit ArrowKeys" action:@selector(terminate:) keyEquivalent:@"q"].target = NSApp;
    self.item.menu = menu;
    SMAppService *loginService = SMAppService.mainAppService;
    configureLoginDefault(NSUserDefaults.standardUserDefaults, loginService.status, ^BOOL {
        NSError *error = nil;
        if ([loginService registerAndReturnError:&error] || loginService.status == SMAppServiceStatusRequiresApproval ||
            error.code == kSMErrorLaunchDeniedByUser)
            return YES;
        NSLog(@"Open at Login registration failed: %@", error);
        return NO;
    });
    [self menuNeedsUpdate:menu];
    // A menu-bar process can outlive its on-disk bundle when it is moved or deleted.
    self.bundleWatcher = watchBundleRemoval(^{
        SMAppService *login = SMAppService.mainAppService;
        SMAppServiceStatus status = login.status;
        if (status == SMAppServiceStatusEnabled || status == SMAppServiceStatusRequiresApproval) {
            BOOL removed = [login unregisterAndReturnError:NULL];
            if (removed && status == SMAppServiceStatusEnabled)
                [NSUserDefaults.standardUserDefaults removeObjectForKey:loginSetupKey];
        }
        [NSApp terminate:nil];
    });
    // Quit normally on SIGTERM, as from kill or launchctl, so Caps Lock is restored.
    self.termination = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_main_queue());
    signal(SIGTERM, SIG_IGN);
    dispatch_source_set_event_handler(self.termination, ^{ [NSApp terminate:nil]; });
    dispatch_resume(self.termination);
    [self connect];
    [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *timer){ [self connect]; }];
    // Connect and close the guide as soon as access changes, the user returns, or leaves Settings.
    [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(accessMayHaveChanged:)
        name:@"com.apple.accessibility.api" object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(accessMayHaveChanged:)
        name:NSApplicationDidBecomeActiveNotification object:nil];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(accessMayHaveChanged:)
        name:NSWorkspaceDidActivateApplicationNotification object:nil];
    // Fast user switching: hand Caps Lock back, or take it again.
    for (NSNotificationName change in @[NSWorkspaceSessionDidResignActiveNotification, NSWorkspaceSessionDidBecomeActiveNotification])
        [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(accessMayHaveChanged:)
            name:change object:nil];
    // Right after login or installation, macOS can take a moment to confirm existing access.
    [self performSelector:@selector(offerSetupIfNeeded) withObject:nil afterDelay:3];
}
@end
int main(void) {
    @autoreleasepool {
        NSApplication *app = NSApplication.sharedApplication;
        __attribute__((objc_precise_lifetime)) Controller *controller = [Controller new];
        app.delegate = controller;
        [app run];
    }
    return 0;
}
#endif
