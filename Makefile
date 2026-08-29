.PHONY: app test preflight notarize clean

ifneq (,$(wildcard /Applications/Xcode.app/Contents/Developer))
DEVELOPER_DIR ?= /Applications/Xcode.app/Contents/Developer
export DEVELOPER_DIR
else ifneq (,$(wildcard /Applications/Xcode-beta.app/Contents/Developer))
DEVELOPER_DIR ?= /Applications/Xcode-beta.app/Contents/Developer
export DEVELOPER_DIR
endif

app:
	./scripts/preflight.sh
	./scripts/package.sh

test:
	./scripts/preflight.sh
	swift test --disable-sandbox

preflight:
	./scripts/preflight.sh

notarize:
	./scripts/notarize.sh

clean:
	swift package clean
	rm -rf dist
