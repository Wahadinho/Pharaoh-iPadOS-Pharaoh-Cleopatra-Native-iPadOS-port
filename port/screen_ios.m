#import <UIKit/UIKit.h>
#import <CoreImage/CoreImage.h>
#import <QuartzCore/QuartzCore.h>
#import <AudioToolbox/AudioToolbox.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#include <arm_neon.h>
#include <math.h>
#include <pthread.h>
#include <unistd.h>
#include "port.h"
#include "keys.inc"
#include "inno.h"
#include "zip/zip.h"

#define G32(a) (*(volatile int32_t *)(g_mem_base + (a)))
#define G8(a) (*(volatile uint8_t *)(g_mem_base + (a)))
#define GSTR(a) ((char *)g_mem_base + (uint32_t)(a))

static int g_ui_scale = 150, g_smooth_filter = 1, g_fps_120 = 0, g_debug_log = 0, g_pencil_mode = 0;
static volatile int g_want_bg_quicksave = 0, g_want_undo = 0, g_want_cancel_build = 0;
int ios_get_debug_log_enabled(void) { return g_debug_log; }

static void ph_compute_scaled_size(int scalePct, int *outW, int *outH) {
    CGSize nb = UIScreen.mainScreen.nativeBounds.size;
    double nw = MAX(nb.width, nb.height), nh = MIN(nb.width, nb.height);
    if (nw < 1024.0 || nh < 768.0) {
        CGSize bs = UIScreen.mainScreen.bounds.size; double sc = UIScreen.mainScreen.scale;
        nw = MAX(bs.width, bs.height) * sc; nh = MIN(bs.width, bs.height) * sc;
    }
    double capF = fmin(1.0, fmin(2560.0 / nw, 1600.0 / nh));
    double baseW = nw * capF, baseH = nh * capF;
    double minF = fmax(1024.0 / baseW, 768.0 / baseH);
    double f = fmin(1.0, fmax(100.0 / (double)MAX(100, MIN(200, scalePct)), minF));
    int w = (int)floor((baseW * f) / 2.0) * 2, h = (int)llround(baseH * f);
    *outW = MAX(1024, MIN(2560, w)); *outH = MAX(768, MIN(1600, h));
}

void ios_init_prefs_and_log(const char *docs_root) {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if ([ud objectForKey:@"ph_ui_scale"]) g_ui_scale = (int)[ud integerForKey:@"ph_ui_scale"];
    if ([ud objectForKey:@"ph_smooth_filter"]) g_smooth_filter = (int)[ud integerForKey:@"ph_smooth_filter"];
    if ([ud objectForKey:@"ph_fps_120"]) g_fps_120 = (int)[ud integerForKey:@"ph_fps_120"];
    if ([ud objectForKey:@"ph_debug_log"]) g_debug_log = (int)[ud integerForKey:@"ph_debug_log"];
    if (!g_debug_log || !docs_root || !docs_root[0]) return;
    NSString *base = [NSString stringWithUTF8String:docs_root];
    NSString *lp = [base stringByAppendingPathComponent:@"pharaoh_debug.log"];
    NSString *pp = [base stringByAppendingPathComponent:@"pharaoh_debug.prev.log"];
    NSFileManager *fm = [NSFileManager defaultManager];
    if ([fm fileExistsAtPath:lp]) { [fm removeItemAtPath:pp error:nil]; [fm moveItemAtPath:lp toPath:pp error:nil]; }
}

typedef NS_ENUM(NSInteger, PhPickerMode) { PhPickerModeGameData = 0, PhPickerModeMod = 1 };

@interface PharaohLauncherVC : UIViewController <UIDocumentPickerDelegate>
@property (nonatomic, strong) UIImageView *bgViewA, *bgViewB;
@property (nonatomic, strong) NSArray<UIImage *> *slides;
@property (nonatomic, assign) NSInteger slideIndex;
@property (nonatomic, strong) NSTimer *slideTimer;
@property (nonatomic, strong) UILabel *statusBadge, *fileLabel, *progressText, *checklistLabel;
@property (nonatomic, strong) UILabel *scaleDetailLabel, *filterDetailLabel, *fpsDetailLabel;
@property (nonatomic, strong) UIProgressView *progressBar;
@property (nonatomic, strong) UIButton *pickGameBtn, *installGameBtn, *installModBtn, *restoreVanillaBtn, *playBtn, *controlsTabBtn;
@property (nonatomic, strong) UISegmentedControl *scaleControl, *filterControl, *fpsControl, *logControl;
@property (nonatomic, strong) NSLayoutConstraint *controlsDrawerTop;
@property (nonatomic, assign) BOOL controlsDrawerOpen, isBusy;
@property (nonatomic, strong) NSURL *pickedInstallerURL;
@property (nonatomic, assign) PhPickerMode pickerMode;
@property (nonatomic, assign) CGFloat uiScale;
@property (nonatomic, copy) NSString *docsRoot, *gameDir;
@property (nonatomic, copy) void (^playCallback)(void);
@end

static __weak PharaohLauncherVC *gActiveLauncher = nil;
static void PhInnoProgressCallback(uint64_t done, uint64_t total) {
    PharaohLauncherVC *vc = gActiveLauncher; if (!vc || total == 0) return;
    float pct = (float)done / (float)total;
    dispatch_async(dispatch_get_main_queue(), ^{
        [vc.progressBar setProgress:pct animated:YES];
        vc.progressText.text = [NSString stringWithFormat:@"Extracting GOG: %llu / %llu MB (%.0f%%)", (unsigned long long)(done >> 20), (unsigned long long)(total >> 20), pct * 100.0f];
    });
}
static void ph_copy_dir_contents(NSString *srcDir, NSString *dstDir) {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:dstDir withIntermediateDirectories:YES attributes:nil error:nil];
    for (NSString *it in [fm contentsOfDirectoryAtPath:srcDir error:nil]) {
        if ([it hasPrefix:@"."] || [it isEqualToString:@"__MACOSX"]) continue;
        NSString *s = [srcDir stringByAppendingPathComponent:it], *d = [dstDir stringByAppendingPathComponent:it];
        [fm removeItemAtPath:d error:nil]; [fm copyItemAtPath:s toPath:d error:nil];
    }
}
static void ph_normalize_game_dir(NSString *g) {
    NSFileManager *fm = [NSFileManager defaultManager];
    [fm createDirectoryAtPath:g withIntermediateDirectories:YES attributes:nil error:nil];
    for (NSString *sub in @[@"app", @"Pharaoh", @"Pharaoh Gold", @"Pharaoh and Cleopatra"]) {
        NSString *n = [g stringByAppendingPathComponent:sub]; BOOL isDir = NO;
        if ([fm fileExistsAtPath:n isDirectory:&isDir] && isDir) {
            for (NSString *it in [fm contentsOfDirectoryAtPath:n error:nil]) {
                if ([it isEqualToString:@"__support"] || [it hasPrefix:@"."]) continue;
                NSString *s = [n stringByAppendingPathComponent:it], *d = [g stringByAppendingPathComponent:it];
                [fm removeItemAtPath:d error:nil]; [fm moveItemAtPath:s toPath:d error:nil];
            }
            [fm removeItemAtPath:n error:nil];
        }
    }
    for (NSString *d in @[@"Maps", @"Campaigns", @"Save"]) [fm createDirectoryAtPath:[g stringByAppendingPathComponent:d] withIntermediateDirectories:YES attributes:nil error:nil];
}
static BOOL ph_has_valid_game_data(NSString *g) {
    NSFileManager *fm = [NSFileManager defaultManager];
    return [fm fileExistsAtPath:[g stringByAppendingPathComponent:@"Pharaoh.exe"]] && [fm fileExistsAtPath:[g stringByAppendingPathComponent:@"Data"]];
}
static BOOL ph_has_vanilla_backup(NSString *g) { return [[NSFileManager defaultManager] contentsOfDirectoryAtPath:[g stringByAppendingPathComponent:@"_vanilla_backup"] error:nil].count > 0; }
static void ph_restore_vanilla_backup(NSString *g) {
    NSFileManager *fm = [NSFileManager defaultManager]; NSString *bak = [g stringByAppendingPathComponent:@"_vanilla_backup"];
    for (NSString *it in [fm contentsOfDirectoryAtPath:bak error:nil]) {
        NSString *s = [bak stringByAppendingPathComponent:it], *d = [g stringByAppendingPathComponent:it];
        [fm removeItemAtPath:d error:nil]; [fm moveItemAtPath:s toPath:d error:nil];
    }
    [fm removeItemAtPath:bak error:nil];
}
static BOOL ph_install_mod_from_staging(NSString *stg, NSString *g) {
    NSFileManager *fm = [NSFileManager defaultManager]; NSMutableArray *items = [NSMutableArray array];
    for (NSString *it in [fm contentsOfDirectoryAtPath:stg error:nil]) if (![it hasPrefix:@"."] && ![it isEqualToString:@"__MACOSX"]) [items addObject:it];
    if (!items.count) return NO;
    NSString *wrk = stg;
    if (items.count == 1) {
        NSString *only = [stg stringByAppendingPathComponent:items[0]]; BOOL isDir = NO;
        if ([fm fileExistsAtPath:only isDirectory:&isDir] && isDir) {
            wrk = only; [items removeAllObjects];
            for (NSString *it in [fm contentsOfDirectoryAtPath:wrk error:nil]) if (![it hasPrefix:@"."] && ![it isEqualToString:@"__MACOSX"]) [items addObject:it];
        }
    }
    BOOL allMaps = YES, hasCmp = NO;
    for (NSString *it in items) { NSString *e = it.pathExtension.lowercaseString; if ([e isEqualToString:@"cmp"] || [e isEqualToString:@"pak"]) hasCmp = YES; if (![e isEqualToString:@"map"]) allMaps = NO; }
    if (allMaps && items.count) { ph_copy_dir_contents(wrk, [g stringByAppendingPathComponent:@"Maps"]); return YES; }
    if (hasCmp) { ph_copy_dir_contents(wrk, [g stringByAppendingPathComponent:@"Campaigns"]); return YES; }
    NSString *bak = [g stringByAppendingPathComponent:@"_vanilla_backup"];
    [fm createDirectoryAtPath:bak withIntermediateDirectories:YES attributes:nil error:nil];
    for (NSString *it in items) {
        NSString *ex = [g stringByAppendingPathComponent:it], *bt = [bak stringByAppendingPathComponent:it];
        if ([fm fileExistsAtPath:ex] && ![fm fileExistsAtPath:bt]) [fm copyItemAtPath:ex toPath:bt error:nil];
    }
    ph_copy_dir_contents(wrk, g); return YES;
}

static UIImage *ph_make_frieze_img(CGFloat h) {
    CGFloat w = 48.0;
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h)];
    return [[r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGContextSetFillColorWithColor(c, [UIColor colorWithRed:0.04 green:0.08 blue:0.14 alpha:1.0].CGColor);
        CGContextFillRect(c, CGRectMake(0, 0, w, h));
        NSArray<UIColor *> *tiles = @[
            [UIColor colorWithRed:0.12 green:0.58 blue:0.59 alpha:1.0],
            [UIColor colorWithRed:0.86 green:0.69 blue:0.28 alpha:1.0],
            [UIColor colorWithRed:0.64 green:0.20 blue:0.16 alpha:1.0],
            [UIColor colorWithRed:0.86 green:0.69 blue:0.28 alpha:1.0]
        ];
        CGFloat tw = w / 4.0;
        for (int i = 0; i < 4; i++) {
            CGContextSetFillColorWithColor(c, tiles[i].CGColor);
            CGContextFillRect(c, CGRectMake(i * tw + 1.0, 1.0, tw - 2.0, h - 3.0));
        }
        CGContextSetFillColorWithColor(c, [UIColor colorWithRed:0.92 green:0.76 blue:0.36 alpha:0.95].CGColor);
        CGContextFillRect(c, CGRectMake(0, h - 1.5, w, 1.5));
    }] resizableImageWithCapInsets:UIEdgeInsetsZero resizingMode:UIImageResizingModeTile];
}

static UIImage *ph_make_winged_sun_img(CGSize sz) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGFloat cx = sz.width * 0.5, cy = sz.height * 0.52;
        CGFloat span = sz.width * 0.45, rad = MIN(sz.height * 0.34, 11.0);
        UIColor *gold = [UIColor colorWithRed:0.95 green:0.78 blue:0.34 alpha:1.0];
        UIColor *goldDeep = [UIColor colorWithRed:0.66 green:0.46 blue:0.14 alpha:1.0];
        UIColor *turq = [UIColor colorWithRed:0.16 green:0.68 blue:0.69 alpha:0.95];
        for (int side = -1; side <= 1; side += 2) {
            CGFloat sx = (CGFloat)side;
            UIBezierPath *upper = [UIBezierPath bezierPath];
            [upper moveToPoint:CGPointMake(cx + sx * (rad + 2.0), cy - rad * 0.55)];
            [upper addQuadCurveToPoint:CGPointMake(cx + sx * span, cy - rad * 0.72) controlPoint:CGPointMake(cx + sx * span * 0.55, cy - rad * 1.05)];
            [upper addLineToPoint:CGPointMake(cx + sx * (span * 0.88), cy - rad * 0.05)];
            [upper addLineToPoint:CGPointMake(cx + sx * (rad + 2.0), cy + rad * 0.05)];
            [upper closePath];
            [gold setFill]; [upper fill];

            UIBezierPath *mid = [UIBezierPath bezierPath];
            [mid moveToPoint:CGPointMake(cx + sx * (rad + 3.0), cy + rad * 0.12)];
            [mid addLineToPoint:CGPointMake(cx + sx * (span * 0.84), cy + rad * 0.06)];
            [mid addLineToPoint:CGPointMake(cx + sx * (span * 0.70), cy + rad * 0.56)];
            [mid addLineToPoint:CGPointMake(cx + sx * (rad + 3.0), cy + rad * 0.48)];
            [mid closePath];
            [turq setFill]; [mid fill];

            UIBezierPath *low = [UIBezierPath bezierPath];
            [low moveToPoint:CGPointMake(cx + sx * (rad + 5.0), cy + rad * 0.56)];
            [low addLineToPoint:CGPointMake(cx + sx * (span * 0.64), cy + rad * 0.62)];
            [low addLineToPoint:CGPointMake(cx + sx * (span * 0.46), cy + rad * 0.96)];
            [low addLineToPoint:CGPointMake(cx + sx * (rad + 6.0), cy + rad * 0.80)];
            [low closePath];
            [goldDeep setFill]; [low fill];

            CGContextSetStrokeColorWithColor(c, [UIColor colorWithRed:0.05 green:0.10 blue:0.18 alpha:0.65].CGColor);
            CGContextSetLineWidth(c, 1.0);
            for (int f = 1; f <= 5; f++) {
                CGFloat fx = cx + sx * (rad + 8.0 + f * (span - rad - 18.0) / 6.0);
                CGContextMoveToPoint(c, fx, cy - rad * 0.55);
                CGContextAddLineToPoint(c, fx - sx * 4.0, cy + rad * 0.52);
            }
            CGContextStrokePath(c);
        }
        CGRect disk = CGRectMake(cx - rad, cy - rad, rad * 2.0, rad * 2.0);
        CGContextSetFillColorWithColor(c, [UIColor colorWithRed:0.99 green:0.84 blue:0.40 alpha:1.0].CGColor);
        CGContextFillEllipseInRect(c, disk);
        CGContextSetStrokeColorWithColor(c, [UIColor colorWithRed:0.55 green:0.34 blue:0.08 alpha:0.95].CGColor);
        CGContextSetLineWidth(c, 1.5);
        CGContextStrokeEllipseInRect(c, CGRectInset(disk, 0.8, 0.8));
        CGContextSetStrokeColorWithColor(c, turq.CGColor);
        CGContextSetLineWidth(c, 1.2);
        CGContextStrokeEllipseInRect(c, CGRectInset(disk, 3.6, 3.6));
    }];
}

