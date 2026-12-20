//
//  AppDelegate.m
//  ModernKey
//
//  Created by Tuyen on 1/18/19.
//  Copyright © 2019 Tuyen Mai. All rights reserved.
//

#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
#import <UserNotifications/UserNotifications.h>
#include <libproc.h>
#include <sys/proc_info.h>
#import "AppDelegate.h"
#import "OpenKeyManager.h"
#import "MJAccessibilityUtils.h"
#import "Logging.h"
#import "InputSources.h"
#import "ViKey-Swift.h"

extern void UpdateInputSourceLanguage(void);

AppDelegate* appDelegate;
extern void OnTableCodeChange(void);
extern void OnInputMethodChanged(void);
extern void RequestNewSession(void);
extern void OnFrontAppChanged(void);
extern bool IsExcludedAppActive(void);
//the engine lock, see Engine.h: hold it while changing the engine options which the keyboard thread also changes
extern void EngineLock(void);
extern void EngineUnlock(void);

//see document in Engine.h
int vLanguage = 1;
int vInputType = 0;
int vFreeMark = 0;
int vCodeTable = 0;
int vCheckSpelling = 1;
int vUseModernOrthography = 1;
int vQuickTelex = 0;
#define DEFAULT_SWITCH_STATUS 0x7A000206 //default option + z
int vSwitchKeyStatus = DEFAULT_SWITCH_STATUS;
int vRestoreIfWrongSpelling = 0;
int vFixRecommendBrowser = 1;
int vUseMacro = 1;
int vUseMacroInEnglishMode = 1;
int vAutoCapsMacro = 0;
int vSendKeyStepByStep = 0;
int vUseSmartSwitchKey = 1;
int vUpperCaseFirstChar = 0;
int vTempOffSpelling = 0;
int vAllowConsonantZFWJ = 0;
int vQuickStartConsonant = 0;
int vQuickEndConsonant = 0;
int vRememberCode = 1; //new on version 2.0
int vOtherLanguage = 1; //new on version 2.0
int vTempOffOpenKey = 0; //new on version 2.0

int vShowIconOnDock = 0; //new on version 2.0

int vPerformLayoutCompat = 0;

//beta feature
int vFixChromiumBrowser = 0; //new on version 2.0

extern int convertToolHotKey;
extern bool convertToolDontAlertWhenCompleted;

#define SECURE_INPUT_NOTIFY_DELAY 10 //seconds; short password typing should not show a notification
#define SECURE_INPUT_NOTIFICATION @"SecureInput"
static NSString *const automaticSwitchKey = @"AutoSwitchSecureInput";

//ViKey was OpenKey, which used this bundle id
#define OPENKEY_LEGACY_BUNDLE @"com.tuyenmai.openkey"

@interface AppDelegate () <UNUserNotificationCenterDelegate>

@end

//YES if process a started before process b
static BOOL startedBefore(const struct proc_bsdinfo* a, const struct proc_bsdinfo* b) {
    if (a->pbi_start_tvsec != b->pbi_start_tvsec)
        return a->pbi_start_tvsec < b->pbi_start_tvsec;
    if (a->pbi_start_tvusec != b->pbi_start_tvusec)
        return a->pbi_start_tvusec < b->pbi_start_tvusec;
    return a->pbi_pid < b->pbi_pid;
}


@implementation AppDelegate {
    SettingsWindowController *_settingsWC;
    MacroWindowController *_macroWC;
    ConvertToolWindowController *_convertWC;
    DiagnosticsWindowController *_diagnosticsWC;
    WelcomeWindowController *_welcomeWC;
    BOOL _started;
    VKInputSources *_inputSources;
    NSMenuItem *mnuMechanism;
    NSMenuItem *mnuAutomaticSwitch;
    NSString *_shortcutTitle;
    BOOL _switchingSource;
    BOOL _reopenedForIMKSetup;
    
    NSStatusItem *statusItem;
    NSMenu *theMenu;
    
    NSMenuItem* menuInputMethod;
    
    NSMenuItem* mnuTelex;
    NSMenuItem* mnuVNI;
    NSMenuItem* mnuSimpleTelex1;
    NSMenuItem* mnuSimpleTelex2;
    
    NSMenuItem* mnuUnicode;
    NSMenuItem* mnuTCVN;
    NSMenuItem* mnuVNIWindows;
    
    NSMenuItem* mnuUnicodeComposite;
    NSMenuItem* mnuVietnameseLocaleCP1258;
    
    NSMenuItem* mnuQuickConvert;

    //Secure Input
    NSMenuItem* mnuSecureInput;
    NSMenuItem* mnuSecureInputSeparator;
    VKSecureInputState* _secureInputState;
    VKAutomaticInputSwitch *_automaticSwitch;
    NSTimer *_secureInputTimer;
    NSTimeInterval _nextSecureReport;
    NSRunningApplication* _secureInputApplication;
    NSRunningApplication* _secureInputInitialApplication;
    BOOL _secureInputNotified;
}

//no Accessibility permission yet: the welcome window waits for it, then ViKey starts without a restart
-(void)showWelcome {
    if (_welcomeWC == nil) {
        __weak AppDelegate* weakSelf = self;
        _welcomeWC = [[WelcomeWindowController alloc] initOnGranted:^{
            [weakSelf startViKey];
        }];
    }
    [_welcomeWC show];
}

//Wait until this process exits so that the single-instance check accepts the new app.
//The path and arguments are positional parameters, never interpolated into shell source.
-(BOOL)reopenViKey {
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@"/bin/sh"];
    task.arguments = @[@"-c", @"while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; exec /usr/bin/open -g \"$0\"",
                       NSBundle.mainBundle.bundlePath, @(getpid()).stringValue];
    if (![task launchAndReturnError:nil]) return NO;
    [NSApp terminate:nil];
    return YES;
}

//the permission is granted but macOS does not send the keys yet: ViKey must be opened again
-(void)askToRelaunch {
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"Cần mở lại ViKey"];
    [alert setInformativeText:@"ViKey đã có quyền nhưng chưa nhận được phím gõ. Hãy mở lại ViKey để bắt đầu gõ."];
    [alert addButtonWithTitle:@"Mở lại ViKey"];
    [alert addButtonWithTitle:@"Thoát"];
    [alert.window makeKeyAndOrderFront:nil];
    [alert.window setLevel:NSStatusWindowLevel];
    if ([alert runModal] == NSAlertFirstButtonReturn) {
        if ([self reopenViKey]) return;
    }
    [NSApp terminate:nil];
}

