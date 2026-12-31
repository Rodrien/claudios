APP_NAME    := Claudios
BUNDLE_DIR  := $(APP_NAME).app
SPRITES_SRC := Resources/sprites
DIST_DIR    := dist

# ARCHS: empty builds for this Mac only. CI sets ARCHS="arm64 x86_64" for a
# universal binary (Touch Bar Macs span Intel and Apple silicon).
ARCHS        ?=
SWIFT_FLAGS  := -c release $(foreach a,$(ARCHS),--arch $(a))
# VERSION / BUILD_NUMBER: stamped into Info.plist when set (release builds).
VERSION      ?=
BUILD_NUMBER ?=

PLISTBUDDY  := /usr/libexec/PlistBuddy

.PHONY: all build bundle sign run dist demo showcase check-version clean

all: sign

build:
	swift build $(SWIFT_FLAGS)

bundle: build
	rm -rf $(BUNDLE_DIR)
	mkdir -p $(BUNDLE_DIR)/Contents/MacOS
	mkdir -p $(BUNDLE_DIR)/Contents/Resources
	cp Info.plist $(BUNDLE_DIR)/Contents/Info.plist
	cp "$$(swift build $(SWIFT_FLAGS) --show-bin-path)/$(APP_NAME)" $(BUNDLE_DIR)/Contents/MacOS/$(APP_NAME)
	@if [ -d $(SPRITES_SRC) ] && [ "$$(ls -A $(SPRITES_SRC) 2>/dev/null)" ]; then \
		cp -R $(SPRITES_SRC) $(BUNDLE_DIR)/Contents/Resources/; \
	fi
	cp Resources/AppIcon.icns Resources/touchbar-icon.png $(BUNDLE_DIR)/Contents/Resources/
	@if [ -n "$(VERSION)" ]; then \
		$(PLISTBUDDY) -c "Set :CFBundleShortVersionString $(VERSION)" $(BUNDLE_DIR)/Contents/Info.plist; \
	fi
	@if [ -n "$(BUILD_NUMBER)" ]; then \
		$(PLISTBUDDY) -c "Set :CFBundleVersion $(BUILD_NUMBER)" $(BUNDLE_DIR)/Contents/Info.plist; \
	fi

sign: bundle
	codesign --sign - --force --deep $(BUNDLE_DIR)
	@echo "Built $(BUNDLE_DIR) — run: open $(BUNDLE_DIR)"

run: sign
	./$(BUNDLE_DIR)/Contents/MacOS/$(APP_NAME)

check-version:
	@test -n "$(VERSION)" || { echo "usage: make dist VERSION=1.2.3 [ARCHS=\"arm64 x86_64\"]"; exit 1; }

# Downloadable installers: a drag-to-Applications DMG and a zip, with stable
# file names so releases/latest/download/Claudios.dmg always points at the newest.
dist: check-version sign
	rm -rf $(DIST_DIR)
	mkdir -p $(DIST_DIR)/dmg
	ditto $(BUNDLE_DIR) $(DIST_DIR)/dmg/$(BUNDLE_DIR)
	ln -s /Applications $(DIST_DIR)/dmg/Applications
	hdiutil create -volname "$(APP_NAME) $(VERSION)" -srcfolder $(DIST_DIR)/dmg \
		-fs HFS+ -format UDZO -ov $(DIST_DIR)/$(APP_NAME).dmg
	rm -rf $(DIST_DIR)/dmg
	ditto -c -k --sequesterRsrc --keepParent $(BUNDLE_DIR) $(DIST_DIR)/$(APP_NAME).zip
	cd $(DIST_DIR) && shasum -a 256 $(APP_NAME).dmg $(APP_NAME).zip > SHA256SUMS.txt
	@echo "Installers in $(DIST_DIR)/:" && ls -lh $(DIST_DIR)

clean:
	rm -rf .build $(BUNDLE_DIR) $(DIST_DIR)

# The README's animation, drawn from the app's sprites. Needs ffmpeg.
# See assets/RECORDING.md.
DEMO_DIR     := .build/demo
DEMO_SOURCES := scripts/make-demo.swift $(addprefix Sources/Clawd/,SpriteFrames.swift ClawdHead.swift \
                Hat.swift Headgear.swift Outfit.swift Preferences.swift)
demo:
	mkdir -p $(DEMO_DIR)
	swiftc -O -parse-as-library -o $(DEMO_DIR)/make-demo $(DEMO_SOURCES)
	$(DEMO_DIR)/make-demo . $(DEMO_DIR)/frames.bgra
	ffmpeg -v error -y -f rawvideo -pixel_format bgra -video_size 1200x540 -framerate 20 -i $(DEMO_DIR)/frames.bgra \
		-filter_complex "split[a][b];[a]palettegen=stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
		assets/demo.gif
	rm $(DEMO_DIR)/frames.bgra

# GIFs of the newer Clawds (assets/new-clawds.gif, colours.gif, playtime.gif),
# drawn from the app's sprites. No ffmpeg needed. See assets/RECORDING.md.
SHOWCASE_DIR     := .build/showcase
SHOWCASE_SOURCES := scripts/make-showcase.swift $(addprefix Sources/Clawd/,SpriteFrames.swift ClawdHead.swift \
                    Hat.swift Headgear.swift Outfit.swift Preferences.swift WalkingLegs.swift ClawdColor.swift \
                    MascotPlay.swift ClawdState.swift)
showcase:
	mkdir -p $(SHOWCASE_DIR)
	swiftc -O -parse-as-library -o $(SHOWCASE_DIR)/make-showcase $(SHOWCASE_SOURCES)
	$(SHOWCASE_DIR)/make-showcase .
