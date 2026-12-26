// EncoreRexFix: app-specific CloudKit fallback for Rex on iOS 16.
// This is intentionally separate from EncoreApps16: it is loaded only into
// tv.rexnow.app by ElleKit and never changes the shared compatibility core.
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>

static id (*origContainer)(id, SEL) = NULL;
static id rexContainer(id self, SEL _cmd) {
    // Returning nil makes callers use their documented local-store fallback.
    // Do not fabricate CKContainer/CKSyncEngine objects: their iOS 17 ABI is
    // not present on iOS 16 and a fake object would cause a later crash.
    NSLog(@"EncoreRexFix: disabled CloudKit default container for Rex");
    return nil;
}

static void hookClassMethod(NSString *className, NSString *selectorName) {
    Class cls = NSClassFromString(className);
    if (!cls) return;
    Class meta = object_getClass(cls);
    SEL sel = NSSelectorFromString(selectorName);
    Method method = class_getClassMethod(cls, sel);
    if (!method) return;
    IMP old = method_getImplementation(method);
    if (old == (IMP)rexContainer) return;
    if ([selectorName isEqualToString:@"defaultContainer"]) {
        origContainer = (id (*)(id, SEL))old;
        method_setImplementation(method, (IMP)rexContainer);
        NSLog(@"EncoreRexFix: hooked +[%@ %@]", className, selectorName);
    }
    (void)meta;
}

__attribute__((constructor)) static void EncoreRexFixLoad(void) {
    @autoreleasepool {
        NSString *bundle = NSBundle.mainBundle.bundleIdentifier;
        if (![bundle isEqualToString:@"tv.rexnow.app"]) return;
        // CKContainer exists on iOS 16; this is safe to discover dynamically
        // and avoids linking the fix against an unavailable SDK symbol.
        hookClassMethod(@"CKContainer", @"defaultContainer");
        NSLog(@"EncoreRexFix: loaded for Rex");
    }
}
