/* JapaneseInput.prefPane: NBInputMethod's settings in Gershwin's System
   Preferences (the controls of the NextBSD settings app, JapaneseInput.app,
   in a pane: the same controls in tabs, in Mac OS X terms).

   Every choice is saved at once in org.nextbsd.NBInputMethod
   (NBIMEShared.h); the applications and the menu bar's input menu are
   told, and the engine and Zenzai also act on the running servers. */
#import <AppKit/AppKit.h>
#import <PreferencePanes/PreferencePanes.h>
#import "NBIMEShared.h"

#define JIMargin 24.0		/* METRICS_CONTENT_SIDE_MARGIN */
#define JITopMargin 15.0	/* METRICS_CONTENT_TOP_MARGIN */
#define JIBottomMargin 20.0
#define JIPaneWidth 560.0	/* as the Keyboard pane */
#define JIPaneHeight 440.0
#define JITabInset 20.0
#define JIButtonWidth 100.0
#define JIButtonHeight 22.0
#define JIRowGap 12.0
#define JISwitchHeight 18.0
#define JILine 22.0
#define JILabelWidth 130.0
#define JIPopupWidth 220.0
#define JIIndent 20.0

static NSString * const JIModels[] = { @"small", @"xsmall" };

@interface JIFlippedView : NSView
@end
@implementation JIFlippedView
- (BOOL) isFlipped { return YES; }
@end

static NSTextField *
JILabel(NSRect frame, NSString *text, NSFont *font)
{
  NSTextField *l = [[NSTextField alloc] initWithFrame: frame];
  [l setStringValue: text ? text : @""];
  [l setEditable: NO];
  [l setSelectable: NO];
  [l setBordered: NO];
  [l setBezeled: NO];
  [l setDrawsBackground: NO];
  if (font != nil)
    [l setFont: font];
  return l;
}

static NSFont *
JISmallFont(void)
{
  return [NSFont systemFontOfSize: [NSFont smallSystemFontSize]];
}

static NSTextField *
JIRowLabel(CGFloat y, NSString *text)
{
  NSTextField *l = JILabel(NSMakeRect(0, y + 2, JILabelWidth, 20), text, nil);
  [l setAlignment: NSRightTextAlignment];
  return l;
}

/* ------------------------------------------------------------------ */
/* On or off: an application loads the input method when the user's
   GSAppKitUserBundles (NSGlobalDomain) lists it. Gershwin keeps bundles
   of its own there; they stay. */

static NSString * const JIBundleName = @"NBInputMethod.bundle";

/* The input method: the user's own (install.sh) or everybody's. */
static NSString *
input_method_path(void)
{
  NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory,
    NSUserDomainMask | NSLocalDomainMask | NSSystemDomainMask, YES);
  for (NSString *dir in dirs)
    {
      NSString *p = [[dir stringByAppendingPathComponent: @"Bundles"]
		      stringByAppendingPathComponent: JIBundleName];
      if ([[NSFileManager defaultManager] fileExistsAtPath: p])
	return p;
    }
  return nil;
}

static NSArray *
user_bundles(void)
{
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  [d synchronize];
  id list = [[d persistentDomainForName: NSGlobalDomain] objectForKey: @"GSAppKitUserBundles"];
  if (list == nil)		/* the system's, if it has one */
    list = [d objectForKey: @"GSAppKitUserBundles"];
  return [list isKindOfClass: [NSArray class]] ? list : [NSArray array];
}

static BOOL
input_method_on(void)
{
  for (NSString *b in user_bundles())
    if ([[b lastPathComponent] isEqual: JIBundleName]
	&& [[NSFileManager defaultManager] fileExistsAtPath: b])
      return YES;
  return NO;
}

static void
set_input_method_on(BOOL on)
{
  NSMutableArray *list = [NSMutableArray array];
  for (NSString *b in user_bundles())
    if (![[b lastPathComponent] isEqual: JIBundleName])
      [list addObject: b];
  NSString *path = input_method_path();
  if (on && path != nil)
    [list addObject: path];
  NSUserDefaults *d = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *global = [NSMutableDictionary dictionaryWithDictionary:
				  [d persistentDomainForName: NSGlobalDomain]];
  [global setObject: list forKey: @"GSAppKitUserBundles"];
  [d setPersistentDomain: global forName: NSGlobalDomain];
  [d synchronize];
}

@interface JapaneseInputPane : NSPreferencePane
@end

@implementation JapaneseInputPane
{
  NSTabView *_tabs;
  NSTextField *_note;
  NSString *_shown;		/* what the pane shows, to rebuild on change */
  NSTimer *_timer;
  NSPanel *_keysPanel;
  NSPanel *_dictPanel;
  NSTableView *_dictTable;
  NSMutableArray *_dictEntries;
  NSTextField *_dictReading, *_dictWord;
  NSPopUpButton *_dictKind;
  NSPanel *_appsPanel;
  NSTableView *_appsTable;
  NSMutableArray *_apps;
  NSTextField *_appName;
}

