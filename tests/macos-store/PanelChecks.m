// Runs only on the disposable hosted Mac. Spotlight and other launchers type into a panel while
// another app stays active. Show such a panel over the given app and check that the registered
// shortcuts move the cursor in the panel, where the keyboard is, and not in the app behind it.
#import "../../macos/StoreHotKeys.h"

@interface KeyPanel : NSPanel
@end
@implementation KeyPanel
- (BOOL)canBecomeKeyWindow { return YES; }
@end

static void pump(NSTimeInterval seconds) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (until.timeIntervalSinceNow > 0) {
        NSEvent *event = [NSApp nextEventMatchingMask:NSEventMaskAny untilDate:until
                                               inMode:NSDefaultRunLoopMode dequeue:YES];
        if (event) [NSApp sendEvent:event];
    }
}

static void keyEvent(CGKeyCode code, BOOL down, CGEventFlags flags, BOOL modifier) {
    CGEventRef event = CGEventCreateKeyboardEvent(NULL, code, down);
    if (modifier) CGEventSetType(event, kCGEventFlagsChanged);
    CGEventSetFlags(event, flags);
    CGEventPost(kCGHIDEventTap, event);
    CFRelease(event);
    pump(0.04);
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        NSDictionary *env = NSProcessInfo.processInfo.environment;
        if (argc != 2 || ![env[@"GITHUB_ACTIONS"] isEqual:@"true"] ||
            ![env[@"RUNNER_ENVIRONMENT"] isEqual:@"github-hosted"] || !CGPreflightPostEventAccess()) return 77;
        NSString *behind = @(argv[1]);
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        KeyPanel *panel = [[KeyPanel alloc] initWithContentRect:NSMakeRect(200, 400, 640, 200)
            styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
        panel.level = NSFloatingWindowLevel;
        NSTextView *text = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 640, 200)];
        text.font = [NSFont monospacedSystemFontOfSize:15 weight:NSFontWeightRegular];
        NSString *sample = @"alpha bravo charlie\nsecond line here\nthird line here";
        text.string = sample;
        panel.contentView = text;
        [panel makeKeyAndOrderFront:nil];
        [panel makeFirstResponder:text];
        BOOL (^ready)(void) = ^BOOL {
            return panel.isKeyWindow && [NSWorkspace.sharedWorkspace.frontmostApplication.bundleIdentifier isEqual:behind];
        };
        for (int i = 0; i < 50 && !ready(); ++i) pump(0.2);
        if (!ready()) { fprintf(stderr, "The panel did not take the keyboard over %s\n", argv[1]); return 2; }
        StoreHotKeys *navigation = [StoreHotKeys new];
        if ([navigation registerShortcuts] != noErr) return 1;
        const NSUInteger expected[] = {28, 46, 30, 9, 20, 36, 27, 31};
        int failures = 0;
        for (NSUInteger i = 0; i < bindingCount; ++i) {
            text.selectedRange = NSMakeRange(29, 0);
            if (!ready()) { fprintf(stderr, "The panel lost the keyboard\n"); return 2; }
            keyEvent(kVK_Option, YES, kCGEventFlagMaskAlternate, YES);
            keyEvent(bindings[i].input, YES, kCGEventFlagMaskAlternate, NO);
            keyEvent(bindings[i].input, NO, kCGEventFlagMaskAlternate, NO);
            keyEvent(kVK_Option, NO, 0, YES);
            pump(0.1);
            BOOL moved = NSEqualRanges(text.selectedRange, NSMakeRange(expected[i], 0)) && [text.string isEqual:sample];
            printf("Shortcut %lu in the panel: cursor at %lu, expected %lu %s\n", (unsigned long)i + 1,
                   (unsigned long)text.selectedRange.location, (unsigned long)expected[i], moved ? "PASS" : "FAIL");
            if (!moved) ++failures;
        }
        [navigation unregisterShortcuts];
        return failures ? 1 : 0;
    }
}