static UIImage *ph_make_launcher_btn_img(BOOL isPlay, BOOL highlighted) {
    CGSize sz = CGSizeMake(72.0, 44.0);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGRect rect = CGRectMake(0, 0, sz.width, sz.height);
        UIBezierPath *clip = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:9.0];
        CGContextSaveGState(c);
        [clip addClip];
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        NSArray *cols = isPlay
            ? (highlighted
                ? @[(id)[UIColor colorWithRed:0.74 green:0.53 blue:0.15 alpha:1.0].CGColor, (id)[UIColor colorWithRed:0.48 green:0.31 blue:0.07 alpha:1.0].CGColor]
                : @[(id)[UIColor colorWithRed:0.94 green:0.76 blue:0.33 alpha:1.0].CGColor, (id)[UIColor colorWithRed:0.74 green:0.51 blue:0.14 alpha:1.0].CGColor, (id)[UIColor colorWithRed:0.55 green:0.35 blue:0.08 alpha:1.0].CGColor])
            : (highlighted
                ? @[(id)[UIColor colorWithRed:0.14 green:0.32 blue:0.46 alpha:0.98].CGColor, (id)[UIColor colorWithRed:0.08 green:0.18 blue:0.30 alpha:0.98].CGColor]
                : @[(id)[UIColor colorWithRed:0.10 green:0.22 blue:0.36 alpha:0.96].CGColor, (id)[UIColor colorWithRed:0.06 green:0.13 blue:0.23 alpha:0.98].CGColor]);
        CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cols, NULL);
        CGContextDrawLinearGradient(c, g, CGPointMake(0, 0), CGPointMake(0, sz.height), 0);
        CGGradientRelease(g); CGColorSpaceRelease(cs);

        CGContextSetFillColorWithColor(c, isPlay
            ? [UIColor colorWithRed:1.0 green:0.95 blue:0.74 alpha:0.38].CGColor
            : [UIColor colorWithRed:0.22 green:0.74 blue:0.75 alpha:0.20].CGColor);
        CGContextFillRect(c, CGRectMake(2, 1.5, sz.width - 4, 2.0));
        CGContextRestoreGState(c);

        UIBezierPath *border = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(rect, 1.0, 1.0) cornerRadius:8.5];
        border.lineWidth = isPlay ? 2.0 : 1.4;
        [(isPlay ? [UIColor colorWithRed:1.0 green:0.88 blue:0.50 alpha:1.0] : [UIColor colorWithRed:0.84 green:0.67 blue:0.28 alpha:0.88]) setStroke];
        [border stroke];

        UIColor *gem = isPlay
            ? [UIColor colorWithRed:0.07 green:0.26 blue:0.30 alpha:0.85]
            : [UIColor colorWithRed:0.18 green:0.68 blue:0.69 alpha:0.85];
        [gem setFill];
        for (CGFloat dx = 9.0; dx <= sz.width - 9.0; dx += (sz.width - 18.0)) {
            UIBezierPath *d = [UIBezierPath bezierPath];
            [d moveToPoint:CGPointMake(dx, sz.height * 0.5 - 3.0)];
            [d addLineToPoint:CGPointMake(dx + 3.0, sz.height * 0.5)];
            [d addLineToPoint:CGPointMake(dx, sz.height * 0.5 + 3.0)];
            [d addLineToPoint:CGPointMake(dx - 3.0, sz.height * 0.5)];
            [d closePath]; [d fill];
        }
    }];
    return [img resizableImageWithCapInsets:UIEdgeInsetsMake(14.0, 20.0, 14.0, 20.0)];
}

static UIImage *ph_make_vignette_img(CGSize sz) {
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:sz];
    return [r imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        CGContextRef c = ctx.CGContext;
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
        NSArray *cols = @[
            (id)[UIColor colorWithRed:0.02 green:0.05 blue:0.11 alpha:0.74].CGColor,
            (id)[UIColor colorWithRed:0.03 green:0.06 blue:0.12 alpha:0.16].CGColor,
            (id)[UIColor colorWithRed:0.03 green:0.06 blue:0.12 alpha:0.22].CGColor,
            (id)[UIColor colorWithRed:0.02 green:0.05 blue:0.10 alpha:0.78].CGColor
        ];
        CGFloat locs[4] = {0.0, 0.28, 0.62, 1.0};
        CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cols, locs);
        CGContextDrawLinearGradient(c, g, CGPointZero, CGPointMake(0, sz.height), 0);
        CGGradientRelease(g); CGColorSpaceRelease(cs);
    }];
}

@implementation PharaohLauncherVC
- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (UIFont *)egyptTitleFontOfSize:(CGFloat)size {
    UIFont *f = [UIFont fontWithName:@"Papyrus" size:size];
    return f ?: [UIFont fontWithName:@"Optima-ExtraBlack" size:size] ?: [UIFont systemFontOfSize:size weight:UIFontWeightHeavy];
}
- (UIFont *)egyptFontOfSize:(CGFloat)size bold:(BOOL)bold {
    UIFont *f = [UIFont fontWithName:bold ? @"Optima-Bold" : @"Optima-Regular" size:size];
    if (!f) f = [UIFont fontWithName:bold ? @"AvenirNext-DemiBold" : @"AvenirNext-Regular" size:size];
    return f ?: [UIFont systemFontOfSize:size weight:bold ? UIFontWeightBold : UIFontWeightRegular];
}
- (UIView *)makeTempleCard {
    CGFloat s = self.uiScale;
    UIView *box = [UIView new]; box.translatesAutoresizingMaskIntoConstraints = NO;
    box.backgroundColor = [UIColor colorWithRed:0.04 green:0.09 blue:0.15 alpha:0.91];
    box.layer.cornerRadius = 12.0 * s; box.layer.masksToBounds = YES;
    box.layer.borderWidth = 1.8; box.layer.borderColor = [UIColor colorWithRed:0.86 green:0.69 blue:0.29 alpha:0.92].CGColor;
    UIImageView *frieze = [[UIImageView alloc] initWithImage:ph_make_frieze_img(round(7.0 * s))];
    frieze.translatesAutoresizingMaskIntoConstraints = NO;
    frieze.contentMode = UIViewContentModeScaleToFill;
    [box addSubview:frieze];
    [NSLayoutConstraint activateConstraints:@[
        [frieze.topAnchor constraintEqualToAnchor:box.topAnchor],
        [frieze.leadingAnchor constraintEqualToAnchor:box.leadingAnchor],
        [frieze.trailingAnchor constraintEqualToAnchor:box.trailingAnchor],
        [frieze.heightAnchor constraintEqualToConstant:round(7.0 * s)]
    ]];
    return box;
}
- (UIImage *)applyGoldenFilter:(UIImage *)input {
    if (!input || (!input.CIImage && !input.CGImage)) return input;
    CIContext *ctx = [CIContext contextWithOptions:nil]; CIImage *ci = [[CIImage alloc] initWithImage:input]; if (!ci) return input;
    CIFilter *s = [CIFilter filterWithName:@"CISepiaTone"]; [s setValue:ci forKey:kCIInputImageKey]; [s setValue:@(0.14) forKey:kCIInputIntensityKey]; ci = s.outputImage ?: ci;
    CIFilter *c = [CIFilter filterWithName:@"CIColorControls"]; [c setValue:ci forKey:kCIInputImageKey]; [c setValue:@(1.09) forKey:kCIInputContrastKey]; [c setValue:@(1.16) forKey:kCIInputSaturationKey]; ci = c.outputImage ?: ci;
    CGImageRef cg = [ctx createCGImage:ci fromRect:ci.extent]; if (!cg) return input;
    UIImage *out = [UIImage imageWithCGImage:cg]; CGImageRelease(cg); return out;
}
- (void)loadSlides {
    NSMutableArray *arr = [NSMutableArray array];
    for (int i = 1; i <= 8; i++) {
        NSString *n = [NSString stringWithFormat:@"%d", i];
        NSString *p = [[NSBundle mainBundle] pathForResource:n ofType:@"jpeg"] ?: [[NSBundle mainBundle] pathForResource:n ofType:@"jpg"];
        if (p) { UIImage *img = [self applyGoldenFilter:[UIImage imageWithContentsOfFile:p]]; if (img) [arr addObject:img]; }
    }
    self.slides = arr;
}
- (UIButton *)makeGoldButtonWithTitle:(NSString *)title isPlay:(BOOL)isPlay {
    CGFloat s = self.uiScale; UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = isPlay ? [self egyptTitleFontOfSize:round(19.0 * s)] : [self egyptFontOfSize:round(11.5 * s) bold:YES];
    b.titleLabel.adjustsFontSizeToFitWidth = YES; b.titleLabel.minimumScaleFactor = 0.78;
    [b setTitleColor:(isPlay ? [UIColor colorWithRed:0.05 green:0.09 blue:0.15 alpha:1.0] : [UIColor colorWithRed:0.97 green:0.91 blue:0.75 alpha:1.0]) forState:UIControlStateNormal];
    [b setTitleColor:(isPlay ? [UIColor colorWithRed:0.20 green:0.18 blue:0.12 alpha:0.75] : [UIColor colorWithWhite:0.55 alpha:0.75]) forState:UIControlStateDisabled];
    [b setBackgroundImage:ph_make_launcher_btn_img(isPlay, NO) forState:UIControlStateNormal];
    [b setBackgroundImage:ph_make_launcher_btn_img(isPlay, YES) forState:UIControlStateHighlighted];
    [b.heightAnchor constraintEqualToConstant:round((isPlay ? 42.0 : 33.0) * s)].active = YES;
    return b;
}
- (NSString *)scaleDetailString {
    int rw = 0, rh = 0; ph_compute_scaled_size(g_ui_scale, &rw, &rh);
    return [NSString stringWithFormat:@"%d%% Scale (%d × %d — Fullscreen)", g_ui_scale, rw, rh];
}
- (UIView *)makeRightPanel {
    CGFloat s = self.uiScale, pad = round(12.0 * s);
    UIColor *gold = [UIColor colorWithRed:0.94 green:0.79 blue:0.38 alpha:1.0];
    UIColor *turq = [UIColor colorWithRed:0.56 green:0.88 blue:0.87 alpha:0.95];
    UIColor *pale = [UIColor colorWithRed:0.94 green:0.90 blue:0.81 alpha:0.96];
    UIView *box = [self makeTempleCard];
    UIStackView *st = [UIStackView new]; st.translatesAutoresizingMaskIntoConstraints = NO; st.axis = UILayoutConstraintAxisVertical; st.spacing = round(5.5 * s); [box addSubview:st];
    [NSLayoutConstraint activateConstraints:@[
        [st.topAnchor constraintEqualToAnchor:box.topAnchor constant:pad + round(6.0 * s)], [st.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-pad],
        [st.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:pad], [st.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-pad]
    ]];
    UILabel *(^ml)(NSString *, CGFloat, UIColor *, BOOL) = ^UILabel *(NSString *t, CGFloat sz, UIColor *c, BOOL bold) {
        UILabel *l = [UILabel new]; l.text = t; l.font = [self egyptFontOfSize:round(sz * s) bold:bold]; l.textColor = c; return l;
    };
    UILabel *hdr = [UILabel new]; hdr.text = @"TEMPLE DISPLAY & ENGINE"; hdr.font = [self egyptTitleFontOfSize:round(14.0 * s)]; hdr.textColor = gold; hdr.textAlignment = NSTextAlignmentCenter; [st addArrangedSubview:hdr];
    UIView *div = [UIView new]; div.backgroundColor = [UIColor colorWithRed:0.86 green:0.69 blue:0.29 alpha:0.45]; [div.heightAnchor constraintEqualToConstant:1.0].active = YES; [st addArrangedSubview:div];

    [st addArrangedSubview:ml(@"UI DISPLAY SCALE (iPad Retina)", 9.5, turq, YES)];
    self.scaleControl = [[UISegmentedControl alloc] initWithItems:@[@"100%", @"125%", @"150%", @"200%"]];
    self.scaleControl.selectedSegmentIndex = (g_ui_scale == 100) ? 0 : (g_ui_scale == 125) ? 1 : (g_ui_scale == 200) ? 3 : 2;
    [self.scaleControl addTarget:self action:@selector(onScaleChanged:) forControlEvents:UIControlEventValueChanged]; [st addArrangedSubview:self.scaleControl];
    self.scaleDetailLabel = ml([self scaleDetailString], 9.5, pale, NO); self.scaleDetailLabel.textAlignment = NSTextAlignmentCenter; [st addArrangedSubview:self.scaleDetailLabel];

    [st addArrangedSubview:ml(@"RENDER FILTERING", 9.5, turq, YES)];
    self.filterControl = [[UISegmentedControl alloc] initWithItems:@[@"Crisp Pixel", @"Smooth"]];
    self.filterControl.selectedSegmentIndex = g_smooth_filter ? 1 : 0;
    [self.filterControl addTarget:self action:@selector(onFilterChanged:) forControlEvents:UIControlEventValueChanged]; [st addArrangedSubview:self.filterControl];
    self.filterDetailLabel = ml(g_smooth_filter ? @"Smooth Metal bilinear scaling" : @"Crisp nearest-neighbor pixels", 9.5, pale, NO); self.filterDetailLabel.textAlignment = NSTextAlignmentCenter; [st addArrangedSubview:self.filterDetailLabel];

    [st addArrangedSubview:ml(@"REFRESH RATE (60 / 120 Hz)", 9.5, turq, YES)];
    self.fpsControl = [[UISegmentedControl alloc] initWithItems:@[@"60 Hz", @"120 Hz"]];
    self.fpsControl.selectedSegmentIndex = g_fps_120 ? 1 : 0;
    [self.fpsControl addTarget:self action:@selector(onFpsChanged:) forControlEvents:UIControlEventValueChanged]; [st addArrangedSubview:self.fpsControl];
    NSInteger maxHz = [UIScreen mainScreen].maximumFramesPerSecond;
    self.fpsDetailLabel = ml(g_fps_120 ? (maxHz >= 110 ? @"120Hz ProMotion unlocked" : @"60Hz screen detected") : @"60Hz locked (Battery Saver)", 9.5, pale, NO); self.fpsDetailLabel.textAlignment = NSTextAlignmentCenter; [st addArrangedSubview:self.fpsDetailLabel];

    [st addArrangedSubview:ml(@"DEBUG LOG (Files → pharaoh_debug.log)", 9.5, turq, YES)];
    self.logControl = [[UISegmentedControl alloc] initWithItems:@[@"Off", @"On"]]; self.logControl.selectedSegmentIndex = g_debug_log ? 1 : 0;
    [self.logControl addTarget:self action:@selector(onLogChanged:) forControlEvents:UIControlEventValueChanged]; [st addArrangedSubview:self.logControl];

    [st addArrangedSubview:ml(@"ROYAL ARCHIVE CHECKLIST", 9.5, gold, YES)];
    self.checklistLabel = ml(@"", 9.8, pale, NO); self.checklistLabel.numberOfLines = 4; [st addArrangedSubview:self.checklistLabel];
    for (UISegmentedControl *seg in @[self.scaleControl, self.filterControl, self.fpsControl, self.logControl]) {
        seg.backgroundColor = [UIColor colorWithRed:0.08 green:0.16 blue:0.26 alpha:0.92];
        seg.selectedSegmentTintColor = [UIColor colorWithRed:0.12 green:0.50 blue:0.52 alpha:1.0];
        [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: pale, NSFontAttributeName: [self egyptFontOfSize:round(9.8 * s) bold:NO]} forState:UIControlStateNormal];
        [seg setTitleTextAttributes:@{NSForegroundColorAttributeName: [UIColor colorWithRed:1.0 green:0.96 blue:0.82 alpha:1.0], NSFontAttributeName: [self egyptFontOfSize:round(9.8 * s) bold:YES]} forState:UIControlStateSelected];
    }
    return box;
}
- (UIView *)makeControlsCol:(NSString *)title rows:(NSArray<NSArray<NSString *> *> *)rows {
    CGFloat s = self.uiScale;
    UIColor *gold = [UIColor colorWithRed:0.95 green:0.79 blue:0.38 alpha:1.0];
    UIColor *turq = [UIColor colorWithRed:0.56 green:0.88 blue:0.87 alpha:0.98];
    UIColor *cream = [UIColor colorWithRed:0.95 green:0.91 blue:0.83 alpha:0.96];
    UIStackView *col = [UIStackView new]; col.axis = UILayoutConstraintAxisVertical; col.spacing = round(5.0 * s);
    UILabel *h = [UILabel new]; h.text = title; h.font = [self egyptTitleFontOfSize:round(14.0 * s)]; h.textColor = gold; [col addArrangedSubview:h];
    for (NSArray *pair in rows) {
        UIStackView *r = [UIStackView new]; r.axis = UILayoutConstraintAxisHorizontal; r.alignment = UIStackViewAlignmentTop; r.spacing = round(6.0 * s);
        UILabel *k = [UILabel new]; k.text = pair[0]; k.font = [self egyptFontOfSize:round(9.6 * s) bold:YES]; k.textColor = turq; k.numberOfLines = 0; [k.widthAnchor constraintEqualToConstant:round(138.0 * s)].active = YES;
        UILabel *v = [UILabel new]; v.text = pair[1]; v.font = [self egyptFontOfSize:round(9.8 * s) bold:NO]; v.textColor = cream; v.numberOfLines = 0;
        [r addArrangedSubview:k]; [r addArrangedSubview:v]; [col addArrangedSubview:r];
    }
    return col;
}

