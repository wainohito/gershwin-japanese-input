/* JapaneseInput.gsmenuextra: NBInputMethod's input menu in Gershwin's
   menu bar (gershwin-components Menu, GSMenuExtra.h), as Mac OS X's
   input menu: "あ" when the application in front types Japanese, "A"
   when it types directly, dimmed when it has no Japanese input. Its menu
   switches the mode and the engine and opens the settings.

   GNUstep applications tell it their state with distributed
   notifications (NBIMEShared.h) and it asks them back the same way. GTK
   applications (gtk/im-nbime.c) send datagrams to
   /tmp/nbime-<uid>/menu.sock and take requests on their own
   gtk-<pid>.sock. */
#import <AppKit/AppKit.h>
#import "NBIMEShared.h"
#include <sys/socket.h>
#include <sys/un.h>
#include <dispatch/dispatch.h>
#include <errno.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>

/* What is used of Menu's GSMenuExtra.h and GSMenuExtraContext.h. */
@protocol NBMenuExtraContext <NSObject>
- (void) invalidatePresentation;
- (void) invalidateWidth;
@end

/* An application that went to the back stays the one the menu acts on
   this long: the click that opens the menu may take its focus first. */
#define GRACE 1.5

/* Menu loads a principal class that conforms to GSMenuExtra (the
   runtime matches protocols by name; this is its required part). */
@protocol GSMenuExtra <NSObject>
- (NSMenu *) menu;
- (NSImage *) image;
- (NSString *) title;
@end

@interface NBMenuExtra : NSObject <GSMenuExtra>
@end

@implementation NBMenuExtra
{
  id<NBMenuExtraContext> _context;
  int _pid;			/* the application last in front */
  BOOL _active;			/* ... and still in front */
  BOOL _enabled;
  BOOL _gtk;			/* it is a GTK application */
  NSString *_app;
  NSDate *_leftAt;		/* when it went to the back */
  BOOL _menuOpen;
  int _fd;
  dispatch_source_t _source;
}

- (void) setContext: (id)context
{
  _context = context;
}

- (BOOL) enabledByDefault
{
  return YES;
}

static NSString *
tmp_path(NSString *name)
{
  NSString *dir = [NSString stringWithFormat: @"/tmp/nbime-%u", (unsigned)getuid()];
  mkdir([dir fileSystemRepresentation], 0700);
  return [dir stringByAppendingPathComponent: name];
}

- (void) _listenForGTK
{
  NSString *path = tmp_path(@"menu.sock");
  struct sockaddr_un sa;
  memset(&sa, 0, sizeof sa);
  sa.sun_family = AF_UNIX;
  strlcpy(sa.sun_path, [path fileSystemRepresentation], sizeof sa.sun_path);
  _fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC | SOCK_NONBLOCK, 0);
  unlink(sa.sun_path);
  if (_fd < 0 || bind(_fd, (struct sockaddr *)&sa, sizeof sa) != 0)
    {
      NSLog(@"JapaneseInput: can't listen on %@", path);
      if (_fd >= 0)
	close(_fd);
      _fd = -1;
      return;
    }
  int fd = _fd;
  __weak NBMenuExtra *weakSelf = self;
  _source = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ, fd, 0, dispatch_get_main_queue());
  dispatch_source_set_event_handler(_source, ^{
    char buf[512];
    ssize_t n;
    while ((n = recv(fd, buf, sizeof buf - 1, 0)) > 0)
      {
	buf[n] = 0;
	NSString *line = [NSString stringWithUTF8String: buf];
	NSArray *f = [line componentsSeparatedByString: @"\t"];
	if ([f count] >= 5 && [[f objectAtIndex: 0] isEqual: @"STATE"])
	  [weakSelf _pid: [[f objectAtIndex: 1] intValue]
		 enabled: [[f objectAtIndex: 2] boolValue]
		  active: [[f objectAtIndex: 3] boolValue]
		     app: [f objectAtIndex: 4] gtk: YES];
      }
  });
  dispatch_resume(_source);
}

