PROJECT := ColimaGUI.xcodeproj
SCHEME := ColimaGUI
DERIVED_DATA := build/DerivedData
XCODEBUILD := xcodebuild -project $(PROJECT) -scheme $(SCHEME) -derivedDataPath $(DERIVED_DATA)

.PHONY: build release test format clean

build:
	$(XCODEBUILD) -configuration Debug build

release:
	$(XCODEBUILD) -configuration Release build
	@echo "Built: $(DERIVED_DATA)/Build/Products/Release/ColimaGUI.app"

test:
	cd ColimaKit && swift test

format:
	xcrun swift format --in-place --recursive --configuration .swift-format \
		ColimaGUI ColimaGUIAgent ColimaKit/Package.swift ColimaKit/Sources ColimaKit/Tests

clean:
	$(XCODEBUILD) -configuration Debug clean
	$(XCODEBUILD) -configuration Release clean
	cd ColimaKit && swift package clean
