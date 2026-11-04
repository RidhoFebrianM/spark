# PRODUCT REQUIREMENTS DOCUMENT (PRD)
# SPARK — Sistem Pemesanan Area Rapat Kepri

**Organisasi:** PT PLN Indonesia Power UBP Kepri  
**Platform utama:** Mobile Application  
**Framework:** Flutter  
**Bahasa aplikasi:** Bahasa Indonesia  
**Target pengguna:** Karyawan, penyelenggara rapat, admin fasilitas, dan approver  
**Dokumen:** PRD v1.0  
**Status:** Draft untuk implementasi oleh AI coding agent

---

# 1. PRODUCT OVERVIEW

## 1.1 Latar Belakang

PT PLN Indonesia Power UBP Kepri memiliki kebutuhan penggunaan ruang rapat yang digunakan oleh berbagai unit kerja. Proses pemesanan yang belum terpusat berpotensi menyebabkan:

- Jadwal penggunaan ruang rapat bertabrakan.
- Pengguna tidak mengetahui ketersediaan ruangan secara real-time.
- Informasi jumlah peserta dan durasi rapat tidak terkoordinasi.
- Peralatan multimedia tidak tersedia saat rapat dimulai.
- Pengaturan meja dan kursi tidak sesuai kebutuhan rapat.
- Permintaan konsumsi tidak tercatat dengan baik.
- Penjemputan tamu atau narasumber tidak terkoordinasi.
- Absensi dan dokumentasi pelaksanaan rapat tersebar di berbagai media.

SPARK dibuat sebagai platform terpusat untuk mengelola seluruh kebutuhan tersebut melalui smartphone.

## 1.2 Product Vision

Menjadikan SPARK sebagai satu sumber informasi utama untuk pemesanan dan pengelolaan ruang rapat yang transparan, terjadwal, mudah digunakan, dan terukur.

## 1.3 Problem Statement

Bagaimana menyediakan sistem mobile yang memungkinkan karyawan melihat ketersediaan ruangan, memesan ruangan sesuai kebutuhan, mendapatkan kepastian status pemesanan, serta memastikan seluruh kebutuhan operasional rapat terkoordinasi sebelum kegiatan dimulai?

## 1.4 Product Goals

1. Mencegah pemesanan ruangan yang saling bertabrakan.
2. Menyediakan informasi ketersediaan ruangan secara real-time.
3. Mempermudah pemesanan melalui smartphone.
4. Mengintegrasikan kebutuhan ruangan, multimedia, konsumsi, dan transportasi tamu.
5. Mempermudah pencatatan kehadiran peserta.
6. Menyediakan riwayat pemesanan dan laporan utilisasi ruangan.
7. Mengurangi pekerjaan koordinasi manual oleh admin fasilitas.

## 1.5 Non-Goals untuk MVP

Versi pertama tidak wajib mencakup:

- Integrasi langsung dengan Microsoft Outlook atau Google Calendar.
- Integrasi otomatis dengan Zoom atau Microsoft Teams.
- Pemesanan hotel atau perjalanan dinas.
- Pengadaan barang dan pembayaran konsumsi.
- Sistem ERP atau HRIS yang kompleks.
- Aplikasi desktop terpisah.
- Sistem IoT untuk membuka pintu ruangan.

Fitur tersebut dapat dipertimbangkan setelah kebutuhan utama berjalan stabil.

---

# 2. TARGET USERS DAN ROLE

SPARK harus menggunakan role-based access control (RBAC).

## 2.1 Employee / Meeting Organizer

Karyawan yang mengajukan penggunaan ruang rapat.

Hak akses:
- Login ke aplikasi.
- Melihat daftar dan ketersediaan ruangan.
- Membuat pemesanan.
- Memilih tanggal, waktu, durasi, jumlah peserta, dan konfigurasi rapat.
- Meminta fasilitas multimedia, konsumsi, dan transportasi tamu.
- Melihat status pengajuan.
- Mengubah atau membatalkan pengajuan sesuai aturan.
- Melihat riwayat pemesanan miliknya.
- Melakukan check-in atau absensi jika ditunjuk sebagai penyelenggara.

## 2.2 Approver / Atasan

Pihak yang berwenang menyetujui pemesanan berdasarkan kebijakan perusahaan.

Hak akses:
- Melihat daftar pengajuan yang memerlukan persetujuan.
- Melihat detail agenda dan kebutuhan rapat.
- Menyetujui atau menolak pengajuan.
- Memberikan alasan penolakan.
- Melihat riwayat keputusan.

Persetujuan harus dapat diaktifkan atau dinonaktifkan melalui konfigurasi kebijakan.

## 2.3 Admin Fasilitas

Petugas yang mengelola ruang rapat dan kesiapan fasilitas.

Hak akses:
- Melihat seluruh pemesanan.
- Mengelola data ruangan.
- Mengatur kapasitas dan konfigurasi ruangan.
- Mengelola jadwal maintenance atau penutupan ruangan.
- Memverifikasi kebutuhan fasilitas.
- Memproses permintaan multimedia dan penataan ruangan.
- Melihat permintaan konsumsi dan penjemputan.
- Membantu perubahan jadwal dengan audit trail.
- Melakukan check-in atau mencatat pelaksanaan rapat sesuai kewenangan.

## 2.4 Admin Konsumsi / Operasional

Hak akses:
- Melihat permintaan konsumsi yang ditugaskan.
- Melihat jumlah peserta, waktu, lokasi, dan jenis konsumsi.
- Memperbarui status persiapan dan pengantaran konsumsi.

## 2.5 Admin Transportasi

