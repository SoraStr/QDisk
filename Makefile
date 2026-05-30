.PHONY: build release test run clean iconset

APP_NAME  = QDisk
EXEC_NAME = QDiskApp
ICON_PNG  = icon.png
ICON_ICNS = icon.icns
ICONSET   = icon.iconset
PLIST     = Info.plist

build: $(ICON_ICNS)
	swift build -c release
	# Create app bundle
	mkdir -p "$(APP_NAME).app/Contents/MacOS"
	mkdir -p "$(APP_NAME).app/Contents/Resources"
	cp -f "$(shell swift build -c release --show-bin-path)/$(EXEC_NAME)" "$(APP_NAME).app/Contents/MacOS/"
	cp -f "$(ICON_ICNS)" "$(APP_NAME).app/Contents/Resources/"
	cp -f "$(PLIST)" "$(APP_NAME).app/Contents/"
	cp -f $(APP_NAME).app/Contents/MacOS/$(EXEC_NAME) ./$(EXEC_NAME)
	@echo "→ $(APP_NAME).app (ready)"
	@echo "→ ./$(EXEC_NAME) (standalone)"

$(ICON_ICNS): $(ICON_PNG)
	@echo "Generating $(ICON_ICNS)..."
	mkdir -p "$(ICONSET)"
	cp "$(ICON_PNG)" /tmp/icon_src.png
	sips -z 16  16   /tmp/icon_src.png --out "$(ICONSET)/icon_16x16.png"
	sips -z 32  32   /tmp/icon_src.png --out "$(ICONSET)/icon_32x32.png"
	sips -z 128 128  /tmp/icon_src.png --out "$(ICONSET)/icon_128x128.png"
	sips -z 256 256  /tmp/icon_src.png --out "$(ICONSET)/icon_256x256.png"
	sips -s format jpeg -s formatOptions 50 "$(ICONSET)/icon_128x128.png" --out /tmp/icon_jpg.jpg
	sips -s format png /tmp/icon_jpg.jpg --out "$(ICONSET)/icon_128x128.png"
	sips -s format jpeg -s formatOptions 50 "$(ICONSET)/icon_256x256.png" --out /tmp/icon_jpg.jpg
	sips -s format png /tmp/icon_jpg.jpg --out "$(ICONSET)/icon_256x256.png"
	iconutil -c icns "$(ICONSET)" -o "$(ICON_ICNS)"
	rm -f /tmp/icon_src.png /tmp/icon_jpg.jpg

release: build

test:
	swift test

run: build
	open "$(APP_NAME).app"

clean:
	rm -rf $(APP_NAME).app
	rm -f $(EXEC_NAME)
	rm -rf $(ICONSET)
	rm -f $(ICON_ICNS)
	swift package clean
