# Remove Pixel kernel headers Android.bp to avoid module collision with
# device/xiaomi/fog-kernel/kernel-headers during Soong analysis.
if [ -f "hardware/google/pixel/kernel_headers/Android.bp" ]; then
    rm -f hardware/google/pixel/kernel_headers/Android.bp
fi

# Remove unused hardware/xiaomi/vibrator (depends on vendor libc++fs not in ArrowOS-HK;
# fog uses vendor.qti.hardware.vibrator.service from vendor/qcom/opensource/vibrator).
if [ -d "hardware/xiaomi/vibrator" ]; then
    rm -rf hardware/xiaomi/vibrator
fi