- (NSView *) loadMainView
{
  JIFlippedView *v = [[JIFlippedView alloc]
		       initWithFrame: NSMakeRect(0, 0, JIPaneWidth, JIPaneHeight)];
  CGFloat w = JIPaneWidth - 2 * JIMargin;
  _note = JILabel(NSMakeRect(JIMargin, JITopMargin, w, 36), @"", JISmallFont());
  [v addSubview: _note];
  CGFloat top = JITopMargin + 40;
  _tabs = [[NSTabView alloc] initWithFrame:
	     NSMakeRect(JIMargin - 4, top, w + 8, JIPaneHeight - top - JIBottomMargin)];
  NSArray *titles = [NSArray arrayWithObjects: NBIMEString(@"Conversion"), NBIMEString(@"Typing"), NBIMEString(@"Dictionary"), nil];
  for (NSString *t in titles)
    {
      NSTabViewItem *item = [[NSTabViewItem alloc] initWithIdentifier: t];
      [item setLabel: t];
      [item setView: [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)]];
      [_tabs addTabViewItem: item];
    }
  [v addSubview: _tabs];
  [self setMainView: v];
  [self _reload];
  return v;
}

- (void) didSelect
{
  [super didSelect];
  NSDistributedNotificationCenter *dnc = [NSDistributedNotificationCenter defaultCenter];
  [dnc addObserver: self selector: @selector(_reload) name: NBIMESettingsChanged object: nil];
  /* The servers' state: no notification for it, so look now and then. */
  _timer = [NSTimer scheduledTimerWithTimeInterval: 2.0 target: self
					  selector: @selector(_reload) userInfo: nil repeats: YES];
  _shown = nil;
  [self _reload];
}

- (void) willUnselect
{
  [_timer invalidate];
  _timer = nil;
  [[NSDistributedNotificationCenter defaultCenter] removeObserver: self];
  [_keysPanel close];
  [_dictPanel close];
  [_appsPanel close];
  [super willUnselect];
}

/* ------------------------------------------------------------------ */
/* State                                                               */

- (NSString *) _mozcState
{
  return NBIMEEngineRequest(@"mozc", @"PING") ? NBIMEString(@"running") : NBIMEString(@"stopped");
}

- (NSString *) _azookeyState
{
  NSString *z = NBIMEZenzaiState();
  if (z == nil)
    return NBIMEString(@"stopped");
  if ([z isEqualToString: @"on"])
    return NBIMEString(@"running (Zenzai on)");
  if ([z isEqualToString: @"off"])
    return NBIMEString(@"running (Zenzai off)");
  return NBIMEString(@"running (no Zenzai)");
}

static BOOL
model_installed(NSString *model)
{
  NSString *p = [NSString stringWithFormat: @"engines/azookey/models/v3.2-%@.gguf", model];
  return [[NSFileManager defaultManager] fileExistsAtPath:
		       [NBIMEProgramDir() stringByAppendingPathComponent: p]];
}

/* Rebuilds the tabs when anything they show has changed. */
- (void) _reload
{
  NSString *state = [NSString stringWithFormat: @"%d\n%@\n%@\n%@\n%lu",
			      input_method_on(), NBIMESettings(), [self _mozcState], [self _azookeyState],
			      (unsigned long)[NBIMEUserDictEntries() count]];
  if ([state isEqualToString: _shown])
    return;
  _shown = state;
  [self _rebuild];
}

- (void) _rebuild
{
  [_note setStringValue: [NBIMESetting(@"ToggleKey") isEqual: @"none"]
    ? NBIMEString(@"Tap the left or right Command key, or use the input menu (あ or A) in the menu bar, to switch between hiragana and English.")
    : [NSString stringWithFormat: NBIMEString(@"Press %@, tap the left or right Command key, or use the input menu (あ or A) in the menu bar, to switch between hiragana and English."),
		NBIMECurrentToggleKeyName()]];
  NSRect content = [_tabs contentRect];
  CGFloat width = NSWidth(content) - 2 * JITabInset;
  SEL builders[] = { @selector(_engineSection:), @selector(_inputSection:), @selector(_dictSection:) };
  for (int i = 0; i < 3; i++)
    {
      NSView *tab = [[_tabs tabViewItemAtIndex: i] view];
      for (NSView *s in [[tab subviews] copy])
	[s removeFromSuperview];
      NSView *(*build)(id, SEL, CGFloat) = (void *)[self methodForSelector: builders[i]];
      NSView *s = build(self, builders[i], width);
      [s setFrameOrigin: NSMakePoint(JITabInset, JITabInset - 4)];
      [tab addSubview: s];
      [tab setNeedsDisplay: YES];
    }
}

