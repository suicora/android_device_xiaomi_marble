# Google services for Suicora, taken from Evolution-X/vendor_gms (branch cnb) checked out at vendor/gms.
# PIN: vendor_gms 1a649b7d69e8061f5a9e8fd19347543e58c5b49a (2026-11-16, "gms: Bring back AmbientStreaming"); LFS objects from
# gitea.com/Evolution-X/blobs. See FEATURES.md. Curated: NOT gms_mini wholesale, because that tier carries Pixel-only parts
# (Pixel Launcher, Pixel Setup Wizard, Tycho, Pixel support sysconfig) that need Evolution X's SystemUI/Settings/framework forks.
# Kept: AOSP Launcher3, SystemUI, Settings, Provision. WebView: Chrome-Stub and WebViewGoogle-Stub OVERRIDE AOSP's webview, so WebViewGoogle (Trichrome) provides it; the provider is registered in overlay/MarbleFrameworks/res/xml/config_webview_packages.xml. Each Google app below OVERRIDES its AOSP counterpart
# (Dialer, messaging, Contacts, DeskClock, Calendar, Gallery2) through LOCAL_OVERRIDES_PACKAGES in its Android.mk.
# Switch off with SUICORA_WITH_GMS := false (device.mk).

DISABLE_DEXPREOPT_CHECK := true

# Google's APKs are presigned prebuilts. The <uses-library> lists in vendor/gms's Android.mk files (pinned, not edited) do not
# exactly match each APK's manifest (seen: GoogleContacts, GoogleDialer, Photos, DeskClock, DynamiteModulesC), and
# manifest_check.py turns that into a build error. This is AOSP's documented product-level switch; it only skips that check.
# It is inside the SUICORA_WITH_GMS switch, so a build without Google services keeps the strict check.
PRODUCT_BROKEN_VERIFY_USES_LIBRARIES := true

# Play services core (APEX + its dynamite modules), Play Store, Services Framework, provisioning helpers
PRODUCT_PACKAGES += \
    com.google.android.gmssystem.prodvic \
    PrebuiltGmsCoreVic_AdsDynamite \
    PrebuiltGmsCoreVic_CronetDynamite \
    PrebuiltGmsCoreVic_DynamiteLoader \
    PrebuiltGmsCoreVic_DynamiteModulesA \
    PrebuiltGmsCoreVic_DynamiteModulesC \
    PrebuiltGmsCoreVic_GoogleCertificates \
    PrebuiltGmsCoreVic_MapsDynamite \
    PrebuiltGmsCoreVic_MeasurementDynamite \
    AndroidPlatformServices \
    MlkitBarcodeUIPrebuilt \
    TfliteDynamitePrebuilt \
    VisionBarcodePrebuilt \
    Phonesky \
    GoogleServicesFramework \
    FilesPrebuilt \
    LatinIMEGooglePrebuilt \
    PartnerSetupPrebuilt \
    ConfigUpdater

# Apps that replace the AOSP ones
PRODUCT_PACKAGES += \
    GoogleDialer \
    com.google.android.dialer.support \
    PrebuiltBugle \
    GoogleContacts \
    PrebuiltDeskClockGoogle_76060331 \
    CalendarGooglePrebuilt \
    Photos \
    Chrome \
    Chrome-Stub \
    TrichromeLibrary \
    TrichromeLibrary-Stub \
    WebViewGoogle \
    WebViewGoogle-Stub

# Permission, sysconfig and certificate files these apps depend on
PRODUCT_PACKAGES += \
    default_permissions_allowlist \
    split-permissions-google \
    privapp-permissions-google-p \
    privapp-permissions-google \
    privapp-permissions-google-se \
    allowed_apex_com.google.android.gmssystem \
    google-hiddenapi-package-whitelist \
    google-initial-package-stopped-states \
    google-install-constraints-package-allowlist \
    google-staged-installer-whitelist \
    google-system-apps-update-ownership \
    google \
    google_build \
    gms_fsverity_cert \
    play_store_fsi_cert \
    preferred_apps_google

PRODUCT_ARTIFACT_PATH_REQUIREMENT_ALLOWED_LIST += \
    system/etc/permissions/privapp-permissions-google.xml

# LOG, not enforce: a priv-app asking for a permission that is not allowlisted must not abort system_server at boot.
# Evolution X ships the same setting. Tighten after the first clean boot (see KNOWN_ISSUES).
PRODUCT_PRODUCT_PROPERTIES += ro.control_privapp_permissions=log
PRODUCT_PRODUCT_PROPERTIES += ro.com.google.clientidbase=android-xiaomi

# Hide the AOSP Files and Search launcher icons (Files by Google replaces the first; no Google app is shipped)
PRODUCT_COPY_FILES += \
    device/xiaomi/marble/sysconfig/suicora-hide-aosp-apps.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/sysconfig/suicora-hide-aosp-apps.xml