//on the first launch, copy the settings of OpenKey (macros, hotkey, options,...)
-(void)importOpenKeySettings {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults objectForKey:@"NonFirstTime"] != nil || [defaults boolForKey:@"ImportedOpenKeySettings"])
        return;
    NSDictionary* openKeySettings = [defaults persistentDomainForName:OPENKEY_LEGACY_BUNDLE];
    for (NSString* key in openKeySettings) {
        [defaults setObject:openKeySettings[key] forKey:key];
    }
    [defaults setBool:YES forKey:@"ImportedOpenKeySettings"];
}

//ViKey and OpenKey running together would both change the keys
-(void)askToQuitOpenKey {
    NSArray<NSRunningApplication*>* apps = [NSRunningApplication runningApplicationsWithBundleIdentifier:OPENKEY_LEGACY_BUNDLE];
    if (apps.count == 0)
        return;
    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"OpenKey đang chạy"];
    [alert setInformativeText:@"ViKey và OpenKey chạy cùng lúc sẽ gõ sai. Bạn nên thoát OpenKey."];
    [alert addButtonWithTitle:@"Thoát OpenKey"];
    [alert addButtonWithTitle:@"Để sau"];
    [alert.window makeKeyAndOrderFront:nil];
    [alert.window setLevel:NSStatusWindowLevel];
    if ([alert runModal] == NSAlertFirstButtonReturn) {
        for (NSRunningApplication* app in apps)
            [app terminate];
    }
}

- (void)applicationDidFinishLaunching:(NSNotification *)aNotification {
    appDelegate = self;
    NSDictionary* info = [[NSBundle mainBundle] infoDictionary];
    VKLog(@"app", @"ViKey %@ (build %@) on macOS %@", info[@"CFBundleShortVersionString"], info[@"CFBundleVersion"],
          [[NSProcessInfo processInfo] operatingSystemVersionString]);
    [self importOpenKeySettings];
    
    [self registerSupportedNotification];
    
    //set quick tooltip
    [[NSUserDefaults standardUserDefaults] setObject: [NSNumber numberWithInt: 50]
                                              forKey: @"NSInitialToolTipDelay"];
    
    //check whether this app has been launched before that or not
    //Only check instances owned by current user (for multi-user/Fast User Switching support)
    //If two instances start at the same time, only the older one keeps running
    BOOL alreadyRunning = NO;
    struct proc_bsdinfo me, other;
    if (proc_pidinfo(getpid(), PROC_PIDTBSDINFO, 0, &me, sizeof(me)) == sizeof(me)) {
        for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:OPENKEY_BUNDLE]) {
            if (app.processIdentifier == me.pbi_pid || app.terminated)
                continue;
            if (proc_pidinfo(app.processIdentifier, PROC_PIDTBSDINFO, 0, &other, sizeof(other)) != sizeof(other) || other.pbi_uid != me.pbi_uid)
                continue;
            if (startedBefore(&other, &me)) {
                alreadyRunning = YES;
                break;
            }
        }
    }

    if (alreadyRunning) {
        VKLog(@"app", @"another ViKey is running: quit");
        [NSApp terminate:nil];
        return;
    }
    
    // check if user granted Accessabilty permission
    if (!MJAccessibilityIsEnabled()) {
        VKLog(@"app", @"no Accessibility permission: show the welcome window");
        [self showWelcome];
        return;
    }
    [self startViKey];
}

-(void)startViKey {
    if (_started)
        return;
    _started = YES;
    VKSetupRequest setupRequest = [VKInputSources consumeSetupRequest];
    _reopenedForIMKSetup = setupRequest != VKSetupNone;
    [self askToQuitOpenKey];
    
    vShowIconOnDock = (int)[[NSUserDefaults standardUserDefaults] integerForKey:@"vShowIconOnDock"];
    if (vShowIconOnDock)
        [NSApp setActivationPolicy: NSApplicationActivationPolicyRegular];
    
    if (vSwitchKeyStatus & 0x8000)
        NSBeep();

    __weak AppDelegate *weakSelf = self;
    _inputSources = [[VKInputSources alloc] initWithToggle:^{ [weakSelf toggleInputMechanism]; }];
    [self createStatusBarMenu];
    [self startSecureInputCheck];
    
    //init
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![OpenKeyManager initEventTap]) {
            [self askToRelaunch];
        } else {
            //the engine has loaded the macros: the synced file can change them now
            [[MacroSync shared] start];
            NSInteger showui = [[NSUserDefaults standardUserDefaults] integerForKey:@"ShowUIOnStartup"];
            if (self->_reopenedForIMKSetup) {
                //AppKit can restore the previous keyboard layout just after launch. Let it
                //finish, and do not override a source the user picked in the meantime.
                NSString *initial = [VKInputSources currentID];
                self->_switchingSource = YES;
                [self updateMechanismMenu];
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
                    self->_switchingSource = NO;
                    [self updateMechanismMenu];
                    if (![initial isEqual:VK_IMK_ID] && [initial isEqual:[VKInputSources currentID]]) {
                        if (setupRequest == VKSetupManual)
                            [self toggleInputMechanism];
                        else
                            [self checkSecureInput]; //the command may already have finished
                    }
                });
            } else if (showui == 1) {
                [self onControlPanelSelected];
            }
        }
        [self setQuickConvertString];
    });
    
    //load default config if is first launch
    if ([[NSUserDefaults standardUserDefaults] boolForKey:@"NonFirstTime"] == 0) {
        [self loadDefaultConfig];
    }
    [[NSUserDefaults standardUserDefaults] setInteger:1 forKey:@"NonFirstTime"];
    
    [self refreshMechanismShortcut];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(preferencesChanged:)
                                                name:NSUserDefaultsDidChangeNotification object:NSUserDefaults.standardUserDefaults];
    [[NSDistributedNotificationCenter defaultCenter] addObserver:self selector:@selector(languageChangedInIMK:)
        name:VK_IMK_LANGUAGE_CHANGED object:VK_IMK_ID suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];

    //check update if enable
    NSInteger dontCheckUpdate = [[NSUserDefaults standardUserDefaults] integerForKey:@"DontCheckUpdate"];
    if (!dontCheckUpdate)
        [OpenKeyManager checkNewVersion:nil callbackFunc:nil];
    
    //correct run on startup
    NSInteger val = [[NSUserDefaults standardUserDefaults] integerForKey:@"RunOnStartup"];
    [appDelegate setRunOnStartup:val];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender hasVisibleWindows:(BOOL)flag {
    if (_started)
        [self onControlPanelSelected];
    else
        [self showWelcome];
    return YES;
}