/* ------------------------------------------------------------------ */
/* Sections                                                            */

- (NSButton *) _button: (NSRect)frame type: (NSButtonType)type title: (NSString *)title
		 state: (BOOL)on action: (SEL)action in: (NSView *)view
{
  NSButton *b = [[NSButton alloc] initWithFrame: frame];
  [b setButtonType: type];
  [b setTitle: title];
  [b setState: on ? NSOnState : NSOffState];
  [b setTarget: self];
  [b setAction: action];
  if (type == NSMomentaryPushInButton)
    [b setBezelStyle: NSRoundedBezelStyle];
  [view addSubview: b];
  return b;
}

- (NSPopUpButton *) _popup: (NSRect)frame items: (NSArray *)items selected: (NSInteger)i
		    action: (SEL)action in: (NSView *)view
{
  NSPopUpButton *p = [[NSPopUpButton alloc] initWithFrame: frame pullsDown: NO];
  [p addItemsWithTitles: items];
  [p selectItemAtIndex: i];
  [p setTarget: self];
  [p setAction: action];
  [view addSubview: p];
  return p;
}

static CGFloat
add_note(NSView *view, CGFloat x, CGFloat y, CGFloat width, NSString *text)
{
  NSTextField *note = JILabel(NSMakeRect(x, y, width, 16), text, JISmallFont());
  [view addSubview: note];
  return 16;
}

- (NSView *) _engineSection: (CGFloat)width
{
  NSDictionary *s = NBIMESettings();
  BOOL azookey = [[s objectForKey: @"Engine"] isEqualToString: @"azookey"];
  BOOL zenzai = [[s objectForKey: @"Zenzai"] boolValue];
  JIFlippedView *v = [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, width, 100)];
  CGFloat y = 0, x2 = JIIndent;

  [[self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSSwitchButton
	   title: NBIMEString(@"Use Japanese input") state: input_method_on()
	  action: @selector(toggleInputMethod:) in: v]
    setEnabled: input_method_path() != nil];
  y += JILine;
  y += add_note(v, x2, y, width - x2, NBIMEString(@"Applications follow when they next start.")) + JIRowGap;

  if (!NBIMEEnginesInstalled())
    {
      y += add_note(v, 0, y, width, NBIMEString(@"No conversion engine is installed. The README tells how to install one."));
      [v setFrameSize: NSMakeSize(width, y)];
      return v;
    }
  BOOL haveMozc = NBIMEEngineInstalled(@"mozc");
  BOOL haveAzooKey = NBIMEEngineInstalled(@"azookey");

  [[self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSRadioButton
	   title: NBIMEString(@"Mozc (standard)") state: !azookey action: @selector(chooseMozc:) in: v]
    setEnabled: haveMozc];
  y += JILine;
  y += add_note(v, x2, y, width - x2, haveMozc ? NBIMEString(@"Fast and light.")
		: NBIMEString(@"Not installed. The README tells how to install it.")) + 6;

  [[self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSRadioButton
	   title: NBIMEString(@"azooKey (smarter)") state: azookey action: @selector(chooseAzooKey:) in: v]
    setEnabled: haveAzooKey];
  y += JILine;
  if (!haveAzooKey)
    y += add_note(v, x2, y, width - x2,
		  NBIMEString(@"Not installed. The README tells how to install it.")) + JIRowGap + 4;
  else
    {
      y += add_note(v, x2, y, width - x2, NBIMEString(@"Converts by context. Uses more memory.")) + 6;
      [[self _button: NSMakeRect(x2, y, width - x2, JISwitchHeight) type: NSSwitchButton
	      title: NBIMEString(@"Zenzai (a neural model corrects by context)") state: zenzai
	     action: @selector(toggleZenzai:) in: v]
	setEnabled: azookey];
      y += JILine + 4;

      /* The model: only those installed. */
      NSMutableArray *titles = [NSMutableArray array];
      NSInteger selected = 0;
      NSString *model = [s objectForKey: @"ZenzaiModel"];
      for (int i = 0; i < 2; i++)
	{
	  NSString *m = JIModels[i];
	  NSString *t = [m isEqualToString: @"small"] ? NBIMEString(@"small (accurate, 70 MB)")
						      : NBIMEString(@"xsmall (light, 20 MB)");
	  if (!model_installed(m))
	    t = [t stringByAppendingString: NBIMEString(@" - not installed")];
	  if ([m isEqualToString: model])
	    selected = i;
	  [titles addObject: t];
	}
      [v addSubview: JILabel(NSMakeRect(x2 + 20, y + 3, 110, 20), NBIMEString(@"Model:"), nil)];
      NSPopUpButton *p = [self _popup: NSMakeRect(x2 + 130, y, JIPopupWidth, JIButtonHeight)
				items: titles selected: selected
			       action: @selector(chooseModel:) in: v];
      [p setEnabled: azookey && zenzai];
      y += JIButtonHeight + JIRowGap + 4;
    }

  /* The servers. */
  [v addSubview: JILabel(NSMakeRect(0, y, width - JIButtonWidth - 8, 18),
			 [NSString stringWithFormat: @"Mozc: %@", [self _mozcState]],
			 JISmallFont())];
  [self _button: NSMakeRect(width - JIButtonWidth, y + 4, JIButtonWidth, JIButtonHeight)
	   type: NSMomentaryPushInButton title: NBIMEString(@"Restart") state: NO
	 action: @selector(restartServers:) in: v];
  y += 18;
  if (haveAzooKey)
    [v addSubview: JILabel(NSMakeRect(0, y, width - JIButtonWidth - 8, 18),
			   [NSString stringWithFormat: @"azooKey: %@", [self _azookeyState]],
			   JISmallFont())];
  y += 18;

  [v setFrameSize: NSMakeSize(width, y)];
  return v;
}

