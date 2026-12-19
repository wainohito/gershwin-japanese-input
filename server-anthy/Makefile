# Build on the Gershwin VM. ANTHY is the anthy-unicode prefix (FreeBSD 15
# package ja-anthy-unicode): include/anthy-unicode-1.0, lib.
ANTHY ?= /usr/local
# gmake's default CC is cc, which NextBSD lacks.
ifeq ($(origin CC),default)
CC = clang
endif
CFLAGS += -O2 -Wall -I$(ANTHY)/include/anthy-unicode-1.0
LDFLAGS += -L$(ANTHY)/lib -Wl,-rpath,$(ANTHY)/lib
LDLIBS += -lanthy-unicode -lanthydic-unicode -lpthread

nbime-anthy: nbime-anthy.c
	$(CC) $(CFLAGS) -o $@ nbime-anthy.c $(LDFLAGS) $(LDLIBS)

clean:
	rm -f nbime-anthy