- (void)applicationWillTerminate:(NSNotification *)aNotification {
    [[MacroSync shared] flushPendingWrite];
}

-(void) createStatusBarMenu {
    NSStatusBar *statusBar = [NSStatusBar systemStatusBar];
    statusItem = [statusBar statusItemWithLength:NSVariableStatusItemLength];
    
    theMenu = [[NSMenu alloc] initWithTitle:@""];
    [theMenu setAutoenablesItems:NO];
    
    //only shown while Secure Input blocks typing
    mnuSecureInput = [theMenu addItemWithTitle:@"" action:@selector(onSecureInputSelected) keyEquivalent:@""];
    if (@available(macOS 11.0, *)) {
        mnuSecureInput.image = [NSImage imageWithSystemSymbolName:@"lock.fill" accessibilityDescription:nil];
    }
    mnuSecureInput.hidden = YES;
    mnuSecureInputSeparator = [NSMenuItem separatorItem];
    mnuSecureInputSeparator.hidden = YES;
    [theMenu addItem:mnuSecureInputSeparator];

    menuInputMethod = [theMenu addItemWithTitle:@"Bật Tiếng Việt"
                                                     action:@selector(onInputMethodSelected)
                                              keyEquivalent:@""];
    [theMenu addItem:[NSMenuItem separatorItem]];
    mnuMechanism = [theMenu addItemWithTitle:@"" action:@selector(toggleInputMechanism) keyEquivalent:@""];
    mnuAutomaticSwitch = [theMenu addItemWithTitle:@"Tự chuyển theo Secure Input" action:@selector(toggleAutomaticSwitch) keyEquivalent:@""];
    mnuAutomaticSwitch.toolTip = @"Dùng IMK khi Secure Input bật và trở về Event Tap khi tắt.";
    [self updateMechanismMenu];
    NSMenuItem* menuInputType = [theMenu addItemWithTitle:@"Kiểu gõ" action:nil keyEquivalent:@""];
    
    [theMenu addItem:[NSMenuItem separatorItem]];
    
    mnuUnicode = [theMenu addItemWithTitle:@"Unicode dựng sẵn" action:@selector(onCodeSelected:) keyEquivalent:@""];
    mnuUnicode.tag = 0;
    mnuTCVN = [theMenu addItemWithTitle:@"TCVN3 (ABC)" action:@selector(onCodeSelected:) keyEquivalent:@""];
    mnuTCVN.tag = 1;
    mnuVNIWindows = [theMenu addItemWithTitle:@"VNI Windows" action:@selector(onCodeSelected:) keyEquivalent:@""];
    mnuVNIWindows.tag = 2;
    NSMenuItem* menuCode = [theMenu addItemWithTitle:@"Bảng mã khác" action:nil keyEquivalent:@""];
    
    [theMenu addItem:[NSMenuItem separatorItem]];
    
    [theMenu addItemWithTitle:@"Công cụ chuyển mã..." action:@selector(onConvertTool) keyEquivalent:@""];
    mnuQuickConvert = [theMenu addItemWithTitle:@"Chuyển mã nhanh" action:@selector(onQuickConvert) keyEquivalent:@""];
    
    [theMenu addItem:[NSMenuItem separatorItem]];
    
    [theMenu addItemWithTitle:@"Cài đặt…" action:@selector(onControlPanelSelected) keyEquivalent:@","];
    [theMenu addItemWithTitle:@"Gõ tắt..." action:@selector(onMacroSelected) keyEquivalent:@""];
    [theMenu addItemWithTitle:@"Sửa chữ đã gõ…" action:@selector(onReconvertSelected) keyEquivalent:@""];
    [theMenu addItemWithTitle:@"Chẩn đoán…" action:@selector(onDiagnosticsSelected) keyEquivalent:@""];
    [theMenu addItemWithTitle:@"Giới thiệu" action:@selector(onAboutSelected) keyEquivalent:@""];
    [theMenu addItem:[NSMenuItem separatorItem]];
    
    [theMenu addItemWithTitle:@"Thoát" action:@selector(terminate:) keyEquivalent:@"q"];
    
    
    [self setInputTypeMenu:menuInputType];
    [self setCodeMenu:menuCode];
    
    //set menu
    [statusItem setMenu:theMenu];
    
    [self fillData];
}

-(void)setQuickConvertString {
    NSMutableString* hotKey = [NSMutableString stringWithString:@""];
    bool hasAdd = false;
    if (convertToolHotKey & 0x100) {
        [hotKey appendString:@"⌃"];
        hasAdd = true;
    }
    if (convertToolHotKey & 0x200) {
        if (hasAdd)
            [hotKey appendString:@" + "];
        [hotKey appendString:@"⌥"];
        hasAdd = true;
    }
    if (convertToolHotKey & 0x400) {
        if (hasAdd)
            [hotKey appendString:@" + "];
        [hotKey appendString:@"⌘"];
        hasAdd = true;
    }
    if (convertToolHotKey & 0x800) {
        if (hasAdd)
            [hotKey appendString:@" + "];
        [hotKey appendString:@"⇧"];
        hasAdd = true;
    }
    
    unsigned short k = ((convertToolHotKey>>24) & 0xFF);
    if (k != 0xFE) {
        if (hasAdd)
            [hotKey appendString:@" + "];
        if (k == kVK_Space)
            [hotKey appendFormat:@"%@", @"␣ "];
        else
            [hotKey appendFormat:@"%c", k];
    }
    [mnuQuickConvert setTitle: hasAdd ? [NSString stringWithFormat:@"Chuyển mã nhanh - [%@]", [hotKey uppercaseString]] : @"Chuyển mã nhanh"];
}