Hak akses:
- Melihat permintaan penjemputan tamu atau narasumber.
- Melihat informasi operasional yang diperlukan untuk penjemputan.
- Memperbarui status penugasan dan penyelesaian.

## 2.6 Super Admin

Hak akses:
- Mengelola pengguna dan role.
- Mengelola konfigurasi aplikasi.
- Mengelola kebijakan booking.
- Mengakses seluruh laporan dan audit log.
- Mengelola master data dan konfigurasi ruangan.

**Catatan:** Satu pengguna boleh memiliki beberapa role jika memang dibutuhkan oleh struktur organisasi.

---

# 3. MASTER DATA RUANG RAPAT

## 3.1 Ruangan Awal

Data awal berdasarkan informasi yang tersedia:

| Ruangan | Kapasitas indikatif | Keterangan |
|---|---:|---|
| R. Anwijzing | 10–15 orang | Ruangan rapat |
| R. PLTD | 50–80 orang | Ruangan besar |
| R. UBP | 50–80 orang | Dapat dikonfigurasi menjadi dua bagian |
| R. Rapat Manager | 5–10 orang | Ruangan rapat kecil |

Kapasitas di atas merupakan data awal yang perlu dikonfirmasi oleh admin fasilitas sebelum digunakan sebagai batas pemesanan resmi.

## 3.2 Konfigurasi Ruangan UBP

Ruangan UBP harus mendukung tiga konfigurasi operasional:

1. UBP Full — satu ruangan utuh.
2. UBP A — bagian pertama, kapasitas awal indikatif 15–25 orang.
3. UBP B — bagian kedua, kapasitas awal indikatif 15–25 orang.

Sistem tidak boleh memperlakukan ketiga konfigurasi tersebut sebagai ruangan independen tanpa hubungan sumber daya.

### Aturan konflik wajib

- Booking UBP Full harus memblokir UBP A dan UBP B untuk periode yang sama.
- Booking UBP A harus memblokir UBP Full, tetapi tidak otomatis memblokir UBP B.
- Booking UBP B harus memblokir UBP Full, tetapi tidak otomatis memblokir UBP A.
- Booking UBP A dan UBP B dapat berlangsung bersamaan hanya jika konfigurasi fisik dan operasional memang memungkinkan.
- Admin harus dapat menutup salah satu atau seluruh konfigurasi UBP untuk maintenance.

Implementasikan konsep `parent_resource_id` atau mekanisme resource conflict yang setara.

**Asumsi desain:** daftar di atas merupakan empat ruangan fisik yang disebutkan, dengan UBP sebagai satu ruangan yang memiliki dua konfigurasi terpisah. Jumlah total pilihan booking menjadi lima konfigurasi. Jika jumlah ruangan fisik sebenarnya lima, master data harus dapat menampung ruangan tambahan tanpa perubahan struktur database.

## 3.3 Properti Master Ruangan

Setiap ruangan setidaknya mempunyai:

- ID unik.
- Nama ruangan.
- Kode ruangan.
- Deskripsi.
- Kapasitas minimum dan maksimum.
- Status aktif atau nonaktif.
- Lokasi.
- Daftar fasilitas yang tersedia.
- Konfigurasi ruangan.
- Hubungan dengan resource induk, jika ada.
- Jam operasional.
- Aturan waktu persiapan dan pembersihan.
- Status maintenance.
- Catatan admin.

---

# 4. CORE FEATURE REQUIREMENTS

## 4.1 Authentication & Profile

Fitur:
- Login pengguna.
- Logout.
- Informasi profil pengguna.
- Nama lengkap dan identitas pegawai sesuai sumber data yang tersedia.
- Unit kerja atau departemen.
- Role pengguna.
- Pengelolaan sesi autentikasi.

Untuk MVP, gunakan autentikasi yang dapat dikonfigurasi. Jika perusahaan telah memiliki SSO atau sistem identitas internal, integrasi dapat dilakukan setelah endpoint dan mekanismenya dikonfirmasi.

Jangan membuat sistem registrasi publik yang memungkinkan orang luar membuat akun perusahaan tanpa otorisasi.

## 4.2 Home Dashboard

Dashboard harus mengutamakan tindakan yang paling sering dilakukan melalui smartphone.

Komponen:
- Sapaan dan profil pengguna.
- Tombol utama "Pesan Ruang".
- Ringkasan pemesanan hari ini.
- Pemesanan mendatang.
- Status pengajuan yang sedang diproses.
- Daftar ruangan yang tersedia hari ini.
- Notifikasi terbaru.
- Pintasan ke riwayat booking.

Informasi ketersediaan pada dashboard harus mencerminkan status terkini dari backend.

## 4.3 Room Availability

Pengguna dapat melihat ketersediaan ruangan berdasarkan:

- Tanggal.
- Jam mulai.
- Jam selesai atau durasi.
- Jumlah peserta.
- Kapasitas.
- Jenis rapat: offline atau hybrid.
- Fasilitas yang diperlukan.

Tampilan yang direkomendasikan:
- Tampilan daftar ruangan dengan status tersedia atau tidak tersedia.
- Kalender harian.
- Timeline jadwal ruangan.
- Informasi kapasitas dan fasilitas.

Jangan hanya mengandalkan warna untuk menunjukkan status. Gunakan label teks dan ikon agar tetap mudah dipahami.

Status ruangan:
- Tersedia.
- Dipesan.
- Menunggu persetujuan.
- Maintenance.
- Tidak tersedia.

Status "menunggu persetujuan" harus dibedakan dari pemesanan yang sudah dikonfirmasi.

## 4.4 Create Booking

Form pemesanan dibuat bertahap agar nyaman digunakan di layar smartphone.

