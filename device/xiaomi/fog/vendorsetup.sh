# Remove Pixel kernel headers Android.bp to avoid module collision with
# device/xiaomi/fog-kernel/kernel-headers during Soong analysis.
if [ -f "hardware/google/pixel/kernel_headers/Android.bp" ]; then
    rm -f hardware/google/pixel/kernel_headers/Android.bp
fi

# Remove unused hardware/xiaomi modules that conflict with ArrowOS-HK
# (vibrator -> vendor libc++fs; megvii -> libmegface clash with ParanoidSense;
#  hidl/powershare & sensors -> unused on fog).
for unused_dir in \
    hardware/xiaomi/vibrator \
    hardware/xiaomi/megvii \
    hardware/xiaomi/hidl/powershare \
    hardware/xiaomi/sensors; do
    if [ -d "$unused_dir" ]; then
        rm -rf "$unused_dir"
    fi
done