- (NSView *) _inputSection: (CGFloat)width
{
  NSDictionary *s = NBIMESettings();
  JIFlippedView *v = [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, width, 100)];
  CGFloat y = 0, x = JILabelWidth + 8;

  NSMutableArray *styles = [NSMutableArray array];
  for (NSInteger i = 0; i < NBIMEPunctuationCount; i++)
    [styles addObject: [NSString stringWithFormat: @"%@  %@",
				 NBIMEPunctuationComma(i), NBIMEPunctuationPeriod(i)]];
  [v addSubview: JIRowLabel(y, NBIMEString(@"Punctuation:"))];
  [self _popup: NSMakeRect(x, y, 120, JIButtonHeight) items: styles
      selected: [[s objectForKey: @"Punctuation"] integerValue]
	action: @selector(choosePunctuation:) in: v];
  y += JIButtonHeight + JIRowGap;

  [v addSubview: JIRowLabel(y, NBIMEString(@"Space:"))];
  [self _popup: NSMakeRect(x, y, 120, JIButtonHeight)
	 items: [NSArray arrayWithObjects: NBIMEString(@"Full width"), NBIMEString(@"Half width"), nil]
      selected: [[s objectForKey: @"FullWidthSpace"] boolValue] ? 0 : 1
	action: @selector(chooseSpace:) in: v];
  [v addSubview: JILabel(NSMakeRect(x + 128, y + 4, width - x - 128, 16),
			 NBIMEString(@"Shift+Space: the other"), JISmallFont())];
  y += JIButtonHeight + JIRowGap;

  [v addSubview: JIRowLabel(y, NBIMEString(@"Switch with:"))];
  NSMutableArray *names = [NSMutableArray array];
  for (NSString *k in NBIMEToggleKeys())
    [names addObject: NBIMEToggleKeyName(k)];
  NSUInteger sel = [NBIMEToggleKeys() indexOfObject: [s objectForKey: @"ToggleKey"]];
  [self _popup: NSMakeRect(x, y, 160, JIButtonHeight) items: names
      selected: sel == NSNotFound ? 0 : sel
	action: @selector(chooseToggleKey:) in: v];
  y += JIButtonHeight + JIRowGap + 4;

  [self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSSwitchButton
	  title: NBIMEString(@"Start new applications in hiragana")
	  state: [[s objectForKey: @"StartInJapanese"] boolValue]
	 action: @selector(toggleStartInJapanese:) in: v];
  y += JISwitchHeight;

  [self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSSwitchButton
	  title: NBIMEString(@"Left Command alone: English, right Command alone: hiragana")
	  state: [[s objectForKey: @"CommandTap"] boolValue]
	 action: @selector(toggleCommandTap:) in: v];
  y += JISwitchHeight + JIRowGap + 8;
  [self _button: NSMakeRect(0, y, 160, JIButtonHeight) type: NSMomentaryPushInButton
	  title: NBIMEString(@"Keys…") state: NO action: @selector(showKeys:) in: v];
  y += JIButtonHeight;

  [v setFrameSize: NSMakeSize(width, y)];
  return v;
}

