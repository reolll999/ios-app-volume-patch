#import "AudioVolumePatch.h"
#import "PatchPreferences.h"
#import "Vendor/fishhook.h"
#import <AVFoundation/AVFoundation.h>
#import <AudioToolbox/AudioToolbox.h>
#import <objc/runtime.h>
#import <pthread.h>

static const void *kOriginalVolumeAssocKey = &kOriginalVolumeAssocKey;

static NSHashTable<AVPlayer *> *gTrackedAVPlayers = nil;
static NSHashTable<AVAudioPlayer *> *gTrackedAVAudioPlayers = nil;
static NSHashTable<AVAudioMixerNode *> *gTrackedMixerNodes = nil;
static id gObjCLock = nil;

// 追踪活跃的 AudioQueue 及其原始音量（覆盖 C 层自研解码器，如部分音乐/播客 App）
static pthread_mutex_t gQueueMutex = PTHREAD_MUTEX_INITIALIZER;
static CFMutableDictionaryRef gTrackedAudioQueues = NULL;

static OSStatus (*orig_AudioQueueSetParameter)(AudioQueueRef inAQ,
                                               AudioQueueParameterID inParamID,
                                               AudioQueueParameterValue inValue) = NULL;
static OSStatus (*orig_AudioQueueStart)(AudioQueueRef inAQ,
                                        const AudioTimeStamp * _Nullable inStartTime) = NULL;
static OSStatus (*orig_AudioQueueDispose)(AudioQueueRef inAQ, Boolean inImmediate) = NULL;
static OSStatus (*orig_AudioUnitSetParameter)(AudioUnit inUnit,
                                              AudioUnitParameterID inID,
                                              AudioUnitScope inScope,
                                              AudioUnitElement inElement,
                                              AudioUnitParameterValue inValue,
                                              UInt32 inBufferOffsetInFrames) = NULL;

static float OriginalVolumeForObject(id obj) {
    NSNumber *num = objc_getAssociatedObject(obj, kOriginalVolumeAssocKey);
    return num ? num.floatValue : 1.0f;
}

