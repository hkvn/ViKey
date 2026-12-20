#import <Cocoa/Cocoa.h>
#import "../InputMethod/Shared.h"

NS_ASSUME_NONNULL_BEGIN
/// TIS can keep its old list in the process that first installed a new bundle.
extern NSErrorDomain const VKInputSourceErrorDomain;
enum { VKInputSourceNeedsRelaunch = 1, VKInputSourceOtherMethod };
typedef NS_ENUM(NSInteger, VKSetupRequest) {
    VKSetupNone, VKSetupManual, VKSetupAutomatic
};

/// All TIS and Carbon calls run on the main thread, never in the event tap.
@interface VKInputSources : NSObject
-(instancetype)initWithToggle:(dispatch_block_t)toggle;
/// Pass zero to unregister. Returns the Carbon error if the shortcut is taken.
-(OSStatus)setShortcut:(int)shortcut;
+(NSString*)currentID;
/// First installation can require a new TIS cache. Only the surviving instance consumes the request.
+(void)requestSetupAfterRelaunch:(VKSetupRequest)request;
+(VKSetupRequest)consumeSetupRequest;
/// Returns the requested source ID. Check currentID again after macOS processes the selection.
-(nullable NSString*)selectIMK:(BOOL)useIMK automatically:(BOOL)automatic error:(NSError**)error;
@end
NS_ASSUME_NONNULL_END
