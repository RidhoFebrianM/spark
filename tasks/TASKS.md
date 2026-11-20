# SPARK — Task List

Status: `TODO` · `IN_PROGRESS` · `BLOCKED` · `REVIEW` (kode + test lokal lulus, belum diverifikasi ke backend live) · `DONE`
Prioritas: P0 wajib MVP · P1 penting · P2 lanjutan. Requirement ID: `docs/IMPLEMENTATION_PLAN.md`.

## Ringkasan

| Task | Nama | Prio | Status |
|---|---|---|---|
| TASK-FND-001 | Setup proyek Flutter, theme, routing, env | P0 | DONE |
| TASK-DB-001 | Schema inti, RLS, seed dev | P0 | DONE |
| TASK-BOOK-001 | Validasi konflik jadwal (backend) | P0 | DONE |
| TASK-BOOK-002 | RPC booking: buat, setujui, tolak, batal, ubah jadwal | P0 | DONE |
| TASK-AVL-001 | RPC ketersediaan ruangan | P0 | DONE |
| TASK-DB-002 | Provision Supabase & jalankan migration | P0 | DONE (Supabase Cloud `spark-demo` dijadikan resmi 2026-10-23) |
| TASK-AUTH-001 | Login, logout, profil di Flutter | P0 | REVIEW |
| TASK-AVL-002 | Halaman cek ketersediaan | P0 | REVIEW |
| TASK-BOOK-003 | Form booking bertahap (8 langkah) | P0 | REVIEW |
| TASK-BOOK-004 | Daftar, detail, batal, ubah jadwal (UI) | P0 | REVIEW |
| TASK-APR-001 | Inbox approver: setujui / tolak (UI) | P0 | REVIEW |
| TASK-AVL-003 | Kalender harian & timeline ruangan | P0 | REVIEW |
| TASK-ROOM-001 | Admin: kelola ruangan, fasilitas, penutupan | P0 | REVIEW |
| TASK-DASH-001 | Beranda lengkap | P0 | REVIEW |
| TASK-OPS-001 | RPC update status persiapan per petugas | P1 | TODO |
| TASK-OPS-002 | UI petugas fasilitas/konsumsi/transportasi + ringkasan admin | P1 | TODO |
| TASK-NOTIF-001 | Daftar notifikasi in-app | P1 | REVIEW |
| TASK-NOTIF-002 | Push notification | P1 | DONE (Web Push live 2026-10-23) |
| TASK-ATT-001 | Absensi: token check-in, check-in manual & QR (backend) | P1 | TODO |
| TASK-ATT-002 | Absensi: QR & rekap (UI) | P1 | TODO |
| TASK-BOOK-005 | Transisi completed / no_show | P1 | PARTIAL (completed otomatis via pg_cron 2026-11-20; no_show belum) |
| TASK-ADM-001 | Kelola user, role, kebijakan booking (UI) | P1 | PARTIAL (buat & hapus/nonaktifkan akun ada; ubah role, aktifkan ulang & kebijakan belum) |
| TASK-RPT-001 | Riwayat booking & ringkasan admin | P1 | PARTIAL (riwayat pribadi + Laporan Pemakaian Ruang per pengguna, 2026-10-24) |
| TASK-RPT-002 | Laporan utilisasi | P2 | TODO |
| TASK-RPT-003 | Ekspor laporan | P2 | PARTIAL (CSV laporan pemakaian, web saja) |
| TASK-SEC-001 | Security review | P0 | DONE (audit 2026-10-24, lihat PROJECT_DOCUMENTATION.md §19 & §24) |
| TASK-QA-001 | Integration & E2E test di Supabase | P0 | BLOCKED |
| TASK-REL-001 | Build Android/iOS & dokumentasi deployment | P0 | BLOCKED |

---

## Update 2026-10-22 (sesi 2)