### Tahap 1 — Informasi rapat

Field:
- Judul rapat.
- Agenda atau tujuan rapat.
- Tanggal.
- Jam mulai.
- Jam selesai atau durasi.
- Unit kerja penyelenggara.
- Penanggung jawab rapat.

### Tahap 2 — Peserta dan metode rapat

Field:
- Jumlah peserta.
- Jenis peserta: internal, eksternal, atau campuran.
- Mode rapat: offline atau hybrid.
- Nama rapat atau referensi kegiatan jika diperlukan.
- Catatan tambahan.

Jumlah peserta harus divalidasi terhadap kapasitas konfigurasi ruangan yang dipilih.

Untuk rapat hybrid, sistem perlu menyediakan field atau checklist kebutuhan konferensi video dan kamera.

### Tahap 3 — Pilih ruangan

Sistem menampilkan kandidat ruangan yang:
- Tersedia pada periode yang diminta.
- Mampu menampung jumlah peserta.
- Tidak sedang maintenance.
- Memenuhi fasilitas wajib yang dipilih.

Pengguna dapat melihat alasan sebuah ruangan tidak memenuhi kebutuhan, misalnya kapasitas tidak cukup atau fasilitas yang dibutuhkan tidak tersedia.

### Tahap 4 — Pengaturan tempat

Pilihan:
- Round table.
- U-shape.
- Workshop.
- Seminar.

Pilihan harus dapat dikonfigurasi per ruangan. Jangan menganggap seluruh konfigurasi tersedia di semua ruangan.

Field tambahan:
- Jumlah meja atau kelompok meja, jika relevan.
- Kebutuhan khusus penataan.
- Catatan untuk petugas fasilitas.

### Tahap 5 — Multimedia

Pilihan kebutuhan:
- Pointer.
- Mikrofon.
- Speaker.
- Kamera Zoom atau perangkat kamera konferensi.
- Proyektor.
- TV.

Setiap item mempunyai:
- Nama fasilitas.
- Jumlah yang dibutuhkan.
- Ketersediaan.
- Catatan khusus.

Ketersediaan fasilitas harus berasal dari master inventaris atau konfigurasi fasilitas ruangan. Jika suatu perangkat merupakan fasilitas tetap, sistem tidak boleh menganggapnya sebagai inventaris lepas yang dapat dipinjam ke ruangan lain.

### Tahap 6 — Konsumsi

Pilihan:
- Tanpa konsumsi.
- Snack.
- Makan siang.
- Snack dan makan siang.

Field:
- Jumlah paket.
- Waktu penyajian.
- Catatan konsumsi.
- Status kebutuhan konsumsi.

Jika memungkinkan, jumlah paket mengikuti jumlah peserta secara otomatis, tetapi pengguna dapat mengajukan jumlah berbeda dengan validasi atau catatan.

Untuk MVP, kebutuhan khusus seperti alergi atau preferensi makanan harus bersifat opsional dan dikelola sesuai kebijakan privasi perusahaan.

### Tahap 7 — Penjemputan tamu atau narasumber

Field:
- Apakah membutuhkan penjemputan: ya/tidak.
- Nama tamu atau narasumber.
- Jumlah tamu.
- Tanggal dan waktu penjemputan.
- Titik penjemputan.
- Tujuan atau lokasi antar.
- Nomor kontak operasional jika diperlukan.
- Catatan untuk petugas transportasi.

Informasi pribadi tamu hanya boleh diakses oleh pengguna dan petugas yang memang memerlukan informasi tersebut.

### Tahap 8 — Review dan submit

Sebelum dikirim, tampilkan ringkasan:
- Agenda.
- Tanggal dan durasi.
- Ruangan.
- Jumlah peserta.
- Layout.
- Multimedia.
- Konsumsi.
- Penjemputan.
- Catatan.
- Kebijakan persetujuan.

Pengguna dapat kembali ke tahap sebelumnya tanpa kehilangan data.

Setelah submit:
- Buat nomor booking unik.
- Tampilkan status pengajuan.
- Kirim notifikasi jika sistem notifikasi tersedia.
- Simpan seluruh permintaan fasilitas sebagai bagian dari booking yang sama.

## 4.5 Booking Status & Approval Workflow

Status booking yang direkomendasikan:

1. `draft` — belum diajukan.
2. `pending_approval` — menunggu persetujuan.
3. `confirmed` — disetujui dan terkonfirmasi.
4. `rejected` — ditolak.
5. `cancelled` — dibatalkan.
6. `completed` — rapat selesai.
7. `no_show` — tidak hadir sesuai kebijakan.

Status persiapan fasilitas harus dipisahkan dari status booking. Sebagai contoh, booking dapat berstatus `confirmed` sedangkan permintaan konsumsi masih `pending`.

Aturan:
- Penolakan wajib disertai alasan.
- Perubahan jadwal harus menjalankan pemeriksaan konflik kembali.
- Pembatalan harus mencatat pengguna, waktu, dan alasan jika diperlukan.
- Booking yang sudah selesai tidak boleh diubah secara bebas.
- Pengajuan yang menunggu persetujuan harus mempunyai batas waktu proses yang dapat dikonfigurasi.
- Hak approve harus dibatasi berdasarkan role dan kebijakan perusahaan.

### Kebijakan pemesanan

Admin harus dapat mengatur:
- Batas minimal waktu pemesanan.
- Batas maksimal waktu pemesanan ke depan.
- Durasi minimum dan maksimum.
- Buffer persiapan dan pembersihan.
- Jam operasional.
- Apakah approval wajib.
- Aturan pembatalan.
- Aturan perubahan jadwal.

