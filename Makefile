BUILD_DIR := .build
APP := $(BUILD_DIR)/TinyClash.app

.DEFAULT_GOAL := build
.PHONY: build run clean

build:
	./scripts/build-app.sh

run: build
	open $(APP)

clean:
	rm -rf $(BUILD_DIR)
