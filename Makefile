BUNDLE_ID ?= io.github.yoswiroon.clipnoir
SIGN_IDENTITY ?=
UNIVERSAL ?= 0
INSTALL_DIR ?= /Applications
export INSTALL_DIR
export CLANG_MODULE_CACHE_PATH := $(CURDIR)/.build/clang-module-cache
export SWIFTPM_MODULECACHE_OVERRIDE := $(CURDIR)/.build/swift-module-cache

SWIFT_FLAGS = --disable-sandbox --cache-path .build/cache --config-path .build/config --security-path .build/security
SWIFT_RESOURCES = Clipnoir_Clipnoir.bundle
BUNDLE_ENV = BUNDLE_ID='$(BUNDLE_ID)' SIGN_IDENTITY='$(SIGN_IDENTITY)' $(if $(filter-out undefined,$(origin BUILD_NUMBER)),BUILD_NUMBER='$(BUILD_NUMBER)')

.PHONY: build test app release install uninstall run bench dev clean cert-status
build:
	swift build $(SWIFT_FLAGS)

TEST_DEVELOPER_DIR := $(shell xcode-select -p)
TEST_FRAMEWORKS := $(TEST_DEVELOPER_DIR)/Library/Developer/Frameworks
# Xcode's SwiftPM locates Swift Testing itself. Only the CLT layout needs these paths.
ifneq ($(wildcard $(TEST_FRAMEWORKS)),)
TEST_CLT_FLAGS := -Xswiftc -F"$(TEST_FRAMEWORKS)" \
	-Xswiftc -plugin-path -Xswiftc "$(TEST_DEVELOPER_DIR)/usr/lib/swift/host/plugins/testing" \
	-Xlinker -F"$(TEST_FRAMEWORKS)" -Xlinker -rpath -Xlinker "$(TEST_FRAMEWORKS)" \
	-Xlinker -rpath -Xlinker "$(TEST_DEVELOPER_DIR)/Library/Developer/usr/lib"
endif

test:
	swift test $(SWIFT_FLAGS) --disable-xctest --enable-swift-testing $(TEST_CLT_FLAGS)
app:
ifeq ($(UNIVERSAL),1)
	swift build $(SWIFT_FLAGS) -c release --triple arm64-apple-macosx26.0
	swift build $(SWIFT_FLAGS) -c release --triple x86_64-apple-macosx26.0
	mkdir -p build
	lipo -create "$$(swift build $(SWIFT_FLAGS) -c release --triple arm64-apple-macosx26.0 --show-bin-path)/Clipnoir" "$$(swift build $(SWIFT_FLAGS) -c release --triple x86_64-apple-macosx26.0 --show-bin-path)/Clipnoir" -output build/Clipnoir-universal
	$(BUNDLE_ENV) scripts/bundle.sh build/Clipnoir-universal "$$(swift build $(SWIFT_FLAGS) -c release --triple arm64-apple-macosx26.0 --show-bin-path)/$(SWIFT_RESOURCES)"
else
	swift build $(SWIFT_FLAGS) -c release
	$(BUNDLE_ENV) scripts/bundle.sh .build/release/Clipnoir .build/release/$(SWIFT_RESOURCES)
endif
release:
	scripts/release.sh
install: app
	scripts/install.sh "$$INSTALL_DIR"
uninstall: export BUNDLE_ID := $(BUNDLE_ID)
uninstall:
	scripts/uninstall.sh
run: app
	open build/Clipnoir.app
dev:
	scripts/devcmd.sh $(ARGS)
bench:
	scripts/bench-panel.sh $(N)
clean:
	rm -rf .build build

cert-status:
	scripts/signing-cert.sh status
