#import "AudioSessionPatch.h"
#import "AudioVolumePatch.h"
#import "FloatingMixerUI.h"
#import <Foundation/Foundation.h>

__attribute__((constructor))
static void AppAudioPatchEntry(void) {
    @autoreleasepool {
        [AudioSessionPatch install];
        [AudioVolumePatch install];
        [FloatingMixerUI install];
    }
}