/* Every GTK application: whoever is in front, say so. */
- (void) _queryGTK
{
  NSString *dir = [tmp_path(@"x") stringByDeletingLastPathComponent];
  for (NSString *name in [[NSFileManager defaultManager] contentsOfDirectoryAtPath: dir error: NULL])
    if ([name hasPrefix: @"gtk-"] && [name hasSuffix: @".sock"])
      [self _sendTo: [dir stringByAppendingPathComponent: name] message: @"QUERY"];
}

- (BOOL) _sendTo: (NSString *)path message: (NSString *)msg
{
  int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_CLOEXEC, 0);
  if (fd < 0)
    return NO;
  struct sockaddr_un sa;
  memset(&sa, 0, sizeof sa);
  sa.sun_family = AF_UNIX;
  strlcpy(sa.sun_path, [path fileSystemRepresentation], sizeof sa.sun_path);
  const char *s = [msg UTF8String];
  ssize_t r = sendto(fd, s, strlen(s), 0, (struct sockaddr *)&sa, sizeof sa);
  close(fd);
  if (r < 0 && errno == ECONNREFUSED)
    unlink(sa.sun_path);		/* an application that has gone */
  return r >= 0;
}

- (void) menuExtraDidLoad
{
  NSDistributedNotificationCenter *dnc = [NSDistributedNotificationCenter defaultCenter];
  [dnc addObserver: self selector: @selector(_state:)
	      name: NBIMEStateNotification object: nil];
  [dnc addObserver: self selector: @selector(_settingsChanged:)
	      name: NBIMESettingsChanged object: nil];
  [self _listenForGTK];
  [dnc postNotificationName: NBIMEQueryRequest object: nil userInfo: nil
	 deliverImmediately: YES];
  [self _queryGTK];
  /* Menu starts with the session: the engine servers start with it (the
     script leaves running ones alone). */
  NBIMERunStartScript(nil);
}

- (void) menuExtraWillUnload
{
  [[NSDistributedNotificationCenter defaultCenter] removeObserver: self];
  if (_source != nil)
    dispatch_source_cancel(_source);
  if (_fd >= 0)
    close(_fd);
  _context = nil;
}

- (void) _changed
{
  [_context invalidatePresentation];
}

- (void) _pid: (int)pid enabled: (BOOL)enabled active: (BOOL)active
	  app: (NSString *)app gtk: (BOOL)gtk
{
  if (active)
    {
      _pid = pid;
      _enabled = enabled;
      _active = YES;
      _gtk = gtk;
      _app = [app copy];
      _leftAt = nil;
    }
  else if (pid == _pid)
    {
      /* Whatever comes in front says so if it has Japanese input (the
	 two may arrive in either order). */
      _enabled = enabled;
      _active = NO;
      _leftAt = [NSDate date];
      [self performSelector: @selector(_changed) withObject: nil afterDelay: GRACE + 0.1];
    }
  else
    return;
  [self _changed];
}

- (void) _state: (NSNotification *)n
{
  NSDictionary *info = [n userInfo];
  [self _pid: [[info objectForKey: @"Pid"] intValue]
     enabled: [[info objectForKey: @"Enabled"] boolValue]
      active: [[info objectForKey: @"Active"] boolValue]
	 app: [info objectForKey: @"App"] gtk: NO];
}

- (void) _settingsChanged: (NSNotification *)n
{
  [self _changed];
}

/* The application the menu shows and acts on. */
- (BOOL) _haveClient
{
  if (_pid == 0)
    return NO;
  if (_active || _menuOpen)
    return YES;
  return _leftAt != nil && -[_leftAt timeIntervalSinceNow] < GRACE;
}

/* ------------------------------------------------------------------ */
/* In the bar                                                          */

- (NSString *) title
{
  return @"";
}

/* Kotoeri's: the glyph cut out of a rounded square in the bar's text
   colour; dimmed when the application in front has no Japanese input. */
