# Android build on Linux. Windows uses tools/build_android.ps1.
# The key stays outside the repository. Override with: make KEY_DIR=/path/to/apk_key
KEY_DIR ?= ../apk_key

.PHONY: apk clean clean-apk

apk:
	KEY_DIR="$(KEY_DIR)" tools/build_android.sh

clean:
	rm -rf build/android

clean-apk: clean
	$(MAKE) apk