Jangan menanamkan kebijakan tersebut secara permanen di kode aplikasi.

## 4.6 Conflict Prevention

Ini merupakan fitur kritis SPARK.

Sistem wajib mencegah dua booking yang menggunakan sumber daya yang sama pada periode waktu yang tumpang tindih.

Gunakan aturan interval waktu:

`booking_start < existing_end AND booking_end > existing_start`

Periksa juga buffer waktu dan relasi resource UBP Full, UBP A, dan UBP B.

Pemeriksaan harus dilakukan di backend/database, bukan hanya di Flutter.

Skenario:
- Pengguna A dan B memilih ruangan yang sama dalam waktu hampir bersamaan.
- Keduanya melihat ruangan tersedia.
- Keduanya mengirim booking.
- Sistem hanya boleh menerima satu booking yang konflik sesuai kebijakan status dan approval.

Implementasikan operasi yang aman terhadap race condition, misalnya transaksi database, constraint yang sesuai, atau mekanisme locking yang tepat.

Jika booking berstatus `pending_approval`, tetapkan kebijakan apakah slot langsung ditahan sementara atau tetap dapat dipilih pengguna lain. Rekomendasi untuk MVP: tahan slot setelah pengajuan valid diterima, dengan mekanisme kedaluwarsa atau pembatalan yang jelas.

## 4.7 Facility Preparation Management

Setiap permintaan operasional memiliki status tersendiri.

Contoh:
- Penataan ruangan.
- Multimedia.
- Konsumsi.
- Transportasi.

Status yang dapat digunakan:
- `not_requested`.
- `pending`.
- `in_progress`.
- `ready`.
- `completed`.
- `cancelled`.

Petugas dapat memperbarui status sesuai kewenangannya.

Admin dapat melihat apakah seluruh kebutuhan sudah siap sebelum rapat dimulai.

---

# 5. ATTENDANCE / ABSENSI

## 5.1 Tujuan

Mencatat peserta yang hadir pada rapat dan menyediakan rekap kehadiran.

## 5.2 MVP Attendance

Fitur:
- Daftar peserta yang direncanakan.
- Pencatatan jumlah peserta aktual.
- Check-in peserta.
- Waktu kehadiran.
- Rekap peserta hadir.
- Status hadir dan tidak hadir jika daftar peserta tersedia.
- Ekspor rekap jika diperlukan.

Metode yang direkomendasikan:
- QR code unik per booking untuk mempermudah check-in.
- Pencatatan manual oleh penyelenggara atau admin sebagai alternatif.

QR code harus memiliki token yang tidak mudah ditebak, terkait dengan booking tertentu, serta divalidasi oleh backend.

Jangan mengandalkan nama atau nomor booking saja sebagai bukti autentikasi.

## 5.3 Attendance Privacy

Jika nama peserta tidak diwajibkan oleh kebijakan perusahaan, sistem dapat menyediakan pencatatan jumlah hadir saja.

Jika daftar nama diperlukan, data tersebut harus dibatasi aksesnya dan memiliki tujuan penggunaan yang jelas.

---

# 6. NOTIFICATIONS

Notifikasi diperlukan untuk mengurangi koordinasi manual.

Jenis notifikasi:
- Pengajuan berhasil dikirim.
- Booking disetujui.
- Booking ditolak beserta alasan.
- Booking dibatalkan.
- Jadwal rapat akan dimulai.
- Ada perubahan jadwal.
- Permintaan konsumsi diterima atau siap.
- Fasilitas multimedia siap.
- Penjemputan ditugaskan atau selesai.

Prioritas MVP:
1. Notifikasi di dalam aplikasi.
2. Push notification.
3. Integrasi email atau kanal internal setelah infrastruktur perusahaan dikonfirmasi.

Notifikasi tidak boleh menjadi satu-satunya sumber status. Status booking tetap harus bisa dilihat di aplikasi.

---

# 7. ADMIN DASHBOARD DAN REPORTING

Untuk MVP, admin operasional dapat menggunakan aplikasi Flutter yang sama dengan tampilan berdasarkan role. Jika dashboard membutuhkan banyak tabel dan pengelolaan master data, web admin dapat menjadi fase berikutnya.

## 7.1 Ringkasan Admin

Informasi:
- Total booking hari ini.
- Booking menunggu persetujuan.
- Ruangan sedang digunakan.
- Ruangan maintenance.
- Permintaan konsumsi yang belum siap.
- Permintaan multimedia yang belum siap.
- Permintaan transportasi yang belum diproses.

## 7.2 Laporan

Laporan yang direkomendasikan:
- Penggunaan ruangan per hari, minggu, dan bulan.
- Frekuensi penggunaan tiap ruangan.
- Total durasi penggunaan.
- Jumlah rapat berdasarkan unit kerja.
- Pembatalan dan penolakan.
- Kebutuhan multimedia.
- Konsumsi yang diminta.
- Rekap absensi.
- Persentase utilisasi ruangan.

Gunakan definisi utilisasi yang konsisten:

`Utilisasi = total durasi penggunaan terhitung / total durasi ruangan tersedia × 100%`

Aturan penghitungan harus ditetapkan, termasuk apakah waktu persiapan dan booking yang dibatalkan masuk ke denominator atau numerator.

---

# 8. MOBILE UX / UI REQUIREMENTS

## 8.1 Design Principles

- Mobile-first.
- Bahasa Indonesia.
- Mudah digunakan oleh karyawan nonteknis.
- Minim input manual berulang.
- Form bertahap.
- Status mudah dipahami.
- Responsif untuk berbagai ukuran smartphone.
- Memperhatikan aksesibilitas dan kontras teks.

