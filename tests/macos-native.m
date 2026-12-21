#define ARROWKEYS_TEST
#import "../macos/ArrowKeys.m"
#import "../macos/KeyboardMapping.h"
#include <assert.h>

static void testAccessibilitySetup(void) {
    NSString *suite = [@"ArrowKeysTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    assert(offerAccessibilitySetup(defaults, @"112", NO));
    assert(!offerAccessibilitySetup(defaults, @"112", NO));
    assert(!offerAccessibilitySetup(defaults, @"113", YES));
    // A build that had access never asks by itself, as when macOS confirms access late after login.
    rememberAccess(defaults, @"113", YES);
    assert(!offerAccessibilitySetup(defaults, @"113", NO));
    // An update whose earlier grant no longer matches asks once.
    assert(offerAccessibilitySetup(defaults, @"114", NO));
    assert(!offerAccessibilitySetup(defaults, @"114", NO));
    [defaults removePersistentDomainForName:suite];
    puts("Accessibility setup appears once per build that never had access, including after an update.");
}

static void testStaleAccessibilityEntry(void) {
    NSString *suite = [@"ArrowKeysTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults = [[NSUserDefaults alloc] initWithSuiteName:suite];
    // A first installation, signed either way, starts from a clean entry.
    assert(shouldClearAccessibilityEntry(defaults, @"115", YES));
    assert(shouldClearAccessibilityEntry(defaults, @"115", NO));
    // Each new ad hoc build clears once, and never after it had access.
    rememberAccess(defaults, @"115", YES);
    assert(!shouldClearAccessibilityEntry(defaults, @"115", YES));
    assert(shouldClearAccessibilityEntry(defaults, @"116", YES));
    assert(offerAccessibilitySetup(defaults, @"116", NO));
    assert(!shouldClearAccessibilityEntry(defaults, @"116", YES));
    // The first Developer ID build replaces the ad hoc grant. Later ones keep the access.
    assert(shouldClearAccessibilityEntry(defaults, @"120", NO));
    rememberAccess(defaults, @"120", NO);
    assert(!shouldClearAccessibilityEntry(defaults, @"121", NO));
    [defaults removePersistentDomainForName:suite];
    puts("Cleared Accessibility entries only where an earlier ad hoc grant cannot match.");
}

static void testOpenAtLoginDefault(void) {
    NSString *suite = [@"ArrowKeysTests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *settings = [[NSUserDefaults alloc] initWithSuiteName:suite];
    __block unsigned calls = 0;
    BOOL (^enable)(void) = ^BOOL { ++calls; return YES; };
    configureLoginDefault(settings, SMAppServiceStatusNotRegistered, ^BOOL { return NO; });
    assert(![settings boolForKey:loginSetupKey]);
    configureLoginDefault(settings, SMAppServiceStatusNotRegistered, enable);
    assert(calls == 1 && [settings boolForKey:loginSetupKey]);
    // macOS reports NotRegistered again after the user turns off Open at Login.
    configureLoginDefault(settings, SMAppServiceStatusNotRegistered, enable);
    assert(calls == 1);
    for (NSNumber *prior in @[@(SMAppServiceStatusEnabled), @(SMAppServiceStatusRequiresApproval)]) {
        [settings removeObjectForKey:loginSetupKey];
        configureLoginDefault(settings, prior.integerValue, enable);
        assert(calls == 1 && [settings boolForKey:loginSetupKey]);
    }
    [settings removePersistentDomainForName:suite];
    puts("Open at Login defaults on once, preserves opt-outs and leaves approval to macOS.");
}

static void testKeyboardRestoration(void) {
    KeyboardMapping *mapping = [KeyboardMapping new];
    NSDictionary *capsToControl = @{sourceKey:@(caps), destinationKey:@(0x7000000e0)};
    NSDictionary *capsToOption = @{sourceKey:@(caps), destinationKey:@(option)};
    NSDictionary *other = @{sourceKey:@(0x70000003a), destinationKey:@(0x70000003b)};
    NSDictionary *newOther = @{sourceKey:@(0x70000003a), destinationKey:@(0x70000003c)};
    NSArray *before = @[capsToControl, other];
    __block NSArray *current = before;
    BOOL (^write)(NSArray *) = ^BOOL(NSArray *value) { current = [value copy]; return YES; };
    BOOL (^neverWrite)(NSArray *) = ^BOOL(NSArray *unused) { abort(); };
    assert([mapping updateKeyboard:@1 current:current restoring:NO write:write]);
    assert(([current isEqual:@[other, capsToOption]]));
    assert([mapping updateKeyboard:@1 current:current restoring:YES write:write]);
    assert([current isEqual:before]);
    // Reconnect after permission loss and retry a failed restore.
    assert([mapping updateKeyboard:@1 current:current restoring:NO write:write]);
    assert(([current isEqual:@[other, capsToOption]]));
    assert(![mapping updateKeyboard:@1 current:current restoring:YES write:^BOOL(NSArray *unused) { return NO; }]);
    // Preserve new unrelated assignments made after ArrowKeys launched.
    current = @[newOther, capsToOption];
    assert([mapping updateKeyboard:@1 current:current restoring:YES write:write]);
    assert(([current isEqual:@[newOther, capsToControl]]));
    // Do not overwrite a later user change to Caps on refresh or removal.
    assert([mapping updateKeyboard:@1 current:current restoring:NO write:write]);
    assert([mapping updateKeyboard:@1 current:@[newOther] restoring:NO write:neverWrite]);
    assert([mapping updateKeyboard:@1 current:@[newOther] restoring:YES write:neverWrite]);
    assert(mapping.changedKeyboards == 0);
    // The menu tells about such a change, and choosing its first line takes Caps Lock back.
    assert([mapping updateKeyboard:@4 current:@[] restoring:NO write:write]);
    assert([mapping.status isEqual:@"Navigation active"]);
    assert([mapping updateKeyboard:@4 current:@[capsToControl] restoring:NO write:neverWrite]);
    assert(mapping.changedKeyboards == 1 && [mapping.status isEqual:reclaimTitle]);
    assert([mapping updateKeyboard:@4 current:@[capsToControl] restoring:YES write:neverWrite]);
    assert(mapping.changedKeyboards == 0);
    assert([mapping updateKeyboard:@4 current:@[capsToControl] restoring:NO write:write]);
    assert(([current isEqual:@[capsToOption]]));
    assert([mapping updateKeyboard:@4 current:current restoring:YES write:write]);
    assert(([current isEqual:@[capsToControl]]));
    // A second keyboard already configured by its owner is never claimed.
    assert([mapping updateKeyboard:@2 current:@[capsToOption] restoring:NO write:neverWrite]);
    assert([mapping updateKeyboard:@2 current:@[capsToOption] restoring:YES write:neverWrite]);
    // Restore a keyboard that started with no custom assignment.
    assert([mapping updateKeyboard:@3 current:nil restoring:NO write:write]);
    assert([mapping updateKeyboard:@3 current:current restoring:YES write:write]);
    assert(current.count == 0);
    puts("Restored original Caps Lock assignments and preserved independent keyboard edits.");
}

// Two users of one Mac, or the GitHub and App Store editions, each run a copy.
static void testTwoCopies(void) {
    KeyboardMapping *first = [KeyboardMapping new], *second = [KeyboardMapping new];
    __block NSArray *current = @[];
    BOOL (^write)(NSArray *) = ^BOOL(NSArray *value) { current = [value copy]; return YES; };
    assert([first updateKeyboard:@1 current:current restoring:NO write:write]);
    NSArray *assigned = current;
    assert([second updateKeyboard:@1 current:current restoring:NO write:^BOOL(NSArray *unused) { abort(); }]);
    // The first quits and restores the keyboard. The second takes over at its next check.
    assert([first updateKeyboard:@1 current:current restoring:YES write:write] && current.count == 0);
    assert([second updateKeyboard:@1 current:current restoring:NO write:write]);
    assert([current isEqual:assigned] && second.changedKeyboards == 0);
    assert([second updateKeyboard:@1 current:current restoring:YES write:write] && current.count == 0);
    puts("The remaining copy of two took over Caps Lock when the other one restored it.");
}

static void testRefusingKeyboard(void) {
    KeyboardMapping *mapping = [KeyboardMapping new];
    __block NSArray *good = @[], *bad = @[];
    BOOL (^accept)(NSArray *) = ^BOOL(NSArray *value) { good = [value copy]; return YES; };
    BOOL (^refuse)(NSArray *) = ^BOOL(NSArray *unused) { return NO; };
    for (int check = 0; check < 3; ++check) {
        assert([mapping updateKeyboard:@1 read:^{ return good; } restoring:NO write:accept]);
        assert(![mapping updateKeyboard:@2 read:^{ return bad; } restoring:NO write:refuse]);
        assert(good.count == 1 && bad.count == 0);
    }
    assert([mapping updateKeyboard:@1 read:^{ return good; } restoring:YES write:accept] && good.count == 0);
    puts("A keyboard that refuses the assignment left the others working.");
}

static void testPauses(void) {
    assert(!pauseReason(YES, NO));
    assert([pauseReason(YES, YES) isEqual:@"Paused during secure keyboard entry"]);
    assert([pauseReason(NO, NO) isEqual:@"Paused while another user is active"]);
    assert([pauseReason(NO, YES) isEqual:@"Paused while another user is active"]);
    puts("Caps Lock pauses for another user's session and for password fields.");
}

static NSEvent *sendKey(CGKeyCode key, CGEventType type, CGEventFlags flags, bool repeat) {
    CGEventRef event = CGEventCreateKeyboardEvent(NULL, key, type == kCGEventKeyDown);
    CGEventSetFlags(event, flags);
    CGEventSetIntegerValueField(event, kCGKeyboardEventAutorepeat, repeat);
    CGEventRef translated = translate(NULL, type, event, NULL);
    NSEvent *result = [NSEvent eventWithCGEvent:translated];
    CFRelease(event);
    return result;
}

int main(void) {
    @autoreleasepool {
        testAccessibilitySetup();
        testStaleAccessibilityEntry();
        testKeyboardRestoration();
        testTwoCopies();
        testRefusingKeyboard();
        testPauses();
        testOpenAtLoginDefault();
        [NSApplication sharedApplication];
        NSImage *icon = menuBarIcon();
        assert(icon.isTemplate && NSEqualSizes(icon.size, NSMakeSize(18, 18)));
        // Drawn at 2x, as on a Retina menu bar, on the icon's 466-unit grid (y from the top).
        NSBitmapImageRep *mask = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:466
            pixelsHigh:466 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
            colorSpaceName:NSDeviceRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState];
        NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:mask];
        [icon drawInRect:NSMakeRect(0, 0, 466, 466)];
        [NSGraphicsContext restoreGraphicsState];
        CGFloat (^alpha)(NSInteger, NSInteger) = ^(NSInteger x, NSInteger y) {
            return [mask colorAtX:x y:y].alphaComponent;
        };
        // A 15-point key centred on the 18 points (as Ambitype and HotkeyAI draw theirs): a solid face with the four
        // arrows cut out, then a gap and the keycap's edge, and 1.5 points of nothing around it.
        assert(alpha(100, 80) > 0.8 && alpha(400, 330) > 0.8);
        assert(alpha(233, 200) < 0.15);                        // where the arrows cross
        assert(alpha(233, 97) < 0.15 && alpha(346, 200) < 0.15); // up and right arrowheads
        assert(alpha(233, 375) < 0.15 && alpha(233, 410) > 0.8); // gap above the edge, the edge
        assert(alpha(20, 233) < 0.15 && alpha(233, 446) < 0.15); // the margin left and below
        puts("Loaded and rendered the branded menu bar template with transparent arrow cutouts.");
        NSTextView *text = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 640, 240)];
        text.font = [NSFont monospacedSystemFontOfSize:15 weight:NSFontWeightRegular];
        text.string = @"alpha bravo charlie\nsecond line here\nthird line here";
        [text.layoutManager ensureLayoutForTextContainer:text.textContainer];
        const NSUInteger expected[] = {28, 46, 30, 9, 20, 36, 27, 31};
        for (size_t i = 0; i < sizeof(expected)/sizeof(expected[0]); ++i) {
            for (int repeat = 0; repeat < 2; ++repeat) {
                NSEvent *event = sendKey(bindings[i].input, kCGEventKeyDown, kCGEventFlagMaskAlternate, repeat);
                text.selectedRange = NSMakeRange(29, 0);
                [text interpretKeyEvents:@[event]];
                assert(NSEqualRanges(text.selectedRange, NSMakeRange(expected[i], 0)));
            }
            assert(sendKey(bindings[i].input, kCGEventKeyUp, 0, false).keyCode == bindings[i].arrow);
            assert(sendKey(bindings[i].input, kCGEventKeyDown, 0, false).keyCode == bindings[i].input);
            assert(sendKey(bindings[i].input, kCGEventKeyDown, kCGEventFlagMaskAlternate | kCGEventFlagMaskShift, false).keyCode == bindings[i].input);
        }
        puts("Passed all eight AppKit cursor movements, repeats, release order and modifier checks.");
        // The language switcher's Option+Shift chord consists of flags-changed events.
        const CGKeyCode keys[] = {kVK_Option, kVK_Shift, kVK_Shift, kVK_Option};
        const CGEventFlags flags[] = {kCGEventFlagMaskAlternate, kCGEventFlagMaskAlternate | kCGEventFlagMaskShift,
                                      kCGEventFlagMaskAlternate, 0};
        for (size_t i = 0; i < 4; ++i) {
            CGEventRef event = CGEventCreateKeyboardEvent(NULL, keys[i], true);
            CGEventSetType(event, kCGEventFlagsChanged);
            CGEventSetFlags(event, flags[i]);
            assert(translate(NULL, kCGEventFlagsChanged, event, NULL) == event);
            assert(CGEventGetFlags(event) == flags[i] && CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode) == keys[i]);
            CFRelease(event);
        }
        puts("The complete Option+Shift modifier sequence passed through unchanged.");
    }
}
