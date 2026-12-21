// Configure keyboard services without opening devices or listening to HID reports.
#import <Foundation/Foundation.h>
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>
#import <IOKit/hidsystem/IOHIDServiceClient.h>
#import <IOKit/hid/IOHIDUsageTables.h>
#import <IOKit/hidsystem/IOHIDLib.h>
#import <IOKit/hidsystem/IOHIDParameter.h>
#include <sys/sysctl.h>

static NSString *const reclaimTitle = @"Use Caps Lock for Navigation Again";

@interface KeyboardMapping : NSObject
- (instancetype)initWithRecoveryDefaults:(NSUserDefaults *)defaults;
@property(nonatomic, readonly) NSUInteger connectedKeyboards;
// Keyboards that refused the assignment. The others keep theirs.
@property(nonatomic, readonly) NSUInteger refusedKeyboards;
// Keyboards whose Caps Lock somebody assigned to something else while the app runs. Their choice
// stays until the user asks for Caps Lock back.
@property(nonatomic, readonly) NSUInteger changedKeyboards;
// The menu's first line after a successful refresh. With reclaimTitle, choosing it calls reclaim.
@property(nonatomic, readonly) NSString *status;
// Assigns Caps Lock on every keyboard that still needs it. NO when none could be assigned.
- (BOOL)refresh;
- (BOOL)reclaim;
- (BOOL)restore;
- (BOOL)updateKeyboard:(id)registryID current:(NSArray *)current restoring:(BOOL)restoring
                 write:(BOOL (^)(NSArray *))write;
- (BOOL)updateKeyboard:(id)registryID read:(NSArray *(^)(void))read restoring:(BOOL)restoring
                 write:(BOOL (^)(NSArray *))write;
@end

// Once Caps Lock acts as Option, its key can no longer switch the lock off.
static void turnOffCapsLock(void) {
    io_service_t system = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass));
    if (!system) return;
    io_connect_t connection = 0;
    kern_return_t opened = IOServiceOpen(system, mach_task_self(), kIOHIDParamConnectType, &connection);
    IOObjectRelease(system);
    if (opened != KERN_SUCCESS) return;
    bool locked = false;
    if (IOHIDGetModifierLockState(connection, kIOHIDCapsLockState, &locked) == KERN_SUCCESS && locked)
        IOHIDSetModifierLockState(connection, kIOHIDCapsLockState, false);
    IOServiceClose(connection);
}

@implementation KeyboardMapping {
    NSMutableDictionary *_snapshots;
    NSMutableSet *_changed;
    NSUserDefaults *_defaults;
    NSString *_bootID;
}
static NSString *const sourceKey = @"HIDKeyboardModifierMappingSrc";
static NSString *const destinationKey = @"HIDKeyboardModifierMappingDst";
static const uint64_t caps = 0x700000039, option = 0x7000000e2;

