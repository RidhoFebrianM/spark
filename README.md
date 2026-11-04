# SPARK — Sistem Pemesanan Area Rapat Kepri

Aplikasi mobile (Flutter) pemesanan ruang rapat PT PLN Indonesia Power UBP Kepri, dengan backend Supabase/PostgreSQL.
**Dokumentasi utama: [`PROJECT_DOCUMENTATION.md`](PROJECT_DOCUMENTATION.md)** (arsitektur, setup, deployment, hasil audit).
Kebutuhan produk: [`prd.md`](prd.md). Status pekerjaan: [`tasks/TASKS.md`](tasks/TASKS.md).

## Struktur

```
lib/                    Aplikasi Flutter (feature-first)
supabase/migrations/    Schema, RLS, RPC — sumber kebenaran aturan booking
supabase/seed.sql       Data DEV saja (jangan dijalankan di staging/production)
supabase/tests/         Test database (aturan bisnis + konkurensi)
docs/                   Audit, rencana, arsitektur, ERD, keputusan teknis, testing
```

## Prasyarat

- Flutter 3.47+ (Dart 3.13+). Di mesin pengembangan saat ini Flutter ada di `C:\flutter\bin` (tambahkan ke PATH).
- Docker (untuk test database).
- Android SDK / Xcode untuk build perangkat.
- Project Supabase: production memakai Supabase Cloud `spark-demo` (lihat `PROJECT_DOCUMENTATION.md` §21).

## Menjalankan

```bash
flutter pub get

# Test database (PostgreSQL 16 di Docker)
bash supabase/tests/run.sh

# Test & analisis Flutter
flutter analyze
flutter test

# Aplikasi: buat env/development.json dari .env.example, lalu
flutter run --dart-define-from-file=env/development.json
```

Tanpa konfigurasi, aplikasi menampilkan layar "Konfigurasi aplikasi belum lengkap" (tidak ada data contoh).

### Preview bentuk HP di VS Code (tanpa emulator)

Di web dengan `APP_ENV=development`, aplikasi ditampilkan dalam bingkai ponsel (`lib/app/phone_frame.dart`); build staging/production tampil layar penuh.

```bash
npx supabase start -x vector,edge-runtime,imgproxy,logflare   # backend lokal (port 553xx)
flutter build web --dart-define-from-file=env/development.json
cd build/web && python -m http.server 8080 --bind 127.0.0.1
```

Di VS Code: `Ctrl+Shift+P` → **Simple Browser: Show** → `http://127.0.0.1:8080`.
Akun demo **hanya di Supabase lokal** (dibuat manual, bukan dari seed): `karyawan@spark.local`, `approver@spark.local`, `fasilitas@spark.local`, sandi `spark12345`. Akun ini tidak ada di production.

## Setup backend (project Supabase baru)

1. **Matikan sign-up publik** (Authentication → Sign In / Providers). Akun dibuat admin.
2. Terapkan migration: `supabase link --project-ref <ref>` lalu `supabase db push`.
3. Hanya untuk development: jalankan `supabase/seed.sql`.
4. Buat super admin pertama di Authentication → Users (isi `full_name` di user metadata), lalu:
   `insert into user_roles (user_id, role) values ('<uuid>', 'super_admin');`
   Akun berikutnya dibuat dari aplikasi (Kelola Akun → Edge Function `create-user`).
5. Isi `env/<env>.json` dengan URL dan **publishable/anon key** saja. Service-role key tidak boleh masuk aplikasi atau repo.

## Keputusan yang masih menunggu konfirmasi

Lihat `docs/IMPLEMENTATION_PLAN.md` §4 dan `PROJECT_DOCUMENTATION.md` §23.