- (NSImage *) image
{
  BOOL client = [self _haveClient];
  NSString *glyph = (client && _enabled) ? @"あ" : @"A";
  static NSMutableDictionary *cache;
  NSString *key = [NSString stringWithFormat: @"%@%d", glyph, client];
  if (cache == nil)
    cache = [NSMutableDictionary dictionary];
  NSImage *image = [cache objectForKey: key];
  if (image != nil)
    return image;

  NSSize size = NSMakeSize(17, 15);
  image = [[NSImage alloc] initWithSize: size];
  [image lockFocus];
  NSRect plate = NSMakeRect(0.5, 0.5, size.width - 1, size.height - 1);
  NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect: plate xRadius: 3 yRadius: 3];
  NSColor *ink = [[NSColor controlTextColor] colorWithAlphaComponent: client ? 0.85 : 0.35];
  [ink set];
  [path fill];
  NSFont *font = [NSFont boldSystemFontOfSize: [glyph isEqual: @"A"] ? 11 : 10];
  NSDictionary *a = [NSDictionary dictionaryWithObjectsAndKeys:
    font, NSFontAttributeName, [NSColor whiteColor], NSForegroundColorAttributeName, nil];
  NSSize ts = [glyph sizeWithAttributes: a];
  [glyph drawAtPoint: NSMakePoint(floor((size.width - ts.width) / 2),
				  floor((size.height - ts.height) / 2))
      withAttributes: a];
  [image unlockFocus];
  [cache setObject: image forKey: key];
  return image;
}

/* ------------------------------------------------------------------ */
/* The menu                                                            */

- (void) menuExtraWillOpenMenu
{
  _menuOpen = [self _haveClient];
  if (!_menuOpen)
    {
      [[NSDistributedNotificationCenter defaultCenter]
	postNotificationName: NBIMEQueryRequest object: nil userInfo: nil
	  deliverImmediately: YES];
      [self _queryGTK];
    }
}

- (void) menuExtraDidCloseMenu
{
  _menuOpen = NO;
  [self _changed];
}

- (NSMenuItem *) _add: (NSMenu *)menu title: (NSString *)title action: (SEL)action
{
  NSMenuItem *item = [[NSMenuItem alloc] initWithTitle: title action: action keyEquivalent: @""];
  [item setTarget: self];
  [item setEnabled: action != NULL];
  [menu addItem: item];
  return item;
}

- (NSMenu *) menu
{
  NSMenu *menu = [[NSMenu alloc] initWithTitle: NBIMEString(@"Japanese Input")];
  [menu setAutoenablesItems: NO];
  BOOL client = [self _haveClient];
  NSMenuItem *item;

  /* The mode, for the application in front (Kotoeri's terms). */
  NSString *toggle = [NBIMESetting(@"ToggleKey") isEqual: @"none"] ? nil
    : NBIMECurrentToggleKeyName();
  item = [self _add: menu title: NBIMEString(@"Hiragana") action: client ? @selector(chooseJapanese:) : NULL];
  [item setState: (client && _enabled) ? NSOnState : NSOffState];
  item = [self _add: menu title: NBIMEString(@"English") action: client ? @selector(chooseDirect:) : NULL];
  [item setState: (client && !_enabled) ? NSOnState : NSOffState];
  if (!client)
    [self _add: menu title: NBIMEString(@"(No Japanese input in this application)") action: NULL];
  else if (toggle != nil)
    [self _add: menu title: [NSString stringWithFormat: NBIMEString(@"Switch: %@, or tap Command"), toggle]
	action: NULL];

  /* The engine. */
  [menu addItem: [NSMenuItem separatorItem]];
  [self _add: menu title: NBIMEString(@"Conversion Engine") action: NULL];
  NSString *engine = NBIMESetting(@"Engine");
  BOOL azookey = [engine isEqual: @"azookey"];
  BOOL mozcUp = NBIMEEngineRequest(@"mozc", @"PING") != nil;
  NSString *zenzai = NBIMEZenzaiState();
  if (NBIMEEngineInstalled(@"mozc"))
    {
      item = [self _add: menu title: mozcUp ? NBIMEString(@"Mozc (standard)") : NBIMEString(@"Mozc (standard) - stopped")
		 action: @selector(chooseEngine:)];
      [item setRepresentedObject: @"mozc"];
      [item setState: azookey ? NSOffState : NSOnState];
    }
  if (NBIMEEngineInstalled(@"azookey"))
    {
      item = [self _add: menu title: zenzai ? NBIMEString(@"azooKey (smarter)") : NBIMEString(@"azooKey (smarter) - stopped")
		 action: @selector(chooseEngine:)];
      [item setRepresentedObject: @"azookey"];
      [item setState: azookey ? NSOnState : NSOffState];
      BOOL hasModel = zenzai != nil && ![zenzai isEqual: @"none"];
      item = [self _add: menu title: NBIMEString(@"    Zenzai (uses context)")
		 action: (hasModel && azookey) ? @selector(toggleZenzai:) : NULL];
      [item setState: [zenzai isEqual: @"on"] ? NSOnState : NSOffState];
    }

  [menu addItem: [NSMenuItem separatorItem]];
  [self _add: menu title: (azookey ? zenzai != nil : mozcUp) ? NBIMEString(@"Restart Servers") : NBIMEString(@"Start Servers")
      action: @selector(restartServers:)];
  if ([self _settingsPane] != nil)
    [self _add: menu title: NBIMEString(@"Open Japanese Input Preferences…") action: @selector(openSettings:)];
  return menu;
}

