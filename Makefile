# Alternative GNU Make build (useful if you're cross-compiling on Linux
# with the Haiku cross-compiler toolchain).
#
# Prerequisites on Linux:
#   - Haiku cross-compiler: https://github.com/haiku/buildtools
#   - Or use a Haiku nightly image + haikuporter
#
# On Haiku itself, just run `jam -q` or use this Makefile directly.

CXX      ?= g++
RC       ?= rc
XRES     ?= xres
MIMESET  ?= mimeset

TARGET   := SyncthingTray
SRCDIR   := src
RESDIR   := resources

SRCS     := $(SRCDIR)/main.cpp \
            $(SRCDIR)/SyncthingApp.cpp \
            $(SRCDIR)/SyncthingReplicant.cpp

CXXFLAGS := -std=c++17 -O2 -Wall -Wextra \
            -I$(SRCDIR)
LDFLAGS  := -lbe -ltracker -ltranslation

OBJS     := $(SRCS:.cpp=.o)

.PHONY: all clean install

all: $(RESDIR)/syncthing.rsrc $(TARGET)

$(RESDIR)/syncthing.rsrc: $(RESDIR)/syncthing.rdef
	$(RC) -o $@ $<

$(TARGET): $(OBJS)
	$(CXX) -o $@ $(OBJS) $(LDFLAGS)
	$(XRES) -o $@ $(RESDIR)/syncthing.rsrc
	$(MIMESET) -f $@

$(SRCDIR)/%.o: $(SRCDIR)/%.cpp
	$(CXX) $(CXXFLAGS) -c -o $@ $<

install: all
	install -d $(DESTDIR)/boot/system/apps/
	install -m 755 $(TARGET) $(DESTDIR)/boot/system/apps/
	install -d $(DESTDIR)/boot/system/data/syncthing/
	# Optionally install launch_daemon config:
	install -d $(DESTDIR)/boot/system/data/launch/
	install -m 644 launch/syncthing $(DESTDIR)/boot/system/data/launch/

clean:
	rm -f $(OBJS) $(TARGET) $(RESDIR)/syncthing.rsrc
