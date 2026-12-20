// Test the real selection and hotkey code with an isolated source list. Do not touch
// the user's input methods, event tap, hotkeys or ViKey preferences.
#import <Carbon/Carbon.h>
#import "InputSources.h"

static NSDictionary *abc, *custom, *imk, *current;
static BOOL installed, enabled, stale, layoutRemoved;
static int checks, failures, installs, registrations, enables, hotKeys, unregistered;
static OSStatus selectError, hotKeyError;
static EventHotKeyID registeredKey;
static UInt32 keyCode, modifiers;

static void check(BOOL ok, const char *name) {
    checks++;
    if (!ok) { failures++; printf("FAIL  %s\n", name); }
}

static NSDictionary *layout(NSString *name) {
    return @{(__bridge id)kTISPropertyInputSourceID: name,
             (__bridge id)kTISPropertyInputSourceType: (__bridge id)kTISTypeKeyboardLayout,
             (__bridge id)kTISPropertyInputSourceIsASCIICapable: @YES,
             (__bridge id)kTISPropertyInputSourceIsSelectCapable: @YES,
             (__bridge id)kTISPropertyInputSourceIsEnabled: @YES};
}

TISInputSourceRef TISCopyCurrentKeyboardInputSource(void) {
    return (__bridge_retained TISInputSourceRef)current;
}
TISInputSourceRef TISCopyCurrentASCIICapableKeyboardLayoutInputSource(void) {
    return (__bridge_retained TISInputSourceRef)abc;
}
void *TISGetInputSourceProperty(TISInputSourceRef source, CFStringRef key) {
    NSDictionary *item = (__bridge NSDictionary*)source;
    if (item == imk && key == kTISPropertyInputSourceIsEnabled) return (__bridge void*)(enabled ? @YES : @NO);
    return (__bridge void*)item[(__bridge NSString*)key];
}
CFArrayRef TISCreateInputSourceList(CFDictionaryRef filter, Boolean includeDisabled) {
    NSString *name = ((__bridge NSDictionary*)filter)[(__bridge id)kTISPropertyInputSourceID];
    NSDictionary *result = nil;
    if ([name isEqual:VK_IMK_ID] && installed && (includeDisabled || (enabled && !stale))) result = imk;
    if ([name isEqual:@"abc"]) result = abc;
    if ([name isEqual:@"custom"] && !layoutRemoved) result = custom;
    return (__bridge_retained CFArrayRef)(result ? @[result] : @[]);
}
OSStatus TISRegisterInputSource(CFURLRef url) { registrations++; installed = YES; return noErr; }
OSStatus TISEnableInputSource(TISInputSourceRef source) { enables++; enabled = YES; return noErr; }
OSStatus TISSelectInputSource(TISInputSourceRef source) {
    if (selectError) return selectError;
    current = (__bridge NSDictionary*)source;
    return noErr;
}
OSStatus RegisterEventHotKey(UInt32 key, UInt32 flags, EventHotKeyID hotKeyID, EventTargetRef target,
                             OptionBits options, EventHotKeyRef *outRef) {
    if (hotKeyError) return hotKeyError;
    keyCode = key; modifiers = flags; registeredKey = hotKeyID;
    hotKeys++;
    *outRef = (EventHotKeyRef)&registeredKey;
    return noErr;
}
OSStatus UnregisterEventHotKey(EventHotKeyRef hotkey) { unregistered++; return noErr; }

@interface TestInputSources : VKInputSources
@end
@implementation TestInputSources
-(NSURL*)installHelper:(BOOL*)changed error:(NSError**)error {
    installs++;
    *changed = !installed;
    return [NSURL fileURLWithPath:@"/unused/ViKeyInput.app"];
}
@end

static OSStatus dispatchKey(UInt32 kind) {
    EventRef event = NULL;
    CreateEvent(NULL, kEventClassKeyboard, kind, 0, 0, &event);
    SetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, sizeof(registeredKey), &registeredKey);
    OSStatus status = SendEventToEventTarget(event, GetApplicationEventTarget());
    ReleaseEvent(event);
    return status;
}