-(void)loadDefaultConfig {
    EngineLock();
    vLanguage = 1; [[NSUserDefaults standardUserDefaults] setInteger:vLanguage forKey:@"InputMethod"];
    vInputType = 0; [[NSUserDefaults standardUserDefaults] setInteger:vInputType forKey:@"InputType"];
    vFreeMark = 0; [[NSUserDefaults standardUserDefaults] setInteger:vFreeMark forKey:@"FreeMark"];
    vCheckSpelling = 1; [[NSUserDefaults standardUserDefaults] setInteger:vCheckSpelling forKey:@"Spelling"];
    vCodeTable = 0; [[NSUserDefaults standardUserDefaults] setInteger:vCodeTable forKey:@"CodeTable"];
    vSwitchKeyStatus = DEFAULT_SWITCH_STATUS; [[NSUserDefaults standardUserDefaults] setInteger:vCodeTable forKey:@"SwitchKeyStatus"];
    vQuickTelex = 0; [[NSUserDefaults standardUserDefaults] setInteger:vQuickTelex forKey:@"QuickTelex"];
    vUseModernOrthography = 0; [[NSUserDefaults standardUserDefaults] setInteger:vUseModernOrthography forKey:@"ModernOrthography"];
    vRestoreIfWrongSpelling = 0; [[NSUserDefaults standardUserDefaults] setInteger:vRestoreIfWrongSpelling forKey:@"RestoreIfInvalidWord"];
    vFixRecommendBrowser = 1; [[NSUserDefaults standardUserDefaults] setInteger:vFixRecommendBrowser forKey:@"FixRecommendBrowser"];
    vUseMacro = 1; [[NSUserDefaults standardUserDefaults] setInteger:vUseMacro forKey:@"UseMacro"];
    vUseMacroInEnglishMode = 0; [[NSUserDefaults standardUserDefaults] setInteger:vUseMacroInEnglishMode forKey:@"UseMacroInEnglishMode"];
    vSendKeyStepByStep = 0;[[NSUserDefaults standardUserDefaults] setInteger:vUseMacroInEnglishMode forKey:@"SendKeyStepByStep"];
    vUseSmartSwitchKey = 1;[[NSUserDefaults standardUserDefaults] setInteger:vUseSmartSwitchKey forKey:@"UseSmartSwitchKey"];
    vUpperCaseFirstChar = 0;[[NSUserDefaults standardUserDefaults] setInteger:vUpperCaseFirstChar forKey:@"UpperCaseFirstChar"];
    vTempOffSpelling = 0;[[NSUserDefaults standardUserDefaults] setInteger:vTempOffSpelling forKey:@"vTempOffSpelling"];
    vAllowConsonantZFWJ = 0;[[NSUserDefaults standardUserDefaults] setInteger:vAllowConsonantZFWJ forKey:@"vAllowConsonantZFWJ"];
    vQuickStartConsonant = 0;[[NSUserDefaults standardUserDefaults] setInteger:vQuickStartConsonant forKey:@"vQuickStartConsonant"];
    vQuickEndConsonant = 0;[[NSUserDefaults standardUserDefaults] setInteger:vQuickEndConsonant forKey:@"vQuickEndConsonant"];
    vRememberCode = 1;[[NSUserDefaults standardUserDefaults] setInteger:vRememberCode forKey:@"vRememberCode"];
    vOtherLanguage = 1;[[NSUserDefaults standardUserDefaults] setInteger:vOtherLanguage forKey:@"vOtherLanguage"];
    vTempOffOpenKey = 0;[[NSUserDefaults standardUserDefaults] setInteger:vTempOffOpenKey forKey:@"vTempOffOpenKey"];
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:@"SwitchWithFn"];
    vShowIconOnDock = 0;[[NSUserDefaults standardUserDefaults] setInteger:vShowIconOnDock forKey:@"vShowIconOnDock"];
    vFixChromiumBrowser = 0;[[NSUserDefaults standardUserDefaults] setInteger:vFixChromiumBrowser forKey:@"vFixChromiumBrowser"];
    vPerformLayoutCompat = 0;[[NSUserDefaults standardUserDefaults] setInteger:vPerformLayoutCompat forKey:@"vPerformLayoutCompat"];

    [[NSUserDefaults standardUserDefaults] setInteger:1 forKey:@"GrayIcon"];
    [[NSUserDefaults standardUserDefaults] setInteger:1 forKey:@"RunOnStartup"];
    //the macros must follow the new code table, and the word typed before is forgotten
    OnTableCodeChange();
    RequestNewSession();
    EngineUnlock();

    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"MechanismHotKey"];
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:automaticSwitchKey];
    [TypingToolsController restoreDefaults];

    [self fillData];
    [self setRunOnStartup:YES];
}

-(void)setRunOnStartup:(BOOL)val {
    //OpenKey itself is the login item, no helper app needed
    SMAppService* service = [SMAppService mainAppService];
    NSError* error = nil;
    if (val && (service.status == SMAppServiceStatusNotRegistered || service.status == SMAppServiceStatusNotFound)) {
        //"requires approval" means the user turned it off in System Settings: do not register again
        [service registerAndReturnError:&error];
    } else if (!val && service.status != SMAppServiceStatusNotRegistered) {
        [service unregisterAndReturnError:&error];
    }
    if (error)
        NSLog(@"ViKey: can not change login item: %@", error);
}

-(void)setGrayIcon:(BOOL)val {
    [self fillData];
}

-(void)showIconOnDock:(BOOL)val {
    [NSApp setActivationPolicy: val ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory];
}

#pragma mark -StatusBar menu data

