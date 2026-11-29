#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// 拦截当前宿主 App 的高层及底层音频输出接口，实现 App 级独立音量实时控制
@interface AudioVolumePatch : NSObject

+ (void)install;

@end

NS_ASSUME_NONNULL_END