- Tema PLN Indonesia Power (`lib/app/theme.dart`), preview bingkai HP di web (`lib/app/phone_frame.dart`).
- Supabase lokal (port 553xx) berjalan; kedua migration ter-apply; login, RLS, signup-off terverifikasi via API.
- RPC baru `room_schedule` (migration 0002) + test T17.
- UI: Beranda, wizard 8 tahap, daftar/detail/batal, inbox approver (setujui/tolak), Jadwal timeline, notifikasi in-app.
- Diverifikasi manual lewat screenshot headless sebagai karyawan & approver (detail: data tamu tersembunyi bagi approver ✅).
- Bug ditemukan & diperbaiki: profil terus di-reload karena setiap event auth meng-invalidate provider; kini hanya bergantung pada perubahan user id.
- Status REVIEW = belum diuji di perangkat Android/iOS (Android SDK belum ada).

## Update 2026-10-23

- TASK-ROOM-001: halaman `Kelola Ruangan` (`lib/features/rooms/presentation/room_admin_page.dart`, rute `/admin/ruangan`), kartu di Beranda untuk `facility_admin`/`super_admin`.
  Ubah aktif/nonaktif, kapasitas, jam operasional, buffer, layout, jumlah fasilitas, `allow_concurrent_children` (hanya ruangan `full`); tambah/hapus penutupan.
  Tanpa migration baru: tulis langsung ke tabel (RLS `facility_admin` + trigger yang sudah ada). Validasi form meniru check constraint (`roomFormError`, test `test/room_admin_test.dart`).
- Diverifikasi via REST ke Supabase lokal: karyawan tidak bisa mengubah ruangan/penutupan (0 baris); admin bisa; penutupan bertabrakan → pesan `CONFLICT`; hapus penutupan melepas `booking_slots`.
- TASK-BOOK-004: tombol `Ubah jadwal` di detail booking (pemilik/admin, status aktif) → dialog tanggal + jam WIB → RPC `reschedule_booking` (ruangan tetap). Test `test/reschedule_test.dart`. Pindah ruangan belum ada di UI (RPC sudah mendukung `p_room_id`).
- Demo untuk klien: Supabase Cloud `spark-demo` (ref `kaobfynniopkjirhwbaa`, ap-southeast-1; migration + seed, sign-up publik off, 3 akun demo) + web di Vercel https://spark-demo-eosin.vercel.app (build `--dart-define-from-file=env/staging.json`). Bukan produksi.
- Keputusan klien 2026-10-23: sistem resmi, hanya 2 peran — Karyawan (memesan) & Super Admin (mengelola semua). Enum role lama tetap ada (has_role meloloskan super_admin), aplikasi hanya membuat `employee`/`super_admin`.
  - Migration 0003: satu persetujuan = ruangan + semua item diminta (pending → in_progress); super admin dapat notifikasi tiap pengajuan baru. Test T18.
  - Cloud dijadikan resmi: akun demo + booking contoh dihapus, super admin pertama `adminubp@spark.local` (sandi di `env/admin-credentials.secret.json`).
  - Edge Function `create-user` (service key di server, cek super_admin aktif, rollback bila gagal) + halaman `Kelola Akun` (`/admin/akun`). Diuji di cloud: tanpa login 401, karyawan 403.
- **Berikutnya:** fitur ganti kata sandi sendiri di Profil (sandi admin awal sudah sempat dibagikan di chat → wajib diganti), lalu nonaktifkan akun dari Kelola Akun.
- Belum: tambah/hapus ruangan baru, ubah nama/lokasi/catatan admin; simpan fasilitas = 2 request (tidak atomik).

## Detail