- (void)setInputTypeMenu:(NSMenuItem*) parent {
    //sub for Kieu Go
    NSMenu *sub = [[NSMenu alloc] initWithTitle:@""];
    [sub setAutoenablesItems:NO];
    mnuTelex = [sub addItemWithTitle:@"Telex" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuTelex.tag = 0;
    mnuVNI = [sub addItemWithTitle:@"VNI" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuVNI.tag = 1;
    mnuSimpleTelex1 = [sub addItemWithTitle:@"Simple Telex 1" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuSimpleTelex1.tag = 2;
    mnuSimpleTelex2 = [sub addItemWithTitle:@"Simple Telex 2" action:@selector(onInputTypeSelected:) keyEquivalent:@""];
    mnuSimpleTelex2.tag = 3;
    [theMenu setSubmenu:sub forItem:parent];
}

- (void)setCodeMenu:(NSMenuItem*) parent {
    //sub for Code
    NSMenu *sub = [[NSMenu alloc] initWithTitle:@""];
    [sub setAutoenablesItems:NO];
    mnuUnicodeComposite = [sub addItemWithTitle:@"Unicode tổ hợp" action:@selector(onCodeSelected:) keyEquivalent:@""];
    mnuUnicodeComposite.tag = 3;
    mnuVietnameseLocaleCP1258 = [sub addItemWithTitle:@"Vietnamese Locale CP 1258" action:@selector(onCodeSelected:) keyEquivalent:@""];
    mnuVietnameseLocaleCP1258.tag = 4;
    
    [theMenu setSubmenu:sub forItem:parent];
}

- (void) fillData {
    NSUserDefaults* defaults = [NSUserDefaults standardUserDefaults];
    //the keyboard thread also changes the mode: it saves it first (see SaveModeAndRefreshMenu), then this reads it.
    //Only the engine options are set while holding the lock: the keyboard thread does not wait for the menu
    EngineLock();
    vLanguage = (int)[defaults integerForKey:@"InputMethod"];
    vInputType = (int)[defaults integerForKey:@"InputType"];
    vSwitchKeyStatus = (int)[defaults integerForKey:@"SwitchKeyStatus"];
    if (vSwitchKeyStatus == 0)
        vSwitchKeyStatus = DEFAULT_SWITCH_STATUS;
    NSInteger savedCodeTable = [defaults integerForKey:@"CodeTable"];
    vCodeTable = savedCodeTable >= 0 && savedCodeTable <= 4 ? (int)savedCodeTable : 0;
    int language = vLanguage, inputType = vInputType, codeTable = vCodeTable;
    EngineUnlock();
    
    [menuInputMethod setState:(language == 1 ? NSControlStateValueOn : NSControlStateValueOff)];
    [self updateStatusIcon];
    
    [mnuTelex setState:inputType == 0 ? NSControlStateValueOn : NSControlStateValueOff];
    [mnuVNI setState:inputType == 1 ? NSControlStateValueOn : NSControlStateValueOff];
    [mnuSimpleTelex1 setState:inputType == 2 ? NSControlStateValueOn : NSControlStateValueOff];
    [mnuSimpleTelex2 setState:inputType == 3 ? NSControlStateValueOn : NSControlStateValueOff];
    
    [mnuUnicode setState:codeTable == 0 ? NSControlStateValueOn : NSControlStateValueOff];
    [mnuTCVN setState:codeTable == 1 ? NSControlStateValueOn : NSControlStateValueOff];
    [mnuVNIWindows setState:codeTable == 2 ? NSControlStateValueOn : NSControlStateValueOff];
    [mnuUnicodeComposite setState:codeTable == 3 ? NSControlStateValueOn : NSControlStateValueOff];
    [mnuVietnameseLocaleCP1258 setState:codeTable == 4 ? NSControlStateValueOn : NSControlStateValueOff];

    //refresh the settings window
    [[NSNotificationCenter defaultCenter] postNotificationName:SettingsWindowController.settingsDidChangeNotification object:nil];
}

-(void)updateStatusIcon {
    NSStatusBarButton *button = statusItem.button;
    if (!button) return;
    VKStatusIcon *icon = [VKStatusIcon iconForVietnamese:vLanguage == 1 && !IsExcludedAppActive()
                                              usingIMK:_usingIMK
                                           secureInput:_secureInputState.isEnabled
                                            monochrome:[NSUserDefaults.standardUserDefaults boolForKey:@"GrayIcon"]];
    button.image = icon.image;
    button.alternateImage = icon.alternateImage;
    button.accessibilityLabel = icon.label;
}

-(void)onImputMethodChanged:(BOOL)willNotify {
    EngineLock();
    NSInteger intInputMethod = [[NSUserDefaults standardUserDefaults] integerForKey:@"InputMethod"];
    if (intInputMethod == 0)
        intInputMethod = 1;
    else
        intInputMethod = 0;
    vLanguage = (int)intInputMethod;
    [[NSUserDefaults standardUserDefaults] setInteger:intInputMethod forKey:@"InputMethod"];
    EngineUnlock();

    [self fillData];
    
    if (willNotify)
        OnInputMethodChanged();
    VKLog(@"mode", @"%@ from the menu", intInputMethod ? @"Vietnamese" : @"English");
}

#pragma mark -StatusBar menu action
- (void)onInputMethodSelected {
    [self onImputMethodChanged:YES];
}

- (void)onInputTypeSelected:(id)sender {
    NSMenuItem *menuItem = (NSMenuItem*) sender;
    [self onInputTypeSelectedIndex:(int)menuItem.tag];
}

- (void)onInputTypeSelectedIndex:(int)index {
    EngineLock();
    [[NSUserDefaults standardUserDefaults] setInteger:index forKey:@"InputType"];
    vInputType = index;
    EngineUnlock();
    [self fillData];
}

- (void)onCodeTableChanged:(int)index {
    //the macros must use the new code table before the next key
    EngineLock();
    [[NSUserDefaults standardUserDefaults] setInteger:index forKey:@"CodeTable"];
    vCodeTable = index;
    OnTableCodeChange();
    EngineUnlock();
    [self fillData];
}

- (void)onCodeSelected:(id)sender {
    NSMenuItem *menuItem = (NSMenuItem*) sender;
    [self onCodeTableChanged:(int)menuItem.tag];
}

-(void)onConvertTool {
    if (_convertWC == nil) {
        _convertWC = [[ConvertToolWindowController alloc] init];
    }
    [_convertWC show];
}

-(void)onQuickConvert {
    if ([OpenKeyManager quickConvert]) {
        if (!convertToolDontAlertWhenCompleted) {
            [OpenKeyManager showMessage: nil message:@"Chuyển mã thành công!" subMsg:@"Kết quả đã được lưu trong clipboard."];
        }
    } else {
        [OpenKeyManager showMessage: nil message:@"Không có dữ liệu trong clipboard!" subMsg:@"Hãy sao chép một đoạn text để chuyển đổi!"];
    }
}

-(SettingsWindowController*) settingsWindowController {
    if (_settingsWC == nil) {
        _settingsWC = [[SettingsWindowController alloc] init];
    }
    return _settingsWC;
}

-(void) onControlPanelSelected {
    [[self settingsWindowController] show];
}

-(void) onMacroSelected {
    if (_macroWC == nil) {
        _macroWC = [[MacroWindowController alloc] init];
    }
    [_macroWC show];
}

-(void)onReconvertSelected { [TypingToolsController showReconversion]; }

-(void) onAboutSelected {
    [[self settingsWindowController] showWithTab:SettingsWindowController.aboutTab];
}

-(void) onDiagnosticsSelected {
    if (_diagnosticsWC == nil) {
        _diagnosticsWC = [[DiagnosticsWindowController alloc] init];
    }
    [_diagnosticsWC show];
}

#pragma mark - Event Tap / InputMethodKit

-(void)toggleAutomaticSwitch {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setBool:![defaults boolForKey:automaticSwitchKey] forKey:automaticSwitchKey];
    [self refreshAutomaticSwitch];
}

-(void)refreshAutomaticSwitch {
    BOOL enabled = [NSUserDefaults.standardUserDefaults boolForKey:automaticSwitchKey];
    if (_secureInputTimer && enabled == (_automaticSwitch != nil)) return;
    _automaticSwitch = enabled ? [[VKAutomaticInputSwitch alloc] init] : nil;
    mnuAutomaticSwitch.state = enabled ? NSControlStateValueOn : NSControlStateValueOff;
    [_secureInputTimer invalidate];
    _secureInputTimer = [NSTimer timerWithTimeInterval:enabled ? 0.2 : 1.0 target:self
                                             selector:@selector(checkSecureInput) userInfo:nil repeats:YES];
    _secureInputTimer.tolerance = enabled ? 0.04 : 0.5;
    [[NSRunLoop mainRunLoop] addTimer:_secureInputTimer forMode:NSRunLoopCommonModes];
    [self checkSecureInput];
    [self updateSecureInputMenu];
    [[NSNotificationCenter defaultCenter] postNotificationName:SettingsWindowController.settingsDidChangeNotification object:nil];
}

-(void)updateMechanismMenu {
    NSString *action = _usingIMK ? @"Chuyển sang Event Tap" : @"Chuyển sang IMK";
    mnuMechanism.title = _shortcutTitle ? [NSString stringWithFormat:@"%@    %@", action, _shortcutTitle] : action;
    mnuMechanism.toolTip = _mechanismShortcutWarning ?: (_usingIMK ? @"Trở lại bố cục bàn phím trước đó" :
        @"Lần đầu sử dụng, ViKey cài nguồn nhập vào ~/Library/Input Methods.");
    mnuMechanism.enabled = !_switchingSource;
}

-(void)refreshMechanismShortcut {
    MechanismShortcut *shortcut = [MechanismShortcut current];
    OSStatus status = [_inputSources setShortcut:shortcut.registration];
    NSString *warning = status == noErr ? shortcut.warning : @"macOS không đăng ký được phím tắt. Hãy chọn tổ hợp khác.";
    NSString *title = status == noErr && shortcut.registration ? shortcut.title : nil;
    if ((_mechanismShortcutWarning == warning || [_mechanismShortcutWarning isEqual:warning]) &&
        (_shortcutTitle == title || [_shortcutTitle isEqual:title])) return;
    _mechanismShortcutWarning = warning;
    _shortcutTitle = title;
    [self updateMechanismMenu];
    [[NSNotificationCenter defaultCenter] postNotificationName:SettingsWindowController.settingsDidChangeNotification object:nil];
}

-(void)inputSourceChanged:(BOOL)usingIMK {
    _usingIMK = usingIMK;
    [self updateMechanismMenu];
    [self updateSecureInputMenu];
    [self updateStatusIcon];
    if (usingIMK) {
        [[UNUserNotificationCenter currentNotificationCenter] removeDeliveredNotificationsWithIdentifiers:@[SECURE_INPUT_NOTIFICATION]];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:SettingsWindowController.settingsDidChangeNotification object:nil];
}

-(void)toggleInputMechanism {
    [self selectIMK:![[VKInputSources currentID] isEqual:VK_IMK_ID] automatically:NO];
}

-(void)selectIMK:(BOOL)useIMK automatically:(BOOL)automatic {
    if (_switchingSource) return;
    _switchingSource = YES;
    [self updateMechanismMenu];
    BOOL secure = IsSecureEventInputEnabled();
    VKAutomaticInputSwitch *policy = _automaticSwitch;
    NSError *error = nil;
    NSString *target = [_inputSources selectIMK:useIMK automatically:automatic error:&error];
    //TIS also notifies us of manual source changes. Refresh now to close the gap before the next key.
    UpdateInputSourceLanguage();
    if (!target) {
        //An automatic retry can arrive well after the initial launch callback. Never loop on a stale TIS cache.
        if ([error.domain isEqual:VKInputSourceErrorDomain] && error.code == VKInputSourceNeedsRelaunch && !_reopenedForIMKSetup) {
            VKLog(@"keyboard", @"new IMK source not visible in this process, reopening ViKey once");
            [VKInputSources requestSetupAfterRelaunch:automatic ? VKSetupAutomatic : VKSetupManual];
            if ([self reopenViKey]) return;
            [VKInputSources consumeSetupRequest];
        }
        if (automatic && [error.domain isEqual:VKInputSourceErrorDomain] && error.code == VKInputSourceOtherMethod) {
            [policy didSelectForSecureInput:secure manually:NO];
            _switchingSource = NO;
            [self updateMechanismMenu];
            return;
        }
        VKLog(@"keyboard", @"selection error %@ (%ld)", error.domain, (long)error.code);
        [self showMechanismError:error.localizedDescription automaticPolicy:automatic ? policy : nil];
        return;
    }
    //A successful TIS call does not guarantee the field accepts this source (e.g. password fields).
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        UpdateInputSourceLanguage();
        if (![[VKInputSources currentID] isEqual:target]) {
            [self showMechanismError:@"Nguồn nhập chưa đổi. Hãy rời ô mật khẩu hoặc chọn ViKey trong menu nguồn nhập của macOS."
                     automaticPolicy:automatic ? policy : nil];
            return;
        }
        self->_switchingSource = NO;
        [policy didSelectForSecureInput:secure manually:!automatic];
        [self updateMechanismMenu];
        NSString *mode = self->_usingIMK ? @"IMK" : @"Event Tap";
        if (automatic) {
            VKLog(@"keyboard", @"automatically switched to %@", mode);
            return; //the menu bar icon is enough when commands repeatedly toggle Secure Input
        }
        NSString *language = vLanguage && !IsExcludedAppActive() ? @"Tiếng Việt" : @"English";
        if (!self->_usingIMK && IsSecureEventInputEnabled()) language = @"Secure Input đang bật";
        [TypingToolsController showMode:[NSString stringWithFormat:@"%@ · %@", mode, language]];
        VKLog(@"keyboard", @"switched to %@", mode);
    });
}

