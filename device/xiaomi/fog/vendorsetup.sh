# Remove Pixel kernel headers Android.bp to avoid module collision with
# device/xiaomi/fog-kernel/kernel-headers during Soong analysis.
if [ -f "hardware/google/pixel/kernel_headers/Android.bp" ]; then
    rm -f hardware/google/pixel/kernel_headers/Android.bp
fi
