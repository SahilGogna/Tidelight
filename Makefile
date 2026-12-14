CXX := xcrun clang++
CXXFLAGS := -std=c++17 -O3 -fobjc-arc -Wall -Wextra -Wno-unused-parameter -mmacosx-version-min=13.0 -ISources
FRAMEWORKS := -framework AppKit -framework Foundation -framework MetalKit -framework Metal -framework QuartzCore -framework CoreGraphics -framework ImageIO -framework UniformTypeIdentifiers
ENGINE := Sources/Renderer.mm Sources/Scene.mm Sources/Wildlife.mm
ASSETS := Sources/Shared.h Sources/Ocean.metal Artwork/Daylight.png Artwork/Sunset.png Artwork/Moonrise.png
HEADERS := Sources/Shared.h Sources/Scene.h Sources/Renderer.h
.PHONY: all frame
all: app frame
Build/Resources/.ready: $(ASSETS)
	mkdir -p Build/Resources
	cp $(ASSETS) Build/Resources
	touch $@
frame: Build/frame Build/Resources/.ready
Build/frame: Tools/Frame.mm Tools/Demonstration.h $(ENGINE) $(HEADERS)
	mkdir -p Build
	$(CXX) $(CXXFLAGS) $(ENGINE) Tools/Frame.mm $(FRAMEWORKS) -o $@

Build/Tidelight.icns: Tools/Icon.mm
	mkdir -p Build/Tidelight.iconset
	$(CXX) $(CXXFLAGS) Tools/Icon.mm -framework AppKit -framework Foundation -o Build/icon
	Build/icon Build/Tidelight.iconset
	iconutil -c icns -o $@ Build/Tidelight.iconset

APP_SOURCES := Sources/App.mm Sources/Display.mm Sources/Controls.mm $(ENGINE)
APP_HEADERS := $(HEADERS) Sources/Controls.h Sources/Display.h
APP := ../Tidelight.app
CHECK := Build/Test.app

define bundle
	mkdir -p $(1)/Contents/MacOS $(1)/Contents/Resources
	cp Info.plist $(1)/Contents/
	$(if $(3),plutil -replace CFBundleIdentifier -string $(3) $(1)/Contents/Info.plist)
	cp $(ASSETS) Build/Tidelight.icns $(1)/Contents/Resources/
	cp $(2) $(1)/Contents/MacOS/Tidelight
	codesign --force --sign - $(1)
	codesign --verify --deep --strict $(1)
endef

.PHONY: app test-app
app: Build/Tidelight Build/Tidelight.icns $(ASSETS) Info.plist
	$(call bundle,$(APP),Build/Tidelight)
test-app: Build/DesktopCheck Build/Tidelight.icns $(ASSETS) Info.plist
	$(call bundle,$(CHECK),Build/DesktopCheck,local.sahil.tidelight.tests)
Build/Tidelight: $(APP_SOURCES) $(APP_HEADERS)
	mkdir -p Build
	$(CXX) $(CXXFLAGS) -arch arm64 -arch x86_64 $(APP_SOURCES) $(FRAMEWORKS) -o $@
Build/DesktopCheck: $(APP_SOURCES) $(APP_HEADERS) Tests/Desktop.inc
	mkdir -p Build
	$(CXX) $(CXXFLAGS) -DTL_TESTING $(APP_SOURCES) $(FRAMEWORKS) -o $@
.PHONY: test
test: Build/SceneTests
	Build/SceneTests
Build/SceneTests: Tests/SceneTests.mm Sources/Scene.mm Sources/Wildlife.mm Sources/Scene.h Sources/Shared.h
	mkdir -p Build
	$(CXX) $(CXXFLAGS) Tests/SceneTests.mm Sources/Scene.mm Sources/Wildlife.mm -framework Foundation -o $@
