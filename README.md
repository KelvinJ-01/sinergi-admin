# Sinergi Admin Panel

Admin Panel berbasis **Flutter Web** untuk pengelolaan akun pengguna Sinergi Mobile App. Project sudah dirapikan menjadi aplikasi web khusus User Management; modul demo dan target platform native yang tidak digunakan dihapus.

## Fitur

- Login menggunakan Supabase Auth.
- Pemeriksaan role `admin` melalui `public.sinergi_user_roles`.
- Daftar akun dari Supabase Auth, pencarian nama/email/nomor/UUID, dan filter status.
- Informasi akun: nama, email, nomor telepon, waktu registrasi, login terakhir, dan verifikasi email.
- Ubah nama akun. Perubahan disinkronkan ke `public.users` melalui trigger database.
- Suspend dan aktifkan kembali akun menggunakan Supabase Auth Admin API.
- Pencatatan tindakan admin pada `public.admin_activity_logs`.
- Layout responsif desktop dan mobile.

**Penghapusan permanen akun tidak disediakan pada UI.** `public.users` menjadi induk relasi `households`, dan data rumah tangga memiliki histori perangkat serta konsumsi energi. Penangguhan akun lebih aman daripada hard-delete yang dapat merusak relasi atau histori.

## Jalankan di GitHub Codespaces

Project memakai Flutter **3.47.9** (lihat `.fvmrc`). Dev Container sudah disediakan.

```bash
flutter pub get
flutter run -d web-server \
  --web-hostname 0.0.0.0 \
  --web-port 8080 \
  --dart-define-from-file=config/supabase.local.json
```

File `config/supabase.local.json` berisi URL dan publishable key yang sama dengan aplikasi Sinergi pada arsip yang Anda kirim. File ini masuk `.gitignore`. Bila file tersebut tidak tersedia di Codespace, jalankan `cp config/supabase.example.json config/supabase.local.json`, lalu isi URL project dan publishable key dari Supabase Dashboard.

> `SUPABASE_PUBLISHABLE_KEY` aman digunakan di client Flutter selama RLS aktif. Jangan pernah memasukkan `service_role` atau `sb_secret` key ke file konfigurasi Flutter, GitHub, atau browser.

## Setup Supabase

### 1. Terapkan migration

Jalankan melalui Supabase SQL Editor atau migration workflow, berurutan:

1. `supabase/migrations/202612180001_sinergi_admin.sql`
2. `supabase/migrations/202612190001_sync_auth_users.sql`

Migration kedua memerlukan `public.users` dengan kolom `id` (UUID), `name`, `email`, dan `phone`, konsisten dengan model user dari aplikasi mobile. Migration memeriksa kolom tersebut dan akan berhenti dengan pesan yang jelas jika skema database berbeda. Kolom `role_id` dan `status` yang belum memiliki default akan diberi default `1` dan `active`, mengikuti model mobile saat ini. Kolom `NOT NULL` lain harus sudah memiliki default; migration akan menolak melanjutkan bila menemukan kolom wajib tambahan. Pastikan juga data role dengan ID `1` tersedia apabila `role_id` memiliki foreign key.

Migration kedua membuat trigger `auth.users` → `public.users`. Ini memperbaiki kondisi saat akun berhasil dibuat di Supabase Auth, tetapi belum mempunyai baris pasangan di `public.users` ketika aplikasi menyimpan `households`.

### 2. Deploy Supabase Edge Function

Dari root repository, pastikan Supabase CLI sudah terhubung ke project yang benar, lalu jalankan:

```bash
supabase login
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy admin-users
```

Function `admin-users` menggunakan JWT pengguna yang sedang login untuk autentikasi, kemudian memeriksa `sinergi_user_roles.role = 'admin'` di server. Fungsi menggunakan `SUPABASE_SERVICE_ROLE_KEY` yang disediakan runtime Edge Function untuk menjalankan Auth Admin API dan menulis audit log. Kunci ini hanya digunakan di sisi server; jangan menaruhnya di file konfigurasi Flutter atau browser. Supabase mendokumentasikan kunci server/secret sebagai kredensial backend yang melewati RLS, sedangkan publishable key memang untuk client. <https://supabase.com/docs/guides/functions/secrets>