- (NSView *) _dictSection: (CGFloat)width
{
  JIFlippedView *v = [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, width, 100)];
  [self _button: NSMakeRect(0, 0, width, JISwitchHeight) type: NSSwitchButton
	  title: NBIMEString(@"Learn from conversions")
	  state: [NBIMESetting(@"Learning") boolValue]
	 action: @selector(toggleLearning:) in: v];
  CGFloat y = JILine;
  y += add_note(v, JIIndent, y, width - JIIndent,
		NBIMEString(@"Candidates you choose come first the next time, in every application."));
  y += 8;
  [self _button: NSMakeRect(0, y, 130, JIButtonHeight) type: NSMomentaryPushInButton
	  title: NBIMEString(@"Word List…") state: NO action: @selector(showDictionary:) in: v];
  [self _button: NSMakeRect(140, y, 130, JIButtonHeight) type: NSMomentaryPushInButton
	  title: NBIMEString(@"Reset Learning…") state: NO action: @selector(resetLearning:) in: v];
  [v addSubview: JILabel(NSMakeRect(280, y + 4, width - 280, 16),
			 [NSString stringWithFormat: NBIMEString(@"Words: %lu"),
				   (unsigned long)[NBIMEUserDictEntries() count]],
			 JISmallFont())];
  y += JIButtonHeight + JIRowGap + 16;
  [v addSubview: JILabel(NSMakeRect(0, y, width, 18), NBIMEString(@"Applications without Japanese input:"), nil)];
  y += 22;
  NSArray *apps = NBIMESetting(@"ExcludedApps");
  [v addSubview: JILabel(NSMakeRect(JIIndent, y, width - JIIndent, 16),
			 [apps count] ? [apps componentsJoinedByString: NBIMEString(@", ")] : NBIMEString(@"none"), JISmallFont())];
  y += 20;
  [self _button: NSMakeRect(0, y, 130, JIButtonHeight) type: NSMomentaryPushInButton
	  title: NBIMEString(@"Edit…") state: NO action: @selector(showApps:) in: v];
  y += JIButtonHeight;
  [v setFrameSize: NSMakeSize(width, y)];
  return v;
}

/* The keys, for reference (not settable yet). */
- (NSView *) _keysSection: (CGFloat)width
{
  static const char *keys[] = {
    "", "Hiragana / English",		/* the toggle key, as set */
    "Space", "Convert, next candidate (twice: the list)",
    "Shift+Space, ↑", "Previous candidate",
    "← →", "Move between segments",
    "Shift+← →", "Shrink or grow the segment",
    "1–9", "Choose from the list",
    "Return", "Commit",
    "Esc, BackSpace", "Back to the reading (Esc closes the list)",
    "F6 / Ctrl+U", "Hiragana",
    "F7 / Ctrl+I", "Katakana",
    "F8 / Ctrl+O", "Half-width katakana",
    "F9 / Ctrl+P", "Full-width letters (again: UPPER, Capital)",
    "F10 / Ctrl+T", "Half-width letters (the same)",
    NULL
  };
  JIFlippedView *v = [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, width, 100)];
  CGFloat y = 0, kw = 120;
  for (int i = 0; keys[i] != NULL; i += 2)
    {
      NSString *k = keys[i][0] ? [NSString stringWithUTF8String: keys[i]]
			       : NBIMECurrentToggleKeyName();
      [v addSubview: JILabel(NSMakeRect(0, y, kw, 17), k, JISmallFont())];
      [v addSubview: JILabel(NSMakeRect(kw, y, width - kw, 17),
			     NBIMEString([NSString stringWithUTF8String: keys[i + 1]]), JISmallFont())];
      y += 17;
    }
  [v setFrameSize: NSMakeSize(width, y)];
  return v;
}

/* ------------------------------------------------------------------ */
/* Actions                                                             */

- (void) _setEngine: (NSString *)engine
{
  NBIMESetSetting(@"Engine", engine);
  [[NSDistributedNotificationCenter defaultCenter]
    postNotificationName: NBIMESetEngineRequest object: nil
		userInfo: [NSDictionary dictionaryWithObject: engine forKey: @"Engine"]
      deliverImmediately: YES];
  [self _reload];
}

- (void) toggleInputMethod: (id)sender
{
  set_input_method_on([sender state] == NSOnState);
  [self _reload];
}

- (void) chooseAzooKey: (id)sender { [self _setEngine: @"azookey"]; }
- (void) chooseMozc: (id)sender { [self _setEngine: @"mozc"]; }

- (void) toggleZenzai: (id)sender
{
  BOOL on = [sender state] == NSOnState;
  NBIMESetSetting(@"Zenzai", [NSNumber numberWithBool: on]);
  NBIMEEngineRequest(@"azookey", on ? @"ZENZAI\ton" : @"ZENZAI\toff");
  [self _reload];
}

- (void) chooseModel: (id)sender
{
  NSString *model = JIModels[[sender indexOfSelectedItem]];
  if ([model isEqualToString: NBIMESetting(@"ZenzaiModel")])
    return;
  if (!model_installed(model))
    {
      NSRunAlertPanel(NBIMEString(@"Model Not Found"),
		      NBIMEString(@"Put v3.2-%2$@.gguf in %1$@/engines/azookey/models."),
		      @"OK", nil, nil, NBIMEProgramDir(), model);
      [self _rebuild];
      return;
    }
  NBIMESetSetting(@"ZenzaiModel", model);
  /* The model is loaded when azooKey starts. */
  NBIMERunStartScript(@"restart");
  [self _reload];
}

