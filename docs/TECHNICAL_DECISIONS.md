# Technical Decisions — SPARK

## TD-001 — Supabase/PostgreSQL sebagai backend MVP
- **Konteks:** PRD 9.2 merekomendasikan Supabase; kebijakan TI tentang cloud eksternal belum dikonfirmasi (PRD Q11).
- **Keputusan:** Supabase (Auth + PostgREST + PostgreSQL). Semua aturan ditulis sebagai SQL standar (tabel, constraint, trigger, fungsi plpgsql, RLS) sehingga dapat berjalan di Supabase Cloud maupun **Supabase self-hosted** di infrastruktur internal.
- **Konsekuensi:** jika cloud tidak diizinkan, pilihan pertama adalah self-hosted; tidak perlu menulis ulang aturan bisnis.

## TD-002 — Pencegahan konflik dengan exclusion constraint pada `booking_slots`
- **Masalah:** cek "SELECT lalu INSERT" rentan race condition; relasi UBP butuh konflik lintas resource.
- **Alternatif:** (a) cek di aplikasi — ditolak (PRD 4.6); (b) `SELECT ... FOR UPDATE` / advisory lock per ruangan — benar tetapi mudah terlewat di jalur kode baru dan rumit untuk hirarki; (c) isolation `SERIALIZABLE` — butuh retry di setiap pemanggil; (d) **exclusion constraint pada tabel slot turunan** — dipilih.
- **Keputusan:** trigger menurunkan baris slot per resource yang ditempati; `EXCLUDE USING gist (resource_id WITH =, period WITH &&)`. Penutupan ruangan memakai tabel yang sama sehingga maintenance otomatis memblokir.
- **Konsekuensi:** integritas dijamin database untuk semua jalur tulis; diuji dengan sesi paralel.

## TD-003 — Semua penulisan booking lewat RPC `security definer`
- **Keputusan:** tabel booking hanya punya policy SELECT; `create/approve/reject/cancel/reschedule` adalah fungsi Postgres yang memeriksa `auth.uid()` dan role dari tabel `user_roles` (bukan dari klien).
- **Alasan:** satu transaksi untuk booking + fasilitas + audit + notifikasi; role/status dari klien tidak dipercaya (master prompt 8.4).
- **Keamanan:** `search_path = ''` di semua fungsi definer; helper di schema `private` yang tidak diekspos API.

## TD-004 — Kebijakan & konfigurasi di database
- `booking_policies` (satu baris) dan kolom di `rooms`; tidak ada nilai kebijakan di kode Flutter (PRD 4.5).

## TD-005 — Riverpod 3 + GoRouter 18, tanpa code generation
- Sesuai PRD 9.1. Tanpa `riverpod_generator`/`freezed` untuk menjaga toolchain sederhana; model ditulis manual (sedikit).
- Retry otomatis Riverpod 3 dimatikan: error tampil segera dengan tombol "Coba lagi" (PRD 8.6).

## TD-006 — Konfigurasi lingkungan via `--dart-define-from-file`
- File `env/<env>.json` (di-gitignore) berisi URL dan publishable key. Tidak ada secret di repo. Pemisahan dev/staging/prod = file berbeda + project Supabase berbeda.

## TD-007 — Test database di PostgreSQL 16 polos + stub `auth`
- **Konteks:** belum ada credential Supabase; Supabase CLI tidak terpasang.
- **Keputusan:** `supabase/tests/run.sh` menjalankan container `postgres:16-alpine`, memuat stub minimal (`auth.users`, `auth.uid()`, role `anon/authenticated`), lalu migration, seed, test aturan bisnis, dan test konkurensi.
- **Batasan:** belum membuktikan perilaku pada Supabase sungguhan (mis. PostgREST mapping error). Tercakup di TASK-QA-001.

## TD-008 — Zona waktu
- Backend: `timestamptz` + `booking_policies.timezone` untuk jam operasional & nomor booking.
- Flutter: offset tetap UTC+7 (Indonesia tidak memakai DST). Jika zona lain dikonfigurasi, ganti dengan package timezone (dicatat sebagai `shortcut:` di kode).
