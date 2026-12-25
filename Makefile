.PHONY: build run test test-linux coverage widget-docs format lint lint-scripts release release-native install notarize dist xcodeproj xcode clean

SWIFT_SOURCES = Sources App Tests scripts Package.swift
# Without a Swift toolchain (Linux), format and lint run in Docker.
SWIFT_FORMAT = $(if $(shell command -v swift),swift,scripts/docker-swift.sh) format

build:        ## Debug build + .app bundle
	scripts/build-app.sh --debug

run:          ## Build and launch
	scripts/run.sh

test:         ## Run unit tests
	swift test

test-linux:   ## Run the tests that don't need a Mac, in Docker
	scripts/docker-swift.sh --portable-tests

coverage:     ## Run unit tests and print line coverage per module
	swift test --enable-code-coverage
	scripts/coverage.py "$$(swift test --show-codecov-path)"

widget-docs:  ## Regenerate the settings tables in docs/widgets.md from the widget schemas
	OPENDOCK_UPDATE_WIDGET_DOCS=1 swift test --filter WidgetDocsTests

format:       ## Format Swift sources in place (swift-format, per .swift-format)
	$(SWIFT_FORMAT) --in-place --recursive --parallel $(SWIFT_SOURCES)

lint:         ## Fail on formatting or lint warnings, as CI does
	$(SWIFT_FORMAT) lint --strict --recursive --parallel $(SWIFT_SOURCES)
	/usr/bin/python3 scripts/lint-effects.py # Xcode's Python, whatever is first in PATH

lint-scripts: ## Check shell scripts and workflows (needs shellcheck and actionlint)
	shellcheck $$(git ls-files '*.sh')
	actionlint

release:      ## Optimized universal (arm64 + x86_64) build + .app bundle
	scripts/build-app.sh

release-native: ## Optimized build for this Mac's architecture only
	scripts/build-app.sh --native

install:      ## Universal build, back up and replace /Applications/OpenDock.app, relaunch
	scripts/install-app.sh

notarize:     ## Notarize + staple build/OpenDock.app (see RELEASING.md)
	scripts/notarize.sh build/OpenDock.app

dist:         ## Zip build/OpenDock.app + SHA-256 into build/dist
	scripts/package-app.sh

xcodeproj:    ## Generate App/OpenDock.xcodeproj from App/project.yml (needs XcodeGen)
	scripts/xcodeproj.sh

xcode:        ## Generate the Xcode project and open it
	scripts/xcodeproj.sh --open

clean:
	rm -rf .build .build-linux build App/OpenDock.xcodeproj
