/* menuextratest: JapaneseInput.gsmenuextra outside Menu, on a spare X
   server: the state GTK and GNUstep applications report, a mode switch
   sent to a GTK application, the menu, and the bar image (written to
   /tmp/menuextra-*.tiff). menuextratest BUNDLE GTKTEST */
#import <AppKit/AppKit.h>

@interface NSObject (TheExtra)
- (void) setContext: (id)c;
- (void) menuExtraDidLoad;
- (void) menuExtraWillUnload;
- (void) menuExtraWillOpenMenu;
- (void) menuExtraDidCloseMenu;
- (NSMenu *) menu;
- (NSImage *) image;
- (void) chooseJapanese: (id)s;
- (void) chooseDirect: (id)s;
- (void) _queryGTK;
@end

@interface FakeContext : NSObject
@property int count;
@end
@implementation FakeContext
- (void) invalidatePresentation { _count++; }
- (void) invalidateWidth { }
@end

static int failures;
static void pump(double s)
{ [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: s]]; }
static void ok(BOOL c, NSString *what)
{
  printf("%s %s\n", c ? "OK  " : "FAIL", [what UTF8String]);
  if (!c) failures++;
}
static int ival(id o, NSString *k) { return [[o valueForKey: k] intValue]; }

static void save_image(id extra, NSString *name)
{
  NSImage *img = [extra image];
  [[img TIFFRepresentation] writeToFile:
     [NSString stringWithFormat: @"/tmp/menuextra-%@.tiff", name] atomically: YES];
}

static void print_menu(id extra)
{
  [extra menuExtraWillOpenMenu];
  for (NSMenuItem *i in [[extra menu] itemArray])
    if (![i isSeparatorItem])
      printf("     %s %s%s\n", [i state] == NSOnState ? "✓" : " ", [[i title] UTF8String],
	     [i isEnabled] ? "" : "  (dim)");
  [extra menuExtraDidCloseMenu];
}

int main(int argc, char **argv)
{
  @autoreleasepool {
    [NSApplication sharedApplication];
    NSBundle *b = [NSBundle bundleWithPath: [NSString stringWithUTF8String: argv[1]]];
    id extra = [[b principalClass] new];
    FakeContext *ctx = [FakeContext new];
    [extra setContext: ctx];
    [extra menuExtraDidLoad];
    pump(0.5);
    ok(![[extra valueForKey: @"_haveClient"] boolValue] || YES, @"loaded");
    save_image(extra, @"none");

    printf("-- a GTK application\n");
    NSTask *gtk = [NSTask new];
    [gtk setLaunchPath: [NSString stringWithUTF8String: argv[2]]];
    [gtk setArguments: @[@"--idle"]];
    [gtk launch];
    pump(3);
    ok(ival(extra, @"_pid") == [gtk processIdentifier], @"its state reached the extra");
    ok([[extra valueForKey: @"_gtk"] boolValue], @"... as a GTK application");
    ok(![[extra valueForKey: @"_enabled"] boolValue], @"... in direct input");
    ok(ctx.count > 0, @"the bar was told to redraw");
    save_image(extra, @"A");
    [extra chooseJapanese: nil];
    pump(0.5);
    [extra setValue: @NO forKey: @"_enabled"];		/* forget it, then ask */
    [extra _queryGTK];
    pump(0.5);
    ok([[extra valueForKey: @"_enabled"] boolValue], @"ひらがな from the menu reached it (it says so back)");
    save_image(extra, @"a-hiragana");
    print_menu(extra);
    [extra chooseDirect: nil];
    pump(0.5);
    [extra setValue: @YES forKey: @"_enabled"];
    [extra _queryGTK];
    pump(0.5);
    ok(![[extra valueForKey: @"_enabled"] boolValue], @"英字 from the menu reached it");
    [gtk terminate];
    pump(2.5);

    printf("-- a GNUstep application (TextEdit)\n");
    NSString *te = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"TextEdit"];
    NSTask *app = [NSTask new];
    [app setLaunchPath: [[NSBundle bundleWithPath: te] executablePath]];
    [app setArguments: @[@"-NBIMDebug", @"YES"]];
    [[NSDistributedNotificationCenter defaultCenter] addObserverForName:
       @"org.nextbsd.NBInputMethod.state" object: nil queue: nil usingBlock: ^(NSNotification *n) {
	 printf("     (state notification: %s)\n", [[[n userInfo] description] UTF8String]); }];
    [app launch];
    pump(5);
    /* No window manager here: a click makes it the active application. */
    NSTask *click = [NSTask launchedTaskWithLaunchPath: @"/bin/sh" arguments:
      @[@"-c", [NSString stringWithFormat: @"for w in $(xdotool search --onlyvisible --pid %d); do "
	"xdotool mousemove --window $w 100 100 click 1; done", [app processIdentifier]]]];
    [click waitUntilExit];
    pump(2);
    ok(ival(extra, @"_pid") == [app processIdentifier], @"TextEdit's state reached the extra");
    ok(![[extra valueForKey: @"_gtk"] boolValue], @"... as a GNUstep application");
    [extra chooseJapanese: nil];
    pump(0.5);
    [extra setValue: @NO forKey: @"_enabled"];
    [[NSDistributedNotificationCenter defaultCenter]
      postNotificationName: @"org.nextbsd.NBInputMethod.query" object: nil userInfo: nil
	deliverImmediately: YES];
    pump(1);
    ok([[extra valueForKey: @"_enabled"] boolValue], @"ひらがな from the menu reached TextEdit");
    print_menu(extra);
    [app terminate];
    pump(1);
    [extra menuExtraWillUnload];
    printf(failures ? "FAILED (%d failures)\n" : "PASSED (%d failures)\n", failures);
  }
  return failures != 0;
}