/* ------------------------------------------------------------------ */
/* Actions                                                             */

- (void) _setMode: (BOOL)on
{
  if (_gtk)
    [self _sendTo: tmp_path([NSString stringWithFormat: @"gtk-%d.sock", _pid])
	  message: on ? @"ENABLE\t1" : @"ENABLE\t0"];
  else
    [[NSDistributedNotificationCenter defaultCenter]
      postNotificationName: NBIMESetEnabledRequest object: nil
		  userInfo: [NSDictionary dictionaryWithObjectsAndKeys:
					    [NSNumber numberWithBool: on], @"Enabled",
					  [NSNumber numberWithInt: _pid], @"Pid", nil]
	deliverImmediately: YES];
  /* Shown now; the application's own report confirms it. */
  _enabled = on;
  [self _changed];
}

- (void) chooseJapanese: (id)sender { [self _setMode: YES]; }
- (void) chooseDirect: (id)sender { [self _setMode: NO]; }

- (void) chooseEngine: (id)sender
{
  NSString *engine = [sender representedObject];
  NBIMESetSetting(@"Engine", engine);
  [[NSDistributedNotificationCenter defaultCenter]
    postNotificationName: NBIMESetEngineRequest object: nil
		userInfo: [NSDictionary dictionaryWithObject: engine forKey: @"Engine"]
      deliverImmediately: YES];
  [self _changed];
}

- (void) toggleZenzai: (id)sender
{
  BOOL on = [sender state] != NSOnState;
  NBIMESetSetting(@"Zenzai", [NSNumber numberWithBool: on]);
  NBIMEEngineRequest(@"azookey", on ? @"ZENZAI\ton" : @"ZENZAI\toff");
}

- (void) restartServers: (id)sender
{
  NBIMERunStartScript(@"restart");
}

/* The preference pane, where SystemPreferences finds them. */
- (NSString *) _settingsPane
{
  NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSAllDomainsMask, YES);
  for (NSString *d in dirs)
    {
      NSString *p = [d stringByAppendingPathComponent: @"Bundles/JapaneseInput.prefPane"];
      if ([[NSFileManager defaultManager] fileExistsAtPath: p])
	return p;
    }
  return nil;
}

- (void) openSettings: (id)sender
{
  NSString *app = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"SystemPreferences"];
  NSString *exe = [[NSBundle bundleWithPath: app] executablePath];
  if (exe == nil)
    return;
  NSTask *task = [NSTask new];
  [task setLaunchPath: exe];
  [task setArguments: [NSArray arrayWithObject: @"JapaneseInput"]];
  @try { [task launch]; }
  @catch (NSException *e) { NSLog(@"JapaneseInput: %@", e); }
}

@end
