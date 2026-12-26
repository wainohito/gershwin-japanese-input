#!/bin/sh
# Builds NBInputMethod and installs it for the current user of a Gershwin
# desktop (on NextBSD), from this tree:
#   ~/Library/Bundles             NBInputMethod.bundle (the IME in GNUstep apps)
#   /Local/Library/MenuExtras     JapaneseInput.gsmenuextra (the input menu)
#   /Local/Library/Bundles        JapaneseInput.prefPane (System Preferences)
#   /Local/Library/NBIME/lib      im-nbime.so (GTK 3 apps), when GTK 3 is there
#   ~/Library/NBIME               Mozc and nbime-start.sh; azooKey too when
#                                 it was built here (see README)
# and enables the IME in every GNUstep app (NSGlobalDomain
# GSAppKitUserBundles). The /Local parts use sudo when /Local/Library is
# not writable.
set -e
cd "$(dirname "$0")"
if [ -z "$GNUSTEP_MAKEFILES" ]; then
	. /System/Library/Makefiles/GNUstep.sh
fi
SUDO=
[ -w /Local/Library ] || SUDO="sudo -E"

gmake -C frontend >/dev/null
gmake -C frontend install GNUSTEP_INSTALLATION_DOMAIN=USER >/dev/null
echo "frontend: installed in ~/Library/Bundles"
for d in menuextra prefpane; do
	gmake -C $d >/dev/null
	$SUDO gmake -C $d install GNUSTEP_INSTALLATION_DOMAIN=LOCAL >/dev/null
	echo "$d: installed"
done
if pkg-config --exists gtk+-3.0 2>/dev/null; then
	gmake -C gtk >/dev/null
	$SUDO gmake -C gtk install PREFIX=/Local/Library/NBIME >/dev/null
	echo "gtk: installed in /Local/Library/NBIME/lib/gtk-3.0"
else
	echo "gtk: skipped (no gtk+-3.0)"
fi

# The servers: Mozc, and azooKey when it was built here (README).
N=$HOME/Library/NBIME/bin
P=server-azookey/.build/out/Products/Release-freebsd-x86_64
if gmake -C server-mozc >/dev/null; then
	gmake -C server-mozc install GNUSTEP_INSTALLATION_DOMAIN=USER >/dev/null
	# anthy's server, before Mozc took its place.
	rm -f "$N/nbime-anthy"
	echo "Mozc: installed in $N"
	if [ -x $P/nbime-azookey ]; then
		install -m 755 $P/nbime-azookey "$N/"
		# azooKey finds its dictionary in resource bundles beside it.
		for b in $P/*.bundle; do
			rm -rf "$N/$(basename "$b")"
			cp -R "$b" "$N/"
		done
		echo "azooKey: installed in $N"
	elif [ -x "$N/nbime-azookey" ]; then
		echo "azooKey: not built here; the one in $N stays"
	fi
	sh "$N/nbime-start.sh" restart
else
	echo "Mozc: could not be built or downloaded (see above); servers that are installed stay"
fi

# Every GNUstep app of this user loads the IME (NSGlobalDomain), except
# those in the ExcludedApps setting. Gershwin lists its own bundles there
# too (GershwinBehaviors.bundle), so ours is added to the list.
B=$HOME/Library/Bundles/NBInputMethod.bundle
cur=$(defaults read NSGlobalDomain GSAppKitUserBundles 2>/dev/null | tr -d '\n' | sed -n "s/^NSGlobalDomain GSAppKitUserBundles //p" | sed "s/^'//; s/'\$//" || true)
case "$cur" in
*NBInputMethod.bundle*) ;;
""|"()") defaults write NSGlobalDomain GSAppKitUserBundles "(\"$B\")" ;;
"("*")")
	echo "GSAppKitUserBundles was: $cur"
	defaults write NSGlobalDomain GSAppKitUserBundles "$(printf '%s' "$cur" | sed "s|)\$|, \"$B\")|")" ;;
*) echo "NSGlobalDomain GSAppKitUserBundles is $cur: add $B to it by hand" ;;
esac
echo "enabled in every GNUstep app; apps pick it up when they next start"
echo "quit Menu to load the input menu (gershwin-session starts it again)"
echo "GTK apps: see README (ToolkitIntegration.plist)"
