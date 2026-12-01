# Panduan: BaPoin & Kasir (Sagana) jadi aplikasi

Kedua proyek sekarang sudah berupa PWA lengkap (manifest, ikon, service worker, bisa offline).
Ada dua cara menjadikannya aplikasi.

## Cara 1 - Pasang langsung (paling cepat, tanpa APK)
1. Deploy ke Vercel seperti biasa (https wajib).
2. Android (Chrome): menu ⋮ -> "Pasang aplikasi" / "Tambahkan ke layar utama".
3. iPhone (Safari): Bagikan -> "Tambah ke Layar Utama".
Hasilnya muncul di layar utama dengan ikon sendiri dan tampil layar penuh tanpa address bar.

## Cara 2 - File APK / AAB (untuk dibagikan atau Play Store)
Memakai PWABuilder, gratis, tidak perlu Android Studio:
1. Buka https://www.pwabuilder.com
2. Masukkan URL Vercel (contoh https://bapoin.vercel.app) -> Start.
3. Pilih **Package for stores -> Android** -> isi nama paket
   (contoh `com.ilham.bapoin` dan `com.ilham.kasir`) -> Generate.
4. Unduh ZIP hasilnya. Di dalamnya ada `.apk` (untuk dipasang langsung)
   dan `.aab` (untuk Google Play), plus file `signing.keystore` dan `assetlinks.json`.
   **Simpan keystore baik-baik**; tanpanya aplikasi tidak bisa di-update.
5. Agar address bar Chrome hilang di APK, taruh `assetlinks.json` di
   `.well-known/assetlinks.json` pada web Anda (buat folder `.well-known` di repo,
   lalu push ke Vercel).
6. Pasang `.apk` di HP (izinkan "Install dari sumber tidak dikenal").

Catatan:
- Biaya akun Google Play Developer sekali bayar US$25 (hanya jika mau di Play Store).
- BaPoin: login Google lewat popup bisa berbeda perilakunya di dalam APK; coba dulu di HP.
  Domain `xxx.vercel.app` harus tetap ada di Firebase -> Authorized domains.
- Kasir: setiap pembaruan `index.html`, naikkan nomor versi cache di `sw.js`
  (sekarang `kasir-v12`), APK otomatis ikut ter-update karena memuat web yang sama.