- (void)setupTopControlsDrawer {
    CGFloat s = self.uiScale, panelH = round(276.0 * s), tabH = round(30.0 * s);
    CGFloat drawerW = MIN(self.view.bounds.size.width - round(40.0 * s), round(720.0 * s));
    UIView *c = [UIView new]; c.translatesAutoresizingMaskIntoConstraints = NO; [self.view addSubview:c];
    UIView *p = [UIView new]; p.translatesAutoresizingMaskIntoConstraints = NO;
    p.backgroundColor = [UIColor colorWithRed:0.04 green:0.09 blue:0.15 alpha:0.96];
    p.layer.cornerRadius = 12.0 * s; p.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner;
    p.layer.masksToBounds = YES;
    p.layer.borderWidth = 1.8; p.layer.borderColor = [UIColor colorWithRed:0.86 green:0.69 blue:0.29 alpha:0.94].CGColor; [c addSubview:p];
    UIImageView *frieze = [[UIImageView alloc] initWithImage:ph_make_frieze_img(round(6.0 * s))];
    frieze.translatesAutoresizingMaskIntoConstraints = NO; [p addSubview:frieze];

    NSArray *fRows = @[
        @[@"1 FINGER TAP / DRAG", @"Select, pan city/lists or drag-build"],
        @[@"HOLD + 2ND SWIPE ↔", @"Rotate statue, gate or temple complex"],
        @[@"DRAG TO SIDEBAR", @"Cancel current build placement"],
        @[@"2ND FINGER TAP", @"Cancel build / Right-click"],
        @[@"2 FINGER DRAG", @"Pan camera in build mode"],
        @[@"2 FINGER TWIST", @"Rotate city map 90 degrees"],
        @[@"3 FINGER TAP", @"Quick Pause / Resume game"],
        @[@"APP SWITCH", @"Automatic background Quick-Save"]
    ];
    NSArray *pRows = @[
        @[@"AUTO-DETECT", @"Prompts Apple Pencil Mode on touch"],
        @[@"HOLD STILL (1.1s)", @"Hands-free cancel (Pencil only)"],
        @[@"DOUBLE-TAP / SQUEEZE", @"Cancel / Rotate (Pencil 2 & Pro)"],
        @[@"CANCEL / UNDO", @"Cancel build or Undo last action"],
        @[@"ROTATE BUILDING", @"Rotate building footprint (R)"],
        @[@"ROTATE MAP / PAUSE", @"Rotate city 90 deg or Pause game"],
        @[@"COLLAPSE / DISABLE", @"Tap ‹/› to fold • Hold 0.6s to turn off"],
        @[@"KEYBOARD BUTTON ⌨", @"Pop-up iPadOS keyboard on dialogs"]
    ];
    UIStackView *cols = [[UIStackView alloc] initWithArrangedSubviews:@[[self makeControlsCol:@"TOUCH CONTROLS (FINGERS)" rows:fRows], [self makeControlsCol:@"APPLE PENCIL MODE" rows:pRows]]];
    cols.translatesAutoresizingMaskIntoConstraints = NO; cols.axis = UILayoutConstraintAxisHorizontal; cols.alignment = UIStackViewAlignmentTop; cols.distribution = UIStackViewDistributionFillEqually; cols.spacing = round(18.0 * s); [p addSubview:cols];

    UIButton *tab = [UIButton buttonWithType:UIButtonTypeSystem]; tab.translatesAutoresizingMaskIntoConstraints = NO;
    [tab setTitle:@"◈  CONTROLS  ▾" forState:UIControlStateNormal]; tab.titleLabel.font = [self egyptFontOfSize:round(11.5 * s) bold:YES];
    [tab setTitleColor:[UIColor colorWithRed:0.99 green:0.89 blue:0.58 alpha:1.0] forState:UIControlStateNormal];
    tab.backgroundColor = [UIColor colorWithRed:0.06 green:0.14 blue:0.24 alpha:0.95]; tab.layer.cornerRadius = 10.0 * s;
    tab.layer.maskedCorners = kCALayerMinXMaxYCorner | kCALayerMaxXMaxYCorner; tab.layer.borderWidth = 1.6; tab.layer.borderColor = [UIColor colorWithRed:0.86 green:0.69 blue:0.29 alpha:0.94].CGColor;
    [tab addTarget:self action:@selector(onToggleControlsDrawer) forControlEvents:UIControlEventTouchUpInside]; [c addSubview:tab]; self.controlsTabBtn = tab;

    self.controlsDrawerTop = [c.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:-panelH];
    [NSLayoutConstraint activateConstraints:@[
        self.controlsDrawerTop, [c.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor], [c.widthAnchor constraintEqualToConstant:drawerW],
        [p.topAnchor constraintEqualToAnchor:c.topAnchor], [p.leadingAnchor constraintEqualToAnchor:c.leadingAnchor], [p.trailingAnchor constraintEqualToAnchor:c.trailingAnchor], [p.heightAnchor constraintEqualToConstant:panelH],
        [frieze.bottomAnchor constraintEqualToAnchor:p.bottomAnchor], [frieze.leadingAnchor constraintEqualToAnchor:p.leadingAnchor], [frieze.trailingAnchor constraintEqualToAnchor:p.trailingAnchor], [frieze.heightAnchor constraintEqualToConstant:round(6.0 * s)],
        [cols.topAnchor constraintEqualToAnchor:p.topAnchor constant:round(14.0 * s)], [cols.leadingAnchor constraintEqualToAnchor:p.leadingAnchor constant:round(16.0 * s)], [cols.trailingAnchor constraintEqualToAnchor:p.trailingAnchor constant:-round(16.0 * s)],
        [tab.topAnchor constraintEqualToAnchor:p.bottomAnchor constant:-1.5], [tab.centerXAnchor constraintEqualToAnchor:c.centerXAnchor], [tab.widthAnchor constraintEqualToConstant:round(160.0 * s)], [tab.heightAnchor constraintEqualToConstant:tabH], [tab.bottomAnchor constraintEqualToAnchor:c.bottomAnchor]
    ]];
}
- (void)onToggleControlsDrawer {
    CGFloat h = round(276.0 * self.uiScale); self.controlsDrawerOpen = !self.controlsDrawerOpen; self.controlsDrawerTop.constant = self.controlsDrawerOpen ? 0.0 : -h;
    [self.controlsTabBtn setTitle:(self.controlsDrawerOpen ? @"◈  CONTROLS  ▴" : @"◈  CONTROLS  ▾") forState:UIControlStateNormal];
    [UIView animateWithDuration:0.26 animations:^{ [self.view layoutIfNeeded]; }];
}
- (void)onScaleChanged:(UISegmentedControl *)ctrl {
    static const int v[] = {100, 125, 150, 200};
    if (ctrl.selectedSegmentIndex >= 0 && ctrl.selectedSegmentIndex < 4) { g_ui_scale = v[ctrl.selectedSegmentIndex]; [[NSUserDefaults standardUserDefaults] setInteger:g_ui_scale forKey:@"ph_ui_scale"]; self.scaleDetailLabel.text = [self scaleDetailString]; }
}
- (void)onFilterChanged:(UISegmentedControl *)ctrl { g_smooth_filter = (ctrl.selectedSegmentIndex == 1); [[NSUserDefaults standardUserDefaults] setInteger:g_smooth_filter forKey:@"ph_smooth_filter"]; self.filterDetailLabel.text = g_smooth_filter ? @"Smooth Metal bilinear scaling" : @"Crisp nearest-neighbor pixels"; }
- (void)onFpsChanged:(UISegmentedControl *)ctrl { g_fps_120 = (ctrl.selectedSegmentIndex == 1); [[NSUserDefaults standardUserDefaults] setInteger:g_fps_120 forKey:@"ph_fps_120"]; self.fpsDetailLabel.text = g_fps_120 ? ([UIScreen mainScreen].maximumFramesPerSecond >= 110 ? @"120Hz ProMotion unlocked" : @"60Hz screen detected") : @"60Hz locked (Battery Saver)"; }
- (void)onLogChanged:(UISegmentedControl *)ctrl { g_debug_log = (ctrl.selectedSegmentIndex == 1); [[NSUserDefaults standardUserDefaults] setInteger:g_debug_log forKey:@"ph_debug_log"]; }

