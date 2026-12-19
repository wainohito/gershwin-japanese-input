# JapaneseInput.gsmenuextra: NBInputMethod's input menu in Gershwin's
# menu bar. gmake install puts it in /Local/Library/MenuExtras.
include $(GNUSTEP_MAKEFILES)/common.make
GNUSTEP_INSTALLATION_DOMAIN = LOCAL

BUNDLE_NAME = JapaneseInput
BUNDLE_EXTENSION = .gsmenuextra
JapaneseInput_PRINCIPAL_CLASS = NBMenuExtra
JapaneseInput_OBJC_FILES = NBMenuExtra.m Shared.m
BUNDLE_INSTALL_DIR = $(GNUSTEP_LOCAL_LIBRARY)/MenuExtras
JapaneseInput_BUNDLE_LIBS = -lgnustep-gui -lgnustep-base
ADDITIONAL_OBJCFLAGS += -I../shared -fobjc-arc

include $(GNUSTEP_MAKEFILES)/bundle.make
