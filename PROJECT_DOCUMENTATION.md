# SPARK — Dokumentasi Proyek

**SPARK — Sistem Pemesanan Area Rapat Kepri**, PT PLN Indonesia Power UBP Kepri.

Dokumen ini adalah referensi utama proyek. Isinya menggambarkan kode **sebagaimana adanya** pada audit 2026-10-24. Hal yang belum diverifikasi ditandai jelas. Dokumen lain yang masih berguna: `prd.md` (kebutuhan produk), `docs/` (keputusan teknis, ERD, rencana), `tasks/TASKS.md` (status pekerjaan).

> Tidak ada nilai rahasia di dokumen ini. File rahasia hanya disebut namanya.

---

## Daftar isi

1. [Gambaran proyek](#1-gambaran-proyek)
2. [Tujuan aplikasi dan fitur utama](#2-tujuan-aplikasi-dan-fitur-utama)
3. [Teknologi dan kebutuhan runtime](#3-teknologi-dan-kebutuhan-runtime)
4. [Arsitektur sistem](#4-arsitektur-sistem)
5. [Struktur direktori](#5-struktur-direktori)
6. [File penting dan tanggung jawabnya](#6-file-penting-dan-tanggung-jawabnya)
7. [Instalasi dan setup](#7-instalasi-dan-setup)
8. [Variabel lingkungan dan konfigurasi](#8-variabel-lingkungan-dan-konfigurasi)
9. [Arsitektur dan setup database](#9-arsitektur-dan-setup-database)
10. [Migrasi dan seeding](#10-migrasi-dan-seeding)
11. [Menjalankan aplikasi](#11-menjalankan-aplikasi)
12. [Build aplikasi](#12-build-aplikasi)
13. [Test dan pemeriksaan kualitas](#13-test-dan-pemeriksaan-kualitas)
14. [Route aplikasi dan endpoint API](#14-route-aplikasi-dan-endpoint-api)
15. [Autentikasi, role, dan hak akses](#15-autentikasi-role-dan-hak-akses)
16. [Logika bisnis dan alur kerja penting](#16-logika-bisnis-dan-alur-kerja-penting)
17. [Layanan eksternal dan integrasi](#17-layanan-eksternal-dan-integrasi)
18. [Tugas terjadwal dan proses latar belakang](#18-tugas-terjadwal-dan-proses-latar-belakang)
19. [Pertimbangan keamanan](#19-pertimbangan-keamanan)
20. [Pertimbangan performa](#20-pertimbangan-performa)
21. [Deployment](#21-deployment)
22. [Troubleshooting](#22-troubleshooting)
23. [Keterbatasan dan masalah yang belum selesai](#23-keterbatasan-dan-masalah-yang-belum-selesai)
24. [Temuan audit dan tingkat keparahan](#24-temuan-audit-dan-tingkat-keparahan)
25. [Ringkasan pembersihan kode](#25-ringkasan-pembersihan-kode)
26. [Hasil test](#26-hasil-test)
27. [Rekomendasi pengembangan](#27-rekomendasi-pengembangan)
28. [Instruksi pemeliharaan untuk AI agent berikutnya](#28-instruksi-pemeliharaan-untuk-ai-agent-berikutnya)

---

## 1. Gambaran proyek

SPARK adalah aplikasi pemesanan ruang rapat untuk karyawan UBP Kepri. Aplikasi ditulis dengan **Flutter** dan saat ini dipakai sebagai **web app (PWA)** di Vercel. Backend-nya **Supabase** (Auth, PostgREST, PostgreSQL, Edge Functions).

| Hal | Nilai |
|---|---|
| Status | Production sejak 2026-10-23 (dipakai klien) |
| URL production | https://spark-demo-eosin.vercel.app |
| Backend production | Supabase Cloud, project `spark-demo` (region ap-southeast-1) |
| Platform yang dirilis | Web/PWA. Folder `android/` dan `ios/` ada, tetapi build perangkat belum pernah dibuat (lihat §23). |
| Bahasa UI | Indonesia; semua waktu ditampilkan dalam WIB (UTC+7) |

## 2. Tujuan aplikasi dan fitur utama

Tujuan: karyawan bisa melihat ketersediaan ruangan, mengajukan pemesanan beserta kebutuhan rapat, dan admin bisa menyetujui serta mengelola ruangan dan akun. Database mencegah jadwal bentrok, termasuk saat banyak orang memesan bersamaan.

**Karyawan (`employee`)**
- Login dengan email + kata sandi (tidak ada pendaftaran mandiri).
- **Beranda**: rapat berikutnya, statistik (hari ini / mendatang / menunggu), menu cepat, dan cek ketersediaan ruangan. Akun pegawai (tanpa peran admin) versi ringkas: hanya tombol utama (Pesan Ruang/Mobil/Ajukan Dinas) dan statistik; tanpa rapat berikutnya, menu cepat, jadwal terdekat, dan cek ketersediaan.
- **Jadwal**: timeline harian per ruangan. Pemesanan orang lain hanya tampil sebagai "terisi", tanpa judul.
- **Pesan Ruang**: formulir 8 langkah (informasi rapat → peserta & metode → pilih ruangan → pengaturan tempat → multimedia → konsumsi (maksimal 2 kali penyajian) → penjemputan tamu → review & kirim).
- **Pemesanan**: daftar aktif dan riwayat; detail; batalkan; ubah jadwal (ruangan sama).
- **Dinas** (`/dinas`): satu orang mengajukan perjalanan dinas (mis. UBP Kepri ↔ PLTU Tanjung Balai Karimun) untuk seluruh rombongan. Anggota diisi manual oleh pengaju (nama + jabatan/unit opsional), karena tidak semua pegawai punya akun; pengaju otomatis jadi anggota pertama. (Backend tetap mendukung anggota berakun via `profile_id`, tetapi UI tidak lagi memilih dari daftar akun — permintaan pengguna 2026-11-17.) Disetujui super admin seperti pemesanan mobil. Tujuan dipilih dari daftar (PLTU Tanjung Balai Karimun, UBP Kepri). Opsi **Perlu penjemputan** + lokasi dipilih dari daftar pelabuhan (Tanjung Balai Karimun, Sri Bintan Pura, Tanjung Uban); jam jemput = jam berangkat; kolom `pickup_location`, null = tidak dijemput. **Nomor HP** wajib untuk pengaju saja, opsional untuk anggota lain (dicek server, 8–15 angka bila diisi; kolom `official_trip_members.phone`). Daftar tujuan & pelabuhan ada di `trip_pages.dart`. Super admin punya **Laporan Dinas** (`/admin/laporan-dinas`): dinas disetujui per periode tanggal berangkat, rekap per tujuan + rincian (anggota, nomor HP, penjemputan), unduh PDF/Excel/CSV.
- **Notifikasi** di aplikasi dan **notifikasi HP** (Web Push) yang bisa diaktifkan dari Profil.
- **Download aplikasi** (pasang PWA ke layar utama).
- **Absensi QR** (untuk pemesan rapat yang sudah disetujui): tampilkan QR di proyektor atau bagikan link/gambar QR; peserta (termasuk tamu eksternal tanpa akun) memindai dan mengisi nama, jabatan, perusahaan; daftar hadir terlihat di detail pemesanan dan bisa diunduh sebagai **PDF berkop PLN Indonesia Power**.

**Super admin (`super_admin`)** — semua fitur karyawan, ditambah:
- **Persetujuan**: setujui/tolak pengajuan (alasan wajib saat menolak). Satu persetujuan juga menyetujui semua permintaan (penataan, multimedia, konsumsi, penjemputan).
- **Kelola Ruangan**: ubah data ruangan, fasilitas, aktif/nonaktif, partisi UBP A/B boleh bersamaan atau tidak, dan penutupan (maintenance).
- **Kelola Akun**: buat akun; hapus akun (akun yang punya riwayat pemesanan dinonaktifkan, bukan dihapus — lihat §16).
- **Laporan Pemakaian Ruang**: rekap per pengguna (jumlah rapat, total jam, ruangan) untuk periode yang dipilih, dengan unduhan CSV.

## 3. Teknologi dan kebutuhan runtime

| Komponen | Versi / catatan (diverifikasi di mesin pengembangan) |
|---|---|
| Flutter | 3.47.7 stable, Dart 3.13.5 (`pubspec.yaml`: `sdk: ^3.13.5`). Di mesin ini ada di `C:\flutter\bin` dan **tidak** ada di PATH. |
| State management | `flutter_riverpod` ^3.4.3, tanpa code generation |
| Routing | `go_router` ^18.1.1 (hash URL di web: `/#/beranda`) |
| Backend client | `supabase_flutter` ^2.18.3 |
| Lainnya | `intl` ^0.20.3, `flutter_localizations`, `qr_flutter` ^4.1.0 (QR di layar), `pdf` ^3.13.1 (daftar hadir) |
| Database | PostgreSQL (Supabase). Test lokal memakai `postgres:16-alpine`. |
| Edge Functions | Deno (Supabase Edge Runtime), `npm:@supabase/supabase-js@2`, `npm:web-push@3.6.7` |
| Supabase CLI | dipanggil lewat `npx --yes supabase@2.121.0` (tidak terpasang global) |
| Node.js | 22.17.1 (untuk `npx` dan Vercel CLI) |
| Vercel CLI | 59.10.0 |
| Docker Desktop | 29.2.0 (test database dan Supabase lokal) |

## 4. Arsitektur sistem

```
Flutter web/PWA (Riverpod + GoRouter)                 Supabase
  presentation (pages/widgets)                        ├─ Auth: email + kata sandi, sign-up publik mati
        │                                             ├─ PostgREST: SELECT tabel, dibatasi RLS
  data/*_repository.dart ───────── HTTPS ───────────▶ ├─ RPC (security definer): SATU-SATUNYA jalur tulis booking
        │  (semua error → AppFailure)                 ├─ PostgreSQL: constraint, exclusion, trigger, audit
  web/index.html (JS: PWA, push, unduh CSV)           └─ Edge Functions: create-user, delete-user, send-push
  web/sw.js (service worker push)                            ▲
                                                             │ pg_net (trigger notifikasi → send-push)
```

Prinsip utama: **database adalah sumber kebenaran.** Ketersediaan, konflik jadwal, hak akses, dan transisi status diputuskan di PostgreSQL (RLS + RPC + exclusion constraint). Flutter hanya memvalidasi input agar nyaman dipakai, lalu menampilkan pesan dari server.

Hubungan modul:
- Halaman (`presentation/`) hanya membaca provider Riverpod dan memanggil repository.
- Repository (`data/`) memanggil Supabase dan mengubah semua exception menjadi `AppFailure` (`lib/core/app_failure.dart`). Pesan server berformat `KODE: pesan` ditampilkan apa adanya; error lain diganti pesan umum agar detail internal tidak bocor.
- `lib/core/*_web.dart` / `*_stub.dart` adalah jembatan ke JavaScript di `web/index.html` (install PWA, push, unduh file), dipilih dengan conditional import.
- Waktu: database menyimpan `timestamptz`; Flutter mengonversi jam dinding WIB dengan offset tetap +7 (`lib/core/jakarta_time.dart`).

## 5. Struktur direktori

```
lib/
  main.dart                    Inisialisasi env, Supabase, ProviderScope (retry otomatis dimatikan)
  app/                         app.dart, router.dart, home_shell.dart, theme.dart, phone_frame.dart
  core/                        env, AppFailure, waktu WIB, widget bersama, jembatan JS (install/push/download)
  features/
    auth/                      login, profil pengguna, AuthRepository
    dashboard/                 Beranda
    schedule/                  Jadwal (timeline)
    rooms/                     ketersediaan, Kelola Ruangan, RoomsRepository
    bookings/                  formulir pesan, daftar, detail, persetujuan, BookingsRepository
    notifications/             notifikasi di aplikasi + Web Push
    profile/                   halaman Profil
    accounts/                  Kelola Akun (buat/hapus) — satu file
    reports/                   Laporan Pemakaian Ruang + CSV
    attendance/                Absensi QR: kartu & layar QR, PDF daftar hadir
test/                          Unit & widget test Flutter
supabase/
  config.toml                  Konfigurasi Supabase lokal (port 553xx)
  migrations/                  5 migrasi SQL (skema, RLS, RPC, push)
  functions/                   create-user, delete-user, send-push (Deno)
  seed.sql                     Data DEV saja
  tests/                       Test database (Docker) + test konkurensi
web/                           index.html (JS jembatan), hadir.html (form absensi publik), sw.js, manifest.json, ikon
scripts/setup_push.sh          Setup sekali jalan notifikasi HP di production
env/                           Konfigurasi & rahasia (di-gitignore) — lihat §8
docs/                          Arsitektur lama, ERD, keputusan teknis, rencana, testing
tasks/TASKS.md                 Status task
android/, ios/                 Proyek platform Flutter (belum pernah di-build)
```

## 6. File penting dan tanggung jawabnya

| File | Tanggung jawab |
|---|---|
| `lib/main.dart` | Menampilkan `MissingConfigApp` jika env kosong; inisialisasi Supabase; bingkai HP hanya untuk web `APP_ENV=development`. |
| `lib/app/router.dart` | Semua route, redirect login, halaman "tidak ditemukan". |
| `lib/app/home_shell.dart` | Sidebar (layar ≥1024 px) atau bottom nav "liquid" (HP); sinkron push per pengguna. |
| `lib/core/app_failure.dart` | Pemetaan error Postgrest/Function/Auth/jaringan ke pesan aman. |
| `lib/core/jakarta_time.dart` | Konversi dan format waktu WIB. |
| `lib/core/widgets.dart` | `StatusBadge`, `MessageView`, `AsyncSection` (loading/error/data), `SectionTitle`, `askReason`, `showSnack`. |
| `lib/features/auth/data/auth_repository.dart` | Login, logout (melepas langganan push perangkat), profil + role. |
| `lib/features/bookings/data/bookings_repository.dart` | Query pemesanan (milik sendiri, menunggu persetujuan, detail, laporan) dan semua RPC booking. |
| `lib/features/bookings/domain/booking_draft.dart` | Data formulir → parameter RPC `create_booking`. |
| `lib/features/rooms/data/rooms_repository.dart` | Ketersediaan, jadwal, ruangan, fasilitas, penutupan. |
| `lib/features/accounts/accounts.dart` | Daftar akun, buat akun, hapus/nonaktifkan akun (Edge Functions). |
| `lib/features/reports/usage_report_page.dart` | Rekap per pengguna, format durasi, pembuat CSV (dengan perlindungan CSV injection). |
| `lib/features/notifications/push.dart` | Status & aktivasi notifikasi HP, simpan langganan. |
| `web/index.html` | Fungsi JS `sparkInstall`, `sparkIsStandalone`, `sparkPushStatus`, `sparkEnablePush`, `sparkPushSubscription`, `sparkDownload`; VAPID **public** key. |
| `web/hadir.html` | Form absensi publik (HTML+JS ringan, tanpa Flutter). Memanggil RPC `attendance_info` & `submit_attendance`. Berisi URL + publishable key Supabase lokal dan production (publik), dipilih dari hostname. |
| `lib/features/attendance/attendance_section.dart` | Kartu "Absensi rapat" di detail pemesanan, layar QR besar, salin link, unduh gambar QR. |
| `lib/features/attendance/attendance_pdf.dart` | PDF A4 "Daftar Hadir Rapat" dengan kop PLN Indonesia Power (`assets/images/logo_pln_ip.png`). |
| `web/sw.js` | Menampilkan notifikasi push dan membuka halaman terkait saat diketuk. |
| `web/flutter_bootstrap.js` | Sengaja **tidak** memuat service worker bawaan Flutter agar `sw.js` memegang scope root. |
| `supabase/migrations/20261022000001_core_schema.sql` | Tabel, enum, helper `private.*`, trigger slot, validasi, RPC booking, RLS, grant. |
| `supabase/migrations/20261022000002_room_schedule.sql` | RPC `room_schedule` (jadwal tanpa membocorkan detail orang lain). |
| `supabase/migrations/20261023000003_admin_approves_all.sql` | Persetujuan sekaligus untuk semua permintaan; notifikasi admin saat ada pengajuan. |
| `supabase/migrations/20261023000004_two_catering_servings.sql` | Konsumsi maksimal 2 penyajian (`sequence` 1–2). |
| `supabase/migrations/20261023000005_web_push.sql` | Tabel `push_subscriptions`, RPC simpan/hapus, trigger `pg_net` → `send-push`. |
| `supabase/migrations/20261025000006_attendance_qr.sql` | Kode QR per pemesanan, kolom jabatan/perusahaan, RPC publik absensi. |
| `supabase/functions/create-user/index.ts` | Membuat akun (hanya super admin aktif). |
| `supabase/functions/delete-user/index.ts` | Menghapus akun atau menonaktifkan + memblokir login bila punya riwayat. |
| `supabase/functions/send-push/index.ts` | Mengirim Web Push; dipanggil trigger DB dengan shared secret. |
| `supabase/tests/run.sh` | Menjalankan seluruh test database di container sekali pakai. |

## 7. Instalasi dan setup

Prasyarat: Flutter 3.47+ (Dart 3.13+), Docker Desktop (untuk test DB/Supabase lokal), Node.js (untuk `npx`).

```bash
# Windows: Flutter tidak ada di PATH di mesin ini
export PATH="/c/flutter/bin:$PATH"        # Git Bash
# $env:Path = "C:\flutter\bin;$env:Path"  # PowerShell

flutter pub get
```

Buat file konfigurasi dari `.env.example` (format JSON, lihat §8), misalnya `env/development.json`.

Backend lokal (opsional, untuk pengembangan tanpa menyentuh production):

```bash
npx --yes supabase@2.121.0 start -x vector,imgproxy,logflare   # API di http://127.0.0.1:55321
npx --yes supabase@2.121.0 migration up --local                 # terapkan migrasi yang belum ada
```

`supabase start` pada database baru otomatis menjalankan migrasi dan `seed.sql`. Akun demo lokal (`karyawan@`, `approver@`, `fasilitas@spark.local`) dibuat manual dan **tidak ada di production**.

## 8. Variabel lingkungan dan konfigurasi

**Konfigurasi aplikasi** (build-time, `--dart-define-from-file=env/<env>.json`, dibaca di `lib/core/env.dart`):

| Kunci | Isi |
|---|---|
| `APP_ENV` | `development` \| `staging` \| `production`. `development` di web menampilkan bingkai HP. |
| `SUPABASE_URL` | URL project Supabase |
| `SUPABASE_PUBLISHABLE_KEY` | Publishable/anon key (memang publik; keamanan dijamin RLS) |

**File di `env/` (semua di-gitignore kecuali yang disebut):**

| File | Isi (nilai tidak ditulis di sini) |
|---|---|
| `env/development.json` | Konfigurasi aplikasi → Supabase lokal |
| `env/staging.json` | Konfigurasi aplikasi → Supabase Cloud `spark-demo` (dipakai untuk build production) |
| `env/cloud-db.secret.json` | Kata sandi database cloud (`db_password`) |
| `env/admin-credentials.secret.json` | Email & kata sandi super admin production |
| `env/push.secret.env` | `VAPID_SUBJECT`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `PUSH_WEBHOOK_SECRET` |
| `env/push_public_key.txt` | VAPID public key (publik, tidak di-gitignore) |

**Secret Edge Function** (Supabase → Edge Functions → Secrets): `VAPID_SUBJECT`, `VAPID_PUBLIC_KEY`, `VAPID_PRIVATE_KEY`, `PUSH_WEBHOOK_SECRET`. `SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` disediakan otomatis oleh Supabase.

**Vault** (database): `spark_project_url`, `spark_push_secret` — dibaca trigger notifikasi.

**Kebijakan booking** disimpan di tabel `booking_policies` (bukan di kode): `approval_required`, `min_lead_minutes` (30), `max_advance_days` (60), `min_duration_minutes` (30), `max_duration_minutes` (480), `pending_expiry_hours` (24), `cancel_min_minutes_before` (0), `reschedule_min_minutes_before` (60), `timezone` (`Asia/Jakarta`). Saat ini belum ada UI untuk mengubahnya (ubah lewat SQL oleh super admin).

> Jangan pernah memasukkan service-role/secret key ke `env/*.json`, kode Flutter, atau `web/`.

## 9. Arsitektur dan setup database

Detail kolom ada di `docs/ERD.md`. Ringkasan:

| Kelompok | Tabel |
|---|---|
| Pengguna | `profiles` (1:1 `auth.users`), `user_roles`, `departments` |
| Ruangan | `rooms` (hierarki satu tingkat: UBP Full → UBP A/B), `room_features`, `room_closures` |
| Pemesanan | `bookings`, `booking_slots` (okupansi turunan), `booking_facilities`, `booking_catering` (≤2 per booking), `booking_transport`, `booking_attendees` (absensi QR: nama, jabatan, perusahaan, waktu hadir), `booking_approvals` |
| Mobil | `vehicles` (armada, dikelola super admin), `vehicle_bookings` (perjalanan; boleh lintas hari; persetujuan seperti ruangan) |
| Dinas | `official_trips` (pengajuan, kode `DNS-…`), `official_trip_members` (anggota: `profile_id` atau nama ketik) |
| Sistem | `booking_policies` (satu baris), `notifications`, `push_subscriptions`, `audit_logs` |

Mekanisme kunci:
- **Pencegahan bentrok**: trigger menulis baris ke `booking_slots` untuk setiap resource yang ditempati (termasuk buffer setup/cleanup). Constraint `EXCLUDE USING gist (resource_id WITH =, period WITH &&)` membuat tumpang tindih mustahil, bahkan saat konkuren. Penutupan ruangan memakai tabel yang sama.
- **Hierarki UBP**: `private.conflict_resources()` — booking UBP Full memblokir A dan B; A dan B saling memblokir kecuali `allow_concurrent_children = true` pada UBP Full.
- **Fungsi internal** ada di schema `private` (tidak diekspos API), semuanya `security definer` dengan `search_path = ''`.
- **Audit**: perubahan ruangan, fasilitas, penutupan, kebijakan, dan role tercatat otomatis di `audit_logs`; aksi booking juga dicatat oleh RPC.

## 10. Migrasi dan seeding

| Migrasi | Isi |
|---|---|
| `20261022000001_core_schema.sql` | Skema inti, RLS, RPC booking |
| `20261022000002_room_schedule.sql` | RPC jadwal |
| `20261023000003_admin_approves_all.sql` | Persetujuan sekaligus, notifikasi admin |
| `20261023000004_two_catering_servings.sql` | Dua penyajian konsumsi |
| `20261023000005_web_push.sql` | Web Push (butuh extension `pg_net` dan Vault) |
| `20261025000006_attendance_qr.sql` | Absensi QR (`bookings.attendance_token`, `booking_attendees.position/company`, RPC publik) |
| `20261025000007_attendance_one_per_device.sql` | Satu absen per HP per rapat (`booking_attendees.device_id`, `submit_attendance` 5 argumen) |
| `20261103000008_confirm_prep_item.sql` | Admin menandai item persiapan siap |
| `20261104000009_vehicle_bookings.sql` | Pemesanan mobil: `vehicles`, `vehicle_bookings` (constraint anti-bentrok per mobil), RPC `create/approve/reject/cancel_vehicle_booking`, `vehicle_availability` |
| `20261117000011_official_trips.sql` | Pengajuan dinas: `official_trips`, `official_trip_members`, RPC `create/approve/reject/cancel_official_trip`; RLS: pemesan, anggota, admin. Test D01 |
| `20261118000012_official_trip_pickup.sql` | Dinas: kolom `pickup_location` + parameter `p_pickup_location` di `create_official_trip`. Test D02 |
| `20261118000013_official_trip_member_phone.sql` | Dinas: kolom `official_trip_members.phone`, wajib per anggota di `create_official_trip`. Test D03 |
| `20261118000014_official_trip_phone_filer_only.sql` | Dinas: nomor HP wajib hanya untuk pengaju, opsional untuk anggota lain. Test D03 |

Perintah:

```bash
# Lokal
npx --yes supabase@2.121.0 migration up --local

# Production (project sudah di-link di supabase/) — jalankan sendiri, dengan hati-hati
npx --yes supabase@2.121.0 db push --linked
```

`supabase/seed.sql` **hanya untuk development** (unit DEV, 6 resource ruangan, fasilitas placeholder). Jangan dijalankan di production; data production adalah data nyata.

## 11. Menjalankan aplikasi

```bash
# Terhadap Supabase lokal
flutter run -d chrome --dart-define-from-file=env/development.json

# Atau sebagai web-server (buka di browser apa pun)
flutter run -d web-server --web-port 5180 --dart-define-from-file=env/development.json
```

Catatan mesin pengembangan: mode debug web sangat berat di mesin ini (RAM 8 GB). Untuk mencoba UI, lebih stabil memakai build release lalu menyajikannya secara statis:

```bash
flutter build web --release --dart-define-from-file=env/development.json --output build/web-local
cd build/web-local && python -m http.server 8080 --bind 127.0.0.1
```

Tanpa konfigurasi, aplikasi menampilkan layar "Konfigurasi aplikasi belum lengkap".

## 12. Build aplikasi

```bash
# Web production (memakai backend spark-demo)
flutter build web --release --dart-define-from-file=env/staging.json
```

Hasil di `build/web/`. Build ini memakan waktu sekitar 8–15 menit di mesin pengembangan. Untuk Vercel, `build/web/vercel.json` harus berisi rewrite SPA:

```json
{"rewrites":[{"source":"/(.*)","destination":"/index.html"}]}
```

Build Android/iOS (`flutter build apk` / `ipa`) **belum pernah diverifikasi** — Android SDK tidak terpasang di mesin ini.

## 13. Test dan pemeriksaan kualitas

```bash
dart format --page-width 120 --output=none --set-exit-if-changed lib test   # gaya kode proyek: lebar 120
flutter analyze
flutter test
bash supabase/tests/run.sh          # butuh Docker; KEEP=1 untuk membiarkan container hidup
```

`supabase/tests/run.sh` menjalankan `postgres:16-alpine`, memuat stub Supabase (`auth.users`, `auth.uid()`, role, schema `extensions`, stub `pg_net`), menerapkan semua migrasi + seed, lalu test aturan bisnis (T01–T22) dan test konkurensi (sesi paralel).

Cakupan test Flutter: pemetaan error, waktu WIB, parsing status, formulir pesan (validasi per langkah, konsumsi, penjemputan), ubah jadwal, form ruangan, akun, laporan & CSV, ketersediaan, login.

## 14. Route aplikasi dan endpoint API

**Route aplikasi** (web memakai hash, mis. `/#/beranda`):

| Route | Halaman | Siapa |
|---|---|---|
| `/login` | Login | publik |
| `/beranda` | Beranda (tab) | semua |
| `/jadwal` | Jadwal ruangan (tab) | semua |
| `/pemesanan` | Pemesanan saya: aktif & riwayat (tab) | semua |
| `/profil` | Profil (tab) | semua |
| `/pesan` | Formulir pesan ruang | semua |
| `/booking/:id` | Detail pemesanan | pemilik / admin (RLS) |
| `/notifikasi` | Notifikasi | semua |
| `/persetujuan` | Kotak persetujuan | super admin |
| `/admin/ruangan`, `/admin/ruangan/:id` | Kelola ruangan | super admin |
| `/admin/akun` | Kelola akun | super admin |
| `/admin/laporan` | Laporan pemakaian ruang | super admin |
| lainnya | "Halaman tidak ditemukan" + tombol ke Beranda | — |
| `/hadir.html?t=<kode>` | Form absensi (halaman statis, di luar aplikasi Flutter) | siapa saja yang memegang QR |

Menu admin hanya ditampilkan berdasarkan role, tetapi **route-nya tidak dijaga di klien**; keamanan dijamin server (lihat §19).

**RPC PostgREST** (`POST /rest/v1/rpc/<nama>`, hanya role `authenticated`):

| RPC | Siapa | Fungsi |
|---|---|---|
| `room_availability(p_start_at, p_end_at, p_participant_count?)` | user aktif | Status tiap ruangan + alasan, tanpa detail booking orang lain |
| `room_schedule(p_from, p_to)` | user aktif | Jadwal ≤31 hari; judul/kode hanya untuk pemilik & admin |
| `create_booking(...)` | user aktif | Validasi + booking + fasilitas/konsumsi/penjemputan dalam satu transaksi |
| `approve_booking(p_booking_id)` | approver/super admin | `pending_approval → confirmed`, permintaan → `in_progress` |
| `reject_booking(p_booking_id, p_reason)` | approver/super admin | `→ rejected`, alasan wajib |
| `cancel_booking(p_booking_id, p_reason?)` | pemilik / admin | `→ cancelled` |
| `reschedule_booking(p_booking_id, p_start_at, p_end_at, p_room_id?)` | pemilik / admin | Validasi ulang + cek bentrok |
| `save_push_subscription(p_endpoint, p_p256dh, p_auth)` | user aktif | Simpan perangkat notifikasi |
| `delete_push_subscription(p_endpoint)` | user aktif | Hapus perangkat milik sendiri |
| `attendance_info(p_token)` | **publik (anon)** | Judul, ruangan, jam rapat + status form (`open`/`not_yet`/`closed`/`unavailable`); hanya untuk pemegang kode |
| `submit_attendance(p_token, p_device, p_name, p_position, p_company)` | **publik (anon)** | Catat kehadiran; hanya rapat `confirmed`, 15 menit sebelum s.d. 24 jam setelah mulai, satu kali per perangkat |

Akses tabel langsung (SELECT, dan tulis untuk tabel master oleh admin) dibatasi RLS.

**Edge Functions** (`POST /functions/v1/<nama>`):

| Function | Auth | Body | Respons |
|---|---|---|---|
| `create-user` | JWT super admin aktif | `{email, password (≥8), full_name, employee_code?, role: employee\|super_admin}` | `{id}`; error `{error: "KODE: pesan"}` (400/401/403/409/500) |
| `delete-user` | JWT super admin aktif | `{user_id}` | `{result: "deleted"\|"deactivated"}`; error 400 (id tidak valid / akun sendiri), 401, 403, 404, 500 |
| `send-push` | header `x-push-secret` (tanpa JWT, `verify_jwt = false`) | `{notification_id}` | `{sent, removed}` |

## 15. Autentikasi, role, dan hak akses

- **Autentikasi**: Supabase Auth email + kata sandi. Sign-up publik dimatikan; akun hanya dibuat oleh super admin (`create-user`). Akun baru otomatis mendapat profil dan role `employee` (trigger `private.handle_new_user`).
- **Role yang dipakai**: `employee` dan `super_admin` (keputusan klien 2026-10-23). Enum masih memuat `approver`, `facility_admin`, `catering_admin`, `transport_admin`; `private.has_role()` memperlakukan `super_admin` sebagai pemilik semua role tersebut.
- **Akun nonaktif** (`profiles.is_active = false`): semua RPC menolak (`private.require_user`) dan `has_role` mengembalikan false. `delete-user` juga memblokir login lewat `ban_duration`.
- **Ringkasan RLS**:
  - `bookings`: pemilik membaca miliknya; admin membaca semua. Tidak ada INSERT/UPDATE/DELETE langsung — hanya lewat RPC.
  - `booking_transport` (data tamu): hanya pemilik dan admin fasilitas/transportasi.
  - `booking_attendees` (daftar hadir, termasuk tamu eksternal): hanya pemilik rapat dan admin. Pengisian hanya lewat RPC `submit_attendance`.
  - `bookings.attendance_token` (kode QR): ikut aturan `bookings`, jadi hanya pemilik dan admin yang bisa melihat.
  - `profiles`: semua user login bisa membaca (nama penyelenggara); hanya super admin yang bisa mengubah.
  - `user_roles`: user membaca role sendiri; super admin membaca & mengubah semua.
  - `notifications`: hanya milik sendiri; klien hanya boleh mengubah kolom `read_at`.
  - `push_subscriptions`, `booking_slots`: tidak bisa diakses klien sama sekali.
  - `audit_logs`: hanya super admin.
- **UI**: role hanya dipakai untuk menampilkan/menyembunyikan menu (`UserProfile.roles`). Setiap aksi diperiksa ulang oleh server.

## 16. Logika bisnis dan alur kerja penting

**Membuat pemesanan** (`create_booking`):
1. Validasi: ruangan aktif, jam selesai > mulai, durasi 30–480 menit, minimal 30 menit sebelumnya, maksimal 60 hari ke depan, dalam jam operasional ruangan pada hari yang sama, jumlah peserta sesuai kapasitas, layout diizinkan ruangan.
2. Pengajuan kedaluwarsa dilepas (`expire_pending_bookings`).
3. Insert booking → trigger menulis slot → exclusion constraint menolak bila bentrok (`CONFLICT`).
4. Fasilitas divalidasi terhadap fasilitas ruangan; konsumsi (≤2) harus disajikan antara 1 jam sebelum mulai sampai selesai.
5. Status `pending_approval` (jika `approval_required`) dengan `expires_at` = min(24 jam, waktu mulai), atau langsung `confirmed`.
6. Audit + notifikasi ke pemesan; trigger memberi notifikasi ke semua super admin aktif.

**Status pemesanan**: `pending_approval` → `confirmed` / `rejected` / `cancelled` (termasuk kedaluwarsa). `completed` dan `no_show` ada di enum tetapi **belum ada proses yang mengisinya** (lihat §23).

**Persetujuan**: satu klik menyetujui ruangan sekaligus semua permintaan (status permintaan → `in_progress`). Penolakan wajib beralasan dan melepas slot.

**Pembatalan & ubah jadwal**: pemilik (dengan batas waktu kebijakan) atau admin (tanpa batas, wajib alasan untuk milik orang lain). Ubah jadwal mempertahankan status saat ini.

**Laporan pemakaian ruang** (`/admin/laporan`): mengambil booking `confirmed` + `completed` yang **mulai** dalam periode (tanggal WIB, default bulan berjalan), dikelompokkan per penyelenggara, diurutkan dari jumlah rapat terbanyak. Durasi = `end_at − start_at` (tanpa buffer). CSV: satu baris per rapat; sel yang diawali `= + - @` diberi awalan `'` agar tidak dijalankan sebagai rumus.

**Hapus akun** (`delete-user`):
1. Hanya super admin aktif; tidak bisa menghapus diri sendiri.
2. Jika akun **tidak punya pemesanan**: dihapus permanen (profil, role, notifikasi, perangkat ikut terhapus).
3. Jika punya pemesanan (atau masih dirujuk data lain, mis. sebagai penyetuju): login diblokir (`ban_duration` ±100 tahun), `is_active = false`, langganan push dihapus. Riwayat dan laporan tetap utuh. UI menampilkan label "Nonaktif".

**Absensi QR** (keputusan klien 2026-10-25):
1. Setiap pemesanan punya `attendance_token` acak (128 bit). QR berisi `https://<host>/hadir.html?t=<token>` — bukan ID pemesanan.
2. Kartu "Absensi rapat" dan QR hanya tampil untuk pemesan/admin dan hanya bila status `confirmed` (atau `completed`). Server juga menolak rapat yang belum disetujui.
3. Form dibuka **15 menit sebelum sampai 24 jam setelah jam mulai** (contoh: rapat Senin 09:00 → Senin 08:45 s.d. Selasa 09:00 WIB). Di luar itu halaman menampilkan "belum dibuka" / "sudah ditutup".
4. Isian: nama, jabatan, perusahaan (wajib, maks. 100 karakter). Nama+perusahaan yang sama hanya tercatat sekali (`DUPLICATE`). Maksimal 500 peserta per rapat (rem untuk link yang bocor).
4a. **Satu HP satu absen per rapat** (koreksi klien 2026-10-25): `hadir.html` membuat ID perangkat acak (`localStorage` `spark-device`) dan mengirimnya sebagai `p_device`; database menolak absen kedua dari ID yang sama (`DEVICE_USED`). Setelah absen, membuka QR lagi di HP itu langsung menampilkan "sudah tercatat" — tidak ada tombol isi untuk peserta lain.
5. Karyawan dan tamu eksternal memakai alur yang sama, tanpa login.
6. PDF: kop PLN Indonesia Power, info rapat, tabel No/Nama/Jabatan/Perusahaan/Waktu hadir, jumlah hadir, blok tanda tangan penanggung jawab (`responsible_person`, atau penyelenggara).

**Notifikasi HP**: insert ke `notifications` → trigger `private.push_notification` → `net.http_post` ke `send-push` (dengan secret dari Vault) → Web Push ke semua perangkat penerima. Kegagalan push tidak pernah membatalkan aksi booking. Perangkat mengikuti akun yang terakhir login di perangkat itu.

## 17. Layanan eksternal dan integrasi

| Layanan | Dipakai untuk | Konfigurasi |
|---|---|---|
| Supabase Cloud (`spark-demo`) | Auth, database, API, Edge Functions, Vault, `pg_net` | `env/staging.json`, `supabase/.temp/project-ref` |
| Vercel (project `spark-demo`) | Hosting web | Vercel CLI; URL publik `spark-demo-eosin.vercel.app` |
| Web Push (layanan push browser: FCM/Mozilla/Apple) | Notifikasi HP | VAPID keys di secret Edge Function; public key di `web/index.html` |

Tidak ada integrasi lain (SSO, email, vendor konsumsi, dsb.).

## 18. Tugas terjadwal dan proses latar belakang

- **Tidak ada cron/pg_cron.**
- Pengajuan kedaluwarsa diproses **secara malas** saat ada `create_booking`, `approve_booking`, atau `reschedule_booking`. Tampilan ketersediaan, jadwal, dan kotak persetujuan sudah mengabaikan pengajuan yang lewat `expires_at`.
- Transisi `completed` / `no_show` belum diimplementasikan.
- Proses latar belakang satu-satunya: trigger `notifications_push` (asinkron lewat `pg_net`).

## 19. Pertimbangan keamanan

Yang sudah diterapkan:
- Semua tulis booking lewat RPC `security definer` dengan `search_path = ''`; role dibaca dari database, bukan dari klien.
- RLS aktif di semua tabel `public`; tabel sensitif tanpa policy klien.
- Service-role key hanya ada di Edge Functions (disediakan Supabase), tidak di aplikasi maupun repo. Bundle web hanya berisi publishable key (publik) dan VAPID public key — sudah dicek.
- Error ke UI disaring (`AppFailure`) sehingga detail internal tidak bocor.
- Flutter merender teks (bukan HTML), sehingga XSS dari data pengguna tidak berlaku.
- CSRF tidak relevan: autentikasi memakai bearer token, bukan cookie.
- Export CSV dilindungi dari formula injection (diperbaiki pada audit ini).
- `env/*.json` dan `env/*.secret*` di-gitignore. Catatan: folder ini **bukan git repository**, jadi gitignore baru berlaku setelah `git init`.

Risiko tersisa: lihat §24 (S-xx).

## 20. Pertimbangan performa

- Indeks tersedia untuk pola query yang dipakai: `bookings (room_id, start_at)`, `(start_at)`, `(end_at)`, `(status)`, `(organizer_id)`, `notifications (user_id, created_at desc)`, `booking_slots` (gist + FK).
- Ketersediaan selalu diminta ke server (tidak di-cache di perangkat) — sesuai PRD.
- Batas data: riwayat pribadi 100 terakhir; notifikasi 50 terakhir; laporan 1000 pemesanan per periode (batas `max_rows` PostgREST) dengan peringatan di UI.
- `private.rooms_resync_slots` me-resinkron semua booking mendatang saat hierarki ruangan diubah — cukup untuk 6 ruangan (ditandai `shortcut:` di migrasi).
- Profil dimuat dengan 2 query berurutan (profil, lalu role). Dampaknya kecil; bisa digabung bila perlu.
- Riverpod: retry otomatis dimatikan; data di-refresh setelah setiap mutasi (`invalidateBookings`).

## 21. Deployment

**Web (Vercel)** — dari root repo:

```bash
flutter build web --release --dart-define-from-file=env/staging.json
# pastikan build/web/vercel.json ada (lihat §12)
vercel deploy build/web --prod --yes --name spark-demo
```

`vercel.com` tidak bisa diakses dari jaringan pengembang (api.vercel.com bisa); jika `vercel login` macet, pakai `VERCEL_TOKEN`.

**Database (Supabase Cloud)**:

```bash
npx --yes supabase@2.121.0 db push --linked
```

**Edge Functions**:

```bash
npx --yes supabase@2.121.0 functions deploy create-user --use-api
npx --yes supabase@2.121.0 functions deploy delete-user --use-api
npx --yes supabase@2.121.0 functions deploy send-push --no-verify-jwt --use-api
```

**Notifikasi HP (sekali saja, bisa diulang)**: `bash scripts/setup_push.sh` — migrasi, secret function, deploy `send-push`, entri Vault.

Setelah deploy web: pengguna PWA perlu menutup dan membuka ulang aplikasi untuk mendapat versi baru.

## 22. Troubleshooting

| Gejala | Penyebab / solusi |
|---|---|
| `flutter: command not found` | Tambahkan `C:\flutter\bin` ke PATH (lihat §7). |
| Layar "Konfigurasi aplikasi belum lengkap" | Jalankan dengan `--dart-define-from-file=env/<env>.json`. |
| `bash supabase/tests/run.sh` gagal "docker API" | Nyalakan Docker Desktop. |
| Test DB gagal `extension "pg_net" is not available` | Versi lama `run.sh`; versi sekarang memasang stub `pg_net`. |
| Fitur baru tidak muncul di production | Web belum di-deploy ulang, atau PWA masih versi lama (tutup–buka aplikasi). |
| Hapus/buat akun gagal "Terjadi kesalahan" | Edge Function belum di-deploy: `curl -X OPTIONS https://<ref>.supabase.co/functions/v1/delete-user` harus 200 (404 = belum ada). |
| Notifikasi HP tidak datang | Cek secret function, entri Vault, dan izin notifikasi browser; iPhone harus memasang PWA dulu. |
| Browser/Chrome macet saat mencoba app lokal | RAM habis (Docker + Supabase lokal + Chrome). Matikan container yang tidak perlu; pakai build release, bukan mode debug. |
| `vercel login` macet | Pakai `VERCEL_TOKEN`. |
| Laporan menampilkan peringatan batas 1000 | Persempit periode. |

## 23. Keterbatasan dan masalah yang belum selesai

| # | Keterbatasan |
|---|---|
| L-01 | Status `completed` diisi otomatis tiap 5 menit oleh job `pg_cron` `spark-sweep-statuses` (ruang: 24 jam setelah mulai, menunggu jendela absensi; mobil & dinas: setelah selesai). `no_show` belum diisi (butuh keputusan kapan rapat dianggap tidak terjadi). |
| L-02 | Pengajuan kedaluwarsa disapu tiap 5 menit (job yang sama); statistik "Menunggu" bisa tertinggal maksimal 5 menit. |
| L-03 | Belum ada UI untuk: ubah role, aktifkan ulang akun nonaktif, ubah `booking_policies`, unit kerja (departments). |
| L-04 | Absensi (`booking_attendees`) dan status persiapan per petugas belum ada UI (TASK-ATT, TASK-OPS). |
| L-05 | Build Android/iOS belum pernah diverifikasi. |
| L-06 | Laporan maksimal 1000 pemesanan per periode; unduh CSV hanya di web. |
| L-07 | Route admin tidak dijaga di klien (server tetap menolak aksi). |
| L-08 | Membuka halaman non-tab langsung dari URL (mis. refresh di `/#/admin/laporan`) tidak menampilkan tombol kembali. |
| L-09 | Keputusan bisnis yang belum dikonfirmasi (approver per unit, UBP A+B bersamaan, kebijakan TI cloud): `docs/IMPLEMENTATION_PLAN.md` §4. |
| L-10 | Super admin boleh menyetujui pengajuannya sendiri (asumsi A-05). |
| L-11 | Bukan git repository — tidak ada riwayat perubahan atau rollback kode. |
| L-12 | PDF daftar hadir memakai font bawaan (Latin-1): huruf beraksen aman, tanda kutip/pisah dari keyboard HP diubah ke versi biasa, huruf non-Latin (mis. aksara Asia) tercetak `?`. Tampilan di aplikasi tetap benar. |
| L-13 | Absensi tidak memverifikasi kehadiran fisik: siapa pun yang memegang link selama jendela absensi (sampai 24 jam setelah rapat mulai) bisa mengisi. Batas satu absen per HP bergantung pada penyimpanan browser: mode penyamaran/incognito, browser lain di HP yang sama, atau menghapus data situs menghasilkan ID baru. |
| L-14 | Kop PDF memakai teks "PT PLN INDONESIA POWER / UNIT BISNIS PEMBANGKITAN KEPRI" dan kota tanda tangan "Batam" — perlu dikonfirmasi klien. |

## 24. Temuan audit dan tingkat keparahan

Audit 2026-10-24. Status: **Diperbaiki**, **Didokumentasikan** (diterima/ditunda), atau **Tindakan manual**.

| ID | Tingkat | Temuan | Status |
|---|---|---|---|
| Q-01 | Tinggi | Seluruh test database tidak bisa jalan sejak migrasi Web Push: PostgreSQL polos tidak punya `pg_net`, sehingga `run.sh` berhenti sebelum test apa pun. Regresi DB tidak terdeteksi. | Diperbaiki — stub `pg_net` + schema `extensions` di runner test. |
| Q-02 | Sedang | Fitur terbaru (konsumsi 2x, langganan push, akses laporan) tidak punya test DB. | Diperbaiki — T19, T20, T21. |
| S-01 | Sedang | CSV injection: judul rapat/nama yang diawali `=`, `+`, `-`, `@` bisa dijalankan sebagai rumus saat CSV dibuka di Excel. | Diperbaiki + unit test. |
| F-01 | Rendah | URL tidak dikenal menampilkan halaman error bawaan GoRouter (bahasa Inggris) dengan tombol ke `/` yang juga tidak ada — pengguna terjebak. | Diperbaiki — halaman "Halaman tidak ditemukan" + tombol ke Beranda (diverifikasi di browser). |
| D-01 | Rendah | README dan `tasks/TASKS.md`/`docs/TESTING.md` usang (menyebut Supabase belum tersedia, status task lama, jumlah test lama). | Diperbaiki. |
| S-02 | Rendah | Route admin tidak dijaga di klien; non-admin yang membuka URL admin melihat halaman (data tetap dibatasi RLS, aksi ditolak server). | Didokumentasikan (L-07). |
| S-03 | Rendah | `profiles` bisa dibaca semua user login (nama, nomor pegawai). Diperlukan untuk menampilkan nama penyelenggara. | Didokumentasikan; pertimbangkan view terbatas bila nomor pegawai dianggap sensitif. |
| S-04 | Rendah | `send-push` membandingkan secret dengan `!==` (bukan constant-time). Risiko praktis kecil. | Didokumentasikan. |
| S-05 | Rendah | Edge Functions memakai CORS `*`. Aman karena autentikasi bearer token, bukan cookie. | Didokumentasikan. |
| S-06 | Rendah | `delete-user` jalur nonaktif tidak atomik: bila ban berhasil tetapi update profil gagal, akun terblokir tetapi belum berlabel nonaktif (fungsi mengembalikan error). | Didokumentasikan. |
| S-07 | Info | Minimum panjang kata sandi Supabase Auth di cloud belum diverifikasi; `create-user` sendiri mewajibkan ≥8. | Tindakan manual: cek di dashboard Auth. |
| B-01 | Sedang (bisnis) | Status `completed`/`no_show` tidak pernah diisi. | Didokumentasikan (L-01). |
| B-02 | Rendah | Statistik "Menunggu" bisa menghitung pengajuan kedaluwarsa yang belum disapu. | Didokumentasikan (L-02). |
| P-01 | Rendah | Profil dimuat dengan 2 query berurutan. | Didokumentasikan; tidak diubah (dampak kecil). |
| C-01 | Rendah | Getter `AppFailure.isConflict` tidak dipakai aplikasi (hanya oleh test). | Dihapus. |

Tidak ditemukan temuan **kritis**: tidak ada secret di kode/bundle, tidak ada query dibangun dengan konkatenasi string dari input pengguna (semua lewat parameter PostgREST/RPC), dan otorisasi ditegakkan di database.

## 25. Ringkasan pembersihan kode

Klasifikasi kandidat:

| Kandidat | Kelas | Keputusan |
|---|---|---|
| `AppFailure.isConflict` (`lib/core/app_failure.dart`) | A — pasti tidak dipakai (hanya dirujuk test) | Dihapus; test disesuaikan. |
| `assets/images/logo_pln_ip.png` | B — tidak dirujuk kode dan tidak terdaftar di `pubspec.yaml` (tidak ikut build) | Dipertahankan: aset merek, tidak menambah ukuran build. |
| `pln-indonesia-power-logo-png_seeklogo-683121.png`, `sparklogoapp.jpeg`, `sparkxpln.jpg` (root) | D — file sumber logo dari klien | Dipertahankan; tidak ikut build. |
| `lib/app/phone_frame.dart` | C — dipakai saat web `APP_ENV=development` | Dipertahankan. |
| `booking_attendees`, enum role tambahan | C — bagian skema & rencana fitur | Dipertahankan. |
| `docs/*.md` | C — keputusan teknis & ERD | Dipertahankan; README menunjuk ke dokumen ini. |
| `spark.iml`, `.idea/` | C — file IDE (di-gitignore) | Dipertahankan. |

Tidak ada dependency yang tidak dipakai di `pubspec.yaml` (kelima dependency dipakai). Tidak ditemukan kode debug (`print`, `debugPrint`, `console.log`) atau TODO. Penanda `shortcut:` yang tersisa (batas yang disengaja dan terdokumentasi): `jakarta_time.dart`, `bookings_repository.dart` (batas 1000), `booking_draft.dart`, `rooms_repository.dart`, dan dua di migrasi inti.

## 26. Hasil test

Dijalankan pada 2026-10-24 di mesin pengembangan (Windows 11, RAM 8 GB).

**Ringkasan perintah**

| Perintah | Sebelum audit | Sesudah audit |
|---|---|---|
| `flutter analyze` | Bersih | Bersih |
| `flutter test` | 22/22 PASS | 26/26 PASS (+1 CSV injection, +3 absensi QR/PDF pada 2026-10-25) |
| `dart format --page-width 120 --set-exit-if-changed` | — | 0 file berubah |
| `bash supabase/tests/run.sh` | **GAGAL** sebelum test jalan (`pg_net` tidak tersedia) | 22/22 aturan + 4/4 konkurensi PASS (T22 absensi ditambahkan 2026-10-25) |
| `flutter build web --release` (env staging) | PASS (deploy 2026-10-24) | PASS (`✓ Built build\web`, ±14 menit) |

**Tabel test fungsional**

| Test | Harapan | Hasil | Status | Catatan / bukti |
|---|---|---|---|---|
| Aturan booking DB T01–T18 | Validasi, bentrok, UBP, RLS, persetujuan, pembatalan, kedaluwarsa, jadwal | Sesuai | PASS | `run.sh` |
| T19 konsumsi 2x | Maks 2 penyajian, bernomor 1–2 | Sesuai | PASS | test baru |
| T20 langganan push | Validasi https, perangkat pindah ke user terakhir, user lain tak bisa hapus, klien tak bisa baca, notifikasi tetap tercipta tanpa Vault | Sesuai | PASS | test baru |
| T22 absensi QR | Rapat belum disetujui ditolak, jendela -15 menit s.d. +24 jam, validasi, duplikat, satu absen per HP (`DEVICE_USED`), kode salah tidak membocorkan data, hanya pemilik & admin melihat daftar | Sesuai | PASS | test baru 2026-10-25 |
| T21 akses laporan | Super admin membaca semua booking; karyawan hanya miliknya | Sesuai | PASS | test baru |
| Konkurensi | 10 sesi slot sama → 1 sukses; Full vs A → 1; A vs B → 1; tak ada slot tumpang tindih | Sesuai | PASS | `concurrency_test.sh` |
| `delete-user` tanpa token | 401 | 401 | PASS | Supabase lokal |
| `delete-user` oleh karyawan | 403 | 403 | PASS | lokal |
| `delete-user` id tidak valid / akun sendiri / id tak dikenal | 400 / 400 / 404 | 400 / 400 / 404 | PASS | lokal |
| `delete-user` akun tanpa riwayat | Dihapus dari `auth.users` | `deleted`, 0 baris tersisa | PASS | lokal |
| `delete-user` akun dengan riwayat | Nonaktif, login diblokir, booking tetap | `deactivated`, `is_active=f`, `banned_until` terisi, 1 booking tetap, login ditolak | PASS | lokal |
| `create-user` sandi pendek / oleh karyawan / email ganda / sukses | 400 / 403 / 409 / 200 | Sesuai | PASS | lokal |
| `delete-user` di production | Aktif dan menolak tanpa login | OPTIONS 200, POST tanpa auth 401 | PASS | dicek 2026-10-24 setelah deploy |
| Login sandi salah (UI) | Pesan "Email atau kata sandi salah." | Sesuai | PASS | browser, build release lokal |
| Login benar (UI) | Masuk ke Beranda | Masuk ke `/#/beranda` | PASS | browser lokal (lambat karena RAM) |
| Laporan pemakaian (UI) | Ringkasan, rekap per pengguna, rincian rapat | Sesuai (1 pengguna, 1 rapat, 2 j) | PASS | browser lokal |
| Kelola Akun (UI) | Tombol hapus di akun lain, tidak di akun sendiri, label Nonaktif | Sesuai | PASS | browser lokal |
| Dialog hapus akun (UI) | Konfirmasi dengan penjelasan | Sesuai | PASS | browser lokal |
| Hapus akun saat function tidak tersedia (UI) | Pesan error, tidak crash | Server membalas 503; tampilan tidak bisa diambil karena Chrome macet (RAM habis) | BLOCKED | keterbatasan mesin |
| URL tidak dikenal (UI) | Halaman "tidak ditemukan" + ke Beranda | Sesuai | PASS | browser lokal |
| Unduh CSV di browser | File `.csv` tersimpan | — | NOT TESTED | Tidak diklik agar tidak menyimpan file ke perangkat; logika CSV diuji unit test |
| Alur karyawan penuh di browser (pesan → setujui → batal) | — | — | NOT TESTED | Dicakup test DB + widget test formulir; E2E browser terhambat RAM |
| Layout HP vs desktop | — | Bingkai HP (390×844) terlihat benar | PASS (sebagian) | Desktop ≥1024 px tidak diuji ulang pada audit ini |
| Notifikasi HP end-to-end | — | — | NOT TESTED | Butuh perangkat nyata |
| Build Android/iOS | — | — | BLOCKED | Android SDK tidak terpasang |
| Build production web | `✓ Built build\web`, tanpa secret di bundle | Sesuai; `vercel.json` ada; tidak ada `sb_secret_` di bundle | PASS | 2026-10-24, sudah di-deploy dan dicek live |

## 27. Rekomendasi pengembangan

1. **Inisialisasi git** (`git init`) dan commit kondisi sekarang, agar ada riwayat dan rollback. Pastikan `env/` tidak ikut ter-commit.
2. Implementasi transisi `completed`/`no_show` (mis. `pg_cron` harian) dan sapu pengajuan kedaluwarsa secara terjadwal.
3. UI super admin untuk: aktifkan ulang akun, ubah role, `booking_policies`, unit kerja.
4. Penjagaan route admin di klien (redirect bila bukan super admin) — kosmetik/UX, server sudah aman.
5. Laporan: paginasi untuk periode >1000 pemesanan; opsi rekap per ruangan / utilisasi (definisi A-11 di `docs/IMPLEMENTATION_PLAN.md`).
6. Integration test otomatis terhadap Supabase lokal (Edge Functions + RPC) di CI; script uji manual di audit ini bisa dijadikan dasar.
7. Perbandingan secret constant-time di `send-push`.
8. Verifikasi pengaturan Auth di cloud: sign-up publik mati, minimum kata sandi ≥8.
9. Build dan uji Android/iOS bila aplikasi native diperlukan.

## 28. Instruksi pemeliharaan untuk AI agent berikutnya

- **Jangan menulis ke database production** (`db push`, `delete`, secret, Vault) tanpa persetujuan eksplisit pengguna; berikan perintahnya agar pengguna yang menjalankan (`! <perintah>`). Data production adalah data nyata; jangan buat baris uji di sana.
- Uji perubahan backend di **Supabase lokal** (`supabase start`, port 553xx) atau `bash supabase/tests/run.sh`, bukan di cloud.
- Aturan bisnis baru → tulis di SQL (RPC/constraint/RLS) + test di `supabase/tests/01_booking_rules_test.sql`. Jangan hanya menambah validasi di Flutter.
- Error dari server harus berformat `KODE: pesan` (bahasa Indonesia) agar `AppFailure` menampilkannya.
- Gaya kode: `dart format --page-width 120`; repository mengikuti pola `_guard`/`try … AppFailure.from`; komentar hanya untuk "mengapa"; batas yang disengaja diberi komentar `// shortcut: <batas>, <kapan ditingkatkan>`.
- Fitur web yang butuh JS: tambahkan fungsi `window.spark*` di `web/index.html` + pasangan `*_web.dart`/`*_stub.dart` di `lib/core/` (lihat `download/`, `push/`, `install/`).
- Jangan aktifkan kembali service worker bawaan Flutter di `web/flutter_bootstrap.js` (akan bentrok dengan `web/sw.js`).
- Mesin pengembangan lambat (RAM 8 GB): jalankan build di background (8–15 menit), hindari menjalankan Docker + build + Chrome debug bersamaan.
- Setelah mengubah fitur: `flutter analyze`, `flutter test`, `bash supabase/tests/run.sh`, lalu build web; deploy hanya atas permintaan pengguna.
- Perbarui dokumen ini (terutama §2, §14, §23, §26) bila fitur atau hasil test berubah.

---

### Catatan rilis audit 2026-10-24

Perubahan kode audit ini (CSV injection, halaman tidak ditemukan, penghapusan `isConflict`) sudah di-deploy ke production pada 2026-10-24 (Vercel, alias `spark-demo-eosin.vercel.app`). Tidak ada perubahan database atau Edge Function dari audit ini.

### Catatan rilis 2026-10-25 — Absensi QR

Migrasi `20261025000006_attendance_qr.sql` diterapkan ke Supabase production dan web di-deploy ke Vercel. Dicek setelah deploy: `/hadir.html` tersaji (200), RPC `attendance_info`/`submit_attendance` aktif di production dan menolak kode yang salah, kolom `position`/`company` ada. Uji isi form sungguhan di production belum dilakukan (dilakukan pada rapat nyata pertama).

### Catatan rilis 2026-10-25 (2) — Satu HP satu absen

Migrasi `20261025000007_attendance_one_per_device.sql` + `web/hadir.html` baru (tanpa tombol "Isi untuk peserta lain"), sudah di-deploy ke production 2026-10-25 dan dicek live (halaman baru tersaji, RPC 5 argumen aktif, versi 4 argumen sudah tidak ada). Diuji: T22 di test DB; API lokal (HP sama ditolak `DEVICE_USED`, HP lain diterima, tanpa ID ditolak); skrip halaman dijalankan di Node dengan DOM tiruan terhadap Supabase lokal (absen → buka lagi menampilkan "sudah tercatat", catatan lokal hilang → server tetap menolak).

### Catatan rilis 2026-11-17 — Dinas

Migration `20261117000011_official_trips.sql` diterapkan ke Supabase production (`db push` oleh pengguna) dan web di-deploy ke Vercel (`dpl_4Gk6y4mWM6S1FD6NDtBJNjQYtj7C`, alias spark-ubp-kepri.vercel.app). Dicek: `main.dart.js` live memuat halaman Dinas. Uji isi form sungguhan di production belum dilakukan.

### Catatan rilis 2026-11-18 — Penjemputan dinas

Migration `20261118000012_official_trip_pickup.sql` diterapkan ke Supabase production (`db push --remote` oleh pengguna) dan web di-deploy ke Vercel (`dpl_9M85HEsGWza76jTmrt8AAsSJ2Phv`, alias spark-ubp-kepri.vercel.app). Dicek: `main.dart.js` live memuat form penjemputan. Uji isi form sungguhan di production belum dilakukan.

### Catatan rilis 2026-11-18 (2) — Beranda & form Dinas

Tombol Pesan Mobil & Ajukan Dinas di hero Beranda (`dpl_3Q4tDzdyYTKx8Wb2ePQ8TJkJzLaq`). Lalu migration `20261118000013_official_trip_member_phone.sql` diterapkan ke production (`db push --remote` oleh pengguna) dan web di-deploy (`dpl_9QZvEKUXGdLSzEcioGvvr7Na7bKm`): tujuan & lokasi jemput berupa pilihan, nomor HP wajib per anggota. Dicek: `main.dart.js` live memuat daftar pelabuhan. Uji isi form sungguhan di production belum dilakukan.

### Catatan rilis 2026-11-18 (3) — Nomor HP dinas

Migration `20261118000014_official_trip_phone_filer_only.sql` diterapkan ke production (`db push --remote` oleh pengguna) dan web di-deploy (`dpl_2reBb66jUT8Uq6xWjB2jjF2J5Pj8`): nomor HP wajib hanya untuk pengaju. Dicek: `main.dart.js` live memuat label "Nomor HP (opsional)".

### Catatan rilis 2026-11-18 (4) — Laporan Dinas

Web di-deploy (`dpl_4DahaAfgQozYJkYs6FsmssSWp2NZ`): menu Laporan Dinas untuk super admin (`/admin/laporan-dinas`). Tidak ada perubahan database. Dicek: `main.dart.js` live memuat halaman laporan.

### Catatan rilis 2026-11-18 (5) — Beranda pegawai & data mobil

Web di-deploy (`dpl_ANCLxxxkFJAsBDoT1GLEiyfUzzMG`): akun pegawai (tanpa peran admin) tidak lagi melihat "Rapat berikutnya" & "Jadwal terdekat"; menu cepat Pesan Mobil/Dinas diganti Cek Ruang (gulir ke panel ketersediaan) & Cek Mobil (`/mobil/pesan`). Tampilan admin tetap. Pengguna memasukkan 4 mobil ke production (Zenix BP 1487 JT; Avanza BP 1490/1491/1492 JT). Dicek: `main.dart.js` live memuat "Cek Mobil".

### Catatan rilis 2026-11-18 (6) — Beranda pegawai ringkas

Web di-deploy (`dpl_BdWjbZdcifGua1eM1de1QagSGdGR`): Beranda pegawai hanya tombol utama, statistik, dan cek ketersediaan mobil (menu cepat & cek ketersediaan ruang dihapus dari Beranda pegawai). Dicek: ukuran `main.dart.js` live sama dengan build.

### Catatan rilis 2026-11-18 (7) — Beranda pegawai tanpa cek ketersediaan

Web di-deploy (`dpl_4txBH6e4g9gYDWAyjUCDgDNhz9ZA`): Beranda pegawai hanya tombol utama dan statistik. Dicek: ukuran `main.dart.js` live sama dengan build.

### Catatan rilis 2026-11-19 — Beranda info & Jadwal mobil

Tiga kotak Beranda kini: Ruang kosong (saat ini), Mobil tersedia (saat ini, `vehicle_availability`), Dinas aktif (dinas disetujui milik/ikut pengguna). Beranda pegawai menampilkan pengajuan miliknya yang menunggu (Ruangan/Mobil/Dinas, widget `PendingSections` yang juga dipakai halaman Persetujuan). Tab Jadwal punya filter Ruangan/Mobil; mode Mobil menampilkan status tiap mobil sepanjang hari. Tidak ada perubahan database. Web di-deploy (`dpl_BWmkucsUm1yEvKTz4aKYkA6ZYaf5`); dicek: `main.dart.js` live memuat "Mobil tersedia".

### Catatan rilis 2026-11-19 (2) — Surat PDF

Web di-deploy (`dpl_9zDTyeVryqQ5xAYW9EfYNBKB5BRR`): tombol "Unduh surat (PDF)" di detail pengajuan disetujui/selesai — Bukti Pemesanan Ruang Rapat, Surat Jalan Kendaraan Dinas, Surat Tugas Perjalanan Dinas (`lib/features/letters/letter_pdf.dart`, tanda tangan Pemohon & Menyetujui). Tidak ada perubahan database. Dicek: relasi `*_approved_by_fkey` aktif di production, `main.dart.js` live memuat judul surat.

### Catatan rilis 2026-11-20 — Riwayat gabungan

Web di-deploy (`dpl_o2ayT7jdQxNeEfY5Pbi5FbSaLdwj`): tab Pemesanan (Aktif & Riwayat) menggabungkan pemesanan ruang, mobil, dan dinas (`myActivitiesProvider`); batas 100 item per jenis dihapus (kini dibatasi `max_rows` PostgREST 1000). Tidak ada perubahan database. Dicek: `main.dart.js` live memuat teks riwayat baru.

### Catatan rilis 2026-11-20 (2) — Sapu status otomatis

Migration `20261120000015_status_sweep.sql` diterapkan ke production (`db push --remote` oleh pengguna): job `pg_cron` `spark-sweep-statuses` tiap 5 menit menutup pengajuan kedaluwarsa dan menandai pemesanan selesai (`completed`). Dicek (query read-only): job berjalan sukses pukul 01:50 & 01:55 UTC; 8 pemesanan ruang, 1 mobil, 3 dinas berubah menjadi `completed`. Tidak ada perubahan web.

### Catatan rilis 2026-11-20 (3) — Satu daftar Pemesanan

Web di-deploy (`dpl_MuSHSW1u7CNmQksVRAmMLkhE4fLT`): halaman daftar Mobil (`/mobil`) dan Dinas (`/dinas`) dihapus, kini dialihkan ke tab Pemesanan yang memuat ruang, mobil, dan dinas; tombol Pesan di tab itu memilih jenis. Tidak ada perubahan database.

### Catatan rilis 2026-11-21 — Tempat surat

Web di-deploy (`dpl_GvKaCarLWeRqNDveQriVZZhDc5Mw`): tempat tanda tangan surat PDF (bukti pemesanan, surat jalan, surat tugas) dan daftar hadir kini "Tanjungpinang", bukan "Batam". Tidak ada perubahan database.

### Catatan rilis 2026-11-23 — Download di iPhone

Web di-deploy (`dpl_8sgTzcPjLSm9GQHuGfzZPGCoHL2V`): tombol "Download aplikasi" di halaman login kini membuka dialog langkah "Tambah ke Layar Utama" untuk iPhone/iPad (iPadOS yang mengaku Mac ikut dikenali; Chrome/Firefox iOS & browser Instagram/Facebook diarahkan ke Safari). Android tetap memakai dialog instal Chrome. Tidak ada perubahan database. Dicek: `main.dart.js` live memuat "Download di iPhone". Belum diuji di iPhone sungguhan.