## 8.2 Navigasi Utama

Gunakan bottom navigation dengan empat menu:

1. Beranda.
2. Jadwal.
3. Pemesanan.
4. Profil.

Menu notifikasi dapat diakses dari ikon pada bagian atas.

Fitur admin ditampilkan berdasarkan role, bukan kepada seluruh pengguna.

## 8.3 Halaman Utama

Komponen yang disarankan:
- Header SPARK.
- Ringkasan jadwal terdekat.
- Tombol utama "Pesan Ruang".
- Daftar ketersediaan ruang.
- Booking yang menunggu tindakan.
- Notifikasi ringkas.

## 8.4 Halaman Jadwal

Fitur:
- Filter tanggal.
- Daftar agenda.
- Filter ruangan.
- Detail waktu dan status.
- Detail booking.
- Tombol pembatalan atau perubahan sesuai hak akses.

## 8.5 Halaman Detail Booking

Tampilkan:
- Nomor booking.
- Status booking.
- Agenda dan waktu.
- Ruangan.
- Jumlah peserta.
- Konfigurasi layout.
- Multimedia.
- Konsumsi.
- Transportasi.
- Status persiapan.
- Riwayat perubahan.
- QR code check-in jika berlaku.

## 8.6 UI State

Setiap halaman harus menangani:
- Loading.
- Data kosong.
- Error jaringan.
- Akses ditolak.
- Data berhasil dimuat.
- Submit berhasil.
- Submit gagal.
- Konflik jadwal.
- Sesi login berakhir.

Jangan menampilkan data contoh seolah-olah data tersebut berasal dari server produksi.

---

# 9. TECHNICAL ARCHITECTURE

## 9.1 Frontend

Gunakan:
- Flutter.
- Dart.
- Material 3.
- Arsitektur feature-first.
- State management Riverpod sebagai pilihan awal.
- GoRouter untuk navigasi.
- Repository pattern untuk memisahkan UI dan data access.
- Model data yang terstruktur dan tervalidasi.

Versi dependency harus kompatibel satu sama lain dan ditetapkan saat proyek dibuat. Hindari menggunakan API atau package usang.

## 9.2 Backend

Pilihan awal yang direkomendasikan untuk MVP:

- Supabase.
- PostgreSQL.
- Supabase Auth.
- Row Level Security (RLS).
- Database migrations.
- Storage hanya jika diperlukan untuk lampiran atau dokumen.
- Realtime subscription jika dibutuhkan untuk pembaruan ketersediaan.

Alasan pemilihan:
- Data booking bersifat relasional.
- Konflik jadwal memerlukan validasi transaksi yang kuat.
- Relasi antar-ruangan dan laporan lebih alami ditangani oleh SQL.
- Role dan kebijakan akses dapat diterapkan pada backend.

Pilihan ini merupakan rekomendasi awal, bukan asumsi bahwa perusahaan sudah menyetujui penggunaan layanan cloud eksternal.

Jika kebijakan TI perusahaan mensyaratkan infrastruktur internal atau hosting tertentu, gunakan backend alternatif yang memenuhi ketentuan tersebut.

## 9.3 Architectural Principles

- Flutter tidak boleh menjadi sumber kebenaran untuk aturan booking.
- Semua keputusan otorisasi harus divalidasi di backend.
- Service role key dan secret backend tidak boleh dimasukkan ke aplikasi mobile.
- Perubahan database harus menggunakan migration.
- Semua timestamp disimpan secara konsisten dan ditampilkan menurut zona waktu lokal yang dikonfigurasi, dengan default `Asia/Jakarta`.
- Seluruh request harus memiliki error handling.
- Jangan menggunakan mock data setelah integrasi produksi diaktifkan.
- Pisahkan konfigurasi development, staging, dan production.

## 9.4 Recommended Project Structure

    lib/
      app/
        app.dart
        router.dart
        theme/
      core/
        constants/
        errors/
        network/
        utils/
        widgets/
      features/
        auth/
          data/
          domain/
          presentation/
        dashboard/
          data/
          domain/
          presentation/
        rooms/
          data/
          domain/
          presentation/
        bookings/
          data/
          domain/
          presentation/
        attendance/
          data/
          domain/
          presentation/
        notifications/
          data/
          domain/
          presentation/
        admin/
          data/
          domain/
          presentation/
        profile/
          data/
          domain/
          presentation/
      main.dart

Struktur tersebut dapat disesuaikan jika agent memilih pola yang lebih tepat, tetapi pemisahan tanggung jawab tetap wajib dijaga.

---

# 10. DATABASE DESIGN

Database awal harus mencakup entitas berikut.

## 10.1 `profiles`

Kolom:
- `id` — UUID, terkait dengan identitas autentikasi.
- `employee_code` — opsional sesuai sistem identitas perusahaan.
- `full_name`.
- `department_id`.
- `is_active`.
- `created_at`.
- `updated_at`.

## 10.2 `departments`

Kolom:
- `id`.
- `name`.
- `code`.
- `is_active`.

## 10.3 `user_roles`

Kolom:
- `id`.
- `user_id`.
- `role`.
- `created_at`.

Role harus divalidasi di backend. Jangan mempercayai role yang dikirim dari aplikasi client.

## 10.4 `rooms`

Kolom:
- `id`.
- `name`.
- `code`.
- `description`.
- `parent_resource_id`, nullable.
- `min_capacity`.
- `max_capacity`.
- `location`.
- `is_active`.
- `configuration_type`.
- `created_at`.
- `updated_at`.

Relasi resource harus dapat mendukung UBP Full, UBP A, dan UBP B.

## 10.5 `room_features`

