# Repository Audit — SPARK

Tanggal audit: 2026-10-22

## 1. Kondisi awal repository

| Aspek | Temuan |
|---|---|
| Isi repository | Hanya `prd.md` (PRD v1.0). Bukan git repository. |
| Aplikasi Flutter | Belum ada. |
| Backend / database | Belum ada (tidak ada migration, tidak ada project Supabase terhubung). |
| Auth, state management, routing | Belum ada. |
| Test | Belum ada. |
| Dokumentasi teknis | Belum ada. |

## 2. Lingkungan pengembangan yang tersedia

| Tool | Versi / status |
|---|---|
| Flutter | 3.47.7 stable (Dart 3.13.5) di `C:\flutter` — **tidak ada di PATH**, panggil `C:\flutter\bin\flutter.bat` atau tambahkan ke PATH |
| Docker Desktop | 29.2.0 — dipakai untuk menjalankan PostgreSQL 16 sebagai database uji |
| Node.js | 22.17.1 |
| Supabase CLI, psql | Tidak terpasang (tidak wajib; test DB memakai `psql` di dalam container) |
| Project Supabase / credential | **Tidak tersedia** |

## 3. Yang dapat digunakan kembali

Tidak ada kode sebelumnya. PRD cukup rinci untuk dijadikan dasar schema, aturan bisnis, dan acceptance criteria.

## 4. Gap terhadap PRD (saat audit)

Seluruh fitur PRD belum ada. Status terkini per task ada di [`tasks/TASKS.md`](../tasks/TASKS.md).

## 5. Risiko teknis

| Risiko | Dampak | Mitigasi |
|---|---|---|
| Double booking akibat race condition | Kritis | Exclusion constraint PostgreSQL pada `booking_slots` (bukan cek di aplikasi). Diuji dengan sesi paralel. |
| Relasi UBP Full/A/B salah dimodelkan | Kritis | Ekspansi resource di satu fungsi (`private.conflict_resources`) + test per skenario. |
| Kebijakan TI belum mengizinkan cloud eksternal (PRD Q11) | Tinggi | Schema adalah PostgreSQL standar + RLS; bisa dipindah ke Supabase self-hosted. Lihat TD-001. |
| Belum ada credential Supabase | Sedang | Test DB berjalan di PostgreSQL lokal dengan stub `auth`; integrasi live ditandai BLOCKED. |
| Data master (kapasitas, fasilitas, buffer) belum dikonfirmasi | Sedang | Seed ditandai DEV-only; semua nilai dapat diubah admin tanpa ubah kode. |
| Approver per unit kerja belum diketahui (PRD Q3) | Sedang | Sementara semua `approver` bisa memutuskan semua pengajuan (asumsi A-05). |

## 6. Rekomendasi langkah berikutnya

1. Konfirmasi keputusan bisnis di `docs/IMPLEMENTATION_PLAN.md` §4 (terutama Q2, Q3, Q11).
2. Provision project Supabase (atau self-hosted) dan jalankan migration (TASK-DB-002).
3. Lanjutkan TASK-BOOK-003 (form booking bertahap) — backend-nya sudah siap dan teruji.
