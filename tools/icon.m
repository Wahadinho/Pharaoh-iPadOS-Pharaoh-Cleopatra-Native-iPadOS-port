// The icons: icon <folder.iconset> [picture]. Pharaoh.app's is a square of the title picture in the player's own game (Data/C3Title.555: 640x480,
// 16 bits a pixel); build.sh compiles and runs this. Without a picture it draws pyramids of our own, for the installer, which must not hold
// anything of the game. iconutil makes the .icns.
#import <AppKit/AppKit.h>
static NSColor *rgb(double r, double g, double b) { return [NSColor colorWithCalibratedRed:r green:g blue:b alpha:1]; }
static void side(NSColor *c, double x0, double y0, double x1, double y1, double x2, double y2) { [c set]; NSBezierPath *p = [NSBezierPath new]; [p moveToPoint:NSMakePoint(x0, y0)]; [p lineToPoint:NSMakePoint(x1, y1)]; [p lineToPoint:NSMakePoint(x2, y2)]; [p closePath]; [p fill]; }
static void pyramids(void) {      // in the template's 1024 units, from the bottom left: each has a lit and a dark side
    [[[NSGradient alloc] initWithColors:@[ rgb(0.97, 0.80, 0.47), rgb(0.93, 0.56, 0.33), rgb(0.35, 0.33, 0.52) ]] drawInRect:NSMakeRect(100, 100, 824, 824) angle:90];
    [rgb(1.0, 0.93, 0.72) set]; [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(640, 640, 150, 150)] fill];
    NSColor *light = rgb(0.96, 0.84, 0.58), *dark = rgb(0.60, 0.40, 0.26);
    side(rgb(0.88, 0.70, 0.48), 560, 330, 760, 560, 790, 330); side(rgb(0.62, 0.42, 0.32), 790, 330, 760, 560, 980, 330);
    side(light, 130, 300, 440, 740, 520, 300); side(dark, 520, 300, 440, 740, 770, 300);
    [rgb(0.85, 0.64, 0.37) set]; NSRectFill(NSMakeRect(100, 100, 824, 232)); [rgb(0.16, 0.45, 0.52) set]; NSRectFill(NSMakeRect(100, 170, 824, 74)); [rgb(0.35, 0.62, 0.62) set]; NSRectFill(NSMakeRect(100, 226, 824, 10));
}
static NSBitmapImageRep *title_picture(NSString *file) {
    NSData *d = [NSData dataWithContentsOfFile:file]; if (d.length < 640 * 480 * 2) return nil; const uint16_t *p = d.bytes;
    NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:640 pixelsHigh:480 bitsPerSample:8 samplesPerPixel:3 hasAlpha:NO isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:640 * 3 bitsPerPixel:24];
    for (int i = 0; i < 640 * 480; i++) for (int k = 0; k < 3; k++) r.bitmapData[i * 3 + k] = (p[i] >> (10 - 5 * k) & 31) * 255 / 31;
    return r;
}
static NSBitmapImageRep *draw_icon(NSBitmapImageRep *art, int size) {      // in the Mac's icon shape, with a thin gold edge
    NSRect part = NSMakeRect(16, 480 - 294, 294, 294);      // the portrait in the title picture
    NSBitmapImageRep *r = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:size pixelsHigh:size bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    NSGraphicsContext *was = NSGraphicsContext.currentContext, *g = [NSGraphicsContext graphicsContextWithBitmapImageRep:r]; g.imageInterpolation = NSImageInterpolationHigh; NSGraphicsContext.currentContext = g;
    NSAffineTransform *t = [NSAffineTransform transform]; [t scaleBy:size / 1024.0]; [t concat];
    NSRect box = NSMakeRect(100, 100, 824, 824); NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:box xRadius:185 yRadius:185];      // Apple's template
    [NSGraphicsContext saveGraphicsState]; NSShadow *sh = [NSShadow new]; sh.shadowColor = [NSColor colorWithWhite:0 alpha:0.35]; sh.shadowBlurRadius = 20 * size / 1024.0; sh.shadowOffset = NSMakeSize(0, -10 * size / 1024.0); [sh set]; [NSColor.blackColor set]; [shape fill]; [NSGraphicsContext restoreGraphicsState];
    [NSGraphicsContext saveGraphicsState]; [shape addClip];
    if (art) [art drawInRect:box fromRect:part operation:NSCompositingOperationCopy fraction:1 respectFlipped:NO hints:nil]; else pyramids();
    shape.lineWidth = 36; [rgb(0.78, 0.62, 0.30) set]; [shape stroke]; shape.lineWidth = 8; [rgb(0.35, 0.24, 0.08) set]; [shape stroke];
    [NSGraphicsContext restoreGraphicsState]; NSGraphicsContext.currentContext = was; return r;
}
#ifndef ICON_ONLY      // the installer draws with the above
int main(int argc, char **argv) { @autoreleasepool {
    if (argc < 2) return 2;
    NSBitmapImageRep *art = nil; if (argc > 2 && !(art = title_picture(@(argv[2])))) return 1;
    NSString *to = @(argv[1]); [NSFileManager.defaultManager createDirectoryAtPath:to withIntermediateDirectories:YES attributes:nil error:nil];
    for (int size = 128; size <= 1024; size *= 2) {      // macOS makes the smaller ones from these
        NSData *png = [draw_icon(art, size) representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        if (size <= 512) [png writeToFile:[to stringByAppendingPathComponent:[NSString stringWithFormat:@"icon_%dx%d.png", size, size]] atomically:YES];
        if (size >= 256) [png writeToFile:[to stringByAppendingPathComponent:[NSString stringWithFormat:@"icon_%dx%d@2x.png", size / 2, size / 2]] atomically:YES];
    }
} return 0; }
#endif
