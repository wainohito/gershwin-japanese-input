# Japanese input for GNUstep applications: the input method, its input
# menu, its System Preferences pane, and Mozc, the conversion engine.
#
#   gmake && sudo -E gmake install      for every user, in /Local
#   ./install.sh                        for yourself, and more (README)
#
# Gershwin's Build uses this file. Then turn it on in System Preferences >
# Japanese Input. Not built here: gtk/ (Firefox and other GTK
# applications), which install.sh adds where GTK 3 is, and
# server-azookey/ (a second engine).
include $(GNUSTEP_MAKEFILES)/common.make

# Build takes the name and the kind of what it built from these: bundles,
# with nothing to launch.
BUNDLE_NAME = JapaneseInput
BUNDLE_EXTENSION = .bundle

SUBPROJECTS = server-mozc frontend menuextra prefpane

include $(GNUSTEP_MAKEFILES)/aggregate.make