### TASK-FND-001 — Setup proyek Flutter — DONE
- **Req:** REQ-UX-001, REQ-UX-002, REQ-SEC-002, REQ-SEC-005
- **Deps:** —
- **File:** `pubspec.yaml`, `lib/main.dart`, `lib/app/*`, `lib/core/*`, `.env.example`
- **Langkah:** `flutter create`; Riverpod 3, GoRouter 18, supabase_flutter 2; konfigurasi via `--dart-define-from-file`; Material 3 theme; bottom nav 4 menu; layar "konfigurasi belum lengkap" bila env kosong.
- **Acceptance:** analyzer bersih ✅; konfigurasi tanpa secret ✅; menu yang belum dibangun diberi label "sedang dalam pengembangan" ✅.
- **Test:** `flutter analyze`, `flutter test` — lulus.
- **Catatan:** ikon notifikasi di app bar belum ada (ikut TASK-NOTIF-001).

### TASK-DB-001 — Schema inti, RLS, seed — DONE
- **Req:** REQ-ROOM-001..006, REQ-AUTH-002..004, REQ-AUD-001, REQ-SEC-001, REQ-NFR-002, REQ-BOOK-007
- **Deps:** —
- **File:** `supabase/migrations/20261022000001_core_schema.sql`, `supabase/seed.sql`
- **Acceptance:** semua tabel PRD §10 + `booking_policies`, `booking_slots`; FK, check constraint, index; RLS aktif di semua tabel; user baru → profil + role `employee`; perubahan konfigurasi ruangan/role/kebijakan tercatat di `audit_logs` ✅
- **Test:** `bash supabase/tests/run.sh` (T01, T11, T15, T16) — lulus.

### TASK-BOOK-001 — Validasi konflik jadwal — DONE
- **Req:** REQ-BOOK-003, REQ-BOOK-004, REQ-ROOM-002, REQ-ROOM-003, AC-03, AC-04, AC-12
- **Deps:** TASK-DB-001
- **Desain:** `booking_slots` + `EXCLUDE USING gist (resource_id WITH =, period WITH &&)`; slot dibuat trigger dari booking yang menahan slot dan dari penutupan ruangan; ekspansi resource UBP di `private.conflict_resources`.
- **Acceptance:**
  - Booking bertabrakan ditolak backend (termasuk buffer) ✅ T05
  - UBP Full ⇄ A/B; A ⇄ B sesuai `allow_concurrent_children` ✅ T06, T07
  - Mengubah konfigurasi UBP yang menimbulkan bentrok ditolak ✅ T07
  - Maintenance memblokir booking; penutupan tidak boleh menimpa booking ✅ T08
  - 10 request paralel ke slot sama → tepat 1 berhasil; Full vs A dan A vs B paralel → 1 berhasil ✅ `concurrency_test.sh`

### TASK-BOOK-002 — RPC booking — DONE
- **Req:** REQ-BOOK-002, 005..011, REQ-APR-001..004, REQ-OPS-001..005 (pencatatan), REQ-NOTIF-001 (pembuatan), AC-02, AC-05..08, AC-10
- **Deps:** TASK-BOOK-001
- **RPC:** `create_booking`, `approve_booking`, `reject_booking`, `cancel_booking`, `reschedule_booking`
- **Acceptance:** validasi kapasitas/waktu/jam operasional/lead time/layout/fasilitas ✅ T02, T03, T12; status `pending_approval` atau `confirmed` sesuai kebijakan ✅ T04, T15; hanya approver memutuskan, alasan wajib ✅ T09; pembatalan + audit + slot dilepas ✅ T10; perubahan jadwal cek ulang konflik ✅ T14; pengajuan kedaluwarsa melepas slot ✅ T13; data tamu hanya untuk pemohon/transportasi/fasilitas ✅ T12; klien tidak bisa menulis tabel langsung ✅ T11.
- **Belum:** `completed`/`no_show` (TASK-BOOK-005).

### TASK-AVL-001 — RPC ketersediaan — DONE
- **Req:** REQ-AVL-001..003, AC-01
- **Deps:** TASK-BOOK-001
- **Acceptance:** status pending/booked/maintenance/unavailable/available dengan alasan, termasuk efek hirarki UBP, tanpa membuka detail booking orang lain ✅ T08.
- **Belum:** filter fasilitas wajib (dikerjakan bersama TASK-BOOK-003 tahap 3).