- (void)viewDidLoad {
    [super viewDidLoad]; gActiveLauncher = self; self.view.backgroundColor = [UIColor colorWithRed:0.03 green:0.06 blue:0.11 alpha:1.0];
    CGFloat minDim = MIN(UIScreen.mainScreen.bounds.size.width, UIScreen.mainScreen.bounds.size.height);
    self.uiScale = MAX(0.85, MIN(1.25, minDim / 768.0)); CGFloat s = self.uiScale; [self loadSlides];
    self.bgViewA = [[UIImageView alloc] initWithFrame:self.view.bounds]; self.bgViewA.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; self.bgViewA.contentMode = UIViewContentModeScaleAspectFill; [self.view addSubview:self.bgViewA];
    self.bgViewB = [[UIImageView alloc] initWithFrame:self.view.bounds]; self.bgViewB.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; self.bgViewB.contentMode = UIViewContentModeScaleAspectFill; self.bgViewB.alpha = 0; [self.view addSubview:self.bgViewB];
    if (self.slides.count) { self.bgViewA.image = self.slides[0]; if (self.slides.count > 1) self.slideTimer = [NSTimer scheduledTimerWithTimeInterval:6.5 target:self selector:@selector(advanceSlide) userInfo:nil repeats:YES]; }
    UIImageView *scrim = [[UIImageView alloc] initWithFrame:self.view.bounds]; scrim.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight; scrim.image = ph_make_vignette_img(CGSizeMake(64, 512)); [self.view addSubview:scrim];

    UIImageView *crest = [[UIImageView alloc] initWithImage:ph_make_winged_sun_img(CGSizeMake(round(230.0 * s), round(34.0 * s)))];
    crest.translatesAutoresizingMaskIntoConstraints = NO; crest.contentMode = UIViewContentModeScaleAspectFit; [self.view addSubview:crest];

    UIView *cartouche = [UIView new]; cartouche.translatesAutoresizingMaskIntoConstraints = NO;
    cartouche.backgroundColor = [UIColor colorWithRed:0.04 green:0.09 blue:0.16 alpha:0.84];
    cartouche.layer.cornerRadius = round(26.0 * s); cartouche.layer.borderWidth = 1.8;
    cartouche.layer.borderColor = [UIColor colorWithRed:0.89 green:0.72 blue:0.31 alpha:0.94].CGColor;
    [self.view addSubview:cartouche];

    UILabel *t = [UILabel new]; t.translatesAutoresizingMaskIntoConstraints = NO;
    t.attributedText = [[NSAttributedString alloc] initWithString:@"PHARAOH  &  CLEOPATRA" attributes:@{
        NSFontAttributeName: [self egyptTitleFontOfSize:round(33.0 * s)],
        NSForegroundColorAttributeName: [UIColor colorWithRed:0.99 green:0.85 blue:0.42 alpha:1.0],
        NSKernAttributeName: @(2.2 * s)
    }];
    t.textAlignment = NSTextAlignmentCenter; t.adjustsFontSizeToFitWidth = YES; t.minimumScaleFactor = 0.72;
    t.layer.shadowColor = UIColor.blackColor.CGColor; t.layer.shadowOffset = CGSizeMake(0, 2); t.layer.shadowRadius = 4; t.layer.shadowOpacity = 0.85;
    [cartouche addSubview:t];

    UILabel *sub = [UILabel new]; sub.translatesAutoresizingMaskIntoConstraints = NO;
    sub.attributedText = [[NSAttributedString alloc] initWithString:@"iPadOS EDITION   ◆   NATIVE METAL   ◆   APPLE PENCIL & MODS" attributes:@{
        NSFontAttributeName: [self egyptFontOfSize:round(10.8 * s) bold:YES],
        NSForegroundColorAttributeName: [UIColor colorWithRed:0.65 green:0.92 blue:0.90 alpha:0.96],
        NSKernAttributeName: @(1.4 * s)
    }];
    sub.textAlignment = NSTextAlignmentCenter; [cartouche addSubview:sub];

    UIView *leftCard = [self makeTempleCard]; [self.view addSubview:leftCard];
    UILabel *lhdr = [UILabel new]; lhdr.text = @"ROYAL ARCHIVES & LAUNCH"; lhdr.font = [self egyptTitleFontOfSize:round(14.0 * s)]; lhdr.textColor = [UIColor colorWithRed:0.94 green:0.79 blue:0.38 alpha:1.0]; lhdr.textAlignment = NSTextAlignmentCenter;
    UIView *ldiv = [UIView new]; ldiv.backgroundColor = [UIColor colorWithRed:0.86 green:0.69 blue:0.29 alpha:0.45]; [ldiv.heightAnchor constraintEqualToConstant:1.0].active = YES;

    self.pickGameBtn = [self makeGoldButtonWithTitle:@"SELECT GOG .EXE OR PHARAOH FOLDER" isPlay:NO]; [self.pickGameBtn addTarget:self action:@selector(onPickGame) forControlEvents:UIControlEventTouchUpInside];
    self.installGameBtn = [self makeGoldButtonWithTitle:@"EXTRACT GOG INSTALLER" isPlay:NO]; self.installGameBtn.enabled = NO; self.installGameBtn.alpha = 0.42; [self.installGameBtn addTarget:self action:@selector(onExtractGOG) forControlEvents:UIControlEventTouchUpInside];
    self.installModBtn = [self makeGoldButtonWithTitle:@"INSTALL MOD / MAP / CAMPAIGN (.ZIP)" isPlay:NO]; [self.installModBtn addTarget:self action:@selector(onInstallMod) forControlEvents:UIControlEventTouchUpInside];
    self.restoreVanillaBtn = [self makeGoldButtonWithTitle:@"RESTORE VANILLA GAME FILES" isPlay:NO]; self.restoreVanillaBtn.hidden = YES; [self.restoreVanillaBtn addTarget:self action:@selector(onRestoreVanilla) forControlEvents:UIControlEventTouchUpInside];
    self.playBtn = [self makeGoldButtonWithTitle:@"◈   PLAY   ◈" isPlay:YES]; [self.playBtn addTarget:self action:@selector(onPlay) forControlEvents:UIControlEventTouchUpInside];

    self.statusBadge = [UILabel new]; self.statusBadge.font = [self egyptFontOfSize:round(10.5 * s) bold:YES]; self.statusBadge.textAlignment = NSTextAlignmentCenter;
    self.statusBadge.layer.cornerRadius = 6.0 * s; self.statusBadge.layer.masksToBounds = YES; self.statusBadge.layer.borderWidth = 1.0;
    [self.statusBadge.heightAnchor constraintEqualToConstant:round(26.0 * s)].active = YES;

    self.fileLabel = [UILabel new]; self.fileLabel.font = [self egyptFontOfSize:round(10.2 * s) bold:NO]; self.fileLabel.textColor = [UIColor colorWithRed:0.92 green:0.87 blue:0.76 alpha:0.95]; self.fileLabel.numberOfLines = 2; self.fileLabel.textAlignment = NSTextAlignmentCenter; self.fileLabel.text = @"Select GOG setup_pharaoh_gold_2.1.0.15.exe or folder";
    self.progressBar = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault]; self.progressBar.progressTintColor = [UIColor colorWithRed:0.18 green:0.72 blue:0.73 alpha:1.0]; self.progressBar.trackTintColor = [UIColor colorWithRed:0.10 green:0.18 blue:0.28 alpha:1.0]; self.progressBar.hidden = YES;
    self.progressText = [UILabel new]; self.progressText.font = [UIFont monospacedDigitSystemFontOfSize:round(10.0 * s) weight:UIFontWeightSemibold]; self.progressText.textColor = [UIColor colorWithRed:0.98 green:0.88 blue:0.56 alpha:1.0]; self.progressText.textAlignment = NSTextAlignmentCenter; self.progressText.hidden = YES;

    UIStackView *ls = [[UIStackView alloc] initWithArrangedSubviews:@[lhdr, ldiv, self.pickGameBtn, self.installGameBtn, self.installModBtn, self.restoreVanillaBtn, self.playBtn, self.statusBadge, self.fileLabel, self.progressBar, self.progressText]];
    ls.translatesAutoresizingMaskIntoConstraints = NO; ls.axis = UILayoutConstraintAxisVertical; ls.spacing = round(7.0 * s); [leftCard addSubview:ls];
    UIView *rightCard = [self makeRightPanel]; [self.view addSubview:rightCard];
    CGFloat pad = round(14.0 * s), m = round(22.0 * s), w = round(332.0 * s);
    [NSLayoutConstraint activateConstraints:@[
        [crest.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:round(34.0 * s)],
        [crest.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [crest.widthAnchor constraintEqualToConstant:round(230.0 * s)], [crest.heightAnchor constraintEqualToConstant:round(34.0 * s)],
        [cartouche.topAnchor constraintEqualToAnchor:crest.bottomAnchor constant:round(3.0 * s)],
        [cartouche.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [cartouche.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:m],
        [cartouche.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-m],
        [t.topAnchor constraintEqualToAnchor:cartouche.topAnchor constant:round(8.0 * s)],
        [t.leadingAnchor constraintEqualToAnchor:cartouche.leadingAnchor constant:round(28.0 * s)],
        [t.trailingAnchor constraintEqualToAnchor:cartouche.trailingAnchor constant:-round(28.0 * s)],
        [sub.topAnchor constraintEqualToAnchor:t.bottomAnchor constant:round(1.0 * s)],
        [sub.leadingAnchor constraintEqualToAnchor:cartouche.leadingAnchor constant:round(22.0 * s)],
        [sub.trailingAnchor constraintEqualToAnchor:cartouche.trailingAnchor constant:-round(22.0 * s)],
        [sub.bottomAnchor constraintEqualToAnchor:cartouche.bottomAnchor constant:-round(10.0 * s)],
        [leftCard.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:m], [leftCard.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-m], [leftCard.widthAnchor constraintEqualToConstant:w],
        [ls.topAnchor constraintEqualToAnchor:leftCard.topAnchor constant:pad + round(6.0 * s)], [ls.bottomAnchor constraintEqualToAnchor:leftCard.bottomAnchor constant:-pad], [ls.leadingAnchor constraintEqualToAnchor:leftCard.leadingAnchor constant:pad], [ls.trailingAnchor constraintEqualToAnchor:leftCard.trailingAnchor constant:-pad],
        [rightCard.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-m], [rightCard.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-m], [rightCard.widthAnchor constraintEqualToConstant:w]
    ]];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshChecklist) name:UIApplicationDidBecomeActiveNotification object:nil];
    [self setupTopControlsDrawer]; [self refreshChecklist];
}
- (void)dealloc { [[NSNotificationCenter defaultCenter] removeObserver:self]; }
- (void)advanceSlide {
    if (self.slides.count < 2) return; self.slideIndex = (self.slideIndex + 1) % self.slides.count;
    self.bgViewB.image = self.slides[self.slideIndex]; self.bgViewB.alpha = 0;
    [UIView animateWithDuration:1.4 animations:^{ self.bgViewB.alpha = 1; } completion:^(BOOL f) { (void)f; self.bgViewA.image = self.bgViewB.image; self.bgViewB.alpha = 0; }];
}
- (void)refreshChecklist {
    ph_normalize_game_dir(self.gameDir); BOOL ready = ph_has_valid_game_data(self.gameDir), hasMod = ph_has_vanilla_backup(self.gameDir);
    self.restoreVanillaBtn.hidden = !hasMod; NSFileManager *fm = [NSFileManager defaultManager];
    NSUInteger maps = [fm contentsOfDirectoryAtPath:[self.gameDir stringByAppendingPathComponent:@"Maps"] error:nil].count;
    NSUInteger cmps = [fm contentsOfDirectoryAtPath:[self.gameDir stringByAppendingPathComponent:@"Campaigns"] error:nil].count;
    NSUInteger savs = [fm contentsOfDirectoryAtPath:[self.docsRoot stringByAppendingPathComponent:@"user/game/Save"] error:nil].count;
    self.checklistLabel.text = [NSString stringWithFormat:@"%@ Base Game (Pharaoh + Cleopatra)\nMaps: %lu  ◆  Campaigns: %lu  ◆  Saves: %lu\nMode: %@", ready ? @"✓" : @"✕", (unsigned long)maps, (unsigned long)cmps, (unsigned long)savs, hasMod ? @"Modded" : @"Vanilla"];
    self.statusBadge.text = ready ? @"✓  PHARAOH & CLEOPATRA DATA READY" : @"GAME DATA NOT FOUND YET";
    self.statusBadge.backgroundColor = ready ? [UIColor colorWithRed:0.07 green:0.32 blue:0.34 alpha:0.95] : [UIColor colorWithRed:0.46 green:0.14 blue:0.12 alpha:0.94];
    self.statusBadge.layer.borderColor = (ready ? [UIColor colorWithRed:0.24 green:0.78 blue:0.78 alpha:0.85] : [UIColor colorWithRed:0.90 green:0.42 blue:0.34 alpha:0.85]).CGColor;
    self.statusBadge.textColor = ready ? [UIColor colorWithRed:0.74 green:1.0 blue:0.96 alpha:1.0] : [UIColor colorWithRed:1.0 green:0.86 blue:0.82 alpha:1.0];
    self.playBtn.enabled = ready; self.playBtn.alpha = ready ? 1.0 : 0.42;
}
- (void)onPickGame { if (self.isBusy) return; self.pickerMode = PhPickerModeGameData; UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder, UTTypeData, UTTypeItem] asCopy:YES]; p.delegate = self; [self presentViewController:p animated:YES completion:nil]; }
- (void)onInstallMod { if (self.isBusy) return; self.pickerMode = PhPickerModeMod; UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeZIP, UTTypeFolder, UTTypeData, UTTypeItem] asCopy:YES]; p.delegate = self; [self presentViewController:p animated:YES completion:nil]; }
- (void)onRestoreVanilla { if (self.isBusy) return; ph_restore_vanilla_backup(self.gameDir); self.fileLabel.text = @"Vanilla game files restored"; [self refreshChecklist]; }
- (void)documentPicker:(UIDocumentPickerViewController *)c didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    (void)c; NSURL *url = urls.firstObject; if (!url) return;
    if (self.pickerMode == PhPickerModeMod) {
        self.isBusy = YES; self.progressBar.hidden = NO; self.progressText.hidden = NO; self.progressBar.progress = 0.3; self.progressText.text = @"Installing mod / maps...";
        NSString *g = self.gameDir;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSFileManager *fm = [NSFileManager defaultManager]; NSString *stg = [NSTemporaryDirectory() stringByAppendingPathComponent:[[NSUUID UUID] UUIDString]];
            [fm createDirectoryAtPath:stg withIntermediateDirectories:YES attributes:nil error:nil];
            BOOL isDir = NO; [fm fileExistsAtPath:url.path isDirectory:&isDir];
            BOOL ok = isDir ? (ph_copy_dir_contents(url.path, [stg stringByAppendingPathComponent:url.lastPathComponent]), YES) : (zip_extract(url.path.UTF8String, stg.UTF8String, NULL, NULL) == 0);
            if (ok) ok = ph_install_mod_from_staging(stg, g);
            [fm removeItemAtPath:stg error:nil]; [fm removeItemAtURL:url error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{ self.isBusy = NO; self.progressBar.progress = 1; self.progressText.text = ok ? @"Mod / map installed" : @"Invalid .zip or folder"; [self refreshChecklist]; });
        }); return;
    }
    BOOL isDir = NO; [[NSFileManager defaultManager] fileExistsAtPath:url.path isDirectory:&isDir];
    if (isDir) {
        self.isBusy = YES; self.progressBar.hidden = NO; self.progressText.hidden = NO; self.progressBar.progress = 0.3; self.progressText.text = @"Copying Pharaoh folder...";
        NSString *g = self.gameDir;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            ph_copy_dir_contents(url.path, g); [[NSFileManager defaultManager] removeItemAtURL:url error:nil];
            dispatch_async(dispatch_get_main_queue(), ^{ self.isBusy = NO; self.progressBar.progress = 1; self.progressText.text = @"Folder imported"; [self refreshChecklist]; });
        });
    } else { self.pickedInstallerURL = url; self.fileLabel.text = [NSString stringWithFormat:@"Selected: %@", url.lastPathComponent]; self.installGameBtn.enabled = YES; self.installGameBtn.alpha = 1; }
}
- (void)onExtractGOG {
    if (!self.pickedInstallerURL || self.isBusy) return;
    self.isBusy = YES; self.pickGameBtn.enabled = NO; self.installGameBtn.enabled = NO; self.playBtn.enabled = NO; self.progressBar.hidden = NO; self.progressText.hidden = NO; self.progressBar.progress = 0;
    NSURL *url = self.pickedInstallerURL; NSString *g = self.gameDir;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        char err[512] = {0}; bool ok = inno_unpack(url.path.UTF8String, g.UTF8String, PhInnoProgressCallback, err, sizeof(err));
        [[NSFileManager defaultManager] removeItemAtURL:url error:nil]; NSString *em = ok ? nil : [NSString stringWithUTF8String:err];
        dispatch_async(dispatch_get_main_queue(), ^{ self.isBusy = NO; self.pickGameBtn.enabled = YES; self.pickedInstallerURL = nil; self.progressBar.progress = ok ? 1 : 0; self.progressText.text = ok ? @"GOG extraction complete" : [NSString stringWithFormat:@"Error: %@", em ?: @"Invalid .exe"]; [self refreshChecklist]; });
    });
}
- (void)onPlay {
    if (!ph_has_valid_game_data(self.gameDir)) return;
    [self.slideTimer invalidate]; self.slideTimer = nil; self.playBtn.enabled = NO;
    if (self.playCallback) { void (^cb)(void) = self.playCallback; self.playCallback = nil; cb(); }
}
@end

UIViewController *ios_create_launcher_vc(char *out_docs_root, size_t max_len, void (^onPlayBlock)(void)) {
    NSURL *docs = [[[NSFileManager defaultManager] URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask] lastObject];
    [docs.path getFileSystemRepresentation:out_docs_root maxLength:max_len];
    NSString *gameDir = [docs.path stringByAppendingPathComponent:@"game"]; ph_normalize_game_dir(gameDir);
    PharaohLauncherVC *vc = [PharaohLauncherVC new]; vc.docsRoot = docs.path; vc.gameDir = gameDir; vc.playCallback = onPlayBlock; return vc;
}

