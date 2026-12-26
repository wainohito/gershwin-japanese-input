/* panesnap PANE OUTPREFIX: the pane's tabs drawn to OUTPREFIX-N.png,
   offscreen (a spare X server), as System Preferences would show it. */
#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>

int main(int argc, char **argv)
{
  @autoreleasepool {
    [NSApplication sharedApplication];
    NSBundle *b = [NSBundle bundleWithPath: [NSString stringWithUTF8String: argv[1]]];
    NSPreferencePane *pane = [[[b principalClass] alloc] initWithBundle: b];
    NSView *v = [pane loadMainView];
    NSWindow *w = [[NSWindow alloc] initWithContentRect: [v frame]
					       styleMask: NSTitledWindowMask
						 backing: NSBackingStoreBuffered defer: NO];
    [w setContentView: v];
    [w orderFront: nil];
    [pane willSelect];
    [pane didSelect];
    NSTabView *tabs = nil;
    for (NSView *s in [v subviews])
      if ([s isKindOfClass: [NSTabView class]])
	tabs = (NSTabView *)s;
    for (int i = 0; i < [tabs numberOfTabViewItems]; i++)
      {
	[tabs selectTabViewItemAtIndex: i];
	[v display];
	[[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.3]];
	NSBitmapImageRep *rep = [v bitmapImageRepForCachingDisplayInRect: [v bounds]];
	[v cacheDisplayInRect: [v bounds] toBitmapImageRep: rep];
	[[rep representationUsingType: NSPNGFileType properties: nil]
	  writeToFile: [NSString stringWithFormat: @"%s-%d.png", argv[2], i] atomically: YES];
      }
    /* The windows of its own, to OUTPREFIX-NAME.png. */
    NSString *shows[] = { @"showDictionary:", @"showApps:", @"showKeys:" };
    NSString *names[] = { @"_dictPanel", @"_appsPanel", @"_keysPanel" };
    for (int i = 0; i < 3; i++)
      {
	[pane performSelector: NSSelectorFromString(shows[i]) withObject: nil];
	NSView *c = [[pane valueForKey: names[i]] contentView];
	[c display];
	NSBitmapImageRep *rep = [c bitmapImageRepForCachingDisplayInRect: [c bounds]];
	[c cacheDisplayInRect: [c bounds] toBitmapImageRep: rep];
	[[rep representationUsingType: NSPNGFileType properties: nil]
	  writeToFile: [NSString stringWithFormat: @"%s%@.png", argv[2], names[i]] atomically: YES];
      }
    [pane willUnselect];
    printf("label: %s\n", [[[b localizedInfoDictionary] objectForKey: @"NSPrefPaneIconLabel"] UTF8String]);
  }
  return 0;
}
