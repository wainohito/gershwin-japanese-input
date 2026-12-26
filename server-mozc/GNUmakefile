# nbime-mozc, and the mozc_server it drives (get-mozc.sh downloads it once
# and checks it). They go to Library/NBIME of the installation domain, with
# nbime-start.sh, which starts them.
include $(GNUSTEP_MAKEFILES)/common.make

# (GNUSTEP_LIBRARY has DESTDIR in it.)
NBIME = $(GNUSTEP_LIBRARY)/NBIME

all: nbime-mozc mozc/mozc_server

nbime-mozc: nbime-mozc.c
	$(CC) -O2 -Wall $(CFLAGS) -o $@ nbime-mozc.c $(LDFLAGS) -lpthread

mozc/mozc_server: get-mozc.sh
	./get-mozc.sh
	touch $@

# To new names, then renamed: the old ones may be running.
install: all
	install -d $(NBIME)/bin $(NBIME)/engines
	install -m 755 nbime-mozc $(NBIME)/bin/nbime-mozc.new
	mv -f $(NBIME)/bin/nbime-mozc.new $(NBIME)/bin/nbime-mozc
	install -m 755 ../nbime-start.sh $(NBIME)/bin/nbime-start.sh.new
	mv -f $(NBIME)/bin/nbime-start.sh.new $(NBIME)/bin/nbime-start.sh
	rm -rf $(NBIME)/engines/mozc
	cp -R mozc $(NBIME)/engines/mozc

uninstall:
	rm -rf $(NBIME)/bin/nbime-mozc $(NBIME)/engines/mozc
	[ -e $(NBIME)/bin/nbime-azookey ] || rm -f $(NBIME)/bin/nbime-start.sh
	-rmdir $(NBIME)/bin $(NBIME)/engines $(NBIME) 2>/dev/null

# What was downloaded stays until distclean.
clean:
	rm -f nbime-mozc

distclean: clean
	rm -rf mozc ja-mozc-server-*.pkg

check strings:

.PHONY: all install uninstall clean distclean check strings