static UIWindow *gWin; static UIView *gView; static CALayer *gPic, *gBack;
static int closing, pw, ph, cx, cy, cw, ch; static uint32_t frames;
int port_ox, port_oy, port_inside, port_seen, port_show, port_turn, port_full, port_film, port_new_player;
uint32_t port_scratch, port_arrow[2]; int port_w = 1024, port_h = 768, port_large = 3;
static int own_w = 1024, own_h = 768, want_w, want_h, seen, list_page = -1, list_turn;
static double slide_x, slide_y, slide_due, sliding, shown_at, first_at; static unsigned shown = ~0u;
static int g_pending_up_msg = 0, g_pending_up_x = 0, g_pending_up_y = 0; static double g_pending_up_at = 0.0;
static int g_pending_drag_down = 0, g_drag_down_sent = 0;
static int g_pending_drag_x = 0, g_pending_drag_y = 0, g_live_drag_x = 0, g_live_drag_y = 0;
static double g_pending_drag_at = 0.0;
static int g_cancel_x = 0, g_cancel_y = 0, g_cancel_need_up = 0, g_cancel_restore_map = 0;

static void ph_schedule_click(int downMsg, int upMsg, int x, int y) {
    if (g_pending_up_msg) { hle_input_mouse(g_pending_up_msg, g_pending_up_x, g_pending_up_y); g_pending_up_msg = 0; }
    hle_input_mouse(0x200, x, y); hle_input_mouse(downMsg, x, y);
    g_pending_up_msg = upMsg; g_pending_up_x = x; g_pending_up_y = y; g_pending_up_at = port_seconds() + 0.055;
}

static void ph_start_drag_delayed(int x, int y) {
    if (g_pending_up_msg) { hle_input_mouse(g_pending_up_msg, g_pending_up_x, g_pending_up_y); g_pending_up_msg = 0; }
    hle_input_mouse(0x200, x, y);
    g_pending_drag_down = 1; g_drag_down_sent = 0;
    g_pending_drag_x = g_live_drag_x = x;
    g_pending_drag_y = g_live_drag_y = y;
    g_pending_drag_at = port_seconds() + 0.055;
}

static void ph_flush_pending_click(void) {
    double now = port_seconds();
    if (g_pending_drag_down && now >= g_pending_drag_at) {
        g_pending_drag_down = 0; g_drag_down_sent = 1;
        hle_input_mouse(0x200, g_pending_drag_x, g_pending_drag_y);
        hle_input_mouse(0x201, g_pending_drag_x, g_pending_drag_y);
        if (g_live_drag_x != g_pending_drag_x || g_live_drag_y != g_pending_drag_y) {
            hle_input_mouse(0x200, g_live_drag_x, g_live_drag_y);
        }
    }
    if (g_pending_up_msg && now >= g_pending_up_at) {
        hle_input_mouse(g_pending_up_msg, g_pending_up_x, g_pending_up_y);
        g_pending_up_msg = 0;
    }
}

static void ph_request_cancel_build(int x, int y, BOOL dragWasActive) {
    g_pending_drag_down = 0;
    if (g_pending_up_msg) { hle_input_mouse(g_pending_up_msg, g_pending_up_x, g_pending_up_y); g_pending_up_msg = 0; }
    uint32_t t = (uint32_t)G32(0x6059E8);
    int wasDragging = (G32(0x6059E4) != 0);
    int isDirectMapTool = (t == 5 || t == 6 || t == 8 || t == 0xA8 || t == 0xA9);
    g_cancel_restore_map = (wasDragging && isDirectMapTool && (uint32_t)G32(0xBC9690) == t) ? 1 : 0;
    G32(0x6059E4) = 0;
    G8(0xE38E07) &= (uint8_t)~1u;
    g_cancel_x = x; g_cancel_y = y;
    g_cancel_need_up = (dragWasActive && g_drag_down_sent) ? 1 : 0;
    g_drag_down_sent = 0;
    g_want_cancel_build = 1;
}

static void ph_run_cancel_build(void) {
    if (!frames || port_film) return;
    uint32_t t = (uint32_t)G32(0x6059E8);
    int restored = 0;
    G32(0x6059E4) = 0;
    G8(0xE38E07) &= (uint8_t)~1u;
    G8(0xE38DF9) = 0;
    G8(0xE38E00) = 0;
    G8(0xE38E04) = 0;
    if (g_cancel_restore_map) {
        g_cancel_restore_map = 0;
        memcpy((void *)(g_mem_base + 0xAF598Cu), (const void *)(g_mem_base + 0x9DE62Cu), 0x32C40u);
        memcpy((void *)(g_mem_base + 0xAE8E7Cu), (const void *)(g_mem_base + 0x9D1B1Cu), 0xCB10u);
        uint32_t zero = 0;
        hle_call_guest(0x485830, 1, &zero);
        restored = 1;
    }
    hle_call_guest(0x405BA0, 0, NULL);
    uint8_t *grid = (uint8_t *)(g_mem_base + 0xB285CCu);
    for (size_t i = 0; i < 0xCB10u; i++) grid[i] &= 0xAFu;
    if (g_cancel_need_up) {
        g_cancel_need_up = 0;
        hle_input_mouse(0x202, g_cancel_x, g_cancel_y);
    }
    G8(0xE38DCA) = 1; G8(0xE38DC8) = 1;
    port_log("Cancel build via 0x405BA0 + mask 0xAF (was tool=0x%X restored=%d)", t, restored);
}

void port_screen_quit(void) { closing = 1; }
int port_running(void) { return frames > 0 && !port_film; }
void port_switch_full(void) {}
void port_front(void) { [gWin makeKeyAndVisible]; }
long port_panel_level(void) { return 0; }
void port_shortcuts_show(void) {}
uint32_t port_key_code(int c) { return (uint32_t)c; }
void port_key(int down, uint32_t vk) { if (vk) hle_input_key(down, vk, SC[vk]); }
int port_menus_script(const char *w, const char *a) { (void)w; (void)a; return 0; }
void port_menus_run(void) {}
void port_note(const char *text) { port_log("note: %s", text); }

static void ph_send_char(uint32_t ch) { uint32_t h = hle_first_hwnd(); if (h) hle_post_message(h, 0x102, ch, 1); }
static void ph_rotate_building(void) { if (G8(0xE38DDA) != 1) return; ph_send_char('r'); hle_tap_key('R'); AudioServicesPlaySystemSound(1104); }
static void ph_toggle_pause(void) { uint8_t p = G8(0xE38DDA); if (p == 1 || p == 0x1E || p == 0x1F || p == 0x20 || p == 0x49) { ph_send_char('p'); AudioServicesPlaySystemSound(1104); } }
static void ph_run_undo(void) { if (port_running() && G8(0xE38DDA) == 1 && G32(0xBC968C) == 1 && G32(0xBC9694) == 1) { hle_call_guest(0x406010, 0, NULL); AudioServicesPlaySystemSound(1104); } }
static int ph_quick_file(char *host, size_t n) { char g[600]; snprintf(g, sizeof g, "%s\\quicksave.sav", GSTR(hle_call_guest(0x5169C0, 0, NULL))); return hle_host_path(g, host, n); }
static void ph_run_bg_quicksave(void) {
    static double last_save = -100.0; double now = port_seconds();
    if (!port_running() || G8(0xE38DDA) != 1 || (now - last_save) < 30.0) return;
    char h[1200], old[1210], last[0x44]; int have = ph_quick_file(h, sizeof h); snprintf(old, sizeof old, "%s.old", h);
    if (have) { rename(h, old); hle_path_changed(); }
    memcpy(last, GSTR(0xE370BC), sizeof last); int32_t arg = G32(0xD3B198);
    strcpy(GSTR(0xE37100), "quicksave"); G32(0xD3B1BC) = 1; G8(0xD3B1C0) = 0; G32(0xD3B198) = 1;
    hle_call_guest(0x402720, 0, NULL);
    memcpy(GSTR(0xE370BC), last, sizeof last); G32(0xD3B198) = arg; hle_path_changed();
    int ok = ph_quick_file(h, sizeof h); if (have) { ok ? remove(old) : rename(old, h); hle_path_changed(); }
    if (ok) { last_save = now; port_log("Background Quick-Save written."); }
}
static BOOL ph_is_build_tool_active(void) { return (G8(0xE38DDA) == 1 && G32(0x6059E8) != 0); }
static BOOL ph_is_drag_build_tool(void) {
    uint32_t t = (uint32_t)G32(0x6059E8);
    return (t == 0x5u || t == 0x6u || t == 0x8u || t == 0x9u || t == 0xAu ||
            t == 0x26u || t == 0x27u || t == 0x88u || t == 0xA8u || t == 0xA9u);
}
static BOOL ph_point_in_city_map(int gx, int gy) { if (G8(0xE38DDA) != 1) return NO; int r = (port_show > 0) ? port_show : (port_w - 186); return (gy >= 30 && gx >= 0 && gx < r); }

static void own_size(void) { ph_compute_scaled_size(g_ui_scale, &own_w, &own_h); }
void port_sizes(int *sw, int *sh, int *w, int *h) { int s = G32(0xE38E68); *sw = own_w; *sh = own_h; *w = s == 1 ? 640 : s == 2 ? 800 : port_w; *h = s == 1 ? 480 : s == 2 ? 600 : port_h; }
void port_choose_size(int w, int h) { own_size(); want_w = w ? w : own_w; want_h = h ? h : own_h; }
int hle_screen_desktop(int *w, int *h) { *w = own_w; *h = own_h; return 1; }
static CGRect place(void) { if (!gView || cw <= 0 || ch <= 0) return CGRectMake(0, 0, 1024, 768); CGSize s = gView.bounds.size; double f = fmin(s.width / cw, s.height / ch); return CGRectMake((s.width - cw * f) / 2.0, (s.height - ch * f) / 2.0, cw * f, ch * f); }
static void lay_out(void) {
    if (!gPic || !gView) return; CGRect r = place(); gPic.frame = r;
    gPic.contentsRect = CGRectMake((double)cx / pw, (double)cy / ph, (double)cw / pw, (double)ch / ph); gPic.contentsScale = 1.0;
    gPic.magnificationFilter = (g_smooth_filter == 0) ? kCAFilterNearest : kCAFilterLinear;
    gBack.frame = gView.bounds; gBack.hidden = (r.origin.x < 1 && r.origin.y < 1);
}
static int black(const uint8_t *px, int pitch, int bpp, int x, int y, int w, int h) {
    size_t n = (size_t)w * (size_t)bpp / 8;
    for (int j = y; j < y + h; j++) { const uint8_t *p = px + (size_t)j * (size_t)pitch + (size_t)x * (size_t)bpp / 8; if (n && (p[0] || memcmp(p, p + 1, n - 1))) return 0; }
    return 1;
}
static int around(const uint8_t *px, int pitch, int bpp, int W, int H, const int *r) {
    int x = r[0], y = r[1], w = r[2], h = r[3];
    return x >= 0 && y >= 0 && black(px, pitch, bpp, 0, 0, W, y) && black(px, pitch, bpp, 0, y, x, h) && black(px, pitch, bpp, x + w, y, W - w - x, h) && black(px, pitch, bpp, 0, y + h, W, H - h - y);
}
static void choose_part(const uint8_t *px, int pitch, int bpp, int W, int H) {
    int mw = G32(0xE38DB0), mh = G32(0xE38DAC); if (W == port_w && mw == 1230 && mh < H) { cx = cy = 0; cw = mw; ch = mh; return; }
    static int was_w, was_h; int x = (W - 640) / 2, y = (H - 480) / 2, all[4] = { 0, 0, W, H }, *r = all;
    int part[3][4] = { { x + 40, y + 73, 560, 333 }, { x, y, 640, 480 }, { (W - 1024) / 2, (H - 768) / 2, 1024, 768 } };
    for (int i = 0; i < 3; i++) if ((W > part[i][2] || H > part[i][3]) && around(px, pitch, bpp, W, H, part[i])) { r = part[i]; break; }
    if (r != all && was_w == W && was_h == H && cw < W && black(px, pitch, bpp, r[0], r[1], r[2], r[3])) return;
    was_w = W; was_h = H; cx = r[0]; cy = r[1]; cw = r[2]; ch = r[3];
}
static void convert(const uint8_t *s, int pitch, int bpp, const uint32_t *pal, uint8_t *d, size_t dp, int w, int h) {
    for (int y = 0; y < h; y++, s += pitch, d += dp) {
        uint32_t *o = (uint32_t *)d; int x = 0;
        if (bpp == 16) {
            const uint16_t *p = (const uint16_t *)s;
            for (; x + 8 <= w; x += 8) {
                uint16x8_t v = vld1q_u16(p + x); uint8x8_t r = vshrn_n_u16(v, 8), g = vshrn_n_u16(v, 3), b = vmovn_u16(vshlq_n_u16(v, 3));
                uint8x8x4_t q; q.val[2] = vsri_n_u8(r, r, 5); q.val[1] = vsri_n_u8(g, g, 6); q.val[0] = vsri_n_u8(b, b, 5); q.val[3] = vdup_n_u8(255); vst4_u8((uint8_t *)(o + x), q);
            }
            for (; x < w; x++) { uint32_t v = p[x], r = v >> 11, g = v >> 5 & 63, b = v & 31; o[x] = 0xFF000000u | (r << 3 | r >> 2) << 16 | (g << 2 | g >> 4) << 8 | (b << 3 | b >> 2); }
        } else if (bpp == 32) for (; x < w; x++) o[x] = 0xFF000000u | ((const uint32_t *)s)[x];
        else if (bpp == 8 && pal) for (; x < w; x++) { uint32_t c = pal[s[x]]; o[x] = 0xFF000000u | (c & 255) << 16 | (c & 0xFF00) | (c >> 16 & 255); }
    }
}
static int step_of(double *left, double unit) { double n = floor(*left / unit + 1e-9); *left -= n * unit; return (int)n; }
#define FASTER 1.5
static void slide(void) {
    static double fx, fy, line, ax, ay; double now = port_seconds(); if ((!slide_x && !slide_y) || !frames) return;
    if (now > sliding + 0.1) ax = ay = 0; slide_due = now - slide_due < 1 / 60.0 ? slide_due + 1 / 60.0 : now + 1 / 60.0; sliding = now + 0.1;
    ax = ax * 0.85 + fabs(slide_x); ay = ay * 0.85 + fabs(slide_y); if (ax > 2.5 * ay) slide_y = 0; else if (ay > 2.5 * ax) slide_x = 0;
    CGRect r = place(); double dx = -slide_x * cw / r.size.width, dy = -slide_y * ch / r.size.height; slide_x = slide_y = 0; int page = G8(0xE38DDA);
    if (page == 0x14 || page == 0x15) {
        static double wx, wy; wx += dx * FASTER; wy += dy * FASTER; G32(0x775910) += step_of(&wx, 1); G32(0x77590C) += step_of(&wy, 1); hle_call_guest(0x442800, 0, NULL);
    } else if (list_page == page && G32(0xE390EC) - list_turn < 20) {
        line += dy; int n = (int)(line / 16); line -= n * 16; uint32_t b = port_arrow[n > 0]; if (!n || !b) return;
        G32(0xD3B198) = G32(b + 28); G32(0xD3B194) = G32(b + 32); for (n = abs(n) > 30 ? 30 : abs(n); n; n--) hle_call_guest((uint32_t)G32(b + 16), 0, NULL);
    } else if (seen & 2) {
        line += dy; int n = (int)(line / 16), last = G32(0xF53E6C) - 14; line -= n * 16; uint32_t a = 0xEA60A4 + (uint32_t)G32(0xEAAC28) * 0x49D8;
        if (!n || last < 1) return; n += G32(a); G32(a) = n < 1 ? 1 : n > last ? last : n;
    } else if (seen & 4) {
        int smooth = port_show; dx *= FASTER; dy *= FASTER; if (smooth) { fx = port_ox + (fx - floor(fx)); fy = port_oy + (fy - floor(fy)); }
        fx += dx; fy += dy; int c = G32(0xBCA2BC) + step_of(&fx, 60), l = G32(0xBCA2C0) + step_of(&fy, 30) * 2;
        G32(0xBCA2BC) = c; G32(0xBCA2C0) = l; hle_call_guest(0x4DE080, 0, NULL);
        int c2 = G32(0xBCA2BC), l2 = G32(0xBCA2C0); if (c2 != c) fx = c2 < c ? 59 : 0; if (l2 != l) fy = l2 < l ? 29 : 0;
        if (smooth) { port_ox = (int)fx; port_oy = (int)fy; }
    } else return;
    G8(0xE38DCA) = 1; G8(0xE38DC8) = 1;
}
static void twist(int begins, double degrees) {
    static double turned; if (begins) turned = 0; turned += degrees; if (fabs(turned) < 38.0) return;
    uint32_t vk = turned > 0 ? 0x21 : 0x22; turned = 0;
    if (G8(0xE38DDA) == 1) { port_key(1, vk); port_key(0, vk); AudioServicesPlaySystemSound(1104); }
}

