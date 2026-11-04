# Arsitektur — SPARK

## 1. Gambaran

```
Flutter app (Riverpod, GoRouter)  ──HTTPS──▶  Supabase
  presentation → repository                    ├─ Auth (email+password, signup off)
  (tidak ada aturan bisnis final)              ├─ PostgREST: SELECT tabel (dibatasi RLS)
                                               └─ RPC (security definer): satu-satunya jalur tulis booking
                                                      └─ PostgreSQL: constraint + exclusion + trigger + audit
```

Prinsip: **database adalah sumber kebenaran** untuk ketersediaan, konflik, otorisasi, dan transisi status (PRD 9.3). Flutter hanya memvalidasi input untuk kenyamanan pengguna.

## 2. Frontend

Feature-first (PRD 9.4):

```
lib/
  main.dart                 init env, Supabase, ProviderScope (retry otomatis dimatikan)
  app/  app.dart router.dart home_shell.dart theme.dart
  core/ env.dart app_failure.dart jakarta_time.dart
  features/
    auth/      data/auth_repository.dart  domain/user_profile.dart  presentation/login_page.dart
    rooms/     data/rooms_repository.dart domain/room_availability.dart presentation/availability_page.dart
    profile/   presentation/profile_page.dart
```

- **Error:** semua repository mengubah exception menjadi `AppFailure(code, message)`. Backend mengirim pesan berbentuk `KODE: pesan` (mis. `CONFLICT`, `CAPACITY`, `FORBIDDEN`); pesan lain diganti teks umum agar detail internal tidak bocor.
- **Waktu:** UI memakai jam dinding Asia/Jakarta (`jakartaToUtc`), backend menyimpan `timestamptz`.

### Screen & route

| Route | Screen | Status |
|---|---|---|
| `/login` | LoginPage | ada |
| `/beranda` | AvailabilityPage (cek ketersediaan) | ada; beranda lengkap = TASK-DASH-001 |
| `/jadwal` | kalender/timeline | placeholder berlabel (TASK-AVL-003) |
| `/pemesanan` | daftar/form booking | placeholder berlabel (TASK-BOOK-003/004) |
| `/profil` | ProfilePage + keluar | ada |

Rencana: `/pemesanan/baru` (wizard), `/pemesanan/:id` (detail), `/approval`, `/admin/ruangan`, `/notifikasi` — menu admin hanya ditampilkan berdasarkan role (PRD 8.2), tetapi tetap divalidasi server.

## 3. Backend

### Tabel & helper — lihat [ERD.md](ERD.md).

### RPC (schema `public`, `security definer`, `search_path = ''`)

| RPC | Siapa | Fungsi |
|---|---|---|
| `room_availability(start, end, participants?)` | user aktif | status tiap ruangan + alasan, tanpa detail booking orang lain |
| `create_booking(...)` | user aktif | validasi + booking + fasilitas/konsumsi/transport dalam satu transaksi |
| `approve_booking(id)` | approver | `pending_approval → confirmed` |
| `reject_booking(id, reason)` | approver | `pending_approval → rejected`, alasan wajib |
| `cancel_booking(id, reason?)` | pemilik / admin fasilitas | `pending_approval|confirmed → cancelled` |
| `reschedule_booking(id, start, end, room?)` | pemilik / admin fasilitas | cek ulang validasi & konflik |

Fungsi internal ada di schema `private` (tidak diekspos PostgREST): `has_role`, `require_user`, `conflict_resources`, `sync_*_slots`, `booking_window_issue`, `validate_*`, `expire_pending_bookings`, `audit`, `notify`.

### Kode error

