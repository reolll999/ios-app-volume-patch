#import "AudioSessionPatch.h"
#import "PatchPreferences.h"
#import <AVFoundation/AVFoundation.h>
#import <objc/runtime.h>

static void SwizzleInstanceMethod(Class cls, SEL originalSelector, SEL swizzledSelector) {
    Method originalMethod = class_getInstanceMethod(cls, originalSelector);
    Method swizzledMethod = class_getInstanceMethod(cls, swizzledSelector);
    if (!originalMethod || !swizzledMethod) {
        return;
    }
    BOOL didAdd = class_addMethod(cls,
                                  originalSelector,
                                  method_getImplementation(swizzledMethod),
                                  method_getTypeEncoding(swizzledMethod));
    if (didAdd) {
        class_replaceMethod(cls,
                            swizzledSelector,
                            method_getImplementation(originalMethod),
                            method_getTypeEncoding(originalMethod));
    } else {
        method_exchangeImplementations(originalMethod, swizzledMethod);
    }
}

static AVAudioSessionCategory AdjustedCategory(AVAudioSessionCategory category) {
    if (![PatchPreferences shared].disableDucking) {
        return category;
    }
    // SoloAmbient 会直接暂停后台音乐，改为 Ambient 以允许混音
    if ([category isEqualToString:AVAudioSessionCategorySoloAmbient]) {
        return AVAudioSessionCategoryAmbient;
    }
    return category;
}

static AVAudioSessionCategoryOptions AdjustedOptions(AVAudioSessionCategory category,
                                                     AVAudioSessionCategoryOptions options) {
    if (![PatchPreferences shared].disableDucking) {
        return options;
    }

    // 1. 清除所有会压低或打断后台音频的标志位
    options &= ~AVAudioSessionCategoryOptionDuckOthers;
    options &= ~AVAudioSessionCategoryOptionInterruptSpokenAudioAndMixWithOthers;

    // 2. 对支持混音的类别强制加上 MixWithOthers
    if ([category isEqualToString:AVAudioSessionCategoryPlayback] ||
        [category isEqualToString:AVAudioSessionCategoryPlayAndRecord] ||
        [category isEqualToString:AVAudioSessionCategoryMultiRoute]) {
        options |= AVAudioSessionCategoryOptionMixWithOthers;
    }
    return options;
}

@interface AVAudioSession (AppAudioPatch)
- (BOOL)aap_setCategory:(AVAudioSessionCategory)category error:(NSError **)outError;
- (BOOL)aap_setCategory:(AVAudioSessionCategory)category
            withOptions:(AVAudioSessionCategoryOptions)options
                  error:(NSError **)outError;
- (BOOL)aap_setCategory:(AVAudioSessionCategory)category
                   mode:(AVAudioSessionMode)mode
                options:(AVAudioSessionCategoryOptions)options
                  error:(NSError **)outError;
- (BOOL)aap_setCategory:(AVAudioSessionCategory)category
                   mode:(AVAudioSessionMode)mode
     routeSharingPolicy:(AVAudioSessionRouteSharingPolicy)policy
                options:(AVAudioSessionCategoryOptions)options
                  error:(NSError **)outError;
- (BOOL)aap_setActive:(BOOL)active
          withOptions:(AVAudioSessionSetActiveOptions)options
                error:(NSError **)outError;
@end

@implementation AVAudioSession (AppAudioPatch)

- (BOOL)aap_setCategory:(AVAudioSessionCategory)category error:(NSError **)outError {
    if ([PatchPreferences shared].disableDucking) {
        AVAudioSessionCategory safeCategory = AdjustedCategory(category);
        AVAudioSessionCategoryOptions safeOptions = AdjustedOptions(safeCategory, 0);
        return [self aap_setCategory:safeCategory withOptions:safeOptions error:outError];
    }
    return [self aap_setCategory:category error:outError];
}

- (BOOL)aap_setCategory:(AVAudioSessionCategory)category
            withOptions:(AVAudioSessionCategoryOptions)options
                  error:(NSError **)outError {
    AVAudioSessionCategory safeCategory = AdjustedCategory(category);
    AVAudioSessionCategoryOptions safeOptions = AdjustedOptions(safeCategory, options);
    return [self aap_setCategory:safeCategory withOptions:safeOptions error:outError];
}

- (BOOL)aap_setCategory:(AVAudioSessionCategory)category
                   mode:(AVAudioSessionMode)mode
                options:(AVAudioSessionCategoryOptions)options
                  error:(NSError **)outError {
    AVAudioSessionCategory safeCategory = AdjustedCategory(category);
    AVAudioSessionCategoryOptions safeOptions = AdjustedOptions(safeCategory, options);
    return [self aap_setCategory:safeCategory mode:mode options:safeOptions error:outError];
}

- (BOOL)aap_setCategory:(AVAudioSessionCategory)category
                   mode:(AVAudioSessionMode)mode
     routeSharingPolicy:(AVAudioSessionRouteSharingPolicy)policy
                options:(AVAudioSessionCategoryOptions)options
                  error:(NSError **)outError {
    AVAudioSessionCategory safeCategory = AdjustedCategory(category);
    AVAudioSessionCategoryOptions safeOptions = AdjustedOptions(safeCategory, options);
    return [self aap_setCategory:safeCategory
                            mode:mode
              routeSharingPolicy:policy
                         options:safeOptions
                           error:outError];
}

- (BOOL)aap_setActive:(BOOL)active
          withOptions:(AVAudioSessionSetActiveOptions)options
                error:(NSError **)outError {
    if (active && [PatchPreferences shared].disableDucking) {
        AVAudioSessionCategory currentCat = AdjustedCategory(self.category);
        AVAudioSessionCategoryOptions currentOpts = AdjustedOptions(currentCat, self.categoryOptions);
        [self aap_setCategory:currentCat withOptions:currentOpts error:nil];
    }
    return [self aap_setActive:active withOptions:options error:outError];
}

@end

@implementation AudioSessionPatch

+ (void)install {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        Class cls = [AVAudioSession class];
        SwizzleInstanceMethod(cls,
                              @selector(setCategory:error:),
                              @selector(aap_setCategory:error:));
        SwizzleInstanceMethod(cls,
                              @selector(setCategory:withOptions:error:),
                              @selector(aap_setCategory:withOptions:error:));
        SwizzleInstanceMethod(cls,
                              @selector(setCategory:mode:options:error:),
                              @selector(aap_setCategory:mode:options:error:));
        SwizzleInstanceMethod(cls,
                              @selector(setCategory:mode:routeSharingPolicy:options:error:),
                              @selector(aap_setCategory:mode:routeSharingPolicy:options:error:));
        SwizzleInstanceMethod(cls,
                              @selector(setActive:withOptions:error:),
                              @selector(aap_setActive:withOptions:error:));

        [[NSNotificationCenter defaultCenter] addObserverForName:AppAudioPatchPreferencesDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
            if ([PatchPreferences shared].disableDucking) {
                AVAudioSession *session = [AVAudioSession sharedInstance];
                AVAudioSessionCategory cat = AdjustedCategory(session.category);
                AVAudioSessionCategoryOptions opts = AdjustedOptions(cat, session.categoryOptions);
                [session setCategory:cat withOptions:opts error:nil];
            }
        }];
    });
}

@end
