TARGET := iphone:clang:latest:15.0
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = WeChatSpy
WeChatSpy_FILES = Tweak.x
WeChatSpy_CFLAGS = -fobjc-arc -Wno-unused-function
WeChatSpy_FRAMEWORKS = Foundation UIKit

include $(THEOS_MAKE_PATH)/tweak.mk
