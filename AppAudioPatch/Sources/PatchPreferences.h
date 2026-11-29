#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const AppAudioPatchPreferencesDidChangeNotification;

/// 管理当前宿主 App 独立的音量与防闪避配置（按宿主 App 沙盒自动隔离存储）
@interface PatchPreferences : NSObject

@property (class, nonatomic, readonly) PatchPreferences *shared;

/// 独立音量（0.0 ~ 1.0，默认 1.0）
@property (nonatomic, assign) float volume;

/// 是否静音（默认 NO）
@property (nonatomic, assign) BOOL muted;

/// 是否禁止压低/打断后台音乐与播客（默认 YES）
@property (nonatomic, assign) BOOL disableDucking;

/// 是否隐藏悬浮球（隐藏后仍可通过三指轻点呼出）
@property (nonatomic, assign) BOOL floatingButtonHidden;

/// 实际生效音量（静音时为 0.0）
@property (nonatomic, readonly) float effectiveVolume;

@end

NS_ASSUME_NONNULL_END
