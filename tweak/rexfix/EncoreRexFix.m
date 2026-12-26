// EncoreRexFix: app-specific CloudKit fallback for Rex on iOS 16.
// This is intentionally separate from EncoreApps16: it is loaded only into
// tv.rexnow.app by ElleKit and never changes the shared compatibility core.
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static id rexContainer(id self, SEL _cmd) {
    NSLog(@"EncoreRexFix: disabled CloudKit default container for Rex");
    (void)self; (void)_cmd;
    return nil;
}

static id rexInitWithIdentifier(id self, SEL _cmd, id identifier) {
    NSLog(@"EncoreRexFix: disabled CloudKit container %@ for Rex", identifier);
    (void)self; (void)_cmd; (void)identifier;
    return nil;
}

static void replaceIfPresent(Class cls, SEL selector, IMP replacement, const char *name) {
    Method method = class_getClassMethod(cls, selector);
    if (!method) return;
    method_setImplementation(method, replacement);
    NSLog(@"EncoreRexFix: hooked +[%s %@]", class_getName(cls), NSStringFromSelector(selector));
    (void)name;
}

__attribute__((constructor)) static void EncoreRexFixLoad(void) {
    @autoreleasepool {
        NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
        if (![bundle isEqualToString:@"tv.rexnow.app"]) return;
        Class ck = NSClassFromString(@"CKContainer");
        if (ck) {
            replaceIfPresent(ck, NSSelectorFromString(@"defaultContainer"), (IMP)rexContainer, "defaultContainer");
            replaceIfPresent(ck, NSSelectorFromString(@"containerWithIdentifier:"), (IMP)rexInitWithIdentifier, "containerWithIdentifier:");
        } else {
            NSLog(@"EncoreRexFix: CKContainer class absent");
        }
        NSLog(@"EncoreRexFix: loaded for Rex");
    }
}
