#
# Copyright (C) 2022-2025 The LineageOS Project
# Copyright (C) 2026 ArrowOS-HK Bringup for Redmi 10C (fog)
#
# SPDX-License-Identifier: Apache-2.0
#

# Inherit from those products. Most specific first.
$(call inherit-product, $(SRC_TARGET_DIR)/product/core_64_bit.mk)
$(call inherit-product, $(SRC_TARGET_DIR)/product/full_base_telephony.mk)

# ArrowOS-HK Device Flags (MUST be defined before inheriting vendor/arrow/config/common.mk)
TARGET_BOOT_ANIMATION_RES := 720
TARGET_FACE_UNLOCK_SUPPORTED := true
TARGET_USE_DOLBY ?= true
PRODUCT_GMS_CLIENTID_BASE := android-xiaomi

# Inherit ArrowOS-HK common configuration
$(call inherit-product, vendor/arrow/config/common.mk)

# Maintainer Info
DEVICE_MAINTAINER ?= Sidikkkkk
DEVICE_MAINTAINER_LINK ?= https://github.com/Sidikkkkk

# Inherit from fog device
$(call inherit-product, device/xiaomi/fog/device.mk)

PRODUCT_NAME := arrow_fog
PRODUCT_DEVICE := fog
PRODUCT_MANUFACTURER := Xiaomi
PRODUCT_BRAND := Redmi
PRODUCT_MODEL := Redmi 10C

BUILD_FINGERPRINT := Redmi/fog_global/fog:13/TKQ1.221114.001/V14.0.5.0.TGEMIXM:user/release-keys
