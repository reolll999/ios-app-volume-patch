#import "FloatingMixerUI.h"
#import "PatchPreferences.h"
#import <UIKit/UIKit.h>

@interface FloatingMixerUI () <UIGestureRecognizerDelegate>

@property (nonatomic, weak) UIWindow *attachedWindow;
@property (nonatomic, strong) UIButton *floatingButton;
@property (nonatomic, strong) UITapGestureRecognizer *threeFingerTap;

@property (nonatomic, strong, nullable) UIView *overlayBackdrop;
@property (nonatomic, weak, nullable) UISlider *volumeSlider;
@property (nonatomic, weak, nullable) UILabel *percentLabel;
@property (nonatomic, weak, nullable) UIButton *muteButton;
@property (nonatomic, weak, nullable) UISwitch *duckingSwitch;
@property (nonatomic, weak, nullable) UISwitch *hideBallSwitch;

@end

@implementation FloatingMixerUI

+ (instancetype)shared {
    static FloatingMixerUI *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

+ (void)install {
    FloatingMixerUI *ui = [self shared];
    [[NSNotificationCenter defaultCenter] addObserver:ui
                                             selector:@selector(handleAppDidBecomeActive)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:ui
                                             selector:@selector(refreshFloatingButtonState)
                                                 name:AppAudioPatchPreferencesDidChangeNotification
                                               object:nil];
}

- (void)handleAppDidBecomeActive {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self attachToActiveWindowIfNeeded];
    });
}

- (nullable UIWindow *)findKeyWindow {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *win in windowScene.windows) {
            if (win.isKeyWindow && !win.isHidden) {
                return win;
            }
        }
        if (windowScene.windows.firstObject) {
            return windowScene.windows.firstObject;
        }
    }
    return nil;
}

- (void)attachToActiveWindowIfNeeded {
    UIWindow *window = [self findKeyWindow];
    if (!window) return;

    if (self.attachedWindow != window) {
        self.attachedWindow = window;

        // 1. 三指轻点手势（隐藏悬浮球后也能随时唤出调音面板）
        if (!self.threeFingerTap) {
            self.threeFingerTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleMixerPanel)];
            self.threeFingerTap.numberOfTouchesRequired = 3;
            self.threeFingerTap.cancelsTouchesInView = NO;
            self.threeFingerTap.delegate = self;
        }
        [window addGestureRecognizer:self.threeFingerTap];

        // 2. 半透明可拖动悬浮球
        if (!self.floatingButton) {
            [self setupFloatingButton];
        }
        [window addSubview:self.floatingButton];
        [window bringSubviewToFront:self.floatingButton];
        [self snapFloatingButtonToEdgeAnimated:NO];
    } else if (self.floatingButton.superview == window) {
        [window bringSubviewToFront:self.floatingButton];
    }

    [self refreshFloatingButtonState];
}

- (void)setupFloatingButton {
    CGFloat size = 46.0;
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(14.0, 220.0, size, size);
    btn.backgroundColor = [[UIColor systemBackgroundColor] colorWithAlphaComponent:0.86];
    btn.layer.cornerRadius = size / 2.0;
    btn.layer.shadowColor = [UIColor blackColor].CGColor;
    btn.layer.shadowOpacity = 0.22f;
    btn.layer.shadowRadius = 6.0;
    btn.layer.shadowOffset = CGSizeMake(0, 2);
    btn.layer.borderWidth = 1.0;
    btn.layer.borderColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.35].CGColor;
    btn.titleLabel.font = [UIFont monospacedDigitSystemFontOfSize:11.0 weight:UIFontWeightBold];
    [btn setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    btn.alpha = 0.72;

    [btn addTarget:self action:@selector(toggleMixerPanel) forControlEvents:UIControlEventTouchUpInside];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleFloatingPan:)];
    [btn addGestureRecognizer:pan];

    self.floatingButton = btn;
    [self refreshFloatingButtonState];
}

