//
//  AppDelegate.h
//  ModernKey
//
//  Created by Tuyen on 1/18/19.
//  Copyright © 2019 Tuyen Mai. All rights reserved.
//

#import <Cocoa/Cocoa.h>

#define OPENKEY_BUNDLE @"com.hkvn.vikey"

NS_ASSUME_NONNULL_BEGIN

@interface AppDelegate : NSObject <NSApplicationDelegate>

/// reads the settings into the engine and refreshes the menu
-(void)fillData;
-(void)onImputMethodChanged:(BOOL)willNotify;
-(void)onInputMethodSelected;
-(void)updateStatusIcon;
@property (nonatomic, readonly) BOOL usingIMK;
@property (nonatomic, readonly, nullable) NSString* mechanismShortcutWarning;
-(void)toggleInputMechanism;
-(void)inputSourceChanged:(BOOL)usingIMK;

-(void)onInputTypeSelectedIndex:(int)index;
-(void)onCodeTableChanged:(int)index;

-(void)setRunOnStartup:(BOOL)val;
-(void)loadDefaultConfig;

-(void)setGrayIcon:(BOOL)val;

-(void)onMacroSelected;
-(void)onReconvertSelected;
-(void)onDiagnosticsSelected;
/// the unverified app macOS reports; nil when Secure Input is off
-(NSString* _Nullable)secureInputStatus;
-(NSString* _Nullable)secureInputDetectionTime;
-(NSString* _Nullable)secureInputInitialApp;
/// the reported app, only while it is still running and can be opened (never ViKey itself)
-(NSRunningApplication* _Nullable)secureInputReportedApplication;
-(NSRunningApplication* _Nullable)secureInputInitialApplication;
-(void)onQuickConvert;
-(void)setQuickConvertString;

-(void)showIconOnDock:(BOOL)val;
@end

NS_ASSUME_NONNULL_END

