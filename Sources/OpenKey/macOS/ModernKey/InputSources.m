#import "InputSources.h"
#import <Carbon/Carbon.h>

NSErrorDomain const VKInputSourceErrorDomain = @"com.hkvn.vikey.input";
static NSString *const previousLayoutKey = @"EventTapKeyboardLayout";
static NSString *const setupRequestKey = @"PendingIMKSetup";
static const EventHotKeyID switchID = { 'ViKy', 1 };

@implementation VKInputSources {
    EventHotKeyRef _hotKey;
    EventHandlerRef _handler;
    dispatch_block_t _toggle;
    BOOL _held;
    int _signature;
}

static OSStatus handleHotKey(EventHandlerCallRef next, EventRef event, void *context) {
    EventHotKeyID key;
    if (GetEventParameter(event, kEventParamDirectObject, typeEventHotKeyID, NULL, sizeof(key), NULL, &key) != noErr ||
        key.signature != switchID.signature || key.id != switchID.id)
        return eventNotHandledErr;
    VKInputSources *sources = (__bridge VKInputSources*)context;
    BOOL pressed = GetEventKind(event) == kEventHotKeyPressed;
    BOOL toggle = pressed && !sources->_held;
    sources->_held = pressed;
    if (toggle) sources->_toggle();
    return noErr;
}

-(instancetype)initWithToggle:(dispatch_block_t)toggle {
    if (self = [super init]) {
        _toggle = [toggle copy];
    }
    return self;
}

-(void)dealloc {
    if (_hotKey) UnregisterEventHotKey(_hotKey);
    if (_handler) RemoveEventHandler(_handler);
}

//Register with the system so the shortcut does not depend on seeing key events in OpenKeyCallback.
-(OSStatus)setShortcut:(int)shortcut {
    int signature = shortcut & 0xFFF;
    if (_signature == signature) return noErr;
    if (_hotKey) {
        UnregisterEventHotKey(_hotKey);
        _hotKey = NULL;
    }
    _held = NO;
    _signature = 0;
    if (!signature) return noErr;
    if (!(signature & 0x700) || (signature & 0xff) >= 128) return paramErr;
    if (!_handler) {
        EventTypeSpec types[] = {{kEventClassKeyboard, kEventHotKeyPressed}, {kEventClassKeyboard, kEventHotKeyReleased}};
        OSStatus status = InstallApplicationEventHandler(handleHotKey, 2, types, (__bridge void*)self, &_handler);
        if (status != noErr) return status;
    }
    UInt32 flags = ((signature & 0x100) ? controlKey : 0) | ((signature & 0x200) ? optionKey : 0) |
                   ((signature & 0x400) ? cmdKey : 0) | ((signature & 0x800) ? shiftKey : 0);
    OSStatus status = RegisterEventHotKey(signature & 0xff, flags, switchID, GetApplicationEventTarget(), 0, &_hotKey);
    if (status == noErr) _signature = signature;
    return status;
}

+(void)requestSetupAfterRelaunch:(VKSetupRequest)request {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    [prefs setObject:@{@"time": @(NSDate.timeIntervalSinceReferenceDate), @"kind": @(request)} forKey:setupRequestKey];
    [prefs synchronize];
}

+(VKSetupRequest)consumeSetupRequest {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    NSDictionary *request = [prefs dictionaryForKey:setupRequestKey];
    if (!request) return VKSetupNone;
    [prefs removeObjectForKey:setupRequestKey];
    [prefs synchronize];
    double age = NSDate.timeIntervalSinceReferenceDate - [request[@"time"] doubleValue];
    VKSetupRequest kind = [request[@"kind"] integerValue];
    if (age < 0 || age >= 15 || (kind != VKSetupManual && kind != VKSetupAutomatic)) return VKSetupNone;
    return kind;
}

static id property(id source, CFStringRef key) {
    return source ? (__bridge id)TISGetInputSourceProperty((__bridge TISInputSourceRef)source, key) : nil;
}

+(NSString*)currentID {
    id current = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
    return property(current, kTISPropertyInputSourceID) ?: @"";
}

static id findSource(NSString *sourceID, BOOL includeDisabled) {
    if (!sourceID.length) return nil;
    NSDictionary *filter = @{(__bridge NSString*)kTISPropertyInputSourceID: sourceID};
    NSArray *sources = CFBridgingRelease(TISCreateInputSourceList((__bridge CFDictionaryRef)filter, includeDisabled));
    return sources.firstObject;
}

static BOOL isLayout(id source) {
    return [property(source, kTISPropertyInputSourceType) isEqual:(__bridge NSString*)kTISTypeKeyboardLayout] &&
           [property(source, kTISPropertyInputSourceIsASCIICapable) boolValue] &&
           [property(source, kTISPropertyInputSourceIsSelectCapable) boolValue] &&
           [property(source, kTISPropertyInputSourceIsEnabled) boolValue];
}

static id fail(NSError **error, NSString *message, OSStatus status) {
    if (error) *error = [NSError errorWithDomain:VKInputSourceErrorDomain code:status
                                       userInfo:@{NSLocalizedDescriptionKey:message}];
    return nil;
}