### TASK-DB-002 — Provision Supabase — BLOCKED
- **Blocker:** belum ada keputusan hosting (PRD Q11) dan credential project.
- **Langkah saat tersedia:** buat project (atau self-hosted), **matikan sign-up publik** (Auth → Sign In / Providers → "Allow new users to sign up" off), `supabase link` + `supabase db push`, buat akun awal + role via SQL/dashboard, isi `env/<env>.json`.
- **Acceptance:** migration berjalan tanpa error di Supabase; `run.sh` test diulang terhadap DB tersebut (via pgTAP atau psql).

### TASK-AUTH-001 — Login & profil — REVIEW
- **Req:** REQ-AUTH-001..003, REQ-UX-003
- **Deps:** TASK-FND-001, TASK-DB-001
- **File:** `lib/features/auth/**`, `lib/features/profile/**`, `lib/app/router.dart`
- **Acceptance:** redirect ke login bila tidak ada sesi ✅ (kode); validasi form + pesan error auth ✅ widget test; profil membaca `profiles`/`user_roles` ⏳ belum diuji ke backend live; tidak ada halaman registrasi ✅.
- **Sisa:** verifikasi live (TASK-DB-002), penanganan sesi kedaluwarsa saat request (redirect otomatis sudah lewat auth state stream).

### TASK-AVL-002 — Halaman cek ketersediaan — REVIEW
- **Req:** REQ-AVL-001, REQ-AVL-002, REQ-UX-003, REQ-UX-005
- **Deps:** TASK-AVL-001
- **File:** `lib/features/rooms/**`
- **Acceptance:** status tampil sebagai teks + ikon ✅; loading, kosong, error + coba lagi ✅ widget test; waktu dalam WIB ✅ unit test; data selalu dari RPC ✅; ⏳ belum diuji ke backend live.

### TASK-BOOK-003 — Form booking bertahap — TODO (berikutnya)
- **Req:** REQ-BOOK-001, 002, 005, 006, 013, REQ-AVL-003, REQ-OPS-001..004
- **Deps:** TASK-BOOK-002 ✅, TASK-AVL-001 ✅
- **File:** `lib/features/bookings/{data,domain,presentation}/**`
- **Langkah:** state wizard di Notifier (data bertahan saat kembali); tahap 3 memakai `room_availability` + filter fasilitas dari `room_features`; layout dari `rooms.allowed_layouts`; review; submit sekali (tombol nonaktif saat proses); tampilkan nomor booking; pesan `CONFLICT` mengarahkan kembali ke tahap 3.
- **Acceptance:** semua tahap dapat diselesaikan di ponsel (AC-11); kembali tanpa kehilangan data; konflik dari server ditampilkan; tidak ada status final sebelum server merespons.
- **Test:** widget test wizard (navigasi maju/mundur, validasi, double tap), unit test mapper payload.

### TASK-BOOK-004 — Daftar, detail, batal, ubah jadwal — TODO
- **Req:** REQ-BOOK-008, 009, 012, REQ-UX-003 · **Deps:** TASK-BOOK-003
- **Acceptance:** tab Pemesanan menampilkan booking milik user; detail memuat status booking & persiapan, riwayat (`booking_approvals`, notifikasi); batal/ubah hanya bila status mengizinkan; refresh setelah perubahan.

### TASK-APR-001 — Inbox approver — TODO
- **Req:** REQ-APR-001..005, REQ-UX-004 · **Deps:** TASK-BOOK-004
- **Acceptance:** menu hanya untuk role approver; tolak wajib alasan; daftar diperbarui setelah keputusan.

### TASK-AVL-003 — Kalender & timeline — TODO
- **Req:** REQ-AVL-004 · **Deps:** TASK-AVL-002
- **Langkah:** RPC `room_schedule(from, to)` (security definer, hanya waktu+status, detail hanya untuk pemilik/admin), tampilan timeline per ruangan di tab Jadwal.

