# Implementation Plan — SPARK

Sumber: `prd.md` v1.0. Task rinci dan statusnya: [`tasks/TASKS.md`](../tasks/TASKS.md).

## 1. Requirements

ID dipakai oleh task (`Req`) dan test. AC-xx = acceptance criteria PRD §12.

### Authentication & roles
| ID | Requirement | PRD |
|---|---|---|
| REQ-AUTH-001 | Login, logout, pengelolaan sesi | 4.1 |
| REQ-AUTH-002 | Tidak ada registrasi publik; akun dibuat admin | 4.1 |
| REQ-AUTH-003 | Profil: nama, nomor pegawai, unit kerja, role | 4.1, 10.1 |
| REQ-AUTH-004 | RBAC 6 role, multi-role per user, divalidasi di backend | 2, 10.3, AC-10 |

### Ruangan
| ID | Requirement | PRD |
|---|---|---|
| REQ-ROOM-001 | Master ruangan lengkap (kode, kapasitas min/max, lokasi, aktif, catatan) | 3.3, 10.4 |
| REQ-ROOM-002 | Hirarki UBP Full ⇄ UBP A / UBP B via `parent_resource_id` | 3.2 |
| REQ-ROOM-003 | Penutupan/maintenance per ruangan atau per konfigurasi UBP | 3.2, 10.6 |
| REQ-ROOM-004 | Fasilitas per ruangan (tetap vs inventaris) | 3.3, 10.5 |
| REQ-ROOM-005 | Pilihan layout dikonfigurasi per ruangan | 4.4 tahap 4 |
| REQ-ROOM-006 | Jam operasional dan buffer persiapan/pembersihan per ruangan | 3.3 |
| REQ-ROOM-007 | Admin fasilitas mengelola data ruangan | 2.3 |

### Ketersediaan
| ID | Requirement | PRD |
|---|---|---|
| REQ-AVL-001 | Cek ketersediaan per tanggal, jam, peserta, fasilitas | 4.3, AC-01 |
| REQ-AVL-002 | 5 status (Tersedia, Dipesan, Menunggu persetujuan, Maintenance, Tidak tersedia) dengan label teks + ikon | 4.3 |
| REQ-AVL-003 | Alasan ruangan tidak memenuhi syarat | 4.4 tahap 3 |
| REQ-AVL-004 | Kalender harian & timeline jadwal ruangan | 4.3, 8.4 |

### Booking
| ID | Requirement | PRD |
|---|---|---|
| REQ-BOOK-001 | Form bertahap 8 langkah, bisa kembali tanpa kehilangan data | 4.4 |
| REQ-BOOK-002 | Validasi kapasitas di backend | 4.4, AC-02 |
| REQ-BOOK-003 | Pencegahan konflik di backend, termasuk buffer dan konkurensi | 4.6, AC-03, AC-12 |
| REQ-BOOK-004 | Aturan konflik UBP Full/A/B, A+B bersamaan sesuai konfigurasi | 3.2, AC-04 |
| REQ-BOOK-005 | Nomor booking unik | 4.4 tahap 8 |
| REQ-BOOK-006 | Permintaan fasilitas disimpan dalam booking yang sama, atomik | 4.4 |
| REQ-BOOK-007 | Kebijakan booking dapat dikonfigurasi (lead time, maks hari ke depan, durasi, approval, pembatalan, perubahan) | 4.5 |
| REQ-BOOK-008 | Perubahan jadwal menjalankan cek konflik ulang + audit | 4.5 |
| REQ-BOOK-009 | Pembatalan mencatat pengguna, waktu, alasan; slot dilepas | 4.5, AC-08 |
| REQ-BOOK-010 | Booking selesai tidak dapat diubah bebas | 4.5 |
| REQ-BOOK-011 | Pengajuan pending menahan slot dengan batas waktu yang dapat dikonfigurasi | 4.5, 4.6 |
| REQ-BOOK-012 | Riwayat & detail booking (status, persiapan, riwayat perubahan) | 8.4, 8.5 |
| REQ-BOOK-013 | Cegah double submission | Master prompt 8.5 |
| REQ-BOOK-014 | Transisi `completed` / `no_show` | 4.5 |

### Approval
| ID | Requirement | PRD |
|---|---|---|
| REQ-APR-001 | Hanya role berwenang dapat memutuskan | 2.2, AC-05, AC-10 |
| REQ-APR-002 | Penolakan wajib beralasan, terlihat oleh pemohon | AC-06 |
| REQ-APR-003 | Riwayat keputusan | 2.2, 10.12 |
| REQ-APR-004 | Approval dapat diaktifkan/nonaktifkan lewat kebijakan | 2.2 |
| REQ-APR-005 | Daftar pengajuan yang perlu diputuskan (inbox approver) | 2.2 |

