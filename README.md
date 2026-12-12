# ArrowOS-HK (`arrow-13.1_ext`) Bringup for Xiaomi Redmi 10C (`fog`)

Project bringup lengkap untuk compile dan flash **ArrowOS-HK** (Android 13 / `arrow-13.1_ext`) pada **Xiaomi Redmi 10C / Redmi 10 India / Redmi 10 Power** (`fog` / `rain` / `wind` — Qualcomm SM6225 / `bengal`).

- **ROM Source**: [ArrowOS-HK](https://github.com/ArrowOS-HK) (`arrow-13.1_ext` — ThemePicker, Sharpener, LMOFreeform, Arrow Control Center, optional Lunaris Dolby)
- **Default Build**: **Vanilla** (`ARROW_GAPPS=false`), Prebuilt Kernel 4.19 (`sdcardfs`)
- **Base Trees**:
  - Device Tree (sudah diadaptasi ke ArrowOS-HK): [`device/xiaomi/fog`](./device/xiaomi/fog) (berbasis `alternoegraha/device_xiaomi_fog` `thirteen-oss`)
  - Vendor Blobs: `alternoegraha/vendor_xiaomi_fog` (`thirteen`)
  - Prebuilt Kernel 4.19: `alternoegraha/device_xiaomi_fog-kernel` (`prebuilt-with-sdcardfs`)
  - Hardware HALs: `LineageOS/android_hardware_xiaomi` (`lineage-20`)

---

## 1. Spesifikasi VPS / PC Linux yang Dibutuhkan

| Komponen | Minimal (Cukup) | Rekomendasi Nyaman |
| :--- | :--- | :--- |
| **Arsitektur & OS** | Linux `x86_64` (Ubuntu 22.04 LTS) | Linux `x86_64` (Ubuntu 22.04 LTS) |
| **RAM** | **16 GB** + **Swap 24 GB** (auto-setup oleh `setup_vps.sh`) | 32 GB+ |
| **CPU** | **4 vCPU** (clean build ~4–7 jam) | 8–16 vCPU (clean build ~1.5–3 jam) |
| **Storage (KRUSIAL!)** | **250–300 GB free NVMe/SSD** | 350–400 GB NVMe/SSD |

> **Catatan VPS 16GB / 4 Core**: RAM 16GB + 4 core **CUKUP** selama:
> 1. **Disk minimal 250–300 GB free** (jangan beli VPS 16GB yang disknya cuma 100–160GB!).
> 2. **Swap 24 GB aktif** + `_JAVA_OPTIONS="-Xmx6g"` (keduanya sudah diurus otomatis oleh `scripts/setup_vps.sh` dan `build.sh`).

---

## 2. Adaptasi yang Sudah Dilakukan untuk ArrowOS-HK

1. **`arrow_fog.mk` & `AndroidProducts.mk`**: Mengganti `lineage_fog.mk` & `vendor/lineage/config/common_full_phone.mk` menjadi `vendor/arrow/config/common.mk` dengan target lunch `arrow_fog-{user,userdebug,eng}`.
2. **Prebuilt Kernel Fix untuk `vendor/arrow/build/tasks/kernel.mk`**: Menambahkan `TARGET_FORCE_PREBUILT_KERNEL := true`, `TARGET_PREBUILT_KERNEL := $(KERNEL_PATH)/Image`, `TARGET_KERNEL_CONFIG := vendor/fog-perf_defconfig`, dan `TARGET_KERNEL_VERSION := 4.19`, serta menghapus copy rule duplikat di `device.mk`. Ini mencegah error fatal `"NO KERNEL CONFIG"` di build system ArrowOS-HK.
3. **ArrowOS GApps Partition Sizing**: Memperbaiki `BoardConfig.mk` agar membaca `ARROW_GAPPS` (selain `WITH_GMS`) untuk alokasi `PARTITION_RESERVED_SIZE`.
4. **Cleanup Overlay Non-ArrowOS**: Menghapus `LineageSDKFog` (`lineageos.platform`) dan `ApertureFog` (`org.lineageos.aperture`) yang tidak ada di ArrowOS-HK, serta menambahkan `Camera2` & `CameraGo` ke `persist.vendor.camera.privapp.list`.
5. **Local Manifest Aman (`local_manifests/fog.xml`)**: Memakai remote terpisah (`fog-github`) agar tidak bentrok dengan remote `lineage` milik `arrow_hk_ext.xml`, serta mem-pin kernel ke branch `prebuilt-with-sdcardfs` (Android 13).
6. **Prebuilt Kernel Modules (`vendor-modules`)**: `device.mk` otomatis menyalin semua modul kernel (`qca_cld3_wlan.ko`, `audio_*.ko`, `exfat.ko`, `modules.*`) dari `device/xiaomi/fog-kernel/vendor-modules` ke `/vendor/lib/modules` agar Wi-Fi, Audio, dan exFAT langsung berfungsi saat boot.
7. **Fix Modul ArrowOS-HK**: Mengganti `AntHalService-Soong` (khusus LineageOS) menjadi `AntHalService` sesuai `ArrowOS/android_external_ant-wireless_ant_service`, serta memverifikasi `libpiex_shim` (`hardware/arrow/compat`), `android.hardware.usb@1.0-service.basic` (`hardware/arrow/interfaces`), `disable_configstore`, dan `bootctrl@1.2` tersedia di source ArrowOS-HK.
8. **Pixel Kernel Header Clash Fix**: `vendorsetup.sh` & `build.sh` otomatis menghapus `hardware/google/pixel/kernel_headers/Android.bp` agar tidak bentrok dengan `device/xiaomi/fog-kernel/kernel-headers`.

---

## 3. Cara Compile di ServerHive (via Termux) — Direkomendasikan!

ServerHive sudah pre-installed 99% tools AOSP, otomatis berjalan di sesi **Byobu** (aman walau Termux ditutup), dan tidak butuh `sudo`. **Jangan jalankan `scripts/setup_vps.sh` di ServerHive.**

```bash
# 1. Login SSH dari Termux:
ssh username@server.serverhive.com -p <PORT>

# 2. Set Git identity & Git Cookies (WAJIB agar tidak kena HTTP 429 dari Google):
git config --global user.name "Sidikkkkk"
git config --global user.email "Sidikkkkk@users.noreply.github.com"
# Lalu buka https://android.googlesource.com -> Generate Password -> paste script cookie-nya di sini

# 3. Clone repo ini dan jalankan build (ServerHive mode otomatis aktif, tanpa flag -j):
git clone https://github.com/Sidikkkkk/Arrowos_fog.git
cd Arrowos_fog
SERVERHIVE=1 UPLOAD_GOFILE=1 ./build.sh
```
> **Tips Termux di ServerHive:** Untuk keluar tanpa mematikan build, tekan `Vol Up + 6` (detach Byobu) atau tutup Termux langsung — **jangan ketik `exit` / `Ctrl+D`**.

---

## 4. Cara Compile di VPS Biasa / Linux PC

```bash
# 1. Clone project bringup ini di VPS Ubuntu 22.04
git clone https://github.com/Sidikkkkk/Arrowos_fog.git
cd Arrowos_fog

# 2. Install dependencies, repo tool, dan auto-setup Swap 24GB (untuk VPS 16GB)
chmod +x build.sh scripts/setup_vps.sh
./scripts/setup_vps.sh

# 3. Jalankan build di dalam tmux (agar tidak putus kalau SSH disconnect)
tmux new -s arrow
./build.sh
```

### Opsi Kustomisasi Build

```bash
# Default (Vanilla + arrow-13.1_ext + userdebug):
./build.sh

# Vanilla + Lunaris Dolby:
TARGET_USE_DOLBY=true ./build.sh

# Varian GApps + Dolby:
ARROW_GAPPS=true TARGET_USE_DOLBY=true ./build.sh

# Rebuild cepat tanpa repo sync ulang:
SKIP_SYNC=1 ./build.sh

# Build di mount point disk terpisah (misal volume NVMe /mnt/build):
ROM_DIR=/mnt/build/arrow-13.1_ext CCACHE_DIR=/mnt/build/ccache ./build.sh
```

File hasil compile akan berada di `$ROM_DIR/out/target/product/fog/`:
- `Arrow-v13.1_ext-fog-YYYYMMDD-vanilla.zip` (ROM flashable)
- `boot.img`, `vendor_boot.img`, `dtbo.img`
- `SHA256SUMS.txt`

---

## 5. Cara Flash ke Redmi 10C (`fog` / `rain` / `wind`)

> **PERINGATAN**: Backup semua data penting terlebih dahulu! Clean flash WAJIB format data.

### Prasyarat
- Bootloader sudah **Unlock (UBL)**
- Firmware dasar sudah **MIUI 14 / Android 13 Global (`V14.0.x.0.TGEMIXM`)** atau minimal Android 13 firmware untuk `fog` (jika masih MIUI 13/A11/A12, flash firmware MIUI 14 `fog` dulu agar modem/vendor/fingerprint/kamera normal!).

### Metode A — Lewat Custom Recovery (OrangeFox / TWRP untuk `fog`)
1. Copy `Arrow-v13.1_ext-fog-*-vanilla.zip` ke MicroSD / USB OTG (atau pakai `adb sideload`).
2. Masuk ke OrangeFox / TWRP (`Power + Vol Up`).
3. **Wipe**: Dalvik / ART Cache, Cache, Data (atau langsung lanjut Format Data di akhir).
4. **Flash ROM**: Install `Arrow-v13.1_ext-fog-*-vanilla.zip`.
   - *(Karena `fog` adalah perangkat Virtual A/B, jika ingin install GApps/Magisk setelah ROM, **reboot ke Recovery dulu** agar slot aktif berpindah, baru flash addon).*
5. **Format Data**: Pilih **Format Data** -> ketik `yes` (WAJIB untuk clean flash pertama kali agar tidak bootloop karena enkripsi FBE).
6. **Reboot System**.

### Metode B — Lewat Fastboot + Arrow/AOSP Recovery (`adb sideload`)
1. Masuk ke Fastboot (`Power + Vol Down`) dan sambungkan ke PC.
2. Flash boot & vendor_boot hasil build:
   ```bash
   fastboot flash boot boot.img
   fastboot flash vendor_boot vendor_boot.img
   fastboot flash dtbo dtbo.img
   fastboot reboot recovery
   ```
3. Di Recovery: pilih **Factory Reset -> Format data / factory reset**.
4. Pilih **Apply Update -> Apply from ADB**, lalu di PC jalankan:
   ```bash
   adb sideload Arrow-v13.1_ext-fog-YYYYMMDD-vanilla.zip
   ```
5. Selesai -> **Reboot system now**.