Kolom:
- `id`.
- `room_id`.
- `feature_type`.
- `quantity`.
- `is_fixed`.
- `notes`.

## 10.6 `room_closures`

Kolom:
- `id`.
- `room_id`.
- `start_at`.
- `end_at`.
- `reason`.
- `created_by`.

Digunakan untuk maintenance atau penutupan sementara.

## 10.7 `bookings`

Kolom:
- `id`.
- `booking_code`.
- `organizer_id`.
- `department_id`.
- `room_id`.
- `title`.
- `agenda`.
- `meeting_mode`.
- `participant_count`.
- `start_at`.
- `end_at`.
- `setup_start_at`, nullable.
- `setup_end_at`, nullable.
- `layout_type`.
- `status`.
- `approved_by`, nullable.
- `approved_at`, nullable.
- `rejection_reason`, nullable.
- `cancelled_by`, nullable.
- `cancelled_at`, nullable.
- `notes`.
- `created_at`.
- `updated_at`.

Field tambahan dapat ditambahkan untuk mendukung audit dan aturan operasional.

## 10.8 `booking_facilities`

Kolom:
- `id`.
- `booking_id`.
- `facility_type`.
- `quantity`.
- `notes`.
- `fulfillment_status`.

## 10.9 `booking_catering`

Kolom:
- `id`.
- `booking_id`.
- `catering_type`.
- `quantity`.
- `serving_at`.
- `notes`.
- `status`.

## 10.10 `booking_transport`

Kolom:
- `id`.
- `booking_id`.
- `guest_name`.
- `guest_count`.
- `pickup_at`.
- `pickup_location`.
- `destination`.
- `contact_details`, nullable.
- `notes`.
- `status`.

Akses tabel ini harus dibatasi sesuai kebutuhan operasional.

## 10.11 `booking_attendees`

Kolom:
- `id`.
- `booking_id`.
- `participant_name`, nullable jika kebijakan hanya mencatat jumlah.
- `participant_identifier`, nullable.
- `attendance_status`.
- `checked_in_at`, nullable.
- `checked_in_by`, nullable.

## 10.12 `booking_approvals`

Kolom:
- `id`.
- `booking_id`.
- `approver_id`.
- `decision`.
- `reason`.
- `created_at`.

## 10.13 `notifications`

Kolom:
- `id`.
- `user_id`.
- `title`.
- `body`.
- `type`.
- `related_booking_id`, nullable.
- `read_at`, nullable.
- `created_at`.

## 10.14 `audit_logs`

Kolom:
- `id`.
- `actor_id`.
- `action`.
- `entity_type`.
- `entity_id`.
- `metadata`.
- `created_at`.

Audit log harus mencatat perubahan penting seperti approval, pembatalan, perubahan jadwal, dan perubahan konfigurasi ruangan.

### Database Rules

- Gunakan foreign key.
- Gunakan constraint untuk data penting.
- Tambahkan index pada `room_id`, `start_at`, `end_at`, `status`, `organizer_id`, dan kolom yang sering difilter.
- Gunakan transaksi untuk operasi booking.
- Jangan menyimpan daftar fasilitas atau peserta kompleks sebagai satu string bebas jika data tersebut perlu dicari atau dilaporkan.
- Jangan mengizinkan pengguna mengubah booking milik pengguna lain tanpa otorisasi.
- Hindari hard delete pada data transaksi yang perlu dipertahankan sebagai riwayat.

---

# 11. SECURITY & DATA GOVERNANCE

Sistem harus menerapkan prinsip least privilege.

Persyaratan:
- Autentikasi wajib untuk seluruh fitur internal.
- RLS atau kebijakan otorisasi backend harus aktif.
- Pengguna hanya dapat membaca dan mengubah data sesuai role.
- Pengajuan dan persetujuan harus divalidasi di server.
- Data penjemputan tamu hanya tersedia untuk pihak yang membutuhkan.
- Rahasia aplikasi tidak boleh ditanamkan di repository publik.
- Semua input harus divalidasi.
- Kesalahan backend tidak boleh membocorkan secret atau detail internal.
- Audit log tidak boleh dapat diubah sembarangan oleh pengguna biasa.
- Backup dan prosedur pemulihan harus direncanakan.
- Kebijakan retensi data harus ditentukan bersama pihak perusahaan.

Sebelum implementasi produksi, konfirmasikan kebijakan keamanan TI, klasifikasi data, lokasi hosting, dan aturan penyimpanan data perusahaan.

---

# 12. ACCEPTANCE CRITERIA

MVP dianggap memenuhi kebutuhan utama jika skenario berikut lulus pengujian.

## AC-01 — Ketersediaan Ruangan

Given pengguna memilih tanggal dan waktu tertentu, when sistem menampilkan ruangan, then ruangan yang konflik atau sedang maintenance tidak boleh ditampilkan sebagai tersedia untuk periode tersebut.

## AC-02 — Validasi Kapasitas

Given ruangan mempunyai kapasitas maksimum 15 orang, when pengguna memasukkan 20 peserta, then sistem menolak pilihan tersebut atau meminta pengguna memilih konfigurasi ruangan yang lebih sesuai.

## AC-03 — Konflik Booking

Given sebuah booking telah menahan slot waktu, when pengguna lain mencoba memesan resource yang konflik, then backend menolak pemesanan yang bertabrakan.

## AC-04 — UBP Full dan Split

Given UBP A sedang dipesan, when pengguna memilih UBP Full pada waktu yang konflik, then sistem menolak pemesanan.

Given UBP A sedang dipesan, when pengguna memilih UBP B pada waktu yang sama, then sistem mengizinkan pemesanan hanya jika kebijakan konfigurasi mengizinkannya.

