#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <objc/runtime.h>
#import "EngineBridge.h"
#include "Engine.h"

extern "C" void OpenKeyInit(void);
extern "C" void RequestNewSession(void);
extern "C" void ReloadTypingTools(void);
extern "C" CGEventRef OpenKeyCallback(CGEventTapProxy, CGEventType, CGEventRef, void*);
extern int vSendKeyStepByStep;
extern "C" bool _usingIMK;
extern "C" NSString* _targetApp;
extern "C" NSString* _typingApp;
extern "C" CFAbsoluteTime _targetAppTime;

@interface EventRecipientFixture : NSObject
@property pid_t processIdentifier;
@property(getter=isTerminated) BOOL terminated;
@end
@implementation EventRecipientFixture
@end

static NSArray* recipientFixtures;
static IMP originalApplicationsLookup;
static NSArray* ApplicationsForDeliveryTest(id receiver, SEL selector, NSString* bundleID) {
    if ([bundleID isEqualToString:@"com.raycast.macos"]) return recipientFixtures;
    return ((NSArray* (*)(id, SEL, NSString*))originalApplicationsLookup)(receiver, selector, bundleID);
}

//SwiftUI accessibility nodes implement these selectors without always declaring
//the full NSAccessibility protocol. Traverse their actual children, within this app.
static id ElementWithIdentifier(id element, NSString* identifier) {
    if ([element respondsToSelector:@selector(accessibilityIdentifier)] &&
        [[element accessibilityIdentifier] isEqualToString:identifier]) return element;
    if ([element respondsToSelector:@selector(accessibilityChildren)]) {
        for (id child in [element accessibilityChildren]) {
            id found = ElementWithIdentifier(child, identifier);
            if (found != nil) return found;
        }
    }
    return nil;
}
extern "C" int PressDictionarySave(id root) {
    id element = ElementWithIdentifier(root, @"dictionary-save");
    if (element == nil) return -1;
    if (![element isAccessibilityEnabled]) return 0;
    return [element accessibilityPerformPress] ? 1 : 0;
}
extern "C" int PressSettingsSwitch(id root, NSString *identifier) {
    id element = ElementWithIdentifier(root, identifier);
    if (![element isKindOfClass:NSSwitch.class]) return 0;
    //SwiftUI's native switch advertises AXPress but does not implement the
    //protocol method in-process. Exercise its real target/action instead.
    NSSwitch* control = element;
    control.state = control.state == NSControlStateValueOn ? NSControlStateValueOff : NSControlStateValueOn;
    return [control sendAction:control.action to:control.target] ? 1 : 0;
}
static NSMutableString* output;
static CGEventSourceRef physical;
static int checks = 0, failures = 0;
static BOOL splitSurrogate = NO;
static int tapPosts = 0, directPosts = 0;
static pid_t directRecipient = 0;

//Collect all generated events locally. No test keystroke is posted to the user's apps.
static void CollectEvent(CGEventRef event) {
    if (CGEventGetType(event) != kCGEventKeyDown) return;
    UniChar chars[64]; UniCharCount length = 0;
    CGEventKeyboardGetUnicodeString(event, 64, &length, chars);
    if (length > 0 && (CFStringIsSurrogateLowCharacter(chars[0]) || CFStringIsSurrogateHighCharacter(chars[length-1]))) splitSurrogate = YES;
    int code = (int)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    if (code == KEY_DELETE) {
        if (output.length) [output deleteCharactersInRange:[output rangeOfComposedCharacterSequenceAtIndex:output.length-1]];
    } else if (length) {
        [output appendString:[NSString stringWithCharacters:chars length:length]];
    } else {
        Uint32 data = code | ((CGEventGetFlags(event) & kCGEventFlagMaskShift) ? CAPS_MASK : 0);
        UniChar character = keyCodeToCharacter(data);
        if (character) [output appendString:[NSString stringWithCharacters:&character length:1]];
    }
}
extern "C" void CGEventTapPostEvent(CGEventTapProxy proxy, CGEventRef event) {
    tapPosts++;
    CollectEvent(event);
}
extern "C" void CGEventPostToPid(pid_t pid, CGEventRef event) {
    //Intercept every PID, including fake recipients. Never send a test event outside this process.
    directPosts++; directRecipient = pid;
    CollectEvent(event);
}