static void SetOriginalVolumeForObject(id obj, float vol) {
    objc_setAssociatedObject(obj, kOriginalVolumeAssocKey, @(vol), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SwizzleVolMethod(Class cls, SEL originalSelector, SEL swizzledSelector) {
    Method originalMethod = class_getInstanceMethod(cls, originalSelector);
    Method swizzledMethod = class_getInstanceMethod(cls, swizzledSelector);
    if (!originalMethod || !swizzledMethod) return;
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

#pragma mark - C-Level AudioQueue / AudioUnit Hooks

static OSStatus hooked_AudioQueueSetParameter(AudioQueueRef inAQ,
                                              AudioQueueParameterID inParamID,
                                              AudioQueueParameterValue inValue) {
    if (inParamID == kAudioQueueParam_Volume && inAQ != NULL) {
        pthread_mutex_lock(&gQueueMutex);
        if (gTrackedAudioQueues) {
            NSNumber *origVal = @(inValue);
            CFDictionarySetValue(gTrackedAudioQueues, inAQ, (__bridge const void *)origVal);
        }
        pthread_mutex_unlock(&gQueueMutex);

        float scaled = inValue * [PatchPreferences shared].effectiveVolume;
        return orig_AudioQueueSetParameter(inAQ, inParamID, scaled);
    }
    return orig_AudioQueueSetParameter(inAQ, inParamID, inValue);
}

static OSStatus hooked_AudioQueueStart(AudioQueueRef inAQ,
                                       const AudioTimeStamp * _Nullable inStartTime) {
    if (inAQ != NULL && orig_AudioQueueSetParameter != NULL) {
        float origVol = 1.0f;
        pthread_mutex_lock(&gQueueMutex);
        if (gTrackedAudioQueues) {
            const void *existing = CFDictionaryGetValue(gTrackedAudioQueues, inAQ);
            if (existing) {
                origVol = [(__bridge NSNumber *)existing floatValue];
            } else {
                NSNumber *defaultVal = @(1.0f);
                CFDictionarySetValue(gTrackedAudioQueues, inAQ, (__bridge const void *)defaultVal);
            }
        }
        pthread_mutex_unlock(&gQueueMutex);
        orig_AudioQueueSetParameter(inAQ, kAudioQueueParam_Volume, origVol * [PatchPreferences shared].effectiveVolume);
    }
    return orig_AudioQueueStart(inAQ, inStartTime);
}

static OSStatus hooked_AudioQueueDispose(AudioQueueRef inAQ, Boolean inImmediate) {
    if (inAQ != NULL) {
        pthread_mutex_lock(&gQueueMutex);
        if (gTrackedAudioQueues) {
            CFDictionaryRemoveValue(gTrackedAudioQueues, inAQ);
        }
        pthread_mutex_unlock(&gQueueMutex);
    }
    return orig_AudioQueueDispose(inAQ, inImmediate);
}

static OSStatus hooked_AudioUnitSetParameter(AudioUnit inUnit,
                                             AudioUnitParameterID inID,
                                             AudioUnitScope inScope,
                                             AudioUnitElement inElement,
                                             AudioUnitParameterValue inValue,
                                             UInt32 inBufferOffsetInFrames) {
    if (inID == kHALOutputParam_Volume || inID == kMultiChannelMixerParam_Volume) {
        float scaled = inValue * [PatchPreferences shared].effectiveVolume;
        return orig_AudioUnitSetParameter(inUnit, inID, inScope, inElement, scaled, inBufferOffsetInFrames);
    }
    return orig_AudioUnitSetParameter(inUnit, inID, inScope, inElement, inValue, inBufferOffsetInFrames);
}

#pragma mark - Objective-C Audio Player Hooks

@interface AVPlayer (AppAudioPatchVolume)
- (void)aap_setVolume:(float)volume;
- (void)aap_play;
- (void)aap_playImmediatelyAtRate:(float)rate;
@end

@implementation AVPlayer (AppAudioPatchVolume)

- (void)aap_trackAndApplyVolume {
    @synchronized (gObjCLock) {
        [gTrackedAVPlayers addObject:self];
    }
    float scaled = OriginalVolumeForObject(self) * [PatchPreferences shared].effectiveVolume;
    [self aap_setVolume:scaled];
}

- (void)aap_setVolume:(float)volume {
    SetOriginalVolumeForObject(self, volume);
    [self aap_trackAndApplyVolume];
}

- (void)aap_play {
    [self aap_trackAndApplyVolume];
    [self aap_play];
}

- (void)aap_playImmediatelyAtRate:(float)rate {
    [self aap_trackAndApplyVolume];
    [self aap_playImmediatelyAtRate:rate];
}

@end

@interface AVAudioPlayer (AppAudioPatchVolume)
- (void)aap_setVolume:(float)volume;
- (BOOL)aap_play;
- (BOOL)aap_playAtTime:(NSTimeInterval)time;
@end

@implementation AVAudioPlayer (AppAudioPatchVolume)

- (void)aap_trackAndApplyVolume {
    @synchronized (gObjCLock) {
        [gTrackedAVAudioPlayers addObject:self];
    }
    float scaled = OriginalVolumeForObject(self) * [PatchPreferences shared].effectiveVolume;
    [self aap_setVolume:scaled];
}

- (void)aap_setVolume:(float)volume {
    SetOriginalVolumeForObject(self, volume);
    [self aap_trackAndApplyVolume];
}

- (BOOL)aap_play {
    [self aap_trackAndApplyVolume];
    return [self aap_play];
}

- (BOOL)aap_playAtTime:(NSTimeInterval)time {
    [self aap_trackAndApplyVolume];
    return [self aap_playAtTime:time];
}

@end

@interface AVAudioMixerNode (AppAudioPatchVolume)
- (void)aap_setOutputVolume:(float)outputVolume;
@end

@implementation AVAudioMixerNode (AppAudioPatchVolume)

- (void)aap_trackAndApplyVolume {
    @synchronized (gObjCLock) {
        [gTrackedMixerNodes addObject:self];
    }
    float scaled = OriginalVolumeForObject(self) * [PatchPreferences shared].effectiveVolume;
    [self aap_setOutputVolume:scaled];
}

- (void)aap_setOutputVolume:(float)outputVolume {
    SetOriginalVolumeForObject(self, outputVolume);
    [self aap_trackAndApplyVolume];
}

@end

@interface AVAudioEngine (AppAudioPatchVolume)
- (BOOL)aap_startAndReturnError:(NSError **)outError;
@end

@implementation AVAudioEngine (AppAudioPatchVolume)

- (BOOL)aap_startAndReturnError:(NSError **)outError {
    AVAudioMixerNode *mixer = self.mainMixerNode;
    if (mixer) {
        [mixer aap_trackAndApplyVolume];
    }
    return [self aap_startAndReturnError:outError];
}

@end

@interface AVSpeechSynthesizer (AppAudioPatchVolume)
- (void)aap_speakUtterance:(AVSpeechUtterance *)utterance;
@end

@implementation AVSpeechSynthesizer (AppAudioPatchVolume)

- (void)aap_speakUtterance:(AVSpeechUtterance *)utterance {
    if (utterance) {
        utterance.volume = utterance.volume * [PatchPreferences shared].effectiveVolume;
    }
    [self aap_speakUtterance:utterance];
}

@end

#pragma mark - Live Reapply Helper

static void ApplyEffectiveVolumeToAllActivePlayers(void) {
    float multiplier = [PatchPreferences shared].effectiveVolume;

    NSArray<AVPlayer *> *avPlayers = nil;
    NSArray<AVAudioPlayer *> *audioPlayers = nil;
    NSArray<AVAudioMixerNode *> *mixers = nil;

    @synchronized (gObjCLock) {
        avPlayers = [gTrackedAVPlayers allObjects];
        audioPlayers = [gTrackedAVAudioPlayers allObjects];
        mixers = [gTrackedMixerNodes allObjects];
    }

    for (AVPlayer *player in avPlayers) {
        [player aap_setVolume:OriginalVolumeForObject(player) * multiplier];
    }
    for (AVAudioPlayer *player in audioPlayers) {
        [player aap_setVolume:OriginalVolumeForObject(player) * multiplier];
    }
    for (AVAudioMixerNode *mixer in mixers) {
        [mixer aap_setOutputVolume:OriginalVolumeForObject(mixer) * multiplier];
    }

    // 同步更新活跃的 C 层 AudioQueue
    if (orig_AudioQueueSetParameter != NULL) {
        pthread_mutex_lock(&gQueueMutex);
        if (gTrackedAudioQueues) {
            CFIndex count = CFDictionaryGetCount(gTrackedAudioQueues);
            if (count > 0) {
                const void **keys = (const void **)malloc(sizeof(void *) * (size_t)count);
                const void **vals = (const void **)malloc(sizeof(void *) * (size_t)count);
                if (keys && vals) {
                    CFDictionaryGetKeysAndValues(gTrackedAudioQueues, keys, vals);
                    for (CFIndex i = 0; i < count; i++) {
                        AudioQueueRef queue = (AudioQueueRef)keys[i];
                        float origVol = [(__bridge NSNumber *)vals[i] floatValue];
                        orig_AudioQueueSetParameter(queue, kAudioQueueParam_Volume, origVol * multiplier);
                    }
                }
                free(keys);
                free(vals);
            }
        }
        pthread_mutex_unlock(&gQueueMutex);
    }
}

@implementation AudioVolumePatch

+ (void)install {
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        gObjCLock = [[NSObject alloc] init];
        gTrackedAVPlayers = [NSHashTable weakObjectsHashTable];
        gTrackedAVAudioPlayers = [NSHashTable weakObjectsHashTable];
        gTrackedMixerNodes = [NSHashTable weakObjectsHashTable];

        // CFDictionary 使用指针 key、CFType value（NSNumber）
        gTrackedAudioQueues = CFDictionaryCreateMutable(kCFAllocatorDefault,
                                                        0,
                                                        NULL,
                                                        &kCFTypeDictionaryValueCallBacks);

        // 1. Objective-C 运行时 Swizzling
        SwizzleVolMethod([AVPlayer class], @selector(setVolume:), @selector(aap_setVolume:));
        SwizzleVolMethod([AVPlayer class], @selector(play), @selector(aap_play));
        SwizzleVolMethod([AVPlayer class], @selector(playImmediatelyAtRate:), @selector(aap_playImmediatelyAtRate:));

        SwizzleVolMethod([AVAudioPlayer class], @selector(setVolume:), @selector(aap_setVolume:));
        SwizzleVolMethod([AVAudioPlayer class], @selector(play), @selector(aap_play));
        SwizzleVolMethod([AVAudioPlayer class], @selector(playAtTime:), @selector(aap_playAtTime:));

        SwizzleVolMethod([AVAudioMixerNode class], @selector(setOutputVolume:), @selector(aap_setOutputVolume:));
        SwizzleVolMethod([AVAudioEngine class], @selector(startAndReturnError:), @selector(aap_startAndReturnError:));
        SwizzleVolMethod([AVSpeechSynthesizer class], @selector(speakUtterance:), @selector(aap_speakUtterance:));

        // 2. C 语言 CoreAudio 符号 Hook（fishhook）
        struct rebinding rebindings[] = {
            {"AudioQueueSetParameter", (void *)hooked_AudioQueueSetParameter, (void **)&orig_AudioQueueSetParameter},
            {"AudioQueueStart", (void *)hooked_AudioQueueStart, (void **)&orig_AudioQueueStart},
            {"AudioQueueDispose", (void *)hooked_AudioQueueDispose, (void **)&orig_AudioQueueDispose},
            {"AudioUnitSetParameter", (void *)hooked_AudioUnitSetParameter, (void **)&orig_AudioUnitSetParameter}
        };
        rebind_symbols(rebindings, sizeof(rebindings) / sizeof(struct rebinding));

        // 3. 监听悬浮调音台滑块变动，实时生效
        [[NSNotificationCenter defaultCenter] addObserverForName:AppAudioPatchPreferencesDidChangeNotification
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(__unused NSNotification *note) {
            ApplyEffectiveVolumeToAllActivePlayers();
        }];
    });
}

@end