- (void) choosePunctuation: (id)sender
{
  NBIMESetSetting(@"Punctuation", [NSNumber numberWithInteger: [sender indexOfSelectedItem]]);
}

- (void) chooseSpace: (id)sender
{
  NBIMESetSetting(@"FullWidthSpace", [NSNumber numberWithBool: [sender indexOfSelectedItem] == 0]);
}

- (void) toggleStartInJapanese: (id)sender
{
  NBIMESetSetting(@"StartInJapanese", [NSNumber numberWithBool: [sender state] == NSOnState]);
}

- (void) chooseToggleKey: (id)sender
{
  NBIMESetSetting(@"ToggleKey",
		  [NBIMEToggleKeys() objectAtIndex: [sender indexOfSelectedItem]]);
  /* The keys window shows it. */
  [_keysPanel close];
  _keysPanel = nil;
}

- (void) toggleCommandTap: (id)sender
{
  NBIMESetSetting(@"CommandTap", [NSNumber numberWithBool: [sender state] == NSOnState]);
}

- (void) toggleLearning: (id)sender
{
  NBIMESetSetting(@"Learning", [NSNumber numberWithBool: [sender state] == NSOnState]);
}

- (void) resetLearning: (id)sender
{
  if (NSRunAlertPanel(NBIMEString(@"Reset Learning?"),
		      NBIMEString(@"Every choice remembered so far is forgotten. Your own words stay."),
		      NBIMEString(@"Reset"), NBIMEString(@"Cancel"), nil) != NSAlertDefaultReturn)
    return;
  NBIMEResetLearning();
}

/* ---- the user dictionary window ---- */

/* A kind as shown; the file has NBIMEUserDictKinds()'s own names. */
static NSString *
kind_title(NSString *kind)
{
  NSUInteger i = [NBIMEUserDictKinds() indexOfObject: kind];
  NSString * const titles[] = { @"Noun", @"Person", @"Place" };
  return i < 3 ? NBIMEString(titles[i]) : kind;
}

- (void) _saveDictionary
{
  NBIMESetUserDictEntries(_dictEntries);
  [_dictTable reloadData];
  _shown = nil;			/* the count in the main window */
  [self _reload];
}

- (NSInteger) numberOfRowsInTableView: (NSTableView *)t
{
  return t == _appsTable ? [_apps count] : [_dictEntries count];
}

- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c row: (NSInteger)row
{
  if (t == _appsTable)
    return [_apps objectAtIndex: row];
  id o = [[_dictEntries objectAtIndex: row] objectForKey: [c identifier]];
  return [[c identifier] isEqual: @"Kind"] ? kind_title(o) : o;
}

