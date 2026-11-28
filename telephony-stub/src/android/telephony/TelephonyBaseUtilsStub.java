/*
 * SPDX-FileCopyrightText: 2024 The LineageOS Project (design), Suicora (this copy)
 * SPDX-License-Identifier: Apache-2.0
 */

package android.telephony;

/**
 * Compatibility shim for Xiaomi's stock telephony apps.
 *
 * The stock ims.apk (org.codeaurora.ims) was modified by Xiaomi and calls
 * android.telephony.TelephonyBaseUtilsStub.isMiuiRom(). That class exists only in Xiaomi's own
 * framework.jar, so on AOSP the call fails with NoClassDefFoundError and the IMS app crashes in a
 * loop. This class answers the only question the apps ask ("is this MIUI?") with "no". It
 * contains none of Xiaomi's code. The same shim ships in LineageOS hardware/xiaomi (telephony).
 */
public class TelephonyBaseUtilsStub {
    private TelephonyBaseUtilsStub() {}

    public static boolean isMiuiRom() {
        return false;
    }
}