typedef NS_ENUM(NSInteger, PhToolIcon) {
    PhToolIconCancel = 0, PhToolIconUndo, PhToolIconRotateBldg,
    PhToolIconRotMapLeft, PhToolIconRotMapRight, PhToolIconPause,
    PhToolIconCollapse, PhToolIconExpand, PhToolIconKeyboard
};
static unsigned int ph_rng(unsigned int *seed) { *seed = (*seed) * 1103515245u + 12345u; return (*seed >> 16) & 0x7fffu; }

static void ph_draw_sandstone(CGContextRef ctx, CGSize sz, BOOL isBtn, BOOL pressed, unsigned int seed) {
    CGRect b = CGRectMake(0, 0, sz.width, sz.height); CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *cols = !isBtn
        ? @[(id)[UIColor colorWithRed:0.74 green:0.60 blue:0.38 alpha:1].CGColor, (id)[UIColor colorWithRed:0.62 green:0.49 blue:0.30 alpha:1].CGColor, (id)[UIColor colorWithRed:0.49 green:0.38 blue:0.22 alpha:1].CGColor]
        : (!pressed
            ? @[(id)[UIColor colorWithRed:0.80 green:0.66 blue:0.43 alpha:1].CGColor, (id)[UIColor colorWithRed:0.68 green:0.55 blue:0.34 alpha:1].CGColor, (id)[UIColor colorWithRed:0.55 green:0.43 blue:0.25 alpha:1].CGColor]
            : @[(id)[UIColor colorWithRed:0.48 green:0.37 blue:0.21 alpha:1].CGColor, (id)[UIColor colorWithRed:0.56 green:0.44 blue:0.26 alpha:1].CGColor, (id)[UIColor colorWithRed:0.63 green:0.50 blue:0.31 alpha:1].CGColor]);
    CGFloat locs[3] = {0.0, 0.52, 1.0}; CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)cols, locs);
    CGContextDrawLinearGradient(ctx, g, CGPointZero, CGPointMake(sz.width, sz.height), 0); CGGradientRelease(g); CGColorSpaceRelease(cs);
    for (int i = 0; i < (isBtn ? 9 : 34); i++) {
        CGFloat x = ph_rng(&seed) % (int)MAX(1, sz.width), y = ph_rng(&seed) % (int)MAX(1, sz.height);
        CGFloat w = 8 + ph_rng(&seed) % (isBtn ? 16 : 26), h = 6 + ph_rng(&seed) % (isBtn ? 14 : 22);
        CGContextSetFillColorWithColor(ctx, (i % 3 == 0) ? [UIColor colorWithRed:0.92 green:0.82 blue:0.58 alpha:0.14].CGColor : [UIColor colorWithRed:0.26 green:0.17 blue:0.08 alpha:0.13].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(x - w * 0.5, y - h * 0.5, w, h));
    }
    for (int i = 0; i < (isBtn ? 140 : 520); i++) {
        CGFloat x = ph_rng(&seed) % (int)MAX(1, sz.width), y = ph_rng(&seed) % (int)MAX(1, sz.height);
        CGContextSetFillColorWithColor(ctx, (i % 2 == 0) ? [UIColor colorWithRed:0.20 green:0.13 blue:0.05 alpha:0.16].CGColor : [UIColor colorWithRed:0.95 green:0.86 blue:0.65 alpha:0.18].CGColor);
        CGContextFillRect(ctx, CGRectMake(x, y, 1, 1));
    }
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:0.12 green:0.07 blue:0.03 alpha:0.96].CGColor); CGContextSetLineWidth(ctx, 1.2); CGContextStrokeRect(ctx, CGRectInset(b, 0.6, 0.6));
    UIColor *hi = pressed ? [UIColor colorWithRed:0.19 green:0.13 blue:0.06 alpha:0.92] : [UIColor colorWithRed:0.94 green:0.84 blue:0.62 alpha:0.82];
    UIColor *lo = pressed ? [UIColor colorWithRed:0.86 green:0.75 blue:0.53 alpha:0.60] : [UIColor colorWithRed:0.21 green:0.13 blue:0.06 alpha:0.92];
    CGFloat ins = 1.6, ch = isBtn ? 3.5 : 4.2; CGContextSetLineWidth(ctx, isBtn ? 1.5 : 1.8);
    CGContextSetStrokeColorWithColor(ctx, hi.CGColor); CGContextMoveToPoint(ctx, ins, sz.height - ins); CGContextAddLineToPoint(ctx, ins, ins); CGContextAddLineToPoint(ctx, sz.width - ins, ins); CGContextStrokePath(ctx);
    CGContextSetStrokeColorWithColor(ctx, lo.CGColor); CGContextMoveToPoint(ctx, sz.width - ins, ins); CGContextAddLineToPoint(ctx, sz.width - ins, sz.height - ins); CGContextAddLineToPoint(ctx, ins, sz.height - ins); CGContextStrokePath(ctx);
    CGContextSetLineWidth(ctx, 0.8);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:0.20 green:0.12 blue:0.05 alpha:0.46].CGColor); CGContextMoveToPoint(ctx, ch, sz.height - ch); CGContextAddLineToPoint(ctx, ch, ch); CGContextAddLineToPoint(ctx, sz.width - ch, ch); CGContextStrokePath(ctx);
    CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:0.94 green:0.84 blue:0.62 alpha:0.38].CGColor); CGContextMoveToPoint(ctx, sz.width - ch, ch); CGContextAddLineToPoint(ctx, sz.width - ch, sz.height - ch); CGContextAddLineToPoint(ctx, ch, sz.height - ch); CGContextStrokePath(ctx);
}

static void ph_draw_icon(CGContextRef ctx, PhToolIcon ic, CGSize sz, UIColor *c) {
    CGFloat x = sz.width * 0.5, y = sz.height * 0.5;
    CGContextSetStrokeColorWithColor(ctx, c.CGColor); CGContextSetFillColorWithColor(ctx, c.CGColor);
    CGContextSetLineCap(ctx, kCGLineCapButt); CGContextSetLineJoin(ctx, kCGLineJoinMiter);
    if (ic == PhToolIconCancel) {
        CGContextSetLineWidth(ctx, 2.7); CGContextMoveToPoint(ctx, x - 7, y - 7); CGContextAddLineToPoint(ctx, x + 7, y + 7); CGContextMoveToPoint(ctx, x + 7, y - 7); CGContextAddLineToPoint(ctx, x - 7, y + 7); CGContextStrokePath(ctx);
    } else if (ic == PhToolIconUndo) {
        CGContextSetLineWidth(ctx, 2.5); CGContextSetLineCap(ctx, kCGLineCapRound); UIBezierPath *a = [UIBezierPath bezierPath];
        [a moveToPoint:CGPointMake(x - 5, y - 3)]; [a addLineToPoint:CGPointMake(x + 1.5, y - 3)]; [a addArcWithCenter:CGPointMake(x + 1.5, y + 2.3) radius:5.3 startAngle:-(CGFloat)M_PI_2 endAngle:(CGFloat)M_PI_2 clockwise:YES]; [a addLineToPoint:CGPointMake(x - 3, y + 7.6)];
        CGContextAddPath(ctx, a.CGPath); CGContextStrokePath(ctx); CGContextMoveToPoint(ctx, x - 9.6, y - 3); CGContextAddLineToPoint(ctx, x - 3.8, y - 7.4); CGContextAddLineToPoint(ctx, x - 3.8, y + 1.2); CGContextClosePath(ctx); CGContextFillPath(ctx);
    } else if (ic == PhToolIconRotateBldg) {
        CGContextSetLineWidth(ctx, 1.8); CGContextMoveToPoint(ctx, x, y - 0.5); CGContextAddLineToPoint(ctx, x + 6.5, y + 3.3); CGContextAddLineToPoint(ctx, x, y + 7.1); CGContextAddLineToPoint(ctx, x - 6.5, y + 3.3); CGContextClosePath(ctx); CGContextStrokePath(ctx);
        CGContextFillRect(ctx, CGRectMake(x - 1.2, y + 2.1, 2.4, 2.4)); CGContextSetLineWidth(ctx, 2.2); CGContextSetLineCap(ctx, kCGLineCapRound);
        UIBezierPath *a = [UIBezierPath bezierPathWithArcCenter:CGPointMake(x, y - 1) radius:8 startAngle:(CGFloat)(M_PI * 1.12) endAngle:(CGFloat)(-M_PI * 0.14) clockwise:YES];
        CGContextAddPath(ctx, a.CGPath); CGContextStrokePath(ctx); CGContextMoveToPoint(ctx, x + 9.2, y - 2.6); CGContextAddLineToPoint(ctx, x + 4, y - 4); CGContextAddLineToPoint(ctx, x + 8.3, y - 7.8); CGContextClosePath(ctx); CGContextFillPath(ctx);
    } else if (ic == PhToolIconRotMapLeft || ic == PhToolIconRotMapRight) {
        BOOL L = (ic == PhToolIconRotMapLeft); CGFloat r = 7.2; CGContextSetLineWidth(ctx, 2.4); CGContextSetLineCap(ctx, kCGLineCapRound);
        UIBezierPath *a = [UIBezierPath bezierPathWithArcCenter:CGPointMake(x, y + 0.4) radius:r startAngle:(CGFloat)(M_PI * (L ? 0.35 : 0.65)) endAngle:(CGFloat)(L ? M_PI : 0.0) clockwise:!L];
        CGContextAddPath(ctx, a.CGPath); CGContextStrokePath(ctx); CGFloat ax = L ? (x - r) : (x + r), ay = y + 0.4;
        CGContextMoveToPoint(ctx, ax, ay + 4.3); CGContextAddLineToPoint(ctx, ax - 3.9, ay - 1.5); CGContextAddLineToPoint(ctx, ax + 3.9, ay - 1.5); CGContextClosePath(ctx); CGContextFillPath(ctx);
    } else if (ic == PhToolIconPause) {
        CGContextFillRect(ctx, CGRectMake(x - 5.6, y - 6.8, 3.8, 13.6)); CGContextFillRect(ctx, CGRectMake(x + 1.8, y - 6.8, 3.8, 13.6));
    } else if (ic == PhToolIconCollapse || ic == PhToolIconExpand) {
        CGFloat sgn = (ic == PhToolIconCollapse) ? 1.0 : -1.0; CGContextSetLineWidth(ctx, 2.5); CGContextSetLineCap(ctx, kCGLineCapSquare);
        CGContextMoveToPoint(ctx, x + 3.2 * sgn, y - 6.5); CGContextAddLineToPoint(ctx, x - 3.8 * sgn, y); CGContextAddLineToPoint(ctx, x + 3.2 * sgn, y + 6.5); CGContextStrokePath(ctx);
    } else if (ic == PhToolIconKeyboard) {
        CGContextSetLineWidth(ctx, 1.8); CGContextStrokeRect(ctx, CGRectMake(x - 9, y - 5.5, 18, 11));
        for (int i = -6; i <= 6; i += 4) CGContextFillRect(ctx, CGRectMake(x + i - 1, y - 2.6, 2.2, 2.2));
        CGContextFillRect(ctx, CGRectMake(x - 5, y + 1.4, 10, 2));
    }
}

static UIImage *ph_make_panel_img(CGSize sz) { UIGraphicsBeginImageContextWithOptions(sz, NO, 0); ph_draw_sandstone(UIGraphicsGetCurrentContext(), sz, NO, NO, 2026u); UIImage *i = UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext(); return i; }
static UIImage *ph_make_btn_img(PhToolIcon ic, CGSize sz, BOOL pr) {
    UIGraphicsBeginImageContextWithOptions(sz, NO, 0); CGContextRef ctx = UIGraphicsGetCurrentContext();
    ph_draw_sandstone(ctx, sz, YES, pr, 7171u + (unsigned int)ic * 97u); CGFloat sh = pr ? 0.75 : 0;
    CGContextSaveGState(ctx); CGContextTranslateCTM(ctx, 0.9 + sh, 1.0 + sh); ph_draw_icon(ctx, ic, sz, [UIColor colorWithRed:0.95 green:0.87 blue:0.68 alpha:0.66]); CGContextRestoreGState(ctx);
    CGContextSaveGState(ctx); CGContextTranslateCTM(ctx, -0.45 + sh, -0.45 + sh); ph_draw_icon(ctx, ic, sz, [UIColor colorWithRed:0.11 green:0.06 blue:0.02 alpha:0.88]); CGContextRestoreGState(ctx);
    CGContextSaveGState(ctx); CGContextTranslateCTM(ctx, sh, sh); ph_draw_icon(ctx, ic, sz, [UIColor colorWithRed:0.23 green:0.14 blue:0.06 alpha:0.96]); CGContextRestoreGState(ctx);
    UIImage *i = UIGraphicsGetImageFromCurrentImageContext(); UIGraphicsEndImageContext(); return i;
}

@interface PhKeyboardField : UITextField
@end
@implementation PhKeyboardField
- (void)deleteBackward { [super deleteBackward]; port_key(1, 0x08); ph_send_char(0x08); port_key(0, 0x08); }
@end

@interface PharaohGameView : UIView <UIPencilInteractionDelegate, UITextFieldDelegate>
@property (nonatomic, strong) UIView *pencilPanel;
@property (nonatomic, strong) UIImageView *pencilBgView;
@property (nonatomic, assign) CGSize lastPanelSize;
@property (nonatomic, strong) UIStackView *pencilButtonsStack;
@property (nonatomic, strong) UIButton *cancelBtn, *toggleBtn, *kbToggleBtn;
@property (nonatomic, strong) PhKeyboardField *kbField;
@property (nonatomic, assign) BOOL pencilCollapsed, pencilPrompted;
@end

