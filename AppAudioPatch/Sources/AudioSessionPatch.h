#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 拦截 AVAudioSession：移除 duckOthers 并强制混音（mixWithOthers），防止压低或打断后台音乐/播客
@interface AudioSessionPatch : NSObject

+ (void)install;

@end

NS_ASSUME_NONNULL_END