-(void)showMechanismError:(NSString*)message automaticPolicy:(VKAutomaticInputSwitch*)policy {
    _switchingSource = NO;
    [self updateMechanismMenu];
    VKLog(@"keyboard", @"input source switch failed");
    if (policy) {
        [policy selectionFailedAt:NSProcessInfo.processInfo.systemUptime];
        return; //do not open modal windows or interrupt the foreground app
    }
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Chưa chuyển được cơ chế nhập";
    alert.informativeText = message ?: @"Hãy kiểm tra nguồn nhập trong Cài đặt hệ thống → Bàn phím.";
    alert.window.level = NSStatusWindowLevel;
    [alert runModal];
}

-(void)languageChangedInIMK:(NSNotification*)note {
    if (!_started) return;
    CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication);
    [self fillData];
    OnInputMethodChanged();
}

//Defaults may change on the keyboard thread. Keep TIS, Carbon and cross-process calls on the main thread.
-(void)preferencesChanged:(NSNotification*)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self refreshMechanismShortcut];
        [self refreshAutomaticSwitch];
        if (!self->_usingIMK) return;
        [[NSUserDefaults standardUserDefaults] synchronize];
        [[NSDistributedNotificationCenter defaultCenter] postNotificationName:VK_IMK_SETTINGS_CHANGED
                                                                       object:VK_APP_ID userInfo:nil deliverImmediately:YES];
    });
}