### TASK-ROOM-001 — Admin ruangan — REVIEW
- **Req:** REQ-ROOM-003, 004, 005, 007, REQ-UX-004 · **Deps:** TASK-DB-001
- **Acceptance:** admin fasilitas mengubah kapasitas, jam, buffer, layout, fasilitas, `allow_concurrent_children`, penutupan; error `CONFLICT` saat penutupan menimpa booking ditampilkan.

### TASK-DASH-001 — Beranda — TODO
- **Req:** PRD 4.2, 8.3 · **Deps:** TASK-BOOK-004, TASK-NOTIF-001
- **Isi:** sapaan, tombol "Pesan Ruang", booking hari ini & mendatang, pengajuan diproses, ketersediaan hari ini, notifikasi ringkas.

### TASK-OPS-001 / TASK-OPS-002 — Status persiapan — TODO
- **Req:** REQ-OPS-005..007 · **Deps:** TASK-BOOK-002
- **Langkah:** RPC `update_prep_status(kind, id, status)` yang memeriksa role per jenis (fasilitas/konsumsi/transportasi) + transisi status valid + audit + notifikasi; UI daftar tugas per role; ringkasan kesiapan admin.

### TASK-NOTIF-001 — Notifikasi in-app — TODO
- **Req:** REQ-NOTIF-001, REQ-UX-001 · **Deps:** TASK-FND-001. Tabel & pembuatan notifikasi sudah ada; tinggal UI + tandai dibaca (kolom `read_at` sudah boleh di-update pemilik).

### TASK-NOTIF-002 — Push — BLOCKED
- **Blocker:** butuh project Firebase/APNs dan keputusan infrastruktur.

### TASK-ATT-001 / TASK-ATT-002 — Absensi — TODO
- **Req:** REQ-ATT-001..005, AC-09
- **Langkah:** tabel token check-in terpisah (hanya terbaca pemilik/admin), RPC `check_in(token)` dan `record_attendance`, tampilan QR (butuh dependency QR — ditinjau saat task dimulai), rekap.

### TASK-BOOK-005 — completed / no_show — TODO
- **Req:** REQ-BOOK-010, REQ-BOOK-014 · **Deps:** TASK-ATT-001

### TASK-ADM-001 — User, role, kebijakan — TODO
- Sementara dapat dilakukan lewat dashboard Supabase (insert `user_roles`, update `booking_policies`); RLS sudah membatasi ke `super_admin`.

### TASK-RPT-001..003 — Riwayat & laporan — TODO
- Definisi utilisasi usulan: asumsi A-11.

### TASK-SEC-001 — Security review — TODO
- Tinjau RLS per tabel, fungsi `security definer` (search_path kosong ✅), grant, kebocoran error, rate limit login.

### TASK-QA-001 — Integration/E2E di Supabase — BLOCKED (TASK-DB-002)

### TASK-REL-001 — Build & deployment — BLOCKED
- **Blocker:** Android SDK tidak terpasang di mesin ini (`flutter build apk` gagal: "No Android SDK found"); build iOS butuh macOS.

## Update 2026-11-17 — Fitur Dinas

- TASK-TRIP-001 (baru, REVIEW): pengajuan perjalanan dinas untuk satu rombongan. Migration `20261117000011_official_trips.sql`, test DB D01 (`supabase/tests/03_official_trip_rules_test.sql`), UI `lib/features/trips/` (rute `/dinas`, `/dinas/ajukan`, `/dinas/:id`), menu "Dinas" di Beranda, bagian Dinas di Persetujuan, test `test/trip_test.dart`.
- Belum: migration belum di-push ke Supabase production; belum ada laporan/ekspor dinas; belum ada tautan dari notifikasi ke detail dinas.
- Catatan: `test/report_export_test.dart` (2 test) sudah gagal sejak commit 20c09f3 (format sel snack berubah, test belum diperbarui).
