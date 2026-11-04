# ERD — SPARK

Sumber kebenaran: `supabase/migrations/`. Diagram ini merangkum relasi utama.

```mermaid
erDiagram
    auth_users ||--|| profiles : "id"
    departments ||--o{ profiles : department_id
    profiles ||--o{ user_roles : user_id
    rooms ||--o{ rooms : parent_resource_id
    rooms ||--o{ room_features : room_id
    rooms ||--o{ room_closures : room_id
    rooms ||--o{ bookings : room_id
    profiles ||--o{ bookings : organizer_id
    departments ||--o{ bookings : department_id
    bookings ||--o{ booking_slots : booking_id
    room_closures ||--o{ booking_slots : closure_id
    rooms ||--o{ booking_slots : resource_id
    bookings ||--o{ booking_facilities : booking_id
    bookings ||--o| booking_catering : booking_id
    bookings ||--o{ booking_transport : booking_id
    bookings ||--o{ booking_attendees : booking_id
    bookings ||--o{ booking_approvals : booking_id
    profiles ||--o{ notifications : user_id
    bookings ||--o{ notifications : related_booking_id

    rooms {
        uuid id PK
        text code UK
        uuid parent_resource_id FK
        text configuration_type "standalone|full|partition"
        bool allow_concurrent_children
        int min_capacity
        int max_capacity
        time open_time
        time close_time
        int setup_buffer_minutes
        int cleanup_buffer_minutes
        layout_type[] allowed_layouts
        bool is_active
    }
    bookings {
        uuid id PK
        text booking_code UK
        uuid organizer_id FK
        uuid room_id FK
        timestamptz start_at
        timestamptz end_at
        timestamptz setup_start_at "start - buffer"
        timestamptz setup_end_at "end + buffer"
        booking_status status
        timestamptz expires_at "pending hold"
        prep_status layout_status
    }
    booking_slots {
        bigint id PK
        uuid resource_id FK
        tstzrange period "EXCLUDE (resource_id =, period &&)"
        uuid booking_id FK
        uuid closure_id FK
    }
    booking_policies {
        bool id PK "single row"
        text timezone
        bool approval_required
        int min_lead_minutes
        int max_advance_days
        int min_duration_minutes
        int max_duration_minutes
        int pending_expiry_hours
        int cancel_min_minutes_before
        int reschedule_min_minutes_before
    }
```

## Penyimpangan / tambahan dari PRD §10

| Item | Alasan |
|---|---|
| `booking_slots` (baru) | Penegakan konflik oleh exclusion constraint, termasuk hirarki UBP dan maintenance. |
| `booking_policies` (baru) | Kebijakan booking dapat dikonfigurasi admin (PRD 4.5). |
| `rooms`: `allow_concurrent_children`, jam operasional, buffer, `allowed_layouts`, `admin_notes` | PRD 3.2, 3.3, 4.4 tahap 4. |
| `bookings`: `participant_type`, `responsible_person`, `reference`, `layout_notes`, `layout_status`, `expires_at`, `cancellation_reason` | PRD 4.4, 4.5, 4.7. |
| `booking_catering.booking_id` unik | Satu permintaan konsumsi per booking (PRD 4.4 tahap 6). |
| Enum Postgres untuk status/role/jenis | Nilai tervalidasi di database. |

## Aturan data

- Tidak ada `DELETE` dari klien untuk data transaksi (tidak ada policy delete pada booking).
- `audit_logs` hanya dapat dibaca `super_admin`, tidak dapat ditulis klien.
- Semua timestamp `timestamptz`; tampilan memakai `booking_policies.timezone` (default `Asia/Jakarta`).