- (void) addWord: (id)sender
{
  NSString *reading = [[_dictReading stringValue] stringByTrimmingCharactersInSet:
			 [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSString *word = [[_dictWord stringValue] stringByTrimmingCharactersInSet:
		      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([reading length] == 0 || [word length] == 0)
    {
      NSBeep();
      return;
    }
  NSDictionary *e = [NSDictionary dictionaryWithObjectsAndKeys:
				    reading, @"Reading", word, @"Word",
				  [NBIMEUserDictKinds() objectAtIndex: [_dictKind indexOfSelectedItem]],
				  @"Kind", nil];
  /* The same reading and word again: the new kind replaces it. */
  for (NSUInteger i = 0; i < [_dictEntries count]; i++)
    {
      NSDictionary *o = [_dictEntries objectAtIndex: i];
      if ([[o objectForKey: @"Reading"] isEqual: reading]
	  && [[o objectForKey: @"Word"] isEqual: word])
	{
	  [_dictEntries removeObjectAtIndex: i];
	  break;
	}
    }
  [_dictEntries addObject: e];
  [_dictReading setStringValue: @""];
  [_dictWord setStringValue: @""];
  [_dictPanel makeFirstResponder: _dictReading];
  [self _saveDictionary];
}

- (void) removeWord: (id)sender
{
  NSInteger row = [_dictTable selectedRow];
  if (row < 0 || row >= (NSInteger)[_dictEntries count])
    {
      NSBeep();
      return;
    }
  [_dictEntries removeObjectAtIndex: row];
  [self _saveDictionary];
}

- (void) showDictionary: (id)sender
{
  _dictEntries = [NSMutableArray arrayWithArray: NBIMEUserDictEntries()];
  if (_dictPanel == nil)
    {
      CGFloat w = 460, h = 360, m = 16;
      JIFlippedView *v = [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, w, h)];
      NSScrollView *sv = [[NSScrollView alloc]
			   initWithFrame: NSMakeRect(m, m, w - 2 * m, h - 2 * m - 70)];
      [sv setHasVerticalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      _dictTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
      NSArray *ids = [NSArray arrayWithObjects: @"Reading", @"Word", @"Kind", nil];
      NSArray *titles = [NSArray arrayWithObjects: NBIMEString(@"Reading"), NBIMEString(@"Word"), NBIMEString(@"Kind"), nil];
      CGFloat widths[] = { 160, 170, 70 };
      for (NSUInteger i = 0; i < 3; i++)
	{
	  NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier: [ids objectAtIndex: i]];
	  [[c headerCell] setStringValue: [titles objectAtIndex: i]];
	  [c setWidth: widths[i]];
	  [c setEditable: NO];
	  [_dictTable addTableColumn: c];
	}
      [_dictTable setDataSource: (id)self];
      [_dictTable setAllowsEmptySelection: YES];
      [sv setDocumentView: _dictTable];
      [v addSubview: sv];

      CGFloat y = h - m - 58;
      [v addSubview: JILabel(NSMakeRect(m, y + 4, 50, 16), NBIMEString(@"Reading"), JISmallFont())];
      _dictReading = [[NSTextField alloc] initWithFrame: NSMakeRect(m + 50, y, 130, 22)];
      [v addSubview: _dictReading];
      [v addSubview: JILabel(NSMakeRect(m + 190, y + 4, 40, 16), NBIMEString(@"Word"), JISmallFont())];
      _dictWord = [[NSTextField alloc] initWithFrame: NSMakeRect(m + 230, y, 130, 22)];
      [_dictWord setTarget: self];
      [_dictWord setAction: @selector(addWord:)];
      [v addSubview: _dictWord];
      NSMutableArray *kinds = [NSMutableArray array];
      for (NSString *k in NBIMEUserDictKinds())
	[kinds addObject: kind_title(k)];
      _dictKind = [self _popup: NSMakeRect(m + 368, y, w - 2 * m - 368, 22)
			 items: kinds selected: 0 action: NULL in: v];
      y += 32;
      [self _button: NSMakeRect(w - m - 100, y, 100, JIButtonHeight)
	      type: NSMomentaryPushInButton title: NBIMEString(@"Add") state: NO
	    action: @selector(addWord:) in: v];
      [self _button: NSMakeRect(w - m - 210, y, 100, JIButtonHeight)
	      type: NSMomentaryPushInButton title: NBIMEString(@"Remove") state: NO
	    action: @selector(removeWord:) in: v];
      [v addSubview: JILabel(NSMakeRect(m, y + 4, w - 2 * m - 220, 16),
			     NBIMEString(@"Type the reading in hiragana."), JISmallFont())];

      _dictPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, w, h)
					      styleMask: NSTitledWindowMask | NSClosableWindowMask
								 | NSUtilityWindowMask
						backing: NSBackingStoreBuffered defer: NO];
      [_dictPanel setTitle: NBIMEString(@"Word List")];
      [_dictPanel setReleasedWhenClosed: NO];
      [_dictPanel setContentView: v];
      NSRect f = [[[self mainView] window] frame];
      [_dictPanel setFrameTopLeftPoint: NSMakePoint(NSMaxX(f) + 8, NSMaxY(f))];
    }
  [_dictTable reloadData];
  [_dictPanel makeKeyAndOrderFront: self];
  [_dictPanel makeFirstResponder: _dictReading];
}

/* ---- the excluded apps window ---- */

- (void) _saveApps
{
  NBIMESetSetting(@"ExcludedApps", [NSArray arrayWithArray: _apps]);
  [_appsTable reloadData];
}