## AC-05 — Approval

Given booking memerlukan persetujuan, when pengguna mengirim pengajuan, then status menjadi `pending_approval` dan keputusan hanya dapat dilakukan oleh role yang berwenang.

## AC-06 — Rejection

Given approver menolak pengajuan, when keputusan disimpan, then alasan penolakan wajib tersedia dan pengguna dapat melihat statusnya.

## AC-07 — Fasilitas

Given pengguna meminta multimedia dan konsumsi, when booking berhasil dibuat, then setiap permintaan tercatat dan dapat diproses petugas yang sesuai.

## AC-08 — Pembatalan

Given pengguna membatalkan booking sesuai kebijakan, when pembatalan berhasil, then status berubah, audit log dibuat, dan slot dilepas secara aman.

## AC-09 — Absensi

Given booking aktif dan pengguna yang berwenang membuka check-in, when peserta melakukan check-in dengan QR yang valid, then kehadiran tercatat di backend.

## AC-10 — Akses

Given pengguna biasa mencoba memanggil endpoint admin, when server memvalidasi permintaan, then akses ditolak meskipun pengguna memodifikasi aplikasi client.

## AC-11 — Mobile Usability

Given pengguna menggunakan smartphone, when membuat pemesanan normal, then seluruh langkah dapat diselesaikan tanpa harus membuka aplikasi desktop.

## AC-12 — Data Integrity

Given dua pengguna mengirim pemesanan secara bersamaan, when backend memproses keduanya, then tidak ada dua booking aktif yang melanggar aturan konflik resource.

---

# 13. TESTING STRATEGY

AI agent wajib membuat:

### Unit tests
- Validasi kapasitas.
- Validasi interval waktu.
- Validasi mode rapat.
- Validasi konfigurasi layout.
- Aturan konflik UBP.
- Transisi status booking.
- Otorisasi berdasarkan role.

### Integration tests
- Login dan profil.
- Membuat booking.
- Approval dan rejection.
- Pembatalan.
- Pemrosesan fasilitas.
- Attendance.
- Konflik transaksi database.

### Widget tests
- Form booking.
- Pemilihan ruangan.
- Kalender dan timeline.
- Status booking.
- Tampilan error dan loading.

### End-to-end tests
- Pengguna membuat booking sampai terkonfirmasi.
- Pengajuan ditolak.
- Booking dibatalkan.
- Dua pengguna mencoba memesan ruangan yang sama.
- UBP A dan UBP B dipesan bersamaan sesuai aturan.
- Admin memperbarui status persiapan rapat.

Jangan menyatakan fitur selesai hanya karena aplikasi dapat dijalankan. Acceptance criteria dan pengujian harus menjadi bukti implementasi.

---

# 14. DEVELOPMENT ROADMAP

## Phase 1 — Foundation

- Inisialisasi Flutter.
- Setup struktur proyek.
- Setup environment.
- Setup backend dan database.
- Authentication.
- Profile dan role.
- Master data ruangan.
- Migration dan seed data development.

## Phase 2 — Core Booking

- Dashboard.
- Room availability.
- Kalender dan timeline.
- Form booking.
- Validasi kapasitas.
- Konflik jadwal.
- Relasi konfigurasi UBP.
- Detail booking.
- Status dan approval.
- Pembatalan.

## Phase 3 — Operational Management

- Multimedia.
- Pengaturan layout.
- Konsumsi.
- Transportasi tamu.
- Status persiapan fasilitas.
- Notifikasi in-app.

## Phase 4 — Attendance & Reporting

- Check-in.
- QR code.
- Rekap kehadiran.
- Riwayat booking.
- Laporan utilisasi.
- Ekspor laporan.

## Phase 5 — Hardening & Release

- Pengujian keamanan.
- Pengujian konflik concurrent booking.
- Optimasi performa.
- Penanganan error dan konektivitas.
- UAT bersama perwakilan karyawan dan admin.
- Dokumentasi deployment.
- Persiapan rilis internal.

---

# 15. MVP PRIORITIZATION

| Prioritas | Fitur |
|---|---|
| P0 — Wajib | Login dan role |
| P0 — Wajib | Master data ruangan |
| P0 — Wajib | Ketersediaan ruangan |
| P0 — Wajib | Booking dan konflik jadwal |
| P0 — Wajib | Konfigurasi UBP Full/A/B |
| P0 — Wajib | Status booking dan approval |
| P0 — Wajib | Kapasitas dan durasi |
| P0 — Wajib | Layout dan multimedia |
| P1 — Penting | Konsumsi dan transportasi |
| P1 — Penting | Notifikasi |
| P1 — Penting | Status persiapan operasional |
| P1 — Penting | Riwayat dan absensi |
| P2 — Berikutnya | Laporan utilisasi lanjutan |
| P2 — Berikutnya | Integrasi kalender eksternal |
| P2 — Berikutnya | SSO perusahaan |
| P2 — Berikutnya | Integrasi Zoom/Teams |

Untuk peluncuran pertama, P0 wajib selesai dan teruji. P1 dapat dikerjakan bertahap sesuai prioritas perusahaan, tetapi model data sebaiknya sudah mendukung kebutuhan tersebut.

---

# 16. PRODUCT SUCCESS METRICS

Target angka ditetapkan setelah baseline penggunaan tersedia.

Metrik:
- Jumlah booking melalui SPARK.
- Persentase booking yang mengalami konflik.
- Persentase booking yang dibatalkan.
- Waktu rata-rata dari pengajuan hingga keputusan.
- Persentase permintaan fasilitas yang siap sebelum rapat.
- Tingkat utilisasi tiap ruangan.
- Persentase rapat dengan absensi tercatat.
- Tingkat keberhasilan pengguna menyelesaikan pemesanan.
- Jumlah masalah operasional yang dilaporkan.

