// Optional integration test for a running ViKey. See macOS_Build.md.
// Uses a real Secure Input request. Never select a source, post keys, or release another process's request.
#import <Cocoa/Cocoa.h>
#import <Carbon/Carbon.h>
#import "Shared.h"

static double now(void) { return NSProcessInfo.processInfo.systemUptime; }

static NSString *current(void) {
    id source = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
    if (!source) return @"";
    return (__bridge NSString *)TISGetInputSourceProperty((__bridge TISInputSourceRef)source, kTISPropertyInputSourceID);
}

static void pump(void) {
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
}

static BOOL hold(NSString *source, double duration) {
    double end = now() + duration;
    while (now() < end) {
        if (![current() isEqual:source]) return NO;
        pump();
    }
    return YES;
}

static BOOL waitFor(NSString *target, double timeout) {
    double start = now();
    while (![current() isEqual:target] && now() - start < timeout) pump();
    printf("secure=%d source=%s elapsed=%.2fs\n", IsSecureEventInputEnabled(), current().UTF8String, now() - start);
    return [current() isEqual:target];
}

static BOOL runCommand(void) {
    if (IsSecureEventInputEnabled() || EnableSecureEventInput() != noErr) {
        puts("Cannot start an isolated Secure Input request.");
        return NO;
    }
    BOOL ok = NO;
    @try {
        ok = waitFor(VK_IMK_ID, 3) && hold(VK_IMK_ID, 1.1) && IsSecureEventInputEnabled();
    } @finally {
        if (DisableSecureEventInput() != noErr) ok = NO;
    }
    if (!ok) puts("FAIL: could not activate or hold IMK while Secure Input was on.");
    if (IsSecureEventInputEnabled()) {
        puts("Another process is using Secure Input.");
        return NO;
    }
    return ok;
}

int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        NSString *initial = current();
        NSDictionary *session = CFBridgingRelease(CGSessionCopyCurrentDictionary());
        NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
        if (!session || [session[@"CGSSessionScreenIsLocked"] boolValue] || !front ||
            [front.bundleIdentifier isEqual:@"com.apple.loginwindow"] || IsSecureEventInputEnabled() ||
            ![initial isEqual:@"com.apple.keylayout.ABC"] ||
            !CFPreferencesGetAppBooleanValue(CFSTR("AutoSwitchSecureInput"), (__bridge CFStringRef)VK_APP_ID, NULL) ||
            [NSRunningApplication runningApplicationsWithBundleIdentifier:VK_APP_ID].count == 0) {
            puts("SKIP: require ABC, Secure Input off and ViKey running in automatic mode.");
            return 2;
        }
        if (!runCommand()) return 3;
        if (!hold(VK_IMK_ID, 0.8)) {
            puts("FAIL: switched away from IMK during a brief gap.");
            return 4;
        }
        puts("PASS: held IMK across short break.");
        if (!runCommand()) return 5;
        double start = now();
        if (!waitFor(initial, 7) || now() - start < 1.9 || IsSecureEventInputEnabled() || !hold(initial, 0.3)) {
            puts("FAIL: ABC did not return after the grace period. Check typing activity and other Secure Input requests.");
            return 6;
        }
        puts("PASS: automatic round trip.");
        return 0;
    }
}