@implementation PharaohGameView {
    UITouch *_f1, *_f2; CGPoint _f1Start, _f1AtF2Down, _f2Start, _f1Prev, _f2Prev, _holdAnchor;
    double _f2RotStepX, _lastTwistAngle, _holdStartTime; int _twoFingerMode;
    BOOL _touchStartedInMap, _touchStartedInBuild, _touchStartedDragTool, _isPanning, _buildCancelled, _multiTouchUsed;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.multipleTouchEnabled = YES; self.backgroundColor = [UIColor blackColor];
        if (@available(iOS 12.1, *)) { UIPencilInteraction *pi = [UIPencilInteraction new]; pi.delegate = self; [self addInteraction:pi]; }
        [self setupKeyboardControls];
    }
    return self;
}
- (void)setupKeyboardControls {
    self.kbField = [[PhKeyboardField alloc] initWithFrame:CGRectMake(-120, -120, 10, 10)];
    self.kbField.alpha = 0.02; self.kbField.userInteractionEnabled = YES; self.kbField.autocorrectionType = UITextAutocorrectionTypeNo;
    self.kbField.autocapitalizationType = UITextAutocapitalizationTypeNone; self.kbField.spellCheckingType = UITextSpellCheckingTypeNo;
    self.kbField.smartQuotesType = UITextSmartQuotesTypeNo; self.kbField.returnKeyType = UIReturnKeyDone; self.kbField.delegate = self; [self addSubview:self.kbField];
    UIButton *kb = [UIButton buttonWithType:UIButtonTypeCustom]; kb.translatesAutoresizingMaskIntoConstraints = NO; CGSize sz = CGSizeMake(40, 36);
    [kb setImage:ph_make_btn_img(PhToolIconKeyboard, sz, NO) forState:UIControlStateNormal]; [kb setImage:ph_make_btn_img(PhToolIconKeyboard, sz, YES) forState:UIControlStateHighlighted];
    kb.adjustsImageWhenHighlighted = NO; kb.hidden = YES; [kb addTarget:self action:@selector(onToggleKeyboard) forControlEvents:UIControlEventTouchUpInside]; [self addSubview:kb]; self.kbToggleBtn = kb;
    [NSLayoutConstraint activateConstraints:@[[kb.bottomAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.bottomAnchor constant:-12], [kb.leadingAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.leadingAnchor constant:12], [kb.widthAnchor constraintEqualToConstant:40], [kb.heightAnchor constraintEqualToConstant:36]]];
}
- (void)onToggleKeyboard { if (self.kbField.isFirstResponder) [self.kbField resignFirstResponder]; else [self.kbField becomeFirstResponder]; }
- (void)syncOverlayVisibility {
    BOOL inCity = (G8(0xE38DDA) == 1); self.kbToggleBtn.hidden = inCity || !port_running();
    if (inCity && self.kbField.isFirstResponder) [self.kbField resignFirstResponder];
    if (self.pencilPanel) self.pencilPanel.hidden = !g_pencil_mode || !inCity;
}
- (BOOL)textField:(UITextField *)tf shouldChangeCharactersInRange:(NSRange)r replacementString:(NSString *)str {
    (void)tf; (void)r; if (!str.length) { port_key(1, 0x08); ph_send_char(0x08); port_key(0, 0x08); return NO; }
    for (NSUInteger i = 0; i < str.length; i++) {
        unichar c = [str characterAtIndex:i];
        if (c == '\n' || c == '\r') { port_key(1, 0x0D); ph_send_char(0x0D); port_key(0, 0x0D); [self.kbField resignFirstResponder]; }
        else if (c >= 32 && c < 127) ph_send_char((uint32_t)c);
    }
    return NO;
}
- (BOOL)textFieldShouldReturn:(UITextField *)tf { port_key(1, 0x0D); ph_send_char(0x0D); port_key(0, 0x0D); [tf resignFirstResponder]; return NO; }

- (void)pencilInteractionDidTap:(UIPencilInteraction *)i API_AVAILABLE(ios(12.1)) { (void)i; if (!g_pencil_mode || G8(0xE38DDA) != 1) return; if (ph_is_build_tool_active()) { _buildCancelled = YES; ph_request_cancel_build(cw / 2, ch / 2, _touchStartedDragTool); } else ph_schedule_click(0x204, 0x205, cw / 2, ch / 2); [self flashCancelButton]; }
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 170500
- (void)pencilInteraction:(UIPencilInteraction *)i didReceiveSqueeze:(UIPencilInteractionSqueeze *)sq API_AVAILABLE(ios(17.5)) {
    (void)i; if (!g_pencil_mode || G8(0xE38DDA) != 1 || sq.phase != UIPencilInteractionPhaseEnded) return;
    if (ph_is_build_tool_active() && !ph_is_drag_build_tool()) ph_rotate_building(); else if (ph_is_build_tool_active()) { _buildCancelled = YES; ph_request_cancel_build(cw / 2, ch / 2, _touchStartedDragTool); [self flashCancelButton]; } else { ph_schedule_click(0x204, 0x205, cw / 2, ch / 2); [self flashCancelButton]; }
}
#endif
- (void)promptEnablePencilModeIfNeeded {
    if (self.pencilPrompted || g_pencil_mode || G8(0xE38DDA) != 1) return; self.pencilPrompted = YES;
    UIViewController *vc = self.window.rootViewController; if (!vc) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Apple Pencil Detected" message:@"Enable Apple Pencil Mode with carved sandstone toolbar and 1.1s hold-to-cancel?" preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Enable" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) { (void)a; g_pencil_mode = 1; [self showSandstonePencilBar]; }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Not Now" style:UIAlertActionStyleCancel handler:nil]]; [vc presentViewController:ac animated:YES completion:nil];
}
- (UIButton *)makeToolBtn:(PhToolIcon)ic action:(SEL)sel {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom]; CGSize sz = CGSizeMake(38, 38);
    [b setImage:ph_make_btn_img(ic, sz, NO) forState:UIControlStateNormal]; [b setImage:ph_make_btn_img(ic, sz, YES) forState:UIControlStateHighlighted];
    b.adjustsImageWhenHighlighted = NO; b.layer.cornerRadius = 1; b.clipsToBounds = YES;
    [b.widthAnchor constraintEqualToConstant:38].active = YES; [b.heightAnchor constraintEqualToConstant:38].active = YES;
    [b addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside]; return b;
}
- (void)showSandstonePencilBar {
    if (self.pencilPanel) { self.pencilPanel.hidden = NO; return; }
    self.lastPanelSize = CGSizeZero; UIView *p = [UIView new]; p.translatesAutoresizingMaskIntoConstraints = NO;
    p.layer.shadowColor = UIColor.blackColor.CGColor; p.layer.shadowOffset = CGSizeMake(2, 3); p.layer.shadowOpacity = 0.6; p.layer.shadowRadius = 4; [self addSubview:p]; self.pencilPanel = p;
    UIImageView *bg = [UIImageView new]; bg.translatesAutoresizingMaskIntoConstraints = NO; bg.contentMode = UIViewContentModeScaleToFill; [p addSubview:bg]; self.pencilBgView = bg;
    self.cancelBtn = [self makeToolBtn:PhToolIconCancel action:@selector(onBarCancel)];
    self.pencilButtonsStack = [[UIStackView alloc] initWithArrangedSubviews:@[self.cancelBtn, [self makeToolBtn:PhToolIconUndo action:@selector(onBarUndo)], [self makeToolBtn:PhToolIconRotateBldg action:@selector(onBarRotBldg)], [self makeToolBtn:PhToolIconRotMapLeft action:@selector(onBarRotLeft)], [self makeToolBtn:PhToolIconRotMapRight action:@selector(onBarRotRight)], [self makeToolBtn:PhToolIconPause action:@selector(onBarPause)]]];
    self.pencilButtonsStack.axis = UILayoutConstraintAxisVertical; self.pencilButtonsStack.spacing = 4;
    self.toggleBtn = [self makeToolBtn:PhToolIconCollapse action:@selector(onBarToggle)];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(onBarLongPress:)]; lp.minimumPressDuration = 0.6; [self.toggleBtn addGestureRecognizer:lp];
    UIStackView *o = [[UIStackView alloc] initWithArrangedSubviews:@[self.pencilButtonsStack, self.toggleBtn]]; o.translatesAutoresizingMaskIntoConstraints = NO; o.axis = UILayoutConstraintAxisVertical; o.spacing = 4; [p addSubview:o];
    [NSLayoutConstraint activateConstraints:@[[p.leadingAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.leadingAnchor constant:6], [p.centerYAnchor constraintEqualToAnchor:self.centerYAnchor], [bg.topAnchor constraintEqualToAnchor:p.topAnchor], [bg.bottomAnchor constraintEqualToAnchor:p.bottomAnchor], [bg.leadingAnchor constraintEqualToAnchor:p.leadingAnchor], [bg.trailingAnchor constraintEqualToAnchor:p.trailingAnchor], [o.topAnchor constraintEqualToAnchor:p.topAnchor constant:7], [o.bottomAnchor constraintEqualToAnchor:p.bottomAnchor constant:-7], [o.leadingAnchor constraintEqualToAnchor:p.leadingAnchor constant:7], [o.trailingAnchor constraintEqualToAnchor:p.trailingAnchor constant:-7]]];
    [self setNeedsLayout]; [self layoutIfNeeded];
}
- (void)layoutSubviews { [super layoutSubviews]; if (self.pencilPanel && self.pencilBgView) { CGSize sz = self.pencilPanel.bounds.size; if (sz.width > 4 && sz.height > 4 && !CGSizeEqualToSize(sz, self.lastPanelSize)) { self.lastPanelSize = sz; self.pencilBgView.image = ph_make_panel_img(sz); } } }
- (void)flashCancelButton {
    if (!self.cancelBtn) return; self.cancelBtn.layer.borderWidth = 1.8; self.cancelBtn.layer.borderColor = [UIColor colorWithRed:0.65 green:0.16 blue:0.10 alpha:0.95].CGColor;
    [UIView animateWithDuration:0.11 animations:^{ self.cancelBtn.transform = CGAffineTransformMakeScale(1.12, 1.12); } completion:^(BOOL f) { (void)f; [UIView animateWithDuration:0.15 animations:^{ self.cancelBtn.transform = CGAffineTransformIdentity; } completion:^(BOOL d) { (void)d; self.cancelBtn.layer.borderWidth = 0; self.cancelBtn.layer.borderColor = nil; }]; }];
}
- (void)onBarCancel { if (ph_is_build_tool_active()) { _buildCancelled = YES; ph_request_cancel_build(cw / 2, ch / 2, _touchStartedDragTool); } else ph_schedule_click(0x204, 0x205, cw / 2, ch / 2); AudioServicesPlaySystemSound(1104); }
- (void)onBarUndo { g_want_undo = 1; }
- (void)onBarRotBldg { ph_rotate_building(); }
- (void)onBarRotLeft { if (G8(0xE38DDA) == 1) { port_key(1, 0x21); port_key(0, 0x21); AudioServicesPlaySystemSound(1104); } }
- (void)onBarRotRight { if (G8(0xE38DDA) == 1) { port_key(1, 0x22); port_key(0, 0x22); AudioServicesPlaySystemSound(1104); } }
- (void)onBarPause { ph_toggle_pause(); }
- (void)onBarToggle { self.pencilCollapsed = !self.pencilCollapsed; self.pencilButtonsStack.hidden = self.pencilCollapsed; CGSize sz = CGSizeMake(38, 38); PhToolIcon ic = self.pencilCollapsed ? PhToolIconExpand : PhToolIconCollapse; [self.toggleBtn setImage:ph_make_btn_img(ic, sz, NO) forState:UIControlStateNormal]; [self.toggleBtn setImage:ph_make_btn_img(ic, sz, YES) forState:UIControlStateHighlighted]; [self setNeedsLayout]; [self layoutIfNeeded]; }
- (void)onBarLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return; UIViewController *vc = self.window.rootViewController; if (!vc) return;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"Apple Pencil Mode" message:@"Disable carved sandstone toolbar and 1.1s hold-to-cancel? Touching with Apple Pencil again will re-prompt." preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Disable" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) { (void)a; g_pencil_mode = 0; self.pencilPanel.hidden = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ self.pencilPrompted = NO; }); }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Keep Enabled" style:UIAlertActionStyleCancel handler:nil]]; [vc presentViewController:ac animated:YES completion:nil];
}
- (CGPoint)gameCoordsForPoint:(CGPoint)p { CGRect r = place(); if (r.size.width <= 0 || r.size.height <= 0) return CGPointZero; return CGPointMake(cx + (int)fmin(fmax(floor((p.x - r.origin.x) * cw / r.size.width), 0), cw - 1), cy + (int)fmin(fmax(floor((p.y - r.origin.y) * ch / r.size.height), 0), ch - 1)); }
- (void)checkPencilHoldCancel {
    if (!g_pencil_mode || !_f1 || _f2 || _buildCancelled || !_touchStartedInBuild || !_touchStartedInMap || _holdStartTime <= 0) return;
    if (port_seconds() - _holdStartTime >= 1.10) {
        _holdStartTime = 0; _buildCancelled = YES; CGPoint gp = [self gameCoordsForPoint:[_f1 locationInView:self]];
        ph_request_cancel_build((int)gp.x, (int)gp.y, _touchStartedDragTool); AudioServicesPlaySystemSound(1104); [self flashCancelButton];
    }
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) if (t.type == UITouchTypePencil) [self promptEnablePencilModeIfNeeded];
    if (!(_f1 && _f1.type == UITouchTypePencil) && [event allTouches].count >= 3) {
        if (_f1 && _touchStartedInBuild && !_buildCancelled) { CGPoint gp = [self gameCoordsForPoint:[_f1 locationInView:self]]; ph_request_cancel_build((int)gp.x, (int)gp.y, _touchStartedDragTool); }
        _buildCancelled = YES; _multiTouchUsed = YES; _holdStartTime = 0; ph_toggle_pause(); return;
    }
    for (UITouch *t in touches) {
        if (!_f1) {
            _f1 = t; _f1Start = _f1AtF2Down = _f1Prev = [t locationInView:self]; _isPanning = NO; _buildCancelled = NO; _multiTouchUsed = NO; _twoFingerMode = 0;
            CGPoint gp = [self gameCoordsForPoint:_f1Start];
            _touchStartedInMap = ph_point_in_city_map((int)gp.x, (int)gp.y);
            _touchStartedInBuild = _touchStartedInMap && ph_is_build_tool_active();
            _touchStartedDragTool = _touchStartedInBuild && ph_is_drag_build_tool();
            if (_touchStartedInBuild) port_log("Build touch: tool=0x%X drag=%d at (%d,%d)", (unsigned)G32(0x6059E8), _touchStartedDragTool ? 1 : 0, (int)gp.x, (int)gp.y);
            if (_touchStartedDragTool) ph_start_drag_delayed((int)gp.x, (int)gp.y);
            else hle_input_mouse(0x200, (int)gp.x, (int)gp.y);
            _holdStartTime = (g_pencil_mode && _touchStartedInBuild) ? port_seconds() : 0.0; _holdAnchor = _f1Start;
        } else if (!_f2) {
            _f2 = t; _f1AtF2Down = [_f1 locationInView:self]; _f2Start = _f2Prev = [t locationInView:self];
            _f2RotStepX = _f2Start.x; _twoFingerMode = 0; _multiTouchUsed = YES; _holdStartTime = 0;
            _lastTwistAngle = atan2(_f2Start.y - _f1AtF2Down.y, _f2Start.x - _f1AtF2Down.x) * 180.0 / M_PI; twist(1, 0.0);
        }
    }
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    if (_f1 && _f2) {
        CGPoint p1 = [_f1 locationInView:self], p2 = [_f2 locationInView:self];
        if (_twoFingerMode == 0) {
            double f1m = fabs(p1.x - _f1AtF2Down.x) + fabs(p1.y - _f1AtF2Down.y);
            double f2dx = fabs(p2.x - _f2Start.x), f2dy = fabs(p2.y - _f2Start.y);
            double f2m = hypot(f2dx, f2dy);
            double midm = fabs(((p1.x + p2.x) - (_f1AtF2Down.x + _f2Start.x)) * 0.5) + fabs(((p1.y + p2.y) - (_f1AtF2Down.y + _f2Start.y)) * 0.5);
            double ang = atan2(p2.y - p1.y, p2.x - p1.x) * 180.0 / M_PI, dAng = ang - _lastTwistAngle; if (dAng > 180) dAng -= 360; if (dAng < -180) dAng += 360;
            if (_touchStartedInBuild && !_touchStartedDragTool && f1m < 24 && f2dx >= 22 && f2dx * 2 >= f2dy * 3) { _twoFingerMode = 3; ph_rotate_building(); _f2RotStepX = p2.x; }
            else if (G8(0xE38DDA) == 1 && hypot(p2.x - p1.x, p2.y - p1.y) > 80 && fabs(dAng) > 16 && midm < 28) { _twoFingerMode = 2; if (_touchStartedInBuild && !_buildCancelled) { CGPoint gp = [self gameCoordsForPoint:p1]; ph_request_cancel_build((int)gp.x, (int)gp.y, _touchStartedDragTool); } _buildCancelled = YES; }
            else if (midm > (_touchStartedInBuild ? 22.0 : 14.0) && (!_touchStartedInBuild || f2m > 18.0)) { _twoFingerMode = 1; _isPanning = YES; if (_touchStartedInBuild && !_buildCancelled) { CGPoint gp = [self gameCoordsForPoint:p1]; ph_request_cancel_build((int)gp.x, (int)gp.y, _touchStartedDragTool); } _buildCancelled = YES; }
        }
        if (_twoFingerMode == 3) { if (fabs(p2.x - _f2RotStepX) >= 52) { ph_rotate_building(); _f2RotStepX = p2.x; } }
        else if (_twoFingerMode == 2) { double ang = atan2(p2.y - p1.y, p2.x - p1.x) * 180.0 / M_PI, d = ang - _lastTwistAngle; if (d > 180) d -= 360; if (d < -180) d += 360; twist(0, d); _lastTwistAngle = ang; }
        else if (_twoFingerMode == 1) { slide_x += ((p1.x - _f1Prev.x) + (p2.x - _f2Prev.x)) * 0.5; slide_y += ((p1.y - _f1Prev.y) + (p2.y - _f2Prev.y)) * 0.5; }
        _f1Prev = p1; _f2Prev = p2; return;
    }
    if (!_f1 || ![touches containsObject:_f1] || _buildCancelled) return;
    CGPoint cur = [_f1 locationInView:self];
    if (_touchStartedInBuild) {
        CGPoint gp = [self gameCoordsForPoint:cur];
        if (g_pending_drag_down) { g_live_drag_x = (int)gp.x; g_live_drag_y = (int)gp.y; }
        else hle_input_mouse(0x200, (int)gp.x, (int)gp.y);
        if (g_pencil_mode && hypot(cur.x - _holdAnchor.x, cur.y - _holdAnchor.y) > 14) { _holdAnchor = cur; _holdStartTime = port_seconds(); }
        _f1Prev = cur; return;
    }
    if (hypot(cur.x - _f1Start.x, cur.y - _f1Start.y) > 14 || _isPanning) { _isPanning = YES; slide_x += (cur.x - _f1Prev.x); slide_y += (cur.y - _f1Prev.y); }
    else { CGPoint gp = [self gameCoordsForPoint:cur]; hle_input_mouse(0x200, (int)gp.x, (int)gp.y); }
    _f1Prev = cur;
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    (void)event;
    if (_f2 && [touches containsObject:_f2]) {
        CGPoint p2 = [_f2 locationInView:self];
        if (_twoFingerMode == 0 && !_buildCancelled && (_touchStartedInBuild || hypot(p2.x - _f2Start.x, p2.y - _f2Start.y) < 48)) {
            _buildCancelled = YES;
            CGPoint gp = [self gameCoordsForPoint:_f1 ? [_f1 locationInView:self] : p2];
            if (_touchStartedInBuild || ph_is_build_tool_active()) {
                ph_request_cancel_build((int)gp.x, (int)gp.y, _touchStartedDragTool);
            } else {
                ph_schedule_click(0x204, 0x205, (int)gp.x, (int)gp.y);
            }
            AudioServicesPlaySystemSound(1104);
            if (g_pencil_mode) [self flashCancelButton];
        }
        BOOL wasRot = (_twoFingerMode == 3); _f2 = nil; _twoFingerMode = 0; if (wasRot) _multiTouchUsed = NO;
    }
    if (_f1 && [touches containsObject:_f1]) {
        CGPoint gp = [self gameCoordsForPoint:[_f1 locationInView:self]]; _holdStartTime = 0;
        if (!_buildCancelled && _f2 && _twoFingerMode == 0 && _touchStartedInBuild) {
            _buildCancelled = YES;
            ph_request_cancel_build((int)gp.x, (int)gp.y, _touchStartedDragTool);
            AudioServicesPlaySystemSound(1104);
            if (g_pencil_mode) [self flashCancelButton];
        }
        if (!_buildCancelled) {
            if (_touchStartedInBuild) {
                if (!ph_point_in_city_map((int)gp.x, (int)gp.y)) {
                    ph_request_cancel_build(cw / 2, ch / 2, _touchStartedDragTool);
                } else if (_touchStartedDragTool) {
                    if (g_pending_drag_down) {
                        g_pending_drag_down = 0;
                        ph_schedule_click(0x201, 0x202, (int)gp.x, (int)gp.y);
                    } else if (g_drag_down_sent) {
                        g_drag_down_sent = 0;
                        hle_input_mouse(0x200, (int)gp.x, (int)gp.y);
                        hle_input_mouse(0x202, (int)gp.x, (int)gp.y);
                        hle_input_mouse(0x200, cw - 80, ch - 80);
                    }
                } else {
                    ph_schedule_click(0x201, 0x202, (int)gp.x, (int)gp.y);
                }
            } else if (!_isPanning && !_multiTouchUsed) {
                ph_schedule_click(0x201, 0x202, (int)gp.x, (int)gp.y);
            }
        }
        _f1 = nil; _isPanning = NO; _buildCancelled = NO; _multiTouchUsed = NO; _touchStartedInMap = NO; _touchStartedInBuild = NO; _touchStartedDragTool = NO;
    }
}
- (void)touchesCancelled:(NSSet<UITouch *> *)t withEvent:(UIEvent *)e {
    (void)e;
    BOOL c1 = (_f1 && [t containsObject:_f1]);
    BOOL c2 = (_f2 && [t containsObject:_f2]);
    if (c2) {
        _f2 = nil;
        _twoFingerMode = 0;
        if (!c1) {
            if (!_isPanning) _multiTouchUsed = NO;
            return;
        }
    }
    if (c1) {
        if (_touchStartedInBuild && !_buildCancelled) {
            CGPoint gp = [self gameCoordsForPoint:[_f1 locationInView:self]];
            ph_request_cancel_build((int)gp.x, (int)gp.y, _touchStartedDragTool);
        }
        _f1 = nil; _f2 = nil; _twoFingerMode = 0; _isPanning = NO; _buildCancelled = NO; _holdStartTime = 0;
        _multiTouchUsed = NO; _touchStartedInMap = NO; _touchStartedInBuild = NO; _touchStartedDragTool = NO;
    }
}
@end