#pragma mark -Secure Input
-(void)startSecureInputCheck {
    _secureInputState = [[VKSecureInputState alloc] init];
    if (@available(macOS 10.14, *)) {
        [UNUserNotificationCenter currentNotificationCenter].delegate = self;
    }
    [self refreshAutomaticSwitch];
}

//Check the field type only when a switch is due. Never read the field's text.
static BOOL allowAutomaticSwitch(void) {
    NSDictionary *session = CFBridgingRelease(CGSessionCopyCurrentDictionary());
    if (!session || [session[@"CGSSessionScreenIsLocked"] boolValue] ||
        (session[@"kCGSSessionOnConsoleKey"] && ![session[@"kCGSSessionOnConsoleKey"] boolValue])) return NO;
    NSRunningApplication *front = NSWorkspace.sharedWorkspace.frontmostApplication;
    if (!front || [front.bundleIdentifier isEqual:@"com.apple.loginwindow"]) return NO;

    AXUIElementRef app = AXUIElementCreateApplication(front.processIdentifier);
    if (!app) return NO;
    AXUIElementSetMessagingTimeout(app, 0.05);
    CFTypeRef element = NULL, subrole = NULL;
    AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute, &element);
    CFRelease(app);
    if (element && CFGetTypeID(element) == AXUIElementGetTypeID()) {
        AXUIElementSetMessagingTimeout((AXUIElementRef)element, 0.05);
        AXUIElementCopyAttributeValue((AXUIElementRef)element, kAXSubroleAttribute, &subrole);
    }
    if (element) CFRelease(element);
    return ![CFBridgingRelease(subrole) isEqual:(__bridge NSString*)kAXSecureTextFieldSubrole];
}

-(void)checkSecureInput {
    BOOL on = IsSecureEventInputEnabled();
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    //Only sample the flag on fast ticks. Looking up the owner is for diagnostics, at most once a second.
    if (on != _secureInputState.isEnabled || (on && now >= _nextSecureReport)) {
        _nextSecureReport = now + 1;
        [self updateSecureInputObservation:on];
    }
    if (!_automaticSwitch || _switchingSource || ![OpenKeyManager isInited]) return;
    if (![_automaticSwitch shouldSwitchForSecureInput:on usingIMK:_usingIMK at:now]) return;
    //Do not switch out of IMK in the middle of a burst of typing.
    if (!on && _usingIMK && CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState, kCGEventKeyDown) < 0.6)
        return;
    if (allowAutomaticSwitch() && IsSecureEventInputEnabled() == on)
        [self selectIMK:on automatically:YES];
}

-(void)updateSecureInputObservation:(BOOL)on {
    pid_t pid = 0;
    if (on) {
        NSDictionary* session = CFBridgingRelease(CGSessionCopyCurrentDictionary());
        pid = [[session objectForKey:@"kCGSSessionSecureInputPID"] intValue];
    }

    BOOL wasOn = _secureInputState.isEnabled;
    NSString* previousReport = _secureInputState.reportedAppDescription;
    NSRunningApplication* frontApp = [NSWorkspace sharedWorkspace].frontmostApplication;
    if (on != wasOn)
        _secureInputInitialApplication = on ? frontApp : nil;
    _secureInputApplication = pid > 0 ? [NSRunningApplication runningApplicationWithProcessIdentifier:pid] : nil;
    [_secureInputState observeEnabled:on reportedPID:pid reportedName:[self processName:pid]
                            frontPID:frontApp.processIdentifier frontName:frontApp.localizedName at:[NSDate date]];

    if (on != wasOn) {
        _secureInputNotified = NO;
        RequestNewSession();
        if (on)
            VKLog(@"secure-input", @"on (macOS reports %@; unverified; first observed with %@)",
                  _secureInputState.reportedAppDescription, _secureInputState.initialAppDescription);
        else
            VKLog(@"secure-input", @"off");
        [self updateSecureInputMenu];
        [self updateStatusIcon];

        if (!on) {
            if (@available(macOS 10.14, *)) {
                [[UNUserNotificationCenter currentNotificationCenter] removeDeliveredNotificationsWithIdentifiers:@[SECURE_INPUT_NOTIFICATION]];
            }
        }
    } else if (on && ![previousReport isEqualToString:_secureInputState.reportedAppDescription]) {
        //The reported PID may follow focus. Keep the first observation and notification timer intact.
        [self updateSecureInputMenu];
    }

    //notify only in Vietnamese mode: in English mode typing still works
    if (on && !_usingIMK && !_secureInputNotified && vLanguage == 1 &&
        -[_secureInputState.detectedAt timeIntervalSinceNow] >= SECURE_INPUT_NOTIFY_DELAY) {
        _secureInputNotified = YES;
        [self notifySecureInput];
    }
}

//nil when Secure Input is off
-(NSString*)secureInputStatus {
    return _secureInputState.isEnabled ? _secureInputState.reportedAppDescription : nil;
}

-(NSString*)secureInputDetectionTime {
    return _secureInputState.isEnabled ? _secureInputState.detectionTimeDescription : nil;
}

-(NSString*)secureInputInitialApp {
    return _secureInputState.isEnabled ? _secureInputState.initialAppDescription : nil;
}

-(NSRunningApplication*)secureInputReportedApplication {
    return [self openableSecureInputApplication:_secureInputApplication];
}

-(NSRunningApplication*)secureInputInitialApplication {
    return [self openableSecureInputApplication:_secureInputInitialApplication];
}

-(NSRunningApplication*)openableSecureInputApplication:(NSRunningApplication*)app {
    if (!_secureInputState.isEnabled || app == nil || app.terminated ||
        app.processIdentifier == getpid() || app.activationPolicy != NSApplicationActivationPolicyRegular)
        return nil;
    return app;
}

