# Testing — SPARK

## Menjalankan

```bash
# Database: migration + seed + aturan bisnis + konkurensi (butuh Docker)
bash supabase/tests/run.sh            # KEEP=1 untuk membiarkan container hidup

# Flutter
flutter analyze
flutter test
```

## Cakupan saat ini

### Database (`supabase/tests/01_booking_rules_test.sql`, `concurrency_test.sh`)

| Test | Membuktikan | AC |
|---|---|---|
| T01 | anon & sesi tanpa user/akun nonaktif ditolak | AC-10 |
| T02 | kapasitas min/max per ruangan & konfigurasi UBP | AC-02 |
| T03 | jam selesai > mulai, durasi, jam operasional, lead time, batas hari, layout, judul | — |
| T04 | status `pending_approval`, format nomor booking, buffer, notifikasi, audit | AC-05 |
| T05 | konflik tumpang tindih & buffer; ruangan lain tidak terpengaruh | AC-03 |
| T06 | UBP Full ⇄ A/B, A ⇄ B saat tidak diizinkan | AC-04 |
| T07 | A + B bersamaan saat diizinkan; mengubah konfigurasi yang menimbulkan bentrok ditolak | AC-04 |
| T08 | availability: pending / booked / maintenance / unavailable; penutupan menimpa booking ditolak; karyawan tidak bisa menutup ruangan | AC-01 |
| T09 | hanya approver memutuskan; alasan tolak wajib & terlihat pemohon; slot ditolak dilepas | AC-05, AC-06, AC-10 |
| T10 | pembatalan: hak akses, alasan admin, audit, slot dilepas | AC-08 |
| T11 | klien tidak bisa insert/update/delete booking, membaca slot/audit/booking orang lain, menambah role, mengubah isi notifikasi | AC-10 |
| T12 | fasilitas divalidasi ke ruangan, rollback penuh bila gagal, konsumsi & transportasi tercatat, data tamu hanya untuk pihak berwenang | AC-07 |
| T13 | pengajuan kedaluwarsa melepas slot | — |
| T14 | ubah jadwal: konflik, jam operasional, hak akses, audit | — |
| T15 | approval dapat dimatikan oleh super admin saja | AC-05 |
| T16 | hirarki ruangan maksimal satu tingkat | — |
| Konkurensi | 10 sesi paralel slot sama → 1 berhasil; Full vs A → 1; A vs B → 1; tidak ada slot tumpang tindih | AC-12 |

### Flutter (`test/`)

| Test | Membuktikan |
|---|---|
| `core_test.dart` | pemetaan error backend → pesan aman; konversi WIB; parsing status |
| `widget_test.dart` | availability: label teks per status, loading, error + coba lagi, kosong; login: validasi & pesan error |

## Hasil terakhir

Hasil terbaru dan tabel lengkap ada di [`PROJECT_DOCUMENTATION.md`](../PROJECT_DOCUMENTATION.md) §26 (audit 2026-10-24):
`bash supabase/tests/run.sh` → 21/21 test aturan + 4/4 konkurensi PASS; `flutter analyze` → bersih; `flutter test` → 23/23 PASS.
Test DB T19–T21 (konsumsi 2x, langganan notifikasi HP, akses laporan) ditambahkan pada audit tersebut.

## Belum tercakup

- Integration test terhadap Supabase sungguhan (Auth, PostgREST, mapping HTTP error) — TASK-QA-001, BLOCKED.
- E2E (login → booking → approval) di perangkat — menunggu TASK-BOOK-003/004, APR-001 dan backend live.
- Widget test kalender, form booking, detail booking — fitur belum dibuat.