@interface PharaohGameVC : UIViewController
@end
@implementation PharaohGameVC
- (BOOL)prefersStatusBarHidden { return YES; }
- (BOOL)prefersHomeIndicatorAutoHidden { return YES; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; lay_out(); }
@end

static void open_game_window(int w, int h) {
    pw = w; ph = h;
    if (!gWin) for (UIScene *sc in [UIApplication sharedApplication].connectedScenes) if ([sc isKindOfClass:[UIWindowScene class]]) { gWin = ((UIWindowScene *)sc).windows.firstObject; if (gWin) break; }
    if (!gWin) gWin = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    if (!gView) {
        PharaohGameVC *vc = [PharaohGameVC new]; gView = [[PharaohGameView alloc] initWithFrame:gWin.bounds]; gView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        gBack = [CALayer new]; gBack.contentsGravity = kCAGravityResizeAspectFill; [gView.layer insertSublayer:gBack atIndex:0];
        gPic = [CALayer new]; gPic.opaque = YES; [gView.layer insertSublayer:gPic atIndex:1];
        vc.view = gView; gWin.rootViewController = vc; [gWin makeKeyAndVisible];
    }
    lay_out();
}
static void present(void) {
    const uint8_t *px; const uint32_t *pal; int w, h, pitch, bpp; unsigned seq;
    if (!pthread_main_np() || !hle_dd_frame(&px, &w, &h, &pitch, &bpp, &pal, &seq) || seq == shown) return;
    double now = port_seconds(), minStep = g_fps_120 ? (1.0 / 121.0) : (1.0 / 61.0); if (now - shown_at < minStep) return;
    @autoreleasepool {
        [CATransaction begin]; [CATransaction setDisableActions:YES]; static uint8_t *buf; static size_t cap;
        if (!gWin || !gView || w != pw || h != ph) open_game_window(w, h);
        size_t rb = (size_t)w * 4, need = rb * (size_t)h; if (need > cap) { free(buf); buf = malloc(need); cap = need; }
        convert(px, pitch, bpp, pal, buf, rb, w, h); choose_part(px, pitch, bpp, w, h);
        CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB(); CGDataProviderRef prov = CGDataProviderCreateWithData(NULL, buf, need, NULL);
        CGImageRef img = CGImageCreate((size_t)w, (size_t)h, 8, 32, rb, cs, (CGBitmapInfo)(kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst), prov, NULL, false, kCGRenderingIntentDefault);
        gPic.contents = (__bridge id)img; CGImageRelease(img); CGDataProviderRelease(prov); CGColorSpaceRelease(cs); lay_out(); [CATransaction commit];
    }
    shown = seq; shown_at = now; frames++; if (!first_at) first_at = now;
}
int port_screen_png(const char *path) { (void)path; return 0; }
void port_screen_start(void) {
    own_size(); port_w = own_w; port_h = own_h; port_large = 3;
    port_log("iPadOS UI Scale=%d%% -> %d x %d (FPS=%d)", g_ui_scale, port_w, port_h, g_fps_120 ? 120 : 60);
    [[NSNotificationCenter defaultCenter] addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification *n) { (void)n; g_want_bg_quicksave = 1; }];
}
static int step_time(void) { int s = (100 - G32(0xE38E6C)) / 10; return G32(0x5E1DB4 + 4 * (uint32_t)(s < 0 ? 0 : s > 10 ? 10 : s)) + 2; }
static void keep_pace(void) { static int32_t was; int32_t is = G32(0xE94DB8), due = was + step_time(); if (is != was && was && port_seconds() < sliding && is > due && is - due < 40) G32(0xE94DB8) = is = due; was = is; }
static void rest_step(double left) {
    static int32_t turn; static double began; int32_t n = G32(0xE390EC), scrolling = G32(0xE38DCC);
    if (n != turn) {
        turn = n; seen = port_seen; port_seen = 0; if (seen & 1) { list_page = G8(0xE38DDA); list_turn = n; }
        double t = 0.016 - (port_seconds() - began); if (t > 0 && (scrolling || G32(0xE38E6C) > 90 || G8(0xE38DDA) != 1)) { hle_block_begin(); usleep((useconds_t)(t * 1e6)); hle_block_end(); } began = port_seconds();
    }
    int32_t now = (int32_t)hle_ticks_ms(), wait = 0;
    if (G8(0xE38DDA) && !G8(0xE38DC8)) {
        wait = 50 - G32(0xE92E08) - (now - G32(0xE36C88)); int m = (100 - G32(0xE38E70)) / 10;
        int city = step_time() - (now - G32(0xE94DB8)), scroll = scrolling ? 12 * m + 2 - (now - G32(0xE94DB4)) : 1000;
        if ((city <= 0 && city > -100) || (scroll <= 0 && scroll > -100)) return;
        if (city > 0 && city < wait) wait = city; if (scroll > 0 && scroll < wait) wait = scroll; if (wait > 50) wait = 0;
    }
    if (wait <= 0) { if (port_seconds() - left >= 0.0003) return; wait = 1; }
    hle_block_begin(); @autoreleasepool { [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:wait / 1000.0]]; } hle_block_end();
}
void port_screen_pump(void) {
    if (!pthread_main_np()) return;
    if (port_new_player && G32(0xE38E6C)) { port_new_player = 0; G32(0xE38E6C) = 90; G32(0xE38E70) = 70; }
    if (!port_scratch) { void *p = hle_alloc((2560 + 128) * (1600 + 192) * 2); if (p) port_scratch = hle_va(p); }
    if (g_want_cancel_build) { g_want_cancel_build = 0; ph_run_cancel_build(); }
    if (g_want_undo) { g_want_undo = 0; ph_run_undo(); }
    if (g_want_bg_quicksave) { g_want_bg_quicksave = 0; ph_run_bg_quicksave(); }
    ph_flush_pending_click(); present();
    static double last, left; keep_pace(); rest_step(left); double now = port_seconds(); left = now; if (now - last < 0.002) return; last = now;
    @autoreleasepool {
        while (CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0, true) == kCFRunLoopRunHandledSource) {}
        if (g_want_cancel_build) { g_want_cancel_build = 0; ph_run_cancel_build(); }
        slide();
        if (gView) { PharaohGameView *pv = (PharaohGameView *)gView; [pv checkPencilHoldCancel]; [pv syncOverlayVisibility]; static CGSize was; CGSize s = gView.bounds.size; if (!CGSizeEqualToSize(s, was)) { was = s; lay_out(); } }
    }
    left = port_seconds();
    if (closing) { uint32_t h = hle_first_hwnd(); if (h && !port_film) hle_post_message(h, 0x10, 0, 0); else hle_exit(0); }
}
__attribute__((constructor)) static void hook(void) { hle_dd_primary_hook = present; }
static void u_MessageBoxA(void) { port_log("MessageBox: %s: %s", ASTR(2) ?: "Pharaoh", ASTR(1) ?: ""); RET((A32(3) & 15) >= 3 ? 6 : 1, 4); }
const win32hle_shim port_user[] = { { "MessageBoxA", u_MessageBoxA }, { 0, 0 } };
