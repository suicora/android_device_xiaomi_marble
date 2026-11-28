# SPDX-License-Identifier: Apache-2.0
# Suicora. Pure. Fluid. Refined.
$(call inherit-product, device/xiaomi/marble/device.mk)
PRODUCT_NAME := suicora_marble
PRODUCT_DEVICE := marble
PRODUCT_BRAND := POCO
# The device's real model number, as in the stock marblein odm/vendor props (not the marketing name "POCO F5"):
# Netflix puts Build.MODEL into its device ID. This is the Indian variant; global marble is 23049PCD8G.
PRODUCT_MODEL := 23049PCD8I
PRODUCT_MANUFACTURER := Xiaomi