Function memverifikasi JWT (`verify_jwt = true`) dan tetap melakukan pemeriksaan role admin di dalam handler. CORS bukan mekanisme otorisasi; role check di server adalah kontrol akses utamanya.

### 3. Tetapkan administrator pertama

Buat akun melalui aplikasi Sinergi atau Supabase Auth terlebih dahulu. Setelah akun muncul di Authentication → Users, jalankan SQL berikut dengan mengganti email administrator:

```sql
insert into public.sinergi_user_roles (user_id, role)
select id, 'admin'
from auth.users
where email = 'admin@domainanda.com'
on conflict (user_id)
do update set role = excluded.role;
```

Role `admin` tidak bisa ditetapkan dari UI atau metadata yang dapat diubah pengguna. Ini disengaja agar akun mobile biasa tidak dapat menaikkan hak aksesnya sendiri.

### 4. Konfigurasi redirect dan email

Panel menggunakan email/password sign-in. Untuk alur registrasi dan verifikasi pengguna mobile, pertahankan konfigurasi Email Auth/SMTP yang telah digunakan aplikasi Sinergi. Admin Panel saat ini tidak mengubah email pengguna dan tidak menghapus akun; perubahan email memerlukan alur konfirmasi tersendiri.

## Build untuk deployment

```bash
flutter build web --release \
  --dart-define-from-file=config/supabase.local.json
```

Deploy isi folder `build/web` ke hosting static yang mendukung Flutter Web. Gunakan HTTPS pada production dan daftarkan URL origin yang benar di Supabase Auth URL Configuration bila Anda menambahkan callback flow di masa depan.

## Struktur penting

```text
lib/
  core/
    config/       # Konfigurasi build-time Supabase
    models/       # Model akun Auth
    services/     # Pemanggilan Edge Function admin-users
    theme/        # Warna Sinergi
    widgets/      # Brand mark/wordmark Sinergi
  features/
    auth/         # Login dan role gate
    users/        # User Management, detail, edit nama
  shared/         # Admin shell/sidebar/top bar
supabase/
  functions/admin-users/  # Server-side Auth Admin API
  migrations/             # Role, activity log, dan sinkronisasi user
web/                      # Flutter Web entrypoint dan PWA icons
```

## Catatan keamanan dan operasional

- Daftar akun berasal dari Supabase Auth Admin API, bukan query langsung ke `auth.users` dari browser.
- Kunci server tidak pernah dikirim ke Flutter.
- Semua operasi Edge Function memvalidasi JWT aktif dan role admin.
- Migration role/audit tidak mengubah RLS tabel bisnis `public.users` maupun `public.households`.
- Administrator tidak dapat menangguhkan akun yang sedang digunakan.
- Function memuat maksimal 10.000 akun per permintaan. Untuk skala lebih besar, tambahkan pagination server-side/cursor sebelum jumlah akun mendekati batas tersebut.
- Tindakan ubah nama, suspend, dan reaktivasi dicatat pada `admin_activity_logs`.

## Logo dan aset branding

Admin Panel menggunakan **logo resmi Sinergi** dari arsip `SINERGI Logo.zip` yang disediakan. Logo lengkap (simbol + wordmark) digunakan pada halaman login dan sidebar; simbol saja digunakan untuk favicon serta ikon PWA.

- `assets/branding/sinergi-logo.png` — PNG transparan yang sudah dipangkas area kosongnya untuk tampilan Flutter.
- `assets/branding/sinergi-icon.png` — simbol resmi dalam PNG transparan.
- `assets/branding/source/*.svg` — file SVG master untuk kebutuhan desain dan ekspor ulang.
- `web/favicon.png` dan `web/icons/` — favicon serta ikon PWA 192×192 dan 512×512.

Warna tema utama diselaraskan dengan file SVG resmi (`#014D41` dan `#FCB316`). Flutter memakai PNG secara langsung sehingga tidak memerlukan package SVG tambahan; file SVG master tetap disimpan agar logo dapat diekspor ulang tanpa kehilangan kualitas.
