# CoinWise (Flutter)

Aplikasi edukasi keuangan & kripto untuk tugas akhir Pemrograman Aplikasi Mobile.
Kode ini dibuat dari desain Stitch (`stitch_coinwise_student_crypto_app`).

## Status
| Sudah ada | Menyusul (tahap berikutnya) |
|---|---|
| Semua layar sesuai desain (17 layar) | Database online + sinkronisasi (Supabase/backend) |
| Database SQLite lokal (lihat DATABASE.md), cache offline | Notifikasi harga |
| Register/login hash+salt, session, biometrik, foto profil galeri/kamera | |
| Harga kripto (CoinGecko), kurs (Frankfurter) | |
| Simulasi beli/jual + blockchain sederhana, pencatatan pengeluaran lokal | Rute di peta money changer |
| Sensor: accelerometer (goyang) + gyroscope (miring) | Data tempat bergantung pada kelengkapan OpenStreetMap |
| Mini game, chatbot AI, konversi waktu, peta (LBS) | |

Penyimpanan lokal memakai SQLite (lihat `DATABASE.md`).
Database online akan disambungkan di `lib/services/app_state.dart`.

## Cara menjalankan
1. `flutter create --org com.kelompok --project-name coinwise coinwise`
2. Salin ke folder `coinwise` hasil langkah 1: `lib/`, `assets/`, dan `pubspec.yaml` (timpa).
3. Hapus file `test/widget_test.dart` (bawaan, akan error).
4. Tambahkan izin Android dari `android_setup/AndroidManifest_tambahan.xml`.
5. Ganti `MainActivity.kt` mengikuti `android_setup/MainActivity.kt`.
6. `flutter pub get`
7. Sambungkan HP (USB debugging) lalu `flutter run`.

Dengan API key (opsional):
`flutter run --dart-define=GEMINI_KEY=kunci --dart-define=COINGECKO_KEY=kunci`
Di VS Code, konfigurasi **CoinWise (Gemini)** membaca key dari `secrets.json`
di folder proyek. Hentikan aplikasi lalu jalankan ulang konfigurasi tersebut
setelah mengubah key; hot reload tidak menerapkan perubahan `dart-define`.

## Jika error biometrik "Theme.AppCompat"
Di `android/app/src/main/res/values/styles.xml` (dan `values-night/styles.xml`),
ubah `parent` pada `LaunchTheme` dan `NormalTheme` menjadi `Theme.AppCompat.Light.NoTitleBar`.


## Database online (Supabase)
1. Buat proyek di supabase.com, lalu jalankan `supabase_schema.sql` di SQL Editor.
2. Ambil Project URL dan publishable key (Settings > API Keys).
3. Jalankan dengan:
   `flutter run --dart-define=GEMINI_KEY=... --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_KEY=sb_publishable_...`
Kode: `lib/services/supabase_service.dart` (REST) dan bagian "Sinkronisasi" di `lib/services/app_state.dart`.

## Chatbot AI
Chatbot mencoba `gemini-3.8-flash` terlebih dahulu. Jika model gagal, aplikasi
mencoba `gemini-3.5-flash-lite`. API key bisa dimasukkan melalui ikon kunci di
halaman Asisten atau diberikan melalui `--dart-define=GEMINI_KEY=...`.

## Lokasi money changer
Fitur money changer memakai GPS perangkat dan mencari tempat yang terdaftar pada OpenStreetMap melalui Overpass API dalam radius 5 km. Di Android, aplikasi meminta izin lokasi saat fitur dibuka; internet dan GPS harus aktif. Data jam buka hanya tampil bila tersedia di OpenStreetMap. Daftar tempat bukan jaminan lengkap atau real-time.

## Notifikasi
Tekan ikon lonceng di Beranda untuk mengirim notifikasi pengingat lokal. Android akan meminta izin notifikasi bila belum diberikan. Fitur ini adalah pengingat yang dipicu pengguna, bukan notifikasi perubahan harga otomatis.
