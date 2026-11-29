#import "PatchPreferences.h"

NSNotificationName const AppAudioPatchPreferencesDidChangeNotification = @"com.appaudiopatch.preferences.changed";

static NSString * const kPrefVolumeKey = @"com.appaudiopatch.volume";
static NSString * const kPrefMutedKey = @"com.appaudiopatch.muted";
static NSString * const kPrefDisableDuckingKey = @"com.appaudiopatch.disableDucking";
static NSString * const kPrefHideFloatingKey = @"com.appaudiopatch.hideFloating";

@implementation PatchPreferences

+ (instancetype)shared {
    static PatchPreferences *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
        if ([defaults objectForKey:kPrefVolumeKey] != nil) {
            _volume = [self clampVolume:[defaults floatForKey:kPrefVolumeKey]];
        } else {
            _volume = 1.0f;
        }
        _muted = [defaults boolForKey:kPrefMutedKey];
        if ([defaults objectForKey:kPrefDisableDuckingKey] != nil) {
            _disableDucking = [defaults boolForKey:kPrefDisableDuckingKey];
        } else {
            _disableDucking = YES;
        }
        _floatingButtonHidden = [defaults boolForKey:kPrefHideFloatingKey];
    }
    return self;
}

- (float)clampVolume:(float)value {
    if (value < 0.0f) return 0.0f;
    if (value > 1.0f) return 1.0f;
    return value;
}

- (float)effectiveVolume {
    return self.muted ? 0.0f : self.volume;
}

- (void)setVolume:(float)volume {
    float clamped = [self clampVolume:volume];
    if (fabsf(_volume - clamped) < 0.0001f && !_muted) {
        return;
    }
    _volume = clamped;
    if (_volume > 0.0f && _muted) {
        _muted = NO;
        [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kPrefMutedKey];
    }
    [[NSUserDefaults standardUserDefaults] setFloat:_volume forKey:kPrefVolumeKey];
    [self notifyChanged];
}

- (void)setMuted:(BOOL)muted {
    if (_muted == muted) return;
    _muted = muted;
    [[NSUserDefaults standardUserDefaults] setBool:_muted forKey:kPrefMutedKey];
    [self notifyChanged];
}

- (void)setDisableDucking:(BOOL)disableDucking {
    if (_disableDucking == disableDucking) return;
    _disableDucking = disableDucking;
    [[NSUserDefaults standardUserDefaults] setBool:_disableDucking forKey:kPrefDisableDuckingKey];
    [self notifyChanged];
}

- (void)setFloatingButtonHidden:(BOOL)floatingButtonHidden {
    if (_floatingButtonHidden == floatingButtonHidden) return;
    _floatingButtonHidden = floatingButtonHidden;
    [[NSUserDefaults standardUserDefaults] setBool:_floatingButtonHidden forKey:kPrefHideFloatingKey];
    [self notifyChanged];
}

- (void)notifyChanged {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:AppAudioPatchPreferencesDidChangeNotification object:self];
    });
}

@end
