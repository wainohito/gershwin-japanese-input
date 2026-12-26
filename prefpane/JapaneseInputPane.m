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
  NSArray *titles = [NSArray arrayWithObjects: @"変換", @"入力", @"辞書と学習", nil];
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
  return NBIMEEngineRequest(@"mozc", @"PING") ? @"動作中" : @"停止中";
}

- (NSString *) _azookeyState
{
  NSString *z = NBIMEZenzaiState();
  if (z == nil)
    return @"停止中";
  if ([z isEqualToString: @"on"])
    return @"動作中（Zenzai オン）";
  if ([z isEqualToString: @"off"])
    return @"動作中（Zenzai オフ）";
  return @"動作中（Zenzai なし）";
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
    ? @"左右の ⌘ キーだけを押すか、メニューバーの入力メニュー（「あ」「A」）で、ひらがなと英字を切り替えます。"
    : [NSString stringWithFormat: @"%@、左右の ⌘ キーだけを押す、またはメニューバーの入力メニュー（「あ」「A」）で、ひらがなと英字を切り替えます。",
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
	   title: @"日本語入力を使う" state: input_method_on()
	  action: @selector(toggleInputMethod:) in: v]
    setEnabled: input_method_path() != nil];
  y += JILine;
  y += add_note(v, x2, y, width - x2, @"次に開くアプリケーションから変わります。") + JIRowGap;

  if (!NBIMEEnginesInstalled())
    {
      y += add_note(v, 0, y, width, @"変換エンジンが入っていません。入れ方は README にあります。");
      [v setFrameSize: NSMakeSize(width, y)];
      return v;
    }
  BOOL haveMozc = NBIMEEngineInstalled(@"mozc");
  BOOL haveAzooKey = NBIMEEngineInstalled(@"azookey");

  [[self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSRadioButton
	   title: @"Mozc（標準）" state: !azookey action: @selector(chooseMozc:) in: v]
    setEnabled: haveMozc];
  y += JILine;
  y += add_note(v, x2, y, width - x2, haveMozc ? @"速くて軽い、標準のエンジンです。"
		: @"入っていません。入れ方は README にあります。") + 6;

  [[self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSRadioButton
	   title: @"azooKey（賢さ優先）" state: azookey action: @selector(chooseAzooKey:) in: v]
    setEnabled: haveAzooKey];
  y += JILine;
  if (!haveAzooKey)
    y += add_note(v, x2, y, width - x2,
		  @"入っていません。入れ方は README にあります。") + JIRowGap + 4;
  else
    {
      y += add_note(v, x2, y, width - x2, @"文脈を見て変換します。メモリを多めに使います。") + 6;
      [[self _button: NSMakeRect(x2, y, width - x2, JISwitchHeight) type: NSSwitchButton
	      title: @"Zenzai（AI で文脈を考慮して変換を補正）" state: zenzai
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
	  NSString *t = [m isEqualToString: @"small"] ? @"small（高精度・約 70 MB）"
						      : @"xsmall（軽量・約 20 MB）";
	  if (!model_installed(m))
	    t = [t stringByAppendingString: @" — 未インストール"];
	  if ([m isEqualToString: model])
	    selected = i;
	  [titles addObject: t];
	}
      [v addSubview: JILabel(NSMakeRect(x2 + 20, y + 3, 110, 20), @"モデル:", nil)];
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
	   type: NSMomentaryPushInButton title: @"再起動" state: NO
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
  [v addSubview: JIRowLabel(y, @"句読点:")];
  [self _popup: NSMakeRect(x, y, 120, JIButtonHeight) items: styles
      selected: [[s objectForKey: @"Punctuation"] integerValue]
	action: @selector(choosePunctuation:) in: v];
  y += JIButtonHeight + JIRowGap;

  [v addSubview: JIRowLabel(y, @"スペース:")];
  [self _popup: NSMakeRect(x, y, 120, JIButtonHeight)
	 items: [NSArray arrayWithObjects: @"全角", @"半角", nil]
      selected: [[s objectForKey: @"FullWidthSpace"] boolValue] ? 0 : 1
	action: @selector(chooseSpace:) in: v];
  [v addSubview: JILabel(NSMakeRect(x + 128, y + 4, width - x - 128, 16),
			 @"Shift+Space でもう一方", JISmallFont())];
  y += JIButtonHeight + JIRowGap;

  [v addSubview: JIRowLabel(y, @"切り替えキー:")];
  NSMutableArray *names = [NSMutableArray array];
  for (NSString *k in NBIMEToggleKeys())
    [names addObject: NBIMEToggleKeyName(k)];
  NSUInteger sel = [NBIMEToggleKeys() indexOfObject: [s objectForKey: @"ToggleKey"]];
  [self _popup: NSMakeRect(x, y, 160, JIButtonHeight) items: names
      selected: sel == NSNotFound ? 0 : sel
	action: @selector(chooseToggleKey:) in: v];
  y += JIButtonHeight + JIRowGap + 4;

  [self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSSwitchButton
	  title: @"新しく開いたアプリケーションをひらがな入力で始める"
	  state: [[s objectForKey: @"StartInJapanese"] boolValue]
	 action: @selector(toggleStartInJapanese:) in: v];
  y += JISwitchHeight;

  [self _button: NSMakeRect(0, y, width, JISwitchHeight) type: NSSwitchButton
	  title: @"左の ⌘ だけを押すと英字、右の ⌘ だけを押すとひらがな"
	  state: [[s objectForKey: @"CommandTap"] boolValue]
	 action: @selector(toggleCommandTap:) in: v];
  y += JISwitchHeight + JIRowGap + 8;
  [self _button: NSMakeRect(0, y, 160, JIButtonHeight) type: NSMomentaryPushInButton
	  title: @"キー操作の一覧…" state: NO action: @selector(showKeys:) in: v];
  y += JIButtonHeight;

  [v setFrameSize: NSMakeSize(width, y)];
  return v;
}

- (NSView *) _dictSection: (CGFloat)width
{
  JIFlippedView *v = [[JIFlippedView alloc] initWithFrame: NSMakeRect(0, 0, width, 100)];
  [self _button: NSMakeRect(0, 0, width, JISwitchHeight) type: NSSwitchButton
	  title: @"変換を学習する"
	  state: [NBIMESetting(@"Learning") boolValue]
	 action: @selector(toggleLearning:) in: v];
  CGFloat y = JILine;
  y += add_note(v, JIIndent, y, width - JIIndent,
		@"選んだ候補を覚えて、次から先に出します（どのアプリケーションでも共通）。");
  y += 8;
  [self _button: NSMakeRect(0, y, 130, JIButtonHeight) type: NSMomentaryPushInButton
	  title: @"単語登録…" state: NO action: @selector(showDictionary:) in: v];
  [self _button: NSMakeRect(140, y, 130, JIButtonHeight) type: NSMomentaryPushInButton
	  title: @"学習をリセット…" state: NO action: @selector(resetLearning:) in: v];
  [v addSubview: JILabel(NSMakeRect(280, y + 4, width - 280, 16),
			 [NSString stringWithFormat: @"登録 %lu 語",
				   (unsigned long)[NBIMEUserDictEntries() count]],
			 JISmallFont())];
  y += JIButtonHeight + JIRowGap + 16;
  [v addSubview: JILabel(NSMakeRect(0, y, width, 18), @"日本語入力を使わないアプリケーション:", nil)];
  y += 22;
  NSArray *apps = NBIMESetting(@"ExcludedApps");
  [v addSubview: JILabel(NSMakeRect(JIIndent, y, width - JIIndent, 16),
			 [apps count] ? [apps componentsJoinedByString: @"、"] : @"なし", JISmallFont())];
  y += 20;
  [self _button: NSMakeRect(0, y, 130, JIButtonHeight) type: NSMomentaryPushInButton
	  title: @"編集…" state: NO action: @selector(showApps:) in: v];
  y += JIButtonHeight;
  [v setFrameSize: NSMakeSize(width, y)];
  return v;
}

/* The keys, for reference (not settable yet). */
- (NSView *) _keysSection: (CGFloat)width
{
  static const char *keys[] = {
    "", "ひらがな / 英字",		/* the toggle key, as set */
    "Space", "変換・次の候補（2 回目で候補一覧）",
    "Shift+Space, ↑", "前の候補",
    "← →", "文節を移動",
    "Shift+← →", "文節を縮める・伸ばす",
    "1–9", "候補一覧から選ぶ",
    "Return", "確定",
    "Esc, BackSpace", "読みに戻す（Esc は一覧を閉じる）",
    "F6 / Ctrl+U", "ひらがな",
    "F7 / Ctrl+I", "カタカナ",
    "F8 / Ctrl+O", "半角カタカナ",
    "F9 / Ctrl+P", "全角英数（押すたびに大文字・先頭大文字）",
    "F10 / Ctrl+T", "半角英数（同上）",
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
			     [NSString stringWithUTF8String: keys[i + 1]], JISmallFont())];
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
      NSRunAlertPanel(@"モデルがありません",
		      @"%@/engines/azookey/models に v3.2-%@.gguf を置いてください。",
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
  if (NSRunAlertPanel(@"学習をリセットしますか？",
		      @"これまでに覚えた候補の選び方をすべて忘れます。登録した単語は残ります。",
		      @"リセット", @"キャンセル", nil) != NSAlertDefaultReturn)
    return;
  NBIMEResetLearning();
}

/* ---- the user dictionary window ---- */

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
  return [[_dictEntries objectAtIndex: row] objectForKey: [c identifier]];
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
				  [_dictKind titleOfSelectedItem], @"Kind", nil];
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
      NSArray *titles = [NSArray arrayWithObjects: @"よみ", @"単語", @"品詞", nil];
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
      [v addSubview: JILabel(NSMakeRect(m, y + 4, 40, 16), @"よみ", JISmallFont())];
      _dictReading = [[NSTextField alloc] initWithFrame: NSMakeRect(m + 40, y, 140, 22)];
      [v addSubview: _dictReading];
      [v addSubview: JILabel(NSMakeRect(m + 190, y + 4, 40, 16), @"単語", JISmallFont())];
      _dictWord = [[NSTextField alloc] initWithFrame: NSMakeRect(m + 230, y, 130, 22)];
      [_dictWord setTarget: self];
      [_dictWord setAction: @selector(addWord:)];
      [v addSubview: _dictWord];
      _dictKind = [self _popup: NSMakeRect(m + 368, y, w - 2 * m - 368, 22)
			 items: NBIMEUserDictKinds() selected: 0 action: NULL in: v];
      y += 32;
      [self _button: NSMakeRect(w - m - 100, y, 100, JIButtonHeight)
	      type: NSMomentaryPushInButton title: @"追加" state: NO
	    action: @selector(addWord:) in: v];
      [self _button: NSMakeRect(w - m - 210, y, 100, JIButtonHeight)
	      type: NSMomentaryPushInButton title: @"削除" state: NO
	    action: @selector(removeWord:) in: v];
      [v addSubview: JILabel(NSMakeRect(m, y + 4, w - 2 * m - 220, 16),
			     @"よみはひらがなで入力します。", JISmallFont())];

      _dictPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, w, h)
					      styleMask: NSTitledWindowMask | NSClosableWindowMask
								 | NSUtilityWindowMask
						backing: NSBackingStoreBuffered defer: NO];
      [_dictPanel setTitle: @"単語登録"];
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
		    @"ここに挙げたアプリケーションでは日本語入力を使いません。");
      y += add_note(v, m, y, w - 2 * m,
		    @"名前はプロセス名です。アプリケーションを起動し直すと反映されます。");
      y += 6;
      NSScrollView *sv = [[NSScrollView alloc]
			   initWithFrame: NSMakeRect(m, y, w - 2 * m, h - y - m - 70)];
      [sv setHasVerticalScroller: YES];
      [sv setBorderType: NSBezelBorder];
      _appsTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
      NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier: @"App"];
      [[c headerCell] setStringValue: @"アプリケーション"];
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
	      type: NSMomentaryPushInButton title: @"追加" state: NO
	    action: @selector(addApp:) in: v];
      y += 32;
      [self _button: NSMakeRect(m, y, 120, JIButtonHeight)
	      type: NSMomentaryPushInButton title: @"アプリケーションを選ぶ…" state: NO
	    action: @selector(chooseApp:) in: v];
      [self _button: NSMakeRect(m + 128, y, 120, JIButtonHeight)
	      type: NSMomentaryPushInButton title: @"初期設定に戻す" state: NO
	    action: @selector(defaultApps:) in: v];
      [self _button: NSMakeRect(w - m - 100, y, 100, JIButtonHeight)
	      type: NSMomentaryPushInButton title: @"削除" state: NO
	    action: @selector(removeApp:) in: v];

      _appsPanel = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, w, h)
					      styleMask: NSTitledWindowMask | NSClosableWindowMask
								 | NSUtilityWindowMask
						backing: NSBackingStoreBuffered defer: NO];
      [_appsPanel setTitle: @"日本語入力を使わないアプリケーション"];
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
      [_keysPanel setTitle: @"キー操作"];
      [_keysPanel setReleasedWhenClosed: NO];
      [_keysPanel setContentView: v];
      NSRect f = [[[self mainView] window] frame];
      [_keysPanel setFrameTopLeftPoint: NSMakePoint(NSMaxX(f) + 8, NSMaxY(f))];
    }
  [_keysPanel makeKeyAndOrderFront: self];
}

@end