| errcode | HTTP (PostgREST) | Prefix pesan |
|---|---|---|
| `23P01` | 409 | `CONFLICT` |
| `22023` | 400 | `CAPACITY`, `INVALID_TIME`, `INVALID_DURATION`, `OUTSIDE_HOURS`, `TOO_SOON`, `TOO_FAR`, `TOO_LATE`, `LAYOUT_NOT_ALLOWED`, `FACILITY_UNAVAILABLE`, `INVALID_STATUS`, `VALIDATION`, `ROOM_INACTIVE` |
| `42501` | 403 | `FORBIDDEN` |
| `P0002` | 404 | `NOT_FOUND` (juga untuk booking milik orang lain, agar keberadaannya tidak bocor) |

## 4. Alur booking & approval

```mermaid
stateDiagram-v2
    [*] --> pending_approval: create_booking (approval_required)
    [*] --> confirmed: create_booking (approval tidak wajib)
    pending_approval --> confirmed: approve_booking [approver]
    pending_approval --> rejected: reject_booking [approver, alasan wajib]
    pending_approval --> cancelled: cancel_booking [pemilik/admin]
    pending_approval --> cancelled: kedaluwarsa (expires_at)
    confirmed --> cancelled: cancel_booking [pemilik/admin]
    confirmed --> completed: TASK-BOOK-005
    confirmed --> no_show: TASK-BOOK-005
    note right of pending_approval: menahan slot
    note right of confirmed: menahan slot
```

Status yang menahan slot: `pending_approval`, `confirmed`, `completed`, `no_show`. Status persiapan (`layout_status`, `booking_facilities.fulfillment_status`, `booking_catering.status`, `booking_transport.status`) terpisah dari status booking.

```mermaid
sequenceDiagram
    participant U as Pemohon (Flutter)
    participant DB as Supabase RPC/PostgreSQL
    participant A as Approver (Flutter)
    U->>DB: room_availability(start, end, n)
    DB-->>U: status per ruangan
    U->>DB: create_booking(...)
    DB->>DB: validasi → insert booking → trigger tulis booking_slots (EXCLUDE)
    alt bentrok (termasuk request paralel)
        DB-->>U: 409 CONFLICT
    else ok
        DB->>DB: fasilitas/konsumsi/transport, audit, notifikasi
        DB-->>U: booking (pending_approval, SPK-YYYYMMDD-NNNNN)
        A->>DB: approve_booking / reject_booking(alasan)
        DB-->>U: notifikasi in-app + status terbaru
    end
```

## 5. Konflik resource UBP

Setiap booking/penutupan menulis satu baris `booking_slots` per resource yang ditempatinya; `EXCLUDE (resource_id =, period &&)` melarang dua baris tumpang tindih pada resource yang sama. Periode = `[start − buffer persiapan, end + buffer pembersihan)`.

| Booking pada | Resource yang ditempati (`allow_concurrent_children = false`, default) | (`= true`) |
|---|---|---|
| UBP Full | UBP, UBP-A, UBP-B | UBP, UBP-A, UBP-B |
| UBP A | UBP-A, **UBP** | UBP-A |
| UBP B | UBP-B, **UBP** | UBP-B |
| Penutupan UBP Full | UBP, UBP-A, UBP-B | sama |
| Penutupan UBP A | UBP-A | sama |

```mermaid
flowchart LR
    F[Booking UBP Full] --> P((slot UBP))
    F --> SA((slot UBP-A))
    F --> SB((slot UBP-B))
    A[Booking UBP A] --> SA
    B[Booking UBP B] --> SB
    A -. jika A+B tidak diizinkan .-> P
    B -. jika A+B tidak diizinkan .-> P
```

Akibatnya: Full ⇄ A dan Full ⇄ B selalu bentrok (berbagi slot A/B); A ⇄ B bentrok hanya jika keduanya juga menempati slot UBP. Mengubah `parent_resource_id`/`allow_concurrent_children` menghitung ulang slot semua booking mendatang; bila hasilnya bentrok, perubahan ditolak.

Konkurensi: dua transaksi yang menyisipkan slot bentrok diserialkan oleh exclusion constraint — transaksi kedua menunggu yang pertama commit lalu gagal `23P01`. Tidak bergantung pada isolation level atau lock aplikasi.