### Operasional rapat
| ID | Requirement | PRD |
|---|---|---|
| REQ-OPS-001 | Permintaan penataan (layout, catatan) | 4.4 tahap 4 |
| REQ-OPS-002 | Multimedia divalidasi terhadap fasilitas ruangan | 4.4 tahap 5 |
| REQ-OPS-003 | Konsumsi (jenis, jumlah default = peserta, waktu saji) | 4.4 tahap 6 |
| REQ-OPS-004 | Penjemputan tamu; data tamu hanya untuk pihak yang perlu | 4.4 tahap 7, 11 |
| REQ-OPS-005 | Status persiapan per permintaan, terpisah dari status booking | 4.5, 4.7 |
| REQ-OPS-006 | Petugas memperbarui status sesuai kewenangan | 4.7 |
| REQ-OPS-007 | Ringkasan kesiapan untuk admin | 4.7, 7.1 |

### Absensi, notifikasi, laporan, audit
| ID | Requirement | PRD |
|---|---|---|
| REQ-ATT-001 | Daftar peserta / jumlah hadir aktual | 5.2 |
| REQ-ATT-002 | QR check-in dengan token tak tertebak, divalidasi backend | 5.2, AC-09 |
| REQ-ATT-003 | Check-in manual oleh penyelenggara/admin | 5.2 |
| REQ-ATT-004 | Rekap & ekspor kehadiran | 5.2 |
| REQ-ATT-005 | Mode hanya-jumlah untuk privasi | 5.3 |
| REQ-NOTIF-001 | Notifikasi in-app untuk event booking | 6 |
| REQ-NOTIF-002 | Push notification | 6 |
| REQ-NOTIF-003 | Email / kanal internal (setelah infrastruktur dikonfirmasi) | 6 |
| REQ-RPT-001 | Ringkasan admin harian | 7.1 |
| REQ-RPT-002 | Laporan penggunaan, unit kerja, pembatalan, fasilitas, konsumsi | 7.2 |
| REQ-RPT-003 | Utilisasi dengan definisi konsisten | 7.2 |
| REQ-RPT-004 | Ekspor laporan | 14 |
| REQ-AUD-001 | Audit log approval, pembatalan, perubahan jadwal, konfigurasi ruangan; tidak dapat diubah user | 10.14, 11 |

### Keamanan & non-fungsional
| ID | Requirement | PRD |
|---|---|---|
| REQ-SEC-001 | RLS aktif di semua tabel, least privilege | 11 |
| REQ-SEC-002 | Tidak ada secret di aplikasi/repository | 9.3, 11 |
| REQ-SEC-003 | Error tidak membocorkan detail internal | 11 |
| REQ-SEC-004 | Validasi input di client dan server | 11 |
| REQ-SEC-005 | Konfigurasi dev/staging/prod terpisah | 9.3 |
| REQ-UX-001 | Bottom nav: Beranda, Jadwal, Pemesanan, Profil; ikon notifikasi di atas | 8.2 |
| REQ-UX-002 | UI Bahasa Indonesia | 8.1 |
| REQ-UX-003 | Loading, kosong, error, akses ditolak, sesi habis, konflik | 8.6 |
| REQ-UX-004 | Menu admin hanya untuk role terkait | 8.2 |
| REQ-UX-005 | Waktu ditampilkan dalam Asia/Jakarta | 9.3 |
| REQ-NFR-001 | Tidak ada data contoh yang tampil seolah produksi | 8.6, 9.3 |
| REQ-NFR-002 | Semua perubahan schema via migration | 9.3 |

## 2. Urutan pengerjaan

Mengikuti sprint di master prompt; perubahan urutan: **conflict prevention backend (Sprint 2) dikerjakan bersama schema (Sprint 1)** karena aturan konflik menentukan bentuk tabel, dan seluruhnya dapat diuji tanpa credential.

```
Sprint 1  DB-001 schema+RLS ─┬─ BOOK-001 conflict ─┬─ BOOK-002 RPC booking ── AVL-001 availability RPC
          FND-001 Flutter ───┴─ AUTH-001 login ─────┴─ AVL-002 UI availability
Sprint 2  BOOK-003 wizard → BOOK-004 daftar/detail/batal/ubah → APR-001 inbox approver
          AVL-003 kalender/timeline, ROOM-001 admin ruangan & penutupan, DASH-001 beranda
Sprint 3  OPS-001 RPC status persiapan → OPS-002 UI petugas, NOTIF-001 in-app
Sprint 4  ATT-001/002 absensi+QR, BOOK-005 completed/no_show, RPT-001..003
Sprint 5  SEC-001 review, QA-001 integration test di Supabase, REL-001 deployment
```