//The signed helper travels inside ViKey. TIS only registers input methods from a Library/Input Methods folder.
-(NSURL*)installHelper:(BOOL*)installed error:(NSError**)error {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *bundled = [NSBundle.mainBundle.bundleURL URLByAppendingPathComponent:@"Contents/Helpers/ViKeyInput.app"];
    NSURL *library = [fm URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *folder = [library URLByAppendingPathComponent:@"Input Methods" isDirectory:YES];
    NSURL *destination = [folder URLByAppendingPathComponent:@"ViKeyInput.app"];
    NSString *binary = @"Contents/MacOS/ViKeyInput";
    if (![fm isExecutableFileAtPath:[bundled URLByAppendingPathComponent:binary].path])
        return fail(error, @"Thiếu ViKeyInput.app. Hãy cài lại ViKey.", fnfErr);
    BOOL exists = [fm fileExistsAtPath:destination.path];
    if (exists) {
        NSDictionary *info = [NSDictionary dictionaryWithContentsOfURL:[destination URLByAppendingPathComponent:@"Contents/Info.plist"]];
        if (![info[@"CFBundleIdentifier"] isEqual:VK_IMK_ID] || [fm destinationOfSymbolicLinkAtPath:destination.path error:nil])
            return fail(error, @"Đã có mục khác tại ~/Library/Input Methods/ViKeyInput.app.", dupFNErr);
        if ([fm contentsEqualAtPath:[bundled URLByAppendingPathComponent:binary].path
                            andPath:[destination URLByAppendingPathComponent:binary].path])
            return destination;
    }
    if (![fm createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:error]) return nil;
    //Stage the whole bundle before replacing a previous version. Never leave a half-copied input method.
    NSURL *stage = [fm URLForDirectory:NSItemReplacementDirectory inDomain:NSUserDomainMask
                     appropriateForURL:folder create:YES error:error];
    if (!stage) return nil;
    NSURL *copy = [stage URLByAppendingPathComponent:@"ViKeyInput.app"];
    BOOL ok = [fm copyItemAtURL:bundled toURL:copy error:error];
    if (ok) ok = exists ? [fm replaceItemAtURL:destination withItemAtURL:copy backupItemName:nil
                                       options:NSFileManagerItemReplacementUsingNewMetadataOnly resultingItemURL:nil error:error]
                        : [fm moveItemAtURL:copy toURL:destination error:error];
    [fm removeItemAtURL:stage error:nil];
    if (!ok) return nil;
    //macOS can keep an inactive helper alive even after the file was removed.
    for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:VK_IMK_ID]) {
        if ([app.bundleURL.path isEqual:destination.path]) [app terminate];
    }
    *installed = YES;
    return destination;
}

-(NSString*)selectIMK:(BOOL)useIMK automatically:(BOOL)automatic error:(NSError**)error {
    NSUserDefaults *prefs = NSUserDefaults.standardUserDefaults;
    id current = CFBridgingRelease(TISCopyCurrentKeyboardInputSource());
    NSString *currentID = property(current, kTISPropertyInputSourceID);
    if (!currentID.length) return fail(error, @"Không đọc được nguồn nhập hiện tại.", paramErr);
    //The focused app may have selected a different source since the last notification.
    //Never toggle blindly or displace a third-party input method in automatic mode.
    if (useIMK == [currentID isEqual:VK_IMK_ID]) return currentID;
    if (automatic && useIMK && !isLayout(current))
        return fail(error, @"Đang dùng nguồn nhập khác.", VKInputSourceOtherMethod);
    id target;
    if (!useIMK) {
        target = findSource([prefs stringForKey:previousLayoutKey], NO);
        if (!isLayout(target)) target = CFBridgingRelease(TISCopyCurrentASCIICapableKeyboardLayoutInputSource());
        if (!isLayout(target)) return fail(error, @"Hãy thêm bố cục ABC trong Cài đặt hệ thống → Bàn phím.", paramErr);
    } else {
        BOOL installed = NO;
        NSURL *url = [self installHelper:&installed error:error];
        if (!url) return nil;
        target = findSource(VK_IMK_ID, YES);
        if (installed || !target) {
            OSStatus status = TISRegisterInputSource((__bridge CFURLRef)url);
            if (status != noErr) return fail(error, @"macOS chưa đăng ký được ViKey IMK.", status);
            target = findSource(VK_IMK_ID, YES);
        }
        if (![property(target, kTISPropertyBundleID) isEqual:VK_IMK_ID])
            return fail(error, @"Chưa tìm thấy nguồn nhập ViKey. Hãy đăng xuất rồi đăng nhập lại.", fnfErr);
        if (![property(target, kTISPropertyInputSourceIsEnabled) boolValue]) {
            OSStatus status = TISEnableInputSource((__bridge TISInputSourceRef)target);
            if (status != noErr) return fail(error, @"Hãy bật ViKey trong Cài đặt hệ thống → Bàn phím → Nguồn nhập.", status);
            target = findSource(VK_IMK_ID, NO);
            //Some macOS versions expose the new source only in a fresh process, even after
            //TISEnableInputSource returned noErr. A stale reference also fails selection (-50).
            if (!target) return fail(error, @"Hãy mở lại ViKey để cập nhật danh sách nguồn nhập.", VKInputSourceNeedsRelaunch);
        }
        if (isLayout(current)) [prefs setObject:currentID forKey:previousLayoutKey];
        [prefs synchronize]; //the IMK process reads the same settings on activation
    }
    OSStatus status = TISSelectInputSource((__bridge TISInputSourceRef)target);
    if (status != noErr) return fail(error, @"macOS từ chối chuyển nguồn nhập. Hãy thử lại trong ô văn bản thường.", status);
    return property(target, kTISPropertyInputSourceID);
}
@end