- (void) _addApp: (NSString *)name
{
  name = [name stringByTrimmingCharactersInSet:
		 [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  if ([name length] == 0 || [_apps containsObject: name])
    {
      NSBeep();
      return;
    }
  [_apps addObject: name];
  [self _saveApps];
}

- (void) addApp: (id)sender
{
  [self _addApp: [_appName stringValue]];
  [_appName setStringValue: @""];
}

/* An app from the file system: its process name is its executable's. */
- (void) chooseApp: (id)sender
{
  NSOpenPanel *op = [NSOpenPanel openPanel];
  [op setCanChooseDirectories: NO];
  [op setAllowsMultipleSelection: NO];
  [op setTreatsFilePackagesAsDirectories: NO];
  [op setDirectory: @"/System/Applications"];
  if ([op runModalForTypes: [NSArray arrayWithObject: @"app"]] != NSOKButton)
    return;
  NSBundle *b = [NSBundle bundleWithPath: [op filename]];
  NSString *name = [[b infoDictionary] objectForKey: @"NSExecutable"];
  if (name == nil)
    name = [[[b executablePath] lastPathComponent] stringByDeletingPathExtension];
  if (name == nil)
    name = [[[op filename] lastPathComponent] stringByDeletingPathExtension];
  [self _addApp: name];
}

- (void) removeApp: (id)sender
{
  NSInteger row = [_appsTable selectedRow];
  if (row < 0 || row >= (NSInteger)[_apps count])
    {
      NSBeep();
      return;
    }
  [_apps removeObjectAtIndex: row];
  [self _saveApps];
}

- (void) defaultApps: (id)sender
{
  _apps = [NSMutableArray arrayWithArray: NBIMEDefaultExcludedApps()];
  [self _saveApps];
}

- (void) showApps: (id)sender
{
  _apps = [NSMutableArray arrayWithArray: NBIMESetting(@"ExcludedApps")];
  if (_appsPanel == nil)
    {
      CGFloat w = 400, h = 330, m = 16;
      JIFlippedView *v = [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, w, h)];
      CGFloat y = m;
      y += add_note(v, m, y, w - 2 * m,
		    NBIMEString(@"Japanese input stays out of the applications listed here."));
      y += add_note(v, m, y, w - 2 * m,
		    NBIMEString(@"Names are process names. Applications follow at their next start."));
      y += 6;
      NSScrollView *sv = [[NSScrollView alloc]
			   initWithFrame: NSMakeRect(m, y, w - 2 * m, h - y - m - 70)];
      [sv setHasVerticalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      _appsTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
      NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier: @"App"];
      [[c headerCell] setStringValue: NBIMEString(@"Application")];
      [c setWidth: w - 2 * m - 20];
      [c setEditable: NO];
      [_appsTable addTableColumn: c];
      [_appsTable setDataSource: (id)self];
      [sv setDocumentView: _appsTable];
      [v addSubview: sv];

      y = h - m - 58;
      _appName = [[NSTextField alloc] initWithFrame: NSMakeRect(m, y, w - 2 * m - 110, 22)];
      [_appName setTarget: self];
      [_appName setAction: @selector(addApp:)];
      [v addSubview: _appName];
      [self _button: NSMakeRect(w - m - 100, y, 100, JIButtonHeight)
	      type: NSMomentaryPushInButton title: NBIMEString(@"Add") state: NO
	    action: @selector(addApp:) in: v];
      y += 32;
      [self _button: NSMakeRect(m, y, 120, JIButtonHeight)
	      type: NSMomentaryPushInButton title: NBIMEString(@"Choose…") state: NO
	    action: @selector(chooseApp:) in: v];
      [self _button: NSMakeRect(m + 128, y, 120, JIButtonHeight)
	      type: NSMomentaryPushInButton title: NBIMEString(@"Restore Defaults") state: NO
	    action: @selector(defaultApps:) in: v];
      [self _button: NSMakeRect(w - m - 100, y, 100, JIButtonHeight)
	      type: NSMomentaryPushInButton title: NBIMEString(@"Remove") state: NO
	    action: @selector(removeApp:) in: v];

      _appsPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, w, h)
					      styleMask: NSTitledWindowMask | NSClosableWindowMask
								 | NSUtilityWindowMask
						backing: NSBackingStoreBuffered defer: NO];
      [_appsPanel setTitle: NBIMEString(@"Applications Without Japanese Input")];
      [_appsPanel setReleasedWhenClosed: NO];
      [_appsPanel setContentView: v];
      NSRect f = [[[self mainView] window] frame];
      [_appsPanel setFrameTopLeftPoint: NSMakePoint(NSMaxX(f) + 8, NSMaxY(f) - 40)];
    }
  [_appsTable reloadData];
  [_appsPanel makeKeyAndOrderFront: self];
}

- (void) restartServers: (id)sender
{
  NBIMERunStartScript(@"restart");
}

/* The keys, in a window of their own beside the settings. */
- (void) showKeys: (id)sender
{
  if (_keysPanel == nil)
    {
      CGFloat width = 400;
      NSView *keys = [self _keysSection: width];
      NSSize size = NSMakeSize(width + 2 * JIMargin,
			       NSHeight([keys frame]) + JITopMargin + JIBottomMargin);
      JIFlippedView *v = [[JIFlippedView alloc]
			   initWithFrame: NSMakeRect(0, 0, size.width, size.height)];
      [keys setFrameOrigin: NSMakePoint(JIMargin, JITopMargin)];
      [v addSubview: keys];
      _keysPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, size.width, size.height)
					      styleMask: NSTitledWindowMask | NSClosableWindowMask
								 | NSUtilityWindowMask
						backing: NSBackingStoreBuffered
						  defer: NO];
      [_keysPanel setTitle: NBIMEString(@"Keys")];
      [_keysPanel setReleasedWhenClosed: NO];
      [_keysPanel setContentView: v];
      NSRect f = [[[self mainView] window] frame];
      [_keysPanel setFrameTopLeftPoint: NSMakePoint(NSMaxX(f) + 8, NSMaxY(f))];
    }
  [_keysPanel makeKeyAndOrderFront: self];
}

@end
