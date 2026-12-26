# JapaneseInput.gsmenuextra: NBInputMethod's input menu in Gershwin's
# menu bar. gmake install puts it in Library/MenuExtras of
# the installation domain (/Local).
include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = JapaneseInput
BUNDLE_EXTENSION = .gsmenuextra
JapaneseInput_PRINCIPAL_CLASS = NBMenuExtra
JapaneseInput_OBJC_FILES = NBMenuExtra.m Shared.m
BUNDLE_INSTALL_DIR = $(GNUSTEP_LIBRARY)/MenuExtras
JapaneseInput_LANGUAGES = English Japanese
JapaneseInput_LOCALIZED_RESOURCE_FILES = Localizable.strings
JapaneseInput_BUNDLE_LIBS = -lgnustep-gui -lgnustep-base
ADDITIONAL_OBJCFLAGS += -I../shared -fobjc-arc

include $(GNUSTEP_MAKEFILES)/bundle.make