-(NSString*)processName:(pid_t)pid {
    if (pid <= 0)
        return nil;
    NSString* name = [NSRunningApplication runningApplicationWithProcessIdentifier:pid].localizedName;
    if (name.length > 0)
        return name;
    //not a normal app, such as loginwindow
    char procName[256];
    if (proc_name(pid, procName, sizeof(procName)) > 0)
        return [NSString stringWithUTF8String:procName];
    return nil;
}

-(void)updateSecureInputMenu {
    mnuSecureInput.title = _usingIMK ? @"Secure Input đang bật · Đang dùng IMK…" : @"Secure Input đang chặn Event Tap…";
    mnuSecureInput.hidden = !_secureInputState.isEnabled;
    mnuSecureInputSeparator.hidden = !_secureInputState.isEnabled;
    NSString* details = _secureInputState.isEnabled ? _secureInputState.detailsDescription : nil;
    mnuSecureInput.toolTip = details;
    NSString *mode = _usingIMK ? @"ViKey · IMK" : @"ViKey · Event Tap";
    if (_automaticSwitch) mode = [mode stringByAppendingString:@" · Tự động"];
    statusItem.button.toolTip = details ? [NSString stringWithFormat:@"%@\nSecure Input đang bật\n%@", mode, details] : mode;
}

-(void)notifySecureInput {
    if (@available(macOS 10.14, *)) {
        NSDate* detectedAt = _secureInputState.detectedAt;
        UNUserNotificationCenter* center = [UNUserNotificationCenter currentNotificationCenter];
        [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert completionHandler:^(BOOL granted, NSError* error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                //Authorization can return after Secure Input is off or another observation has started.
                if (!granted || self->_usingIMK || ![detectedAt isEqualToDate:self->_secureInputState.detectedAt])
                    return;
                UNMutableNotificationContent* content = [[UNMutableNotificationContent alloc] init];
                content.title = @"Secure Input đang chặn Event Tap";
                content.body = self->_shortcutTitle
                    ? [NSString stringWithFormat:@"Nhấn %@ để chuyển sang IMK và gõ tiếng Việt trong ô văn bản thường.", self->_shortcutTitle]
                    : @"Chọn Chuyển sang IMK trong menu ViKey để gõ tiếng Việt trong ô văn bản thường.";
                UNNotificationRequest* request = [UNNotificationRequest requestWithIdentifier:SECURE_INPUT_NOTIFICATION content:content trigger:nil];
                [center addNotificationRequest:request withCompletionHandler:nil];
            });
        }];
    }
}

-(void)onSecureInputSelected {
    [self checkSecureInput];
    if (!_secureInputState.isEnabled)
        return;
    //Capture the app before showing the alert: macOS may report ViKey once the alert has focus.
    NSRunningApplication* app = [self secureInputReportedApplication] ?: [self secureInputInitialApplication];

    NSAlert *alert = [[NSAlert alloc] init];
    [alert setMessageText:@"Secure Input đang bật"];
    NSString* explanation = @"Secure Input chặn Event Tap. Bạn có thể dùng IMK trong ô văn bản thường mà không cần tắt Secure Input của Terminal. Ô mật khẩu vẫn do macOS bảo vệ.\n\n"
                            @"Tên ứng dụng macOS báo và ứng dụng khi phát hiện chỉ là đầu mối, có thể khác ứng dụng đã bật Secure Input.";
    [alert setInformativeText:[NSString stringWithFormat:@"%@\n\n%@", _secureInputState.detailsDescription, explanation]];
    BOOL offerIMK = !_usingIMK;
    if (offerIMK) [alert addButtonWithTitle:@"Chuyển sang IMK"];
    [alert addButtonWithTitle:@"Đóng"];
    BOOL canOpenApp = app != nil;
    if (canOpenApp)
        [alert addButtonWithTitle:[NSString stringWithFormat:@"Mở %@", app.localizedName ?: @"ứng dụng macOS báo"]];

    [alert.window makeKeyAndOrderFront:nil];
    [alert.window setLevel:NSStatusWindowLevel];
    NSModalResponse response = [alert runModal];
    if (offerIMK && response == NSAlertFirstButtonReturn && !_usingIMK)
        [self toggleInputMechanism];
    else if (response == (offerIMK ? NSAlertThirdButtonReturn : NSAlertSecondButtonReturn) && canOpenApp && !app.terminated)
        [app activateWithOptions:0];
}

//show the banner even when OpenKey is the active app
-(void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification
        withCompletionHandler:(void (^)(UNNotificationPresentationOptions))completionHandler API_AVAILABLE(macos(10.14)) {
    if (@available(macOS 11.0, *)) {
        completionHandler(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList);
    } else {
        completionHandler(UNNotificationPresentationOptionNone);
    }
}

-(void)userNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)response
        withCompletionHandler:(void (^)(void))completionHandler API_AVAILABLE(macos(10.14)) {
    if ([response.notification.request.identifier isEqualToString:SECURE_INPUT_NOTIFICATION]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self onSecureInputSelected];
        });
    }
    completionHandler();
}

#pragma mark -Short key event
-(void)onSwitchLanguage {
    [self onInputMethodSelected];
}

#pragma mark Reset OpenKey after mac computer awake
-(void)receiveWakeNote: (NSNotification*)note {
    VKLog(@"app", @"Mac woke up");
    [OpenKeyManager initEventTap];
}

-(void)receiveSleepNote: (NSNotification*)note {
    VKLog(@"app", @"Mac goes to sleep");
    [OpenKeyManager stopEventTap];
}

-(void)receiveActiveSpaceChanged: (NSNotification*)note {
    RequestNewSession();
}

-(void)activeAppChanged: (NSNotification*)note {
    //the typing app changes too: it applies its remembered mode (smart switch) and the "always English" list
    OnFrontAppChanged();
    [_automaticSwitch frontApplicationChanged];
    [self updateStatusIcon];
}

-(void)registerSupportedNotification {
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(receiveWakeNote:)
                                                               name: NSWorkspaceDidWakeNotification object: NULL];
    
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(receiveSleepNote:)
                                                               name: NSWorkspaceWillSleepNotification object: NULL];
    
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(receiveActiveSpaceChanged:)
                                                               name: NSWorkspaceActiveSpaceDidChangeNotification object: NULL];
    
    [[[NSWorkspace sharedWorkspace] notificationCenter] addObserver: self
                                                           selector: @selector(activeAppChanged:)
                                                               name: NSWorkspaceDidActivateApplicationNotification object: NULL];
}
@end