int main(void) {
    @autoreleasepool {
        NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
        [prefs removeObjectForKey:@"EventTapKeyboardLayout"];
        [prefs removeObjectForKey:@"PendingIMKSetup"];
        abc = layout(@"abc"); current = custom = layout(@"custom");
        imk = @{(__bridge id)kTISPropertyInputSourceID: VK_IMK_ID, (__bridge id)kTISPropertyBundleID: VK_IMK_ID};
        __block int toggles = 0;
        TestInputSources *sources = [[TestInputSources alloc] initWithToggle:^{ toggles++; }];
        check([sources setShortcut:0x69000322] == noErr && keyCode == kVK_ANSI_I && modifiers == (controlKey | optionKey),
              "Control Option I is registered with Carbon");
        check([sources setShortcut:0x69000322] == noErr && hotKeys == 1, "unchanged settings keep the registration");
        check(dispatchKey(kEventHotKeyPressed) == noErr && toggles == 1, "registered shortcut fires without the tap");
        dispatchKey(kEventHotKeyPressed);
        check(toggles == 1, "repeat while held does not switch again");
        dispatchKey(kEventHotKeyReleased); dispatchKey(kEventHotKeyPressed); dispatchKey(kEventHotKeyReleased);
        check(toggles == 2, "next press works");
        hotKeyError = eventHotKeyExistsErr;
        check([sources setShortcut:0x69000522] == hotKeyError && unregistered == 1, "conflict releases old shortcut and reports error");
        hotKeyError = noErr;
        check([sources setShortcut:0x69000522] == noErr && hotKeys == 2, "retry after conflict");
        check([sources setShortcut:0] == noErr && unregistered == 2, "disable removes shortcut");

        NSError *error = nil;
        stale = YES;
        check([sources selectIMK:YES automatically:NO error:&error] == nil && current == custom && error.code == VKInputSourceNeedsRelaunch,
              "first enable detects stale TIS cache and preserves layout");
        check(installs == 1 && registrations == 1 && enables == 1, "first use registers and enables");
        [VKInputSources requestSetupAfterRelaunch:VKSetupManual];
        check([VKInputSources consumeSetupRequest] == VKSetupManual && ![VKInputSources consumeSetupRequest], "surviving instance retries once");
        [VKInputSources requestSetupAfterRelaunch:VKSetupAutomatic];
        check([VKInputSources consumeSetupRequest] == VKSetupAutomatic && ![VKInputSources consumeSetupRequest], "automatic setup is distinct from a manual toggle");
        [prefs setObject:@{@"time": @(NSDate.timeIntervalSinceReferenceDate - 60), @"kind": @(VKSetupManual)} forKey:@"PendingIMKSetup"];
        check(![VKInputSources consumeSetupRequest], "expired request cannot change a later session");
        stale = NO;
        check([[sources selectIMK:YES automatically:NO error:nil] isEqual:VK_IMK_ID] && current == imk, "selects IMK after reload");
        check([[sources selectIMK:YES automatically:YES error:nil] isEqual:VK_IMK_ID] && current == imk, "a repeat IMK request cannot switch it off");
        check([[sources selectIMK:NO automatically:NO error:nil] isEqual:@"custom"] && current == custom, "restores the saved ASCII layout");
        check(registrations == 1 && enables == 1 && installs == 2, "normal switches do not register again");
        current = @{(__bridge id)kTISPropertyInputSourceID: @"other.inputmethod"};
        check(![sources selectIMK:YES automatically:YES error:&error] && error.code == VKInputSourceOtherMethod && installs == 2,
              "automatic selection preserves other input methods");
        check([[sources selectIMK:NO automatically:YES error:nil] isEqual:@"other.inputmethod"], "automatic return cannot override another source");
        current = custom;
        check([[sources selectIMK:YES automatically:YES error:nil] isEqual:VK_IMK_ID], "secure input selects IMK from a layout");
        check([[sources selectIMK:NO automatically:YES error:nil] isEqual:@"custom"], "automatic return restores exactly the previous layout");
        current = imk;
        layoutRemoved = YES;
        check([[sources selectIMK:NO automatically:YES error:nil] isEqual:@"abc"] && current == abc, "falls back if saved layout is removed");
        selectError = paramErr;
        check([sources selectIMK:YES automatically:YES error:&error] == nil && error.code == paramErr && current == abc, "failed selection preserves source");
        [prefs removeObjectForKey:@"EventTapKeyboardLayout"];
        printf("input sources: %d checks, %d failures\n", checks, failures);
    }
    return failures != 0;
}