## 3. Status ringkas

Lihat `tasks/TASKS.md`. Per 2026-10-22: schema, aturan konflik, RPC booking/approval/pembatalan/perubahan jadwal, dan availability **selesai dan teruji di PostgreSQL 16**; fondasi Flutter, login, profil, dan halaman ketersediaan **selesai di sisi kode dan widget test**, belum diuji terhadap backend live (tidak ada credential).

## 4. Keputusan bisnis yang belum dikonfirmasi

Nilai sementara sudah diterapkan sebagai konfigurasi (bukan hard-code) sehingga bisa diubah tanpa rilis ulang.

| # | Pertanyaan (PRD §17) | Nilai sementara | Di mana diubah | Kritis? |
|---|---|---|---|---|
| Q1 | Ada ruangan fisik ke-5? | Tidak; 4 ruang fisik → 6 resource booking | Tabel `rooms` | Tidak (schema mendukung tambahan) |
| Q2 | UBP A & B boleh dipakai bersamaan? | **Tidak** (aman) | `rooms.allow_concurrent_children` pada UBP | **Ya** |
| Q3 | Siapa approver per unit? | Semua role `approver` dapat memutuskan semua pengajuan | — perlu tabel mapping | **Ya** |
| Q4 | Semua booking perlu approval? | Ya | `booking_policies.approval_required` | Ya |
| Q5 | SSO perusahaan? | Email + password Supabase Auth, signup dimatikan | Supabase Auth | Tidak untuk MVP |
| Q7 | Multimedia tetap atau inventaris? | Hanya fasilitas tetap per ruangan | `room_features` | Sedang |
| Q8/Q9 | Konsumsi internal/vendor? Kendaraan sebagai inventaris? | Hanya status permintaan, tanpa vendor/kendaraan | — | Tidak |
| Q10 | Absensi nama atau jumlah? | Model mendukung keduanya | `booking_attendees` | Tidak |
| Q11 | Cloud eksternal diizinkan? | Belum diketahui — lihat TD-001 | Infrastruktur | **Ya** (blok produksi) |
| Q12 | Buffer per ruangan? | 15/15 menit (seed dev) | `rooms.*_buffer_minutes` | Sedang |

### Asumsi tambahan (perlu validasi)

| ID | Asumsi |
|---|---|
| A-01 | PRD §3.2 menyebut "lima konfigurasi", tetapi 3 ruangan mandiri + UBP Full + UBP A + UBP B = **6 resource booking**. Diimplementasikan 6. |
| A-02 | Kapasitas maksimum = batas atas rentang indikatif PRD; kapasitas minimum = 1. Catatan: UBP A+B (2×25 = 50) < UBP Full (80); perlu konfirmasi admin fasilitas. |
| A-03 | Jam operasional default 07:00–17:00, satu hari (booking tidak boleh melewati tengah malam). |
| A-04 | Status `pending_approval` menahan slot. Kedaluwarsa setelah `pending_expiry_hours` (24 jam) atau saat rapat dimulai, mana yang lebih awal. Kedaluwarsa diproses saat ada operasi booking/approval; tampilan ketersediaan langsung mengabaikan pengajuan kedaluwarsa. |
| A-05 | Approver boleh menyetujui pengajuannya sendiri (belum ada segregation of duties). |
| A-06 | `super_admin` mewarisi semua hak role lain. |
| A-07 | Perubahan jadwal tidak mengembalikan booking `confirmed` ke `pending_approval`. |
| A-08 | Admin fasilitas boleh membatalkan/mengubah booking siapa pun (wajib alasan saat membatalkan milik orang lain) dan tidak terkena batas waktu kebijakan. |
| A-09 | Penutupan ruangan tidak boleh menimpa booking aktif; admin harus membatalkan/memindahkan booking terlebih dahulu. |
| A-10 | Booking `completed`/`no_show` tetap memegang slotnya (riwayat konsisten). |
| A-11 | Usulan definisi utilisasi (REQ-RPT-003): numerator = durasi `start_at..end_at` booking `confirmed`/`completed`/`no_show` (tanpa buffer); denominator = jam operasional dikurangi penutupan. Booking dibatalkan/ditolak tidak dihitung. |
| A-12 | Waktu di aplikasi memakai offset tetap UTC+7 (Asia/Jakarta tanpa DST). |
