# Release builds on Linux. Windows uses tools/build_android.ps1 and tools/export_hd2d.ps1.
# The Android key stays outside the repository. Override with: make KEY_DIR=/path/to/apk_key
KEY_DIR ?= ../apk_key

.PHONY: apk linux windows clean clean-apk
# Every build imports into the same .godot directory.
.NOTPARALLEL:

apk:
	KEY_DIR="$(KEY_DIR)" tools/build_android.sh

linux windows:
	tools/build_desktop.sh $@

clean:
	rm -rf build/android build/linux build/windows

clean-apk:
	rm -rf build/android
	$(MAKE) apk