- (instancetype)init {
    return [self initWithRecoveryDefaults:nil];
}
- (instancetype)initWithRecoveryDefaults:(NSUserDefaults *)defaults {
    if ((self = [super init])) {
        _snapshots = [NSMutableDictionary new];
        _changed = [NSMutableSet new];
        if (defaults) {
            // IORegistry IDs and UserKeyMapping belong to one boot.
            char uuid[64] = {};
            size_t length = sizeof(uuid);
            if (sysctlbyname("kern.bootsessionuuid", uuid, &length, NULL, 0) == 0) {
                _bootID = [NSString stringWithUTF8String:uuid];
                _defaults = defaults;
                NSDictionary *journal = [defaults dictionaryForKey:@"OwnedCapsLockMappings"];
                if ([_bootID isEqual:journal[@"boot"]])
                    [journal[@"devices"] enumerateKeysAndObjectsUsingBlock:^(NSString *key, id entry, BOOL *stop) {
                        self->_snapshots[@(key.longLongValue)] = entry;
                    }];
            }
        }
    }
    return self;
}
- (NSUInteger)changedKeyboards { return _changed.count; }
- (void)saveSnapshots {
    if (!_defaults) return;
    NSMutableDictionary *devices = [NSMutableDictionary new];
    for (NSNumber *key in _snapshots)
        if (_snapshots[key] != NSNull.null) devices[key.stringValue] = _snapshots[key];
    if (devices.count)
        [_defaults setObject:@{@"boot":_bootID, @"devices":devices} forKey:@"OwnedCapsLockMappings"];
    else
        [_defaults removeObjectForKey:@"OwnedCapsLockMappings"];
    [_defaults synchronize];
}
- (BOOL)updateKeyboard:(id)registryID current:(NSArray *)current restoring:(BOOL)restoring
                 write:(BOOL (^)(NSArray *))write {
    if (current && ![current isKindOfClass:NSArray.class]) return NO;
    current = current ?: @[];
    NSDictionary *desired = @{sourceKey:@(caps), destinationKey:@(option)};
    id snapshot = _snapshots[registryID];
    [_changed removeObject:registryID];
    if (restoring && (!snapshot || snapshot == NSNull.null)) {
        [_snapshots removeObjectForKey:registryID];
        return YES;
    }
    NSMutableArray *others = [NSMutableArray new], *capsEntries = [NSMutableArray new];
    for (id entry in current) {
        if ([entry isKindOfClass:NSDictionary.class] && [entry[sourceKey] isEqual:@(caps)])
            [capsEntries addObject:entry];
        else
            [others addObject:entry];
    }
    BOOL configured = [capsEntries isEqual:@[desired]];
    // An assignment made by somebody else, which this copy only relied on, can go away: another
    // ArrowKeys quits and restores the keyboard. Then assign Caps Lock here.
    BOOL released = snapshot == NSNull.null && !capsEntries.count;
    if (!restoring && snapshot && !released) {
        if (!configured) [_changed addObject:registryID]; // Respect edits made while the app runs.
        return YES;
    }
    if (restoring) {
        if (configured) {
            [others addObjectsFromArray:snapshot[@"caps"]];
            NSArray *restored = [current isEqual:snapshot[@"applied"]] ? snapshot[@"before"] : others;
            if (!write(restored)) return NO;
        }
        [_snapshots removeObjectForKey:registryID];
        [self saveSnapshots];
        return YES;
    }
    if (configured) { _snapshots[registryID] = NSNull.null; return YES; }
    [others addObject:desired];
    _snapshots[registryID] = @{@"before":[current copy], @"applied":[others copy], @"caps":capsEntries};
    [self saveSnapshots];
    return write(others);
}
// A keyboard that refuses the assignment goes back to how it was, on its own.
- (BOOL)updateKeyboard:(id)registryID read:(NSArray *(^)(void))read restoring:(BOOL)restoring
                 write:(BOOL (^)(NSArray *))write {
    if ([self updateKeyboard:registryID current:read() restoring:restoring write:write]) return YES;
    if (!restoring) [self updateKeyboard:registryID current:read() restoring:YES write:write];
    return NO;
}
- (BOOL)update:(BOOL)restoring {
    // A client lists only the services present when it was created, so use a new one each time
    // to include keyboards connected later.
    IOHIDEventSystemClientRef client = IOHIDEventSystemClientCreateSimpleClient(NULL);
    if (!client) return NO;
    BOOL success = [self update:restoring client:client];
    CFRelease(client);
    return success;
}
- (BOOL)update:(BOOL)restoring client:(IOHIDEventSystemClientRef)client {
    NSArray *services = CFBridgingRelease(IOHIDEventSystemClientCopyServices(client));
    if (!services) return NO;
    NSUInteger refused = 0;
    __block BOOL applied = NO;
    NSMutableSet *connected = [NSMutableSet new];
    for (id item in services) {
        IOHIDServiceClientRef service = (__bridge IOHIDServiceClientRef)item;
        if (!IOHIDServiceClientConformsTo(service, kHIDPage_GenericDesktop, kHIDUsage_GD_Keyboard)) continue;
        id registryID = (__bridge id)IOHIDServiceClientGetRegistryID(service);
        if (!registryID) continue;
        [connected addObject:registryID];
        NSArray *(^read)(void) = ^NSArray *{
            return CFBridgingRelease(IOHIDServiceClientCopyProperty(service, CFSTR("UserKeyMapping")));
        };
        BOOL updated = [self updateKeyboard:registryID read:read restoring:restoring write:^BOOL(NSArray *mapping) {
            if (!IOHIDServiceClientSetProperty(service, CFSTR("UserKeyMapping"), (__bridge CFArrayRef)mapping))
                return NO;
            BOOL written = [(read() ?: @[]) isEqual:mapping];
            if (written && !restoring) applied = YES;
            return written;
        }];
        if (!updated) ++refused;
    }
    if (applied) turnOffCapsLock();
    _connectedKeyboards = connected.count;
    _refusedKeyboards = restoring ? 0 : refused;
    // A disconnected device loses its temporary mapping. Its new service has a new ID.
    // Keep the recovery record if the service list is temporarily empty.
    for (id key in _snapshots.allKeys) if (connected.count && ![connected containsObject:key]) {
        [_snapshots removeObjectForKey:key];
        [_changed removeObject:key];
        [self saveSnapshots];
    }
    return restoring ? !refused : connected.count > refused;
}
- (NSString *)status {
    if (self.changedKeyboards) return reclaimTitle;
    return self.refusedKeyboards ? @"Navigation active, but not on every keyboard" : @"Navigation active";
}
- (BOOL)reclaim { [self restore]; return [self refresh]; }
- (BOOL)refresh { return [self update:NO]; }
- (BOOL)restore { return !_snapshots.count || [self update:YES]; }
@end
