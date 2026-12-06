.DEFAULT_GOAL := help

APP_NAME := SkillsHub
BUILD_DIR := .build/release
DIST_DIR := dist
APP_BUNDLE := $(DIST_DIR)/$(APP_NAME).app
INSTALL_DIR := /Applications

.PHONY: help build release run run-fg test app install clean

help: ## 显示常用指令帮助
	@echo "Skills Hub 常用指令："
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  make %-10s %s\n", $$1, $$2}'

build: ## 编译 Debug 版本
	swift build --product $(APP_NAME)

release: ## 编译 Release 版本
	swift build -c release --product $(APP_NAME)

run: app ## 打包并启动 SkillsHub.app（不阻塞终端）
	@open "$(APP_BUNDLE)"

run-fg: ## 在当前终端前台直接运行 Debug 版本（Ctrl+C 退出）
	swift run $(APP_NAME)

test: ## 运行全部核心单元测试 (SkillsHubSelfTest)
	swift run SkillsHubSelfTest

app: release ## 打包为可双击运行的 dist/SkillsHub.app（关闭 App Sandbox）
	@rm -rf "$(APP_BUNDLE)"
	@mkdir -p "$(APP_BUNDLE)/Contents/MacOS" "$(APP_BUNDLE)/Contents/Resources"
	@cp "$(BUILD_DIR)/$(APP_NAME)" "$(APP_BUNDLE)/Contents/MacOS/$(APP_NAME)"
	@if [ -f "Resources/AppIcon.icns" ]; then cp "Resources/AppIcon.icns" "$(APP_BUNDLE)/Contents/Resources/AppIcon.icns"; fi
	@printf '%s\n' \
		'<?xml version="1.0" encoding="UTF-8"?>' \
		'<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
		'<plist version="1.0">' \
		'<dict>' \
		'	<key>CFBundleDevelopmentRegion</key>' \
		'	<string>zh_CN</string>' \
		'	<key>CFBundleExecutable</key>' \
		'	<string>$(APP_NAME)</string>' \
		'	<key>CFBundleIconFile</key>' \
		'	<string>AppIcon</string>' \
		'	<key>CFBundleIdentifier</key>' \
		'	<string>com.lhqs.SkillsHub</string>' \
		'	<key>CFBundleInfoDictionaryVersion</key>' \
		'	<string>6.0</string>' \
		'	<key>CFBundleName</key>' \
		'	<string>Skills Hub</string>' \
		'	<key>CFBundlePackageType</key>' \
		'	<string>APPL</string>' \
		'	<key>CFBundleShortVersionString</key>' \
		'	<string>0.3.0</string>' \
		'	<key>CFBundleVersion</key>' \
		'	<string>1</string>' \
		'	<key>LSMinimumSystemVersion</key>' \
		'	<string>14.0</string>' \
		'	<key>NSHighResolutionCapable</key>' \
		'	<true/>' \
		'</dict>' \
		'</plist>' > "$(APP_BUNDLE)/Contents/Info.plist"
	@echo "已生成 $(APP_BUNDLE)"

install: app ## 安装 SkillsHub.app 到 /Applications
	@rm -rf "$(INSTALL_DIR)/$(APP_NAME).app"
	@cp -R "$(APP_BUNDLE)" "$(INSTALL_DIR)/$(APP_NAME).app"
	@echo "已安装到 $(INSTALL_DIR)/$(APP_NAME).app"

clean: ## 清理构建缓存与打包产物
	swift package clean
	rm -rf "$(DIST_DIR)"