Sasaran utama adalah menurunkan konflik jadwal dan meningkatkan kesiapan operasional, bukan sekadar meningkatkan jumlah pemesanan.

---

# 17. OPEN QUESTIONS / ASSUMPTIONS

AI agent harus menandai pertanyaan berikut sebagai konfigurasi atau keputusan yang memerlukan konfirmasi, bukan mengarang jawabannya.

1. Apakah terdapat satu ruangan fisik tambahan yang belum disebutkan?
2. Apakah UBP A dan UBP B dapat dipakai bersamaan tanpa gangguan suara atau aktivitas?
3. Siapa approver untuk tiap unit kerja?
4. Apakah seluruh booking membutuhkan approval?
5. Apakah karyawan memiliki akun perusahaan yang dapat digunakan untuk SSO?
6. Apakah terdapat sistem kalender internal yang perlu diintegrasikan?
7. Apakah fasilitas multimedia merupakan fasilitas tetap ruangan atau inventaris yang dapat dipindahkan?
8. Apakah konsumsi diproses oleh petugas internal atau vendor?
9. Apakah penjemputan menggunakan kendaraan operasional yang perlu dikelola sebagai inventaris?
10. Apakah absensi wajib mencatat nama peserta atau cukup jumlah peserta?
11. Apakah perusahaan mengizinkan penggunaan layanan cloud eksternal?
12. Berapa buffer waktu persiapan dan pembersihan setiap ruangan?

Gunakan nilai awal yang jelas dan mudah diubah melalui konfigurasi. Jangan menghambat pengembangan fitur lain hanya karena keputusan yang tidak kritis belum tersedia.

---

# 18. INSTRUCTIONS FOR AI CODING AGENT

Dokumen ini merupakan sumber kebutuhan utama untuk implementasi SPARK.

## General Rules

1. Gunakan Flutter dan Dart sebagai teknologi frontend mobile.
2. Implementasikan arsitektur modular dan mudah dirawat.
3. Prioritaskan P0 sebelum memperluas fitur.
4. Gunakan database relasional untuk data booking.
5. Implementasikan validasi konflik dan otorisasi di backend.
6. Jangan mengasumsikan data demo sebagai data produksi.
7. Jangan membuat credential, endpoint perusahaan, atau integrasi fiktif.
8. Jika credential atau akses layanan belum tersedia, buat konfigurasi environment dan dokumentasikan kebutuhan integrasinya.
9. Gunakan migration untuk seluruh perubahan schema.
10. Jangan menyimpan secret backend di aplikasi Flutter.
11. Terapkan loading, empty, error, dan success state di setiap fitur utama.
12. Gunakan Bahasa Indonesia untuk UI.
13. Ikuti acceptance criteria dalam PRD.
14. Buat test untuk aturan bisnis yang kritis.
15. Dokumentasikan asumsi yang belum dikonfirmasi.

## Implementation Workflow

Kerjakan secara berurutan:

**Step 1 — Inspect**

- Periksa repository yang tersedia.
- Identifikasi teknologi dan struktur yang sudah ada.
- Jangan menghapus implementasi yang sudah valid.
- Catat keputusan teknis dan asumsi.

**Step 2 — Plan**

- Buat implementation plan.
- Buat rancangan arsitektur.
- Buat ERD.
- Buat daftar migration.
- Buat daftar screen dan route.
- Identifikasi risiko konflik jadwal dan akses data.

**Step 3 — Foundation**

- Setup Flutter.
- Setup state management dan routing.
- Setup design system.
- Setup autentikasi.
- Setup backend dan database.
- Setup seed data development.

**Step 4 — Implement Core Features**

- Master data ruangan.
- Availability.
- Booking.
- Conflict prevention.
- UBP resource hierarchy.
- Approval.
- Cancellation.

**Step 5 — Implement Operational Features**

- Layout.
- Multimedia.
- Konsumsi.
- Transportasi.
- Notifications.
- Attendance.

**Step 6 — Verify**

- Jalankan formatter dan analyzer.
- Jalankan unit, widget, dan integration tests.
- Uji konflik booking secara bersamaan.
- Verifikasi kebijakan akses.
- Verifikasi setiap acceptance criteria.

**Step 7 — Deliver**

Sediakan:
- Source code yang dapat dijalankan.
- Database migrations.
- Seed data development.
- `.env.example` tanpa secret.
- Petunjuk menjalankan proyek.
- Dokumentasi arsitektur.
- Dokumentasi setup backend.
- Hasil pengujian.
- Daftar fitur selesai dan belum selesai.
- Daftar asumsi yang masih membutuhkan keputusan manusia.

## Definition of Done

Sebuah fitur hanya dianggap selesai jika:
- UI telah diimplementasikan.
- Integrasi backend berfungsi.
- Validasi dan otorisasi berjalan.
- Loading dan error state tersedia.
- Test yang relevan lulus.
- Dokumentasi diperbarui.
- Tidak ada klaim bahwa integrasi eksternal aktif jika belum benar-benar terhubung.

**Prioritas tertinggi SPARK adalah kebenaran data ketersediaan ruangan dan pencegahan double booking. Jangan mengorbankan integritas jadwal demi mempercepat UI.**

---

# END OF PRD

Dokumen ini menjadi baseline implementasi SPARK v1.0. Perubahan kebutuhan harus dicatat sebagai revisi PRD, bukan diterapkan melalui asumsi tersembunyi di dalam kode.
