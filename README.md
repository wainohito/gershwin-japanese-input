# Japanese Input for Gershwin

[日本語](#日本語) · [English](#english)

## 日本語

[Gershwin](https://github.com/gershwin-desktop)（NextBSD 上の Xorg）のための日本語入力プログラムです。NextBSD デスクトップ用の NBInputMethod を Gershwin に移したものです。

- **NBInputMethod.bundle**：GNUstep のアプリ（TextEdit、Workspace など）で日本語を入力します。アプリにもライブラリにも手を入れずに、GSAppKitUserBundles で読み込まれます。
- **im-nbime.so**：GTK 3 のアプリ（Firefox など）のための入力モジュールです。GNUstep アプリと同じ変換サーバ、設定、学習を使います。
- **JapaneseInput.gsmenuextra**：メニューバーの入力メニューです。前面のアプリの入力モード（あ／A）を表示し、モードと変換エンジンを切り替えます。
- **JapaneseInput.prefPane**：システム環境設定の「日本語入力」パネルです（変換、入力、辞書と学習）。
- **変換サーバ**：nbime-mozc（[Mozc](https://github.com/google/mozc)。標準。速くて軽い）と nbime-azookey（[azooKey](https://github.com/azooKey/AzooKeyKanaKanjiConverter) と Zenzai。賢い。なくてもかまいません）。どちらも別のプロセスで動きます。

Terminal での日本語入力は gershwin-terminal 本体への変更です（[gershwin-terminal#16](https://github.com/gershwin-desktop/gershwin-terminal/pull/16)）。

### キー

| キー | 働き |
|---|---|
| かな、ひらがな、カタカナ／右 ⌘ だけを押して離す | 日本語入力オン |
| 英数、無変換／左 ⌘ だけを押して離す | 確定して日本語入力オフ |
| 半角/全角、Ctrl+Space | オンとオフを切り替える |
| Space、変換 | 変換、次の候補 |
| ← → ／ Shift+← → | 文節を移る／文節を縮める・伸ばす |
| 1〜9 | 候補を選ぶ |
| Return | 確定 |
| Esc、BackSpace | 読みに戻る |
| F6〜F10（Ctrl+U/I/O/P/T） | ひらがな、カタカナ、半角カタカナ、全角英字、半角英字 |

### 入れ方

NextBSD の Gershwin で、デスクトップのユーザとして実行します。

```sh
server-azookey/build.sh              # azooKey も使うときだけ。Swift 6 と azooKey の llama.cpp が必要（下を参照）
./install.sh
```

install.sh は、Mozc のサーバを FreeBSD の ja-mozc-server パッケージからダウンロードして（約 14 MB。なくなっていれば、このリポジトリのリリースにある同じファイルから）、入れます。GTK 3 があれば、GTK アプリ用のモジュールも入れます。

GNUstep のアプリの分だけを全ユーザ用に入れることもできます（GTK アプリ用と azooKey は入りません）。Gershwin の Build でこのフォルダの GNUmakefile を開いても同じです。

```sh
. /System/Library/Makefiles/GNUstep.sh
gmake && sudo -E gmake install
```

この場合は、入れたあとにシステム環境設定の「日本語入力」で「日本語入力を使う」をオンにします。

前の版の anthy は、Mozc に置き換わりました。前の版から更新するときは、`git pull` のあと、`./install.sh` で入れ直してください。anthy を選んでいた場合は Mozc になり、azooKey を選んでいた場合はそのままです。学習と単語登録も残ります。

install.sh は NSGlobalDomain の GSAppKitUserBundles に NBInputMethod.bundle を追加します。各アプリは、次に起動したときから日本語を入力できます。入力メニューを出すには、Menu をいったん終了します（gershwin-session がまた起動します）。

パスワード欄では、日本語入力がオンでも、打った文字がそのまま入ります（変換も学習もしません）。前の版では変換されていたので、`git pull` のあと `./install.sh` で入れ直してください。日本語入力がオンのままパスワードを打ったことがあるときは、「日本語入力」パネルで学習をリセットしてください。

GTK アプリで使うには、/System/Library/Preferences/ToolkitIntegration.plist にグループを一つ足します。Workspace と Terminal が、アプリを起動するときにこの環境変数を加えます。

```
{
    Environment = {
        GTK_IM_MODULE = nbime;
        GTK_IM_MODULE_FILE = /Local/Library/NBIME/lib/gtk-3.0/immodules.cache;
    };
    Requires = /Local/Library/NBIME/lib/gtk-3.0/im-nbime.so;
}
```

詳しいこと（設定の項目、テスト、変換サーバのビルド）は [English](#english) の節にあります。

## English

Japanese input for [Gershwin](https://github.com/gershwin-desktop) (Xorg on
NextBSD): the NextBSD desktop's NBInputMethod, ported to Gershwin's X11
back end, its menu bar and its System Preferences.

### Architecture

```
 GNUstep app (NSTextView, field editors: any NSTextInput client)
   │ interpretKeyEvents:  →  +[NSInputManager currentInputManager]
   ▼
 NBInputMethod.bundle (frontend/, loaded through GSAppKitUserBundles)
   NBIMLoader       +currentInputManager returns NBInputManager; the mode
                    keys and Command taps are taken in -[NSApplication
                    sendEvent:] (X keysyms 0xff21-0xff34, Super/Meta)
   NBInputManager   modes, romaji to kana, segments, candidates, commit
   NBCandidatePanel candidates at the caret
   NBEngineClient   UNIX socket client (PROTOCOL.md)
   │
 GTK 3 app ── im-nbime.so (gtk/, pure C: the same logic for GtkIMContext)
   │  CONVERT <left context> <kana>
   ▼
 engine servers, one process each (/tmp/nbime-<uid>/<engine>.sock)
   nbime-mozc      C, drives a mozc_server of its own          ~5 ms, ~30 MB
   nbime-azookey   Swift, AzooKeyKanaKanjiConverter + Zenzai   ~50 ms, ~150 MB

 JapaneseInput.gsmenuextra (menuextra/): the input menu in Menu.
   GNUstep apps report their state with distributed notifications
   (shared/NBIMEShared.h); GTK apps send datagrams to
   /tmp/nbime-<uid>/menu.sock and take requests on gtk-<pid>.sock.
 JapaneseInput.prefPane (prefpane/): the settings.
```

- No change to libs-back, libs-gui or any app: GNUstep loads user AppKit
  bundles and routes every key through NSInputManager.
- The preedit is drawn inline in NSTextViews (underlined; the focused
  segment thick). Clients that take marked text draw it themselves. The
  panel at the caret lists the candidates.
- The engines are separate processes: GNUstep Foundation (libobjc2) and
  Swift's Foundation never share one, and an engine can be switched or
  restarted without the apps.

### Keys

| Key | Composing (reading) | Converting (segments) |
|---|---|---|
| Ctrl+Space, 半角/全角 | toggle (commits first) | toggle (commits first) |
| かな, ひらがな, カタカナ | Japanese on | Japanese on |
| 英数, 無変換 | commit, Japanese off | commit, Japanese off |
| 変換 | convert (as Space) | next candidate |
| right ⌘ / left ⌘ alone (CommandTap) | as かな / 英数 | as かな / 英数 |
| a-z, punctuation | add to the reading | commit, start the next reading |
| Shift+A-Z | the rest of this reading as typed | commit, start such a reading |
| Space | convert into segments | open the list / next candidate |
| Shift+Space, ↑ | | previous candidate |
| ↓, Tab | | open the list / next candidate |
| ← / → | commit, the key acts | the previous / next segment |
| Shift+← / Shift+→ | | shrink / grow the segment |
| 1-9 | | choose from the open list |
| Return | commit the kana | commit every segment |
| BackSpace | delete | back to the reading |
| Esc | cancel | close the list, else back to the reading |
| F6 / Ctrl+U | hiragana | the segment in hiragana |
| F7 / Ctrl+I | katakana | ... katakana |
| F8 / Ctrl+O | half-width katakana | ... half-width katakana |
| F9 / Ctrl+P | full-width romaji (again: UPPER, Capital) | ... |
| F10 / Ctrl+T | half-width romaji (again: UPPER, Capital) | ... |

In a password field (NSSecureTextField; in GTK, an entry that hides its text
or whose input purpose is a password or PIN) keys are typed as they are:
nothing is composed, sent to an engine or learned. The input method also
stays out of root's processes, such as the login window.

F6-F10 never commit. The preedit is not undoable and does not mark the
document edited; the commit is one ordinary insertText:.

### Build and install

On Gershwin (NextBSD), as the desktop user:

```sh
server-azookey/build.sh       # only for azooKey too; see "The azooKey server" below
./install.sh
```

It downloads Mozc's server (14 MB) from FreeBSD's ja-mozc-server package,
or the same file from this repository's releases when FreeBSD's is gone.

| What | Where |
|---|---|
| NBInputMethod.bundle | ~/Library/Bundles |
| JapaneseInput.gsmenuextra | /Local/Library/MenuExtras |
| JapaneseInput.prefPane | /Local/Library/Bundles |
| im-nbime.so, immodules.cache | /Local/Library/NBIME/lib/gtk-3.0 |
| servers, nbime-start.sh | ~/Library/NBIME |

The part for GNUstep applications can also be installed for every user,
without the GTK module and azooKey. Gershwin's Build does the same with
the GNUmakefile at the top:

```sh
. /System/Library/Makefiles/GNUstep.sh
gmake && sudo -E gmake install
```

This puts the bundle in /Local/Library/Bundles and Mozc in
/Local/Library/NBIME, next to the menu and the pane. Each user then turns
it on in System Preferences > Japanese Input ("Use Japanese input"), which adds
the bundle to their GSAppKitUserBundles.

The servers used are those in the first of ~/Library/NBIME, /Local/Library/NBIME and
/usr/local/lib/nbime that has bin/nbime-start.sh (NBIMEProgramDir()).

Mozc took anthy's place. To update an earlier version, `git pull` and run
./install.sh again. A saved choice of anthy
becomes Mozc and azooKey stays; learning and the user dictionary are kept.

install.sh adds the bundle to NSGlobalDomain GSAppKitUserBundles, next to
Gershwin's own bundles. Apps load it when they next start. Menu loads
extras only when it starts: quit it, and gershwin-session starts it
again. `SystemPreferences JapaneseInput` opens the pane.

GTK apps: add a group to /System/Library/Preferences/ToolkitIntegration.plist.
Workspace and Terminal add its variables when they start native apps.

```
{
    Environment = {
        GTK_IM_MODULE = nbime;
        GTK_IM_MODULE_FILE = /Local/Library/NBIME/lib/gtk-3.0/immodules.cache;
    };
    Requires = /Local/Library/NBIME/lib/gtk-3.0/im-nbime.so;
}
```

The immodules.cache that `gmake -C gtk install` writes also lists GTK's
own modules, since GTK_IM_MODULE_FILE replaces GTK's cache.

Japanese text needs a font with kana and kanji as the GNUstep system font
(the cairo back end has no per-glyph fallback): LoginWindow sets Sarasa UI J
on a Japanese login. GNUstep also needs
GNUSTEP_STRING_ENCODING=NSUTF8StringEncoding for Japanese file names.

Undo: turn it off in the pane (or remove the bundle from
GSAppKitUserBundles), and the group from
ToolkitIntegration.plist.

### How the servers start

Each server runs under daemon(8), which starts it again 2 s after it
exits (logs: ~/Library/Logs/NBIME-*.log, pid files in /tmp/nbime-UID).
nbime-start.sh is run by the IME when it can't reach a server (at most
every 30 s; it then waits up to 3 s), and by the restart items of the pane
and the input menu. It is not a LaunchAgent yet: launchd gives graphical
logins no per-user session (nextbsd/nextbsd-userland#372).

### Settings

All in the defaults domain `org.nextbsd.NBInputMethod`, shared by every
app (shared/NBIMEShared.h lists them): Engine (mozc | azookey), Zenzai,
ZenzaiModel (small | xsmall), Punctuation, FullWidthSpace,
StartInJapanese, CommandTap, Learning, ToggleKey, ExcludedApps. A change
posts `org.nextbsd.NBInputMethod.settingsChanged`; apps apply it at once.
An app's own `NBIMEngine` default overrides Engine (the tests use it).
The mode (あ / A) is per app. `defaults write TextEdit NBIMDebug YES` logs
to ~/Library/Logs/NBInputMethod.log.

Learning is the IME's own, for both engines: the candidate chosen for a
segment reading (when it wasn't the first offered) is kept in
~/Library/NBIME/learning.plist, at most 5000 readings. The user dictionary
(~/Library/NBIME/userdict.tsv) goes into the engines (USERDICT,
PROTOCOL.md), so a registered word is found inside a sentence.

### Tests

All on a spare X server (Xvfb) with real XTest keys, not on the desktop.
The font settings need the session's fontconfig file, and the GTK
programs (the menu test starts one too) need the module:

```sh
export DISPLAY=:9 FONTCONFIG_FILE=/System/Library/Preferences/fonts.conf
export GTK_IM_MODULE=nbime GTK_IM_MODULE_FILE=/Local/Library/NBIME/lib/gtk-3.0/immodules.cache
gmake -C test && test/obj/nbimetest ~/Library/Bundles/NBInputMethod.bundle
gmake -C gtk && HOME=$(mktemp -d) NBIME_ENGINE=mozc \
    NO_AT_BRIDGE=1 DBUS_SESSION_BUS_ADDRESS=disabled: gtk/nbimegtktest
gmake -C menuextra/test && menuextra/test/obj/menuextratest \
    /Local/Library/MenuExtras/JapaneseInput.gsmenuextra gtk/nbimegtktest
gmake -C prefpane/test && prefpane/test/obj/panesnap \
    /Local/Library/Bundles/JapaneseInput.prefPane /tmp/pane
```

Run nbimetest for one engine at a time: it changes the user's settings and
learning while it runs, and puts them back at the end.

Without a D-Bus session, GTK starts dbus-launch and the AT-SPI bus for
itself, and they outlive the test: under FreeBSD's timeout(1), which waits
for every descendant, the test then seems to hang. NO_AT_BRIDGE=1 and
DBUS_SESSION_BUS_ADDRESS=disabled: keep them from starting.

### The Mozc server

nbime-mozc (server-mozc/) starts a mozc_server for itself, with its files
in ~/Library/NBIME/mozc, and turns each request into the keys of a Mozc
session. Mozc keeps no history: learning is the IME's (above).
get-mozc.sh takes mozc_server from FreeBSD's ja-mozc-server package
(amd64 and arm64), checked by its SHA-256; it runs on NextBSD as it is.
FreeBSD removes a package when a newer build comes, so unmodified copies
are in the release mozc-VERSION here.

### Languages

The menu and the pane are in English and Japanese: Localizable.strings in
their English.lproj and Japanese.lproj, and InfoPlist.strings for the
pane's name.

Engine is mozc unless azookey is chosen, and an engine that isn't
installed gives way to the one that is.

### The azooKey server

server-azookey/build.sh builds nbime-azookey with FreeBSD's swift6
(unpacked into ~/opt/swift-root, environment in ~/opt/swenv.sh) and
azooKey's llama.cpp fork built as static CPU libraries in
~/Library/NBIME/engines/azookey/llama. It expects
../../AzooKeyKanaKanjiConverter with Package.swift patched to enable the
linked llama back end on FreeBSD. The Zenzai models (zenz v3.2, CC BY-SA
4.0) go in ~/Library/NBIME/engines/azookey/models.

## License

MIT (LICENSE). The engines are their own projects: Mozc (BSD 3-Clause;
its dictionary under NAIST's license), AzooKeyKanaKanjiConverter (MIT), the zenz models (CC BY-SA 4.0).