- (void)refreshFloatingButtonState {
    PatchPreferences *prefs = [PatchPreferences shared];
    self.floatingButton.hidden = prefs.floatingButtonHidden;

    if (prefs.muted || prefs.effectiveVolume <= 0.001f) {
        [self.floatingButton setTitle:@"静音" forState:UIControlStateNormal];
        [self.floatingButton setTitleColor:[UIColor systemRedColor] forState:UIControlStateNormal];
    } else {
        int pct = (int)lroundf(prefs.effectiveVolume * 100.0f);
        [self.floatingButton setTitle:[NSString stringWithFormat:@"%d%%", pct] forState:UIControlStateNormal];
        [self.floatingButton setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    }
}

- (void)handleFloatingPan:(UIPanGestureRecognizer *)pan {
    UIWindow *win = self.attachedWindow;
    if (!win) return;

    CGPoint translation = [pan translationInView:win];
    CGPoint center = self.floatingButton.center;
    center.x += translation.x;
    center.y += translation.y;

    CGFloat margin = 26.0;
    CGFloat topLimit = win.safeAreaInsets.top + margin;
    CGFloat bottomLimit = CGRectGetHeight(win.bounds) - win.safeAreaInsets.bottom - margin;
    center.y = MAX(topLimit, MIN(bottomLimit, center.y));
    center.x = MAX(margin, MIN(CGRectGetWidth(win.bounds) - margin, center.x));

    self.floatingButton.center = center;
    [pan setTranslation:CGPointZero inView:win];

    if (pan.state == UIGestureRecognizerStateBegan) {
        self.floatingButton.alpha = 1.0;
    } else if (pan.state == UIGestureRecognizerStateEnded ||
               pan.state == UIGestureRecognizerStateCancelled) {
        [self snapFloatingButtonToEdgeAnimated:YES];
    }
}

- (void)snapFloatingButtonToEdgeAnimated:(BOOL)animated {
    UIWindow *win = self.attachedWindow;
    if (!win || !self.floatingButton) return;

    CGFloat halfW = CGRectGetWidth(self.floatingButton.bounds) / 2.0;
    CGFloat padding = 10.0;
    CGFloat targetX = (self.floatingButton.center.x < CGRectGetWidth(win.bounds) / 2.0)
        ? (padding + halfW)
        : (CGRectGetWidth(win.bounds) - padding - halfW);

    void (^updates)(void) = ^{
        self.floatingButton.center = CGPointMake(targetX, self.floatingButton.center.y);
        self.floatingButton.alpha = 0.68;
    };

    if (animated) {
        [UIView animateWithDuration:0.22
                              delay:0
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:updates
                         completion:nil];
    } else {
        updates();
    }
}

#pragma mark - 调音弹窗

- (void)toggleMixerPanel {
    if (self.overlayBackdrop) {
        [self dismissMixerPanel];
    } else {
        [self showMixerPanel];
    }
}

- (void)showMixerPanel {
    UIWindow *win = [self findKeyWindow];
    if (!win) return;
    self.attachedWindow = win;

    UIView *backdrop = [[UIView alloc] initWithFrame:win.bounds];
    backdrop.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    backdrop.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.35];
    backdrop.alpha = 0.0;

    UITapGestureRecognizer *dismissTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleBackdropTap:)];
    dismissTap.delegate = self;
    [backdrop addGestureRecognizer:dismissTap];

    UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterial];
    UIVisualEffectView *card = [[UIVisualEffectView alloc] initWithEffect:blur];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.layer.cornerRadius = 18.0;
    card.clipsToBounds = YES;
    [backdrop addSubview:card];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:backdrop.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:backdrop.centerYAnchor],
        [card.widthAnchor constraintEqualToConstant:310.0]
    ]];

    NSString *appName = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleDisplayName"]
        ?: [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleName"]
        ?: @"当前 App";

    UILabel *titleLabel = [[UILabel alloc] init];
    titleLabel.text = [NSString stringWithFormat:@"%@ · 独立音量", appName];
    titleLabel.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
    titleLabel.textColor = [UIColor labelColor];

    UILabel *percentLabel = [[UILabel alloc] init];
    percentLabel.font = [UIFont monospacedDigitSystemFontOfSize:16.0 weight:UIFontWeightBold];
    percentLabel.textColor = [UIColor systemBlueColor];
    self.percentLabel = percentLabel;

    UIStackView *headerRow = [[UIStackView alloc] initWithArrangedSubviews:@[titleLabel, percentLabel]];
    headerRow.axis = UILayoutConstraintAxisHorizontal;
    headerRow.distribution = UIStackViewDistributionEqualSpacing;
    headerRow.alignment = UIStackViewAlignmentCenter;

    UISlider *slider = [[UISlider alloc] init];
    slider.minimumValue = 0.0f;
    slider.maximumValue = 1.0f;
    [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    self.volumeSlider = slider;

    UIButton *muteBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    muteBtn.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    [muteBtn addTarget:self action:@selector(muteTapped) forControlEvents:UIControlEventTouchUpInside];
    self.muteButton = muteBtn;

    UIStackView *sliderRow = [[UIStackView alloc] initWithArrangedSubviews:@[slider, muteBtn]];
    sliderRow.axis = UILayoutConstraintAxisHorizontal;
    sliderRow.spacing = 10.0;
    sliderRow.alignment = UIStackViewAlignmentCenter;
    [muteBtn setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];

    // 开关 1：禁止压低后台音乐
    UISwitch *duckSwitch = [[UISwitch alloc] init];
    [duckSwitch addTarget:self action:@selector(duckingSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    self.duckingSwitch = duckSwitch;
    UIStackView *duckRow = [self makeSwitchRowWithTitle:@"禁止压低后台音乐/播客" toggle:duckSwitch];

    // 开关 2：隐藏悬浮球
    UISwitch *hideSwitch = [[UISwitch alloc] init];
    [hideSwitch addTarget:self action:@selector(hideBallSwitchChanged:) forControlEvents:UIControlEventValueChanged];
    self.hideBallSwitch = hideSwitch;
    UIStackView *hideRow = [self makeSwitchRowWithTitle:@"隐藏悬浮球（三指轻点呼出）" toggle:hideSwitch];

    UIButton *doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [doneBtn setTitle:@"完成" forState:UIControlStateNormal];
    doneBtn.titleLabel.font = [UIFont systemFontOfSize:16.0 weight:UIFontWeightSemibold];
    doneBtn.backgroundColor = [[UIColor systemBlueColor] colorWithAlphaComponent:0.14];
    doneBtn.layer.cornerRadius = 10.0;
    [doneBtn.heightAnchor constraintEqualToConstant:40.0].active = YES;
    [doneBtn addTarget:self action:@selector(dismissMixerPanel) forControlEvents:UIControlEventTouchUpInside];

    UIStackView *contentStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        headerRow,
        sliderRow,
        duckRow,
        hideRow,
        doneBtn
    ]];
    contentStack.axis = UILayoutConstraintAxisVertical;
    contentStack.spacing = 16.0;
    contentStack.translatesAutoresizingMaskIntoConstraints = NO;
    [card.contentView addSubview:contentStack];

    [NSLayoutConstraint activateConstraints:@[
        [contentStack.topAnchor constraintEqualToAnchor:card.contentView.topAnchor constant:20.0],
        [contentStack.bottomAnchor constraintEqualToAnchor:card.contentView.bottomAnchor constant:-18.0],
        [contentStack.leadingAnchor constraintEqualToAnchor:card.contentView.leadingAnchor constant:18.0],
        [contentStack.trailingAnchor constraintEqualToAnchor:card.contentView.trailingAnchor constant:-18.0]
    ]];

    [win addSubview:backdrop];
    self.overlayBackdrop = backdrop;
    [self syncPanelUI];

    [UIView animateWithDuration:0.18 animations:^{
        backdrop.alpha = 1.0;
    }];
}

- (UIStackView *)makeSwitchRowWithTitle:(NSString *)title toggle:(UISwitch *)toggle {
    UILabel *label = [[UILabel alloc] init];
    label.text = title;
    label.font = [UIFont systemFontOfSize:14.0];
    label.textColor = [UIColor labelColor];
    label.numberOfLines = 1;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[label, toggle]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionEqualSpacing;
    row.alignment = UIStackViewAlignmentCenter;
    return row;
}

- (void)syncPanelUI {
    PatchPreferences *prefs = [PatchPreferences shared];
    self.volumeSlider.value = prefs.volume;
    self.duckingSwitch.on = prefs.disableDucking;
    self.hideBallSwitch.on = prefs.floatingButtonHidden;

    if (prefs.muted) {
        self.percentLabel.text = @"已静音";
        self.percentLabel.textColor = [UIColor systemRedColor];
        [self.muteButton setTitle:@"取消静音" forState:UIControlStateNormal];
    } else {
        int pct = (int)lroundf(prefs.volume * 100.0f);
        self.percentLabel.text = [NSString stringWithFormat:@"%d%%", pct];
        self.percentLabel.textColor = [UIColor systemBlueColor];
        [self.muteButton setTitle:@"静音" forState:UIControlStateNormal];
    }
}

- (void)sliderChanged:(UISlider *)sender {
    [PatchPreferences shared].volume = sender.value;
    [self syncPanelUI];
}

- (void)muteTapped {
    PatchPreferences *prefs = [PatchPreferences shared];
    prefs.muted = !prefs.muted;
    [self syncPanelUI];
}

- (void)duckingSwitchChanged:(UISwitch *)sender {
    [PatchPreferences shared].disableDucking = sender.isOn;
}

- (void)hideBallSwitchChanged:(UISwitch *)sender {
    [PatchPreferences shared].floatingButtonHidden = sender.isOn;
}

- (void)handleBackdropTap:(UITapGestureRecognizer *)tap {
    CGPoint pt = [tap locationInView:self.overlayBackdrop];
    UIView *card = self.overlayBackdrop.subviews.firstObject;
    if (card && !CGRectContainsPoint(card.frame, pt)) {
        [self dismissMixerPanel];
    }
}

- (void)dismissMixerPanel {
    UIView *backdrop = self.overlayBackdrop;
    self.overlayBackdrop = nil;
    [UIView animateWithDuration:0.15 animations:^{
        backdrop.alpha = 0.0;
    } completion:^(__unused BOOL finished) {
        [backdrop removeFromSuperview];
    }];
}

#pragma mark - UIGestureRecognizerDelegate

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer {
    return (gestureRecognizer == self.threeFingerTap);
}

@end