static void check(NSString* name, BOOL passed) {
    checks++;
    if (!passed) { failures++; printf("FAIL: %s (output=%s)\n", name.UTF8String, output.UTF8String); }
    else printf("PASS: %s\n", name.UTF8String);
}
static BOOL event(CGEventType type, int code, CGEventFlags flags, UniChar character) {
    CGEventRef e = CGEventCreateKeyboardEvent(physical, code, true);
    CGEventSetType(e, type); CGEventSetFlags(e, flags);
    if (character) CGEventKeyboardSetUnicodeString(e, 1, &character);
    CGEventRef result = OpenKeyCallback(NULL, type, e, NULL);
    if (result != NULL && type == kCGEventKeyDown && character) [output appendString:[NSString stringWithCharacters:&character length:1]];
    BOOL forwarded = result != NULL;
    CFRelease(e);
    return forwarded;
}
static void type(NSString* text) {
    for (NSUInteger i = 0; i < text.length; i++) {
        UniChar ch = [text characterAtIndex:i];
        int code = ch == ' ' ? KEY_SPACE : ch == '\n' ? KEY_RETURN : ch == '\t' ? KEY_TAB : -1;
        BOOL shifted = ch >= 'A' && ch <= 'Z';
        UniChar lower = ch >= 'A' && ch <= 'Z' ? ch + 32 : ch;
        if (code == -1) {
            for (int k = 0; k < 128; k++) if (keyCodeToCharacter(k) == lower) { code = k; break; }
        }
        if (code == -1) {
            for (int k = 0; k < 128; k++) if (keyCodeToCharacter(k | CAPS_MASK) == ch) { code = k; shifted = YES; break; }
        }
        CGEventFlags flags = shifted ? kCGEventFlagMaskShift : 0;
        event(kCGEventKeyDown, code, flags, ch);
        event(kCGEventKeyUp, code, flags, 0);
    }
}
static BOOL shortcut(int code) {
    event(kCGEventFlagsChanged, 58, kCGEventFlagMaskControl | kCGEventFlagMaskAlternate, 0);
    BOOL forwarded = event(kCGEventKeyDown, code, kCGEventFlagMaskControl | kCGEventFlagMaskAlternate, 0);
    event(kCGEventKeyUp, code, kCGEventFlagMaskControl | kCGEventFlagMaskAlternate, 0);
    event(kCGEventFlagsChanged, 58, 0, 0);
    return forwarded;
}
static void reset() {
    RequestNewSession(); output = [NSMutableString string]; vLanguage = 1;
    tapPosts = directPosts = 0; directRecipient = 0;
}

