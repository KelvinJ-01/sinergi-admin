# Setup checklist

- [ ] Flutter 3.47.9 aktif (`flutter --version`).
- [ ] `flutter pub get` berhasil.
- [ ] `config/supabase.local.json` berisi URL dan publishable key.
- [ ] Migration role/admin diterapkan.
- [ ] Migration sinkronisasi Auth ke `public.users` diterapkan setelah memeriksa skema tabel.
- [ ] Function `admin-users` berhasil di-deploy.
- [ ] Runtime Edge Function menyediakan `SUPABASE_SERVICE_ROLE_KEY` (server-only; jangan pernah menaruhnya di client).
- [ ] Akun operator diberi role `admin` pada `public.sinergi_user_roles`.
- [ ] SMTP Supabase aktif jika alur email OTP/confirmation digunakan.
- [ ] Admin Panel diuji dengan akun admin dan akun non-admin.
