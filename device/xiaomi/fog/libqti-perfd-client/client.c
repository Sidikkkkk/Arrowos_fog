/*
 * Copyright (C) 2021-2024 The LineageOS Project
 *
 * SPDX-License-Identifier: Apache-2.0
 */

#define LOG_TAG "libqti-perfd-client"

#include <log/log.h>
#include <stdint.h>

void perf_get_feedback(void) {}

int perf_hint(int hint, const char* pkg, int duration, int type) {
    (void)hint;
    (void)pkg;
    (void)duration;
    (void)type;
    return 233;
}

int perf_lock_acq(int handle, int duration, int arg3[], int arg4) {
    ALOGI("perf_lock_acq: handle: %d, duration: %d, arg3[0]: %d, arg4: %d", handle, duration,
          arg3 ? arg3[0] : 0, arg4);
    return handle ? handle : 233;
}

void perf_lock_cmd(void) {}

int perf_lock_rel(int handle) {
    ALOGI("perf_lock_rel: handle: %d", handle);
    return handle ? handle : 233;
}

void perf_lock_use_profile(void) {}
