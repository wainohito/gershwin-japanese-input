# JapaneseInput.prefPane: NBInputMethod's settings in System Preferences.
# gmake install puts it in /Local/Library/Bundles, where System
# Preferences looks for panes.
include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = JapaneseInput
BUNDLE_EXTENSION = .prefPane
BUNDLE_INSTALL_DIR = $(GNUSTEP_LIBRARY)/Bundles
JapaneseInput_PRINCIPAL_CLASS = JapaneseInputPane
JapaneseInput_OBJC_FILES = JapaneseInputPane.m Shared.m
JapaneseInput_RESOURCE_FILES = JapaneseInput.png
JapaneseInput_LANGUAGES = English Japanese
JapaneseInput_LOCALIZED_RESOURCE_FILES = Localizable.strings InfoPlist.strings
JapaneseInput_BUNDLE_LIBS = -lPreferencePanes -lgnustep-gui -lgnustep-base
ADDITIONAL_OBJCFLAGS += -I../shared -fobjc-arc

include $(GNUSTEP_MAKEFILES)/bundle.make