static void testRaycastDelivery() {
    Method method = class_getClassMethod(NSRunningApplication.class, @selector(runningApplicationsWithBundleIdentifier:));
    originalApplicationsLookup = method_setImplementation(method, (IMP)ApplicationsForDeliveryTest);
    EventRecipientFixture* first = [EventRecipientFixture new]; first.processIdentifier = 37411;
    EventRecipientFixture* second = [EventRecipientFixture new]; second.processIdentifier = 37889;
    recipientFixtures = @[first];
    NSString* originalTarget = _targetApp;
    NSString* originalTypingApp = _typingApp;
    CFAbsoluteTime originalTime = _targetAppTime;
    const int originalStep = vSendKeyStepByStep;
    auto begin = [](NSString* app) {
        reset(); _targetApp = _typingApp = app; _targetAppTime = CFAbsoluteTimeGetCurrent() + 300;
        vFixRecommendBrowser = 0; vSendKeyStepByStep = 0;
    };
    begin(@"com.example.typing-target"); type(@"chaof ");
    check(@"other apps retain the event tap delivery", [output isEqualToString:@"chào "] && tapPosts > 0 && directPosts == 0);
    begin(@"com.raycast.macos"); type(@"chaof ");
    check(@"Raycast receives both deletion and Unicode events directly", [output isEqualToString:@"chào "] && directPosts == 6 && directRecipient == first.processIdentifier && tapPosts == 0);
    begin(@"com.raycast.macos"); type(@"tieengs Vieetj ");
    check(@"Raycast direct delivery supports repeated edits and capitals", [output isEqualToString:@"tiếng Việt "] && directPosts > 6 && tapPosts == 0);
    begin(@"com.raycast.macos"); vSendKeyStepByStep = 1; type(@"chaof ");
    check(@"Raycast direct delivery supports step by step input", [output isEqualToString:@"chào "] && directPosts > 6 && tapPosts == 0);
    first.terminated = YES; recipientFixtures = @[second];
    begin(@"com.raycast.macos"); type(@"chaof ");
    check(@"Raycast recipient refreshes after its process restarts", [output isEqualToString:@"chào "] && directRecipient == second.processIdentifier && tapPosts == 0);
    second.terminated = YES; recipientFixtures = @[];
    begin(@"com.raycast.macos"); type(@"chaof ");
    check(@"a closed Raycast never redirects replacement keys to another app", directPosts == 0 && tapPosts == 0);
    begin(@"com.example.typing-target"); type(@"chaof ");
    check(@"leaving Raycast restores event tap delivery", [output isEqualToString:@"chào "] && tapPosts > 0 && directPosts == 0);
    method_setImplementation(method, originalApplicationsLookup);
    recipientFixtures = nil;
    reset(); _targetApp = originalTarget; _typingApp = originalTypingApp; _targetAppTime = originalTime;
    vSendKeyStepByStep = originalStep;
}
static BOOL fn(BOOL down, CGEventFlags other = 0) {
    return event(kCGEventFlagsChanged, kVK_Function, other | (down ? kCGEventFlagMaskSecondaryFn : 0), 0);
}
static void testFnSwitch(NSUserDefaults* d) {
    const int originalShortcut = vSwitchKeyStatus;
    [d removeObjectForKey:@"SwitchWithFn"]; ReloadTypingTools(); reset();
    BOOL forwarded = fn(YES) && fn(NO);
    check(@"Fn passes through without switching by default", forwarded && vLanguage == 1);
    [d setBool:YES forKey:@"SwitchWithFn"]; ReloadTypingTools();
    check(@"Fn down passes through and waits for release", fn(YES) && vLanguage == 1);
    check(@"Fn release switches to English and passes through", fn(NO) && vLanguage == 0);
    fn(YES); fn(NO);
    check(@"second Fn tap switches back to Vietnamese", vLanguage == 1);
    fn(NO);
    check(@"unmatched Fn release never switches", vLanguage == 1);
    fn(YES); fn(YES); fn(NO);
    check(@"duplicate Fn-down notification toggles only once", vLanguage == 0);
    vLanguage = 1;
    int keys[] = {kVK_ForwardDelete, kVK_LeftArrow, kVK_F1, kVK_Space, kVK_ANSI_A};
    for (int key : keys) {
        fn(YES);
        BOOL down = event(kCGEventKeyDown, key, kCGEventFlagMaskSecondaryFn, 0);
        BOOL up = event(kCGEventKeyUp, key, kCGEventFlagMaskSecondaryFn, 0);
        fn(NO);
        check([NSString stringWithFormat:@"Fn + key %d passes through without switching", key], down && up && vLanguage == 1);
    }
    int codes[] = {kVK_Control, kVK_Option, kVK_Command, kVK_Shift};
    CGEventFlags masks[] = {kCGEventFlagMaskControl, kCGEventFlagMaskAlternate, kCGEventFlagMaskCommand, kCGEventFlagMaskShift};
    for (int i = 0; i < 4; i++) {
        event(kCGEventFlagsChanged, codes[i], masks[i], 0);
        fn(YES, masks[i]); fn(NO, masks[i]);
        event(kCGEventFlagsChanged, codes[i], 0, 0);
        check([NSString stringWithFormat:@"modifier %d held before Fn prevents switching", codes[i]], vLanguage == 1);
        fn(YES);
        event(kCGEventFlagsChanged, codes[i], masks[i] | kCGEventFlagMaskSecondaryFn, 0);
        event(kCGEventFlagsChanged, codes[i], kCGEventFlagMaskSecondaryFn, 0);
        fn(NO);
        check([NSString stringWithFormat:@"modifier %d pressed during Fn prevents switching", codes[i]], vLanguage == 1);
    }
    event(kCGEventKeyDown, kVK_ANSI_A, 0, 0);
    fn(YES); fn(NO);
    event(kCGEventKeyUp, kVK_ANSI_A, 0, 0);
    check(@"a normal key held before Fn prevents switching", vLanguage == 1);
    fn(YES);
    event(kCGEventKeyDown, kVK_F1, kCGEventFlagMaskSecondaryFn, 0);
    fn(NO);
    event(kCGEventKeyUp, kVK_F1, 0, 0);
    check(@"releasing Fn before the other key never switches", vLanguage == 1);
    fn(YES); event(kCGEventLeftMouseDown, 0, kCGEventFlagMaskSecondaryFn, 0); fn(NO);
    check(@"Fn with a mouse click does not switch", vLanguage == 1);
    fn(YES);
    BOOL media = event((CGEventType)NSEventTypeSystemDefined, 0, 0, 0);
    fn(NO);
    check(@"Fn + media key passes through without switching", media && vLanguage == 1);
    vSwitchKeyStatus = (int)0xFE0001FE; //Control only
    fn(YES);
    event(kCGEventFlagsChanged, kVK_Control, kCGEventFlagMaskControl | kCGEventFlagMaskSecondaryFn, 0);
    event(kCGEventFlagsChanged, kVK_Control, kCGEventFlagMaskSecondaryFn, 0);
    fn(NO);
    check(@"Fn + Control does not trigger a modifier-only switch shortcut", vLanguage == 1);
    vSwitchKeyStatus = ('z' << 24) | 0x206; //Option + Z
    fn(YES);
    event(kCGEventFlagsChanged, kVK_Option, kCGEventFlagMaskAlternate | kCGEventFlagMaskSecondaryFn, 0);
    BOOL regular = event(kCGEventKeyDown, kVK_ANSI_Z, kCGEventFlagMaskAlternate | kCGEventFlagMaskSecondaryFn, 0);
    event(kCGEventKeyUp, kVK_ANSI_Z, kCGEventFlagMaskAlternate | kCGEventFlagMaskSecondaryFn, 0);
    event(kCGEventFlagsChanged, kVK_Option, kCGEventFlagMaskSecondaryFn, 0);
    fn(NO);
    check(@"Fn combination does not trigger the regular switch shortcut", regular && vLanguage == 1);
    fn(YES);
    BOOL assist = shortcut(kVK_ANSI_E);
    fn(NO);
    check(@"Fn combination does not trigger an assistant mode shortcut", assist && vLanguage == 1);
    vSwitchKeyStatus = originalShortcut;
    fn(YES); [d setBool:NO forKey:@"SwitchWithFn"]; ReloadTypingTools(); fn(NO);
    check(@"disabling Fn during a press cancels the switch", vLanguage == 1);
    fn(YES); [d setBool:YES forKey:@"SwitchWithFn"]; ReloadTypingTools(); fn(NO);
    check(@"enabling Fn during a press waits for a new tap", vLanguage == 1);
    reset(); type(@"chaof"); fn(YES); fn(NO); type(@" chaof");
    check(@"typing after Fn uses English immediately", vLanguage == 0 && [output isEqualToString:@"chào chaof"]);
    fn(YES); fn(NO); type(@" chaof ");
    check(@"typing after the second Fn tap uses Vietnamese", vLanguage == 1 && [output hasSuffix:@" chào "]);
    check(@"Fn leaves the existing shortcut unchanged", vSwitchKeyStatus == originalShortcut);
    [d setBool:NO forKey:@"SwitchWithFn"]; ReloadTypingTools();
}
extern "C" int RunTypingIntegration(void) {
    if (IsSecureEventInputEnabled()) { printf("Secure Input is active; cannot run input integration\n"); return 1; }
    NSUserDefaults* d = NSUserDefaults.standardUserDefaults;
    [d setInteger:1 forKey:@"Spelling"]; [d setInteger:1 forKey:@"ModernOrthography"];
    [d setInteger:0 forKey:@"UseMacro"]; [d setInteger:0 forKey:@"UseSmartSwitchKey"];
    [d setInteger:0 forKey:@"FixRecommendBrowser"]; [d setInteger:0 forKey:@"CodeTable"];
    [d setInteger:0x31000331 forKey:@"AssistHotKey.tools"];
    [d setObject:@[@{@"text":@"pass", @"app":@""}, @{@"text":@"Notion", @"app":@""}] forKey:@"AssistLiteralTerms"];
    physical = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    OpenKeyInit(); vLanguage = 1;
    testFnSwitch(d);
    testRaycastDelivery();
    reset();
    _usingIMK = true;
    type(@"chaof ");
    check(@"IMK owns all composition, tap does not emit replacements", [output isEqual:@"chaof "] && !directPosts && !tapPosts);
    check(@"IMK owns language shortcuts", shortcut(14) && vLanguage == 1);
    _usingIMK = false;
    reset(); type(@"chaof ");
    check(@"Event Tap works after returning from IMK", [output isEqual:@"chào "]);
    reset(); type(@"chaof "); check(@"baseline event callback still types Vietnamese", [output isEqualToString:@"chào "]);
    reset(); type(@"pass "); check(@"literal dictionary restores original physical keys", [output isEqualToString:@"pass "]);
    reset(); type(@"Notion "); check(@"literal restoration preserves original case", [output isEqualToString:@"Notion "]);
    reset(); type(@"tieengs pass chaof "); check(@"literal word stays between Vietnamese words", [output isEqualToString:@"tiếng pass chào "]);
    [d setBool:YES forKey:@"AssistRecognizeIdentifiers"]; ReloadTypingTools();
    for (NSString* token in @[@"user@example.com", @"https://example.vn", @"SKU-123", @"camelCase", @"file_name", @"main.swift"]) {
        reset(); type([token stringByAppendingString:@" "]);
        check([@"identifier survives callback: " stringByAppendingString:token], [output isEqualToString:[token stringByAppendingString:@" "]]);
    }
    reset(); shortcut(37); type(@"chaof xin chaof "); check(@"English phrase retains spaces", [output isEqualToString:@"chaof xin chaof "]);
    type(@"\nchaof "); check(@"Enter returns to Vietnamese after phrase", [output hasSuffix:@"\nchào "]);
    reset(); shortcut(37); type(@"chaof "); shortcut(37); type(@"chaof "); check(@"temporary English can be ended by the same shortcut", [output isEqualToString:@"chaof chào "]);
    reset(); vLanguage = 0; shortcut(9); shortcut(9); check(@"Vietnamese key is idempotent", vLanguage == 1);
    shortcut(14); shortcut(14); check(@"English key is idempotent", vLanguage == 0);
    reset(); vRestoreIfWrongSpelling = 1; type(@"pass. chaof "); check(@"literal tracker survives engine session resets", [output isEqualToString:@"pass. chào "]);
    reset(); shortcut(37); event(kCGEventLeftMouseDown, 0, 0, 0); type(@"chaof "); check(@"click ends temporary English", [output isEqualToString:@"chào "]);
    reset(); vLanguage = 0; type(@"chaof"); check(@"English base mode remains unchanged", [output isEqualToString:@"chaof"]);
    reset(); vFixRecommendBrowser = 1; type(@"tieengs pass chaof "); check(@"mixed typing works with browser workaround", [output isEqualToString:@"tiếng pass chào "]);
    reset(); type(@"chaof. "); check(@"ordinary Vietnamese punctuation is not an identifier", [output isEqualToString:@"chào. "]);
    reset(); addMacro("pass", "Macro"); vUseMacro = 1; type(@"pass "); check(@"explicit macro retains priority over preserved term", [output isEqualToString:@"Macro "]); vUseMacro = 0;
    reset(); NSString* unicode = [@"1234567890123456789😀" stringByAppendingString:@"abcdefghijklmnopqrstu"];
    BOOL inserted = [VKTypingTools insertText:unicode processIdentifier:getpid()];
    check(@"Unicode insertion chunks preserve surrogate pairs", inserted && [output isEqualToString:unicode]);
    reset(); check(@"oversize direct insertion is rejected", ![VKTypingTools insertText:[@"x" stringByPaddingToLength:8193 withString:@"x" startingAtIndex:0] processIdentifier:getpid()] && output.length == 0);
    vUseMacro = 1; vUseMacroInEnglishMode = 1;
    addMacro(";fixed", "{lunar:2026-02-17}");
    addMacro(";echo", "{arg}");
    NSArray* calls = @[@[@";tinh:2+3 ", @"5 "],
        @[@";tien:1250000 ", @"một triệu hai trăm năm mươi nghìn đồng "],
        @[@";so:1250000.5 ", @"1.250.000,5 "], @[@";unicode:1F600 ", @"😀 "],
        @[@";tim ", @"❤️ "], @[@";kyhieu:right ", @"→ "],
        @[@";fixed ", @"1/1/2026 (Bính Ngọ) "], @[@";tinh:1/0 ", @";tinh:1/0 "],
        @[@";tinh ", @";tinh "], @[@";echo:{uuid} ", @"{uuid} "]];
    for (int language : {0, 1}) {
        for (NSArray* item in calls) {
            reset(); vLanguage = language; type(item[0]);
            check([NSString stringWithFormat:@"inline macro in %@ mode: %@", language ? @"Vietnamese" : @"English", item[0]], [output isEqualToString:item[1]]);
        }
    }
    for (int inputType : {1, 2, 3}) {
        reset(); vInputType = inputType; type(@";tinh:2+3 ");
        check([NSString stringWithFormat:@"parameter macro with input type %d", inputType], [output isEqualToString:@"5 "]);
    }
    vInputType = 0;
    for (int codeTable : {1, 2, 3, 4}) {
        reset(); vCodeTable = codeTable; onTableCodeChange(); type(@";tinh:2+3 ");
        check([NSString stringWithFormat:@"parameter macro with code table %d", codeTable], [output isEqualToString:@"5 "]);
    }
    vCodeTable = 0; onTableCodeChange();
    addMacro(";emoji", "123456789012345{unicode:1F600}");
    for (int step : {0, 1}) {
        reset(); splitSurrogate = NO; vSendKeyStepByStep = step; type(@";emoji ");
        check([NSString stringWithFormat:@"macro Unicode event boundaries (step=%d)", step], !splitSurrogate && [output isEqualToString:@"123456789012345😀 "]);
    }
    vSendKeyStepByStep = 0;
    reset(); type(@";al"); event(kCGEventLeftMouseDown, 0, 0, 0); type(@" ");
    check(@"a click invalidates a pending inline macro", [output isEqualToString:@";al "]);
    reset(); vLanguage = 0; vUseMacroInEnglishMode = 0; type(@";al ");
    check(@"English macro preference is respected", [output isEqualToString:@";al "]);
    vUseMacroInEnglishMode = 1;
    check(@"removed macro-finder shortcut passes through", shortcut(49));
    check(@"correction shortcut still opens the correction panel", !shortcut(15));
    printf("Typing integration: %d checks, %d failures\n", checks, failures); fflush(stdout);
    CFRelease(physical);
    return failures;
}
