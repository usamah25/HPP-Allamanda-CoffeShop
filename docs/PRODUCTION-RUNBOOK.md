# Production Runbook — Allamanda Kopi Bintaro (HPP App)

Dokumen teknis operasional untuk admin/pengembang saat menyiapkan akun, menjalankan aplikasi terhadap **Supabase Cloud**, dan mem-build rilis distribusi. *(Dokumen ini **tidak** menyimpan kata sandi, API key, maupun `service_role` key.)*

---

## 1. Informasi Project Supabase Cloud

| Item | Nilai |
|---|---|
| Nama project | `allamanda-hpp` |
| Project ref | `feshknthmfwfahlxpheq` |
| Organisasi | `davichidave25@gmail.com's Org` (paket **Free / \$0**) |
| Region | `ap-southeast-1` (Singapura) |
| Engine | PostgreSQL `17.12` |
| API URL | `https://feshknthmfwfahlxpheq.supabase.co` |
| Migrasi repositori | **`0001_init` s.d. `0014_ingredient_purchase_price_revert`** (`0001`–`0013` terpasang di Cloud; `0014` aditif pemulihan harga pembelian bahan tunggal) |
| Storage bucket privat | `product-photos`, `expense-receipts` (`public = false`, batas `300 KB`, WebP/JPEG) |

> **Aturan keamanan:** Aplikasi Flutter **hanya** menggunakan *Publishable key* (`sb_publishable_...`) atau legacy `anon` key melalui `--dart-define`. `service_role` / *secret key* **tidak boleh** dimasukkan ke kode, repositori Git, file build, maupun log.

---

## 2. Menyiapkan Akun Owner & Admin

Aplikasi Flutter tidak menyediakan halaman *self-signup* publik (`signInWithPassword` saja). Pembuatan akun dilakukan resmi melalui **Supabase Dashboard**:

1. Buka **Authentication → Users**:  
   `https://supabase.com/dashboard/project/feshknthmfwfahlxpheq/auth/users`
2. Klik **Add user → Create new user** dan centang **Auto Confirm User**:
   - **Akun Owner** (mis. email pemilik usaha) + kata sandi kuat.
   - **Akun Admin** (mis. email pengelola/admin kedai) + kata sandi kuat.
3. **Inisialisasi workspace utama (oleh Owner):**
   - Login pertama kali di aplikasi Flutter menggunakan **akun Owner**.
   - Masukkan nama usaha **`Allamanda Kopi Bintaro`** pada layar pembuatan workspace.
   - Aplikasi otomatis memanggil RPC `create_workspace_with_initial_data('Allamanda Kopi Bintaro')` yang:
     - menetapkan akun tersebut sebagai **`owner`**,
     - menjaga `is_demo = false` (workspace utama, terlindungi dari `delete_demo_workspace`), dan
     - mengisi data awal **Oktober & November 2026** secara idempoten (`17` bahan, `10` menu, `15` kategori pengeluaran bawaan, Okt `Rp18.310.000`, Nov `Rp19.315.000`, `21` snapshot HPP).
4. **Menambahkan akun Admin ke workspace yang sama (lewat SQL Editor Dashboard):**
   Jalankan di `https://supabase.com/dashboard/project/feshknthmfwfahlxpheq/sql/new` *(ganti kedua placeholder email)*:
   ```sql
   insert into public.workspace_members (workspace_id, user_id, role)
   select wm.workspace_id, u_admin.id, 'admin'::public.member_role
     from public.workspace_members wm
     join auth.users u_owner on u_owner.id = wm.user_id
     join auth.users u_admin on u_admin.email = 'admin@domain-anda.com'
    where u_owner.email = 'owner@domain-anda.com'
      and wm.role = 'owner'
   on conflict (workspace_id, user_id) do nothing;
   ```
   - Hak **`owner`**: seluruh fitur operasional + ubah pengaturan workspace (`rounding_step`, `capacity_mode`) + fungsi *owner-only*.
   - Hak **`admin`**: seluruh fitur operasional (bahan, pembelian bahan, menu/resep, pengeluaran, volume produksi, hitung HPP, simpan snapshot, laporan/ekspor); **tidak** dapat mengubah `workspaces` (`0 rows` oleh RLS).
5. **Tutup self-signup publik (wajib setelah akun dibuat):**
   - Buka **Authentication → Sign In / Providers → Email** di Dashboard.
   - Nonaktifkan **Allow new users to sign up** (`disable_signup = true`), lalu **Save**.
   - Pastikan **Anonymous Sign-Ins** tetap nonaktif (`false`).
   - *(Opsional disarankan)* Minta klien segera mengganti kata sandi sementara setelah serah terima.

---

## 3. Menjalankan Aplikasi Terhubung ke Supabase Cloud

Ambil *Publishable key* (`sb_publishable_...`) dari **Project Settings → API Keys** pada Supabase Dashboard, lalu jalankan:

```powershell
# Preview Chrome lokal terhubung ke Supabase Cloud (tanpa menulis key ke repo)
flutter run -d chrome --web-port 8088 `
  --dart-define=SUPABASE_URL=https://feshknthmfwfahlxpheq.supabase.co `
  --dart-define=SUPABASE_ANON_KEY=<PUBLISHABLE_OR_ANON_KEY>
```

---

## 4. Checklist Pengujian Produksi End-to-End (Cloud Live)

Setelah akun Owner & Admin aktif, jalankan seluruh langkah berikut pada aplikasi yang terhubung ke `https://feshknthmfwfahlxpheq.supabase.co`:

- [ ] **Perlindungan route:** akses `/beranda` saat belum login → otomatis redirect ke `/login`.
- [ ] **Login & Dashboard (`Beranda`):** login akun Owner, pastikan `November 2026` tampil `Rp19.315.000`, `5.810 unit`, `10 menu` (dan `Oktober 2026` `Rp18.310.000`).
- [ ] **Pengeluaran (`Biaya`):** tambah transaksi uji → cek total naik & tampil di `Laporan → Pengeluaran` → ubah nominal → hapus transaksi uji → total kembali `Rp19.315.000`.
- [ ] **Bahan baku (`Bahan`):** tambah/ubah bahan uji (atau arsipkan setelah selesai) dan cek `Opsi tambahan (opsional)`.
- [ ] **Pembelian bahan (`0012`):** catat pembelian ulang pada `Susu Fresh Milk Full Cream` → cek harga aktif berubah ke terbaru & total `Biaya` tetap `Rp19.315.000` (terpisah) → hapus catatan uji → harga kembali normal.
- [ ] **Menu & resep (`Resep`):** uji filter `Kopi`/`Non-Kopi`/`Makanan`, buka `Ubah Menu` pada `Es Kopi Gula Aren` (pratinjau bahan `Rp11.069`), cek `Cireng Bumbu Rujak`.
- [ ] **Hitung HPP & Harga Jual:** `Es Kopi Gula Aren` = `Rp13.863` → Margin `50%` bulat `Rp500` = `Rp28.000`; `Cireng Bumbu Rujak` = `Rp11.113`.
- [ ] **Laporan & Ekspor:** buka `Pengeluaran`, `Riwayat HPP` (terkunci), `Analisis` → unduh **PDF** & **Excel (.xlsx)** dan pastikan file valid.
- [ ] **Persistensi sesi:** lakukan perubahan kecil (atau cek data), **Logout**, **Login kembali** sebagai Owner & Admin, pastikan data tetap tersimpan dan peran tampil sesuai (`Pemilik` vs `Admin`).

---

## 5. Checklist Sebelum Build Release Android / Web

Temuan konfigurasi yang **wajib** diselesaikan sebelum mem-build APK/AAB rilis:

1. **Izin Internet Android (`android/app/src/main/AndroidManifest.xml`):** tambahkan `<uses-permission android:name="android.permission.INTERNET"/>` (saat ini baru ada di `src/debug/AndroidManifest.xml`).
2. **Label aplikasi Android:** ubah `android:label="allamanda_hpp"` menjadi `"Allamanda HPP"`.
3. **Lisensi Android SDK:** jalankan `flutter doctor --android-licenses`.
4. **Release Signing Keystore (`android/app/build.gradle.kts`):** ganti `signingConfigs.getByName("debug")` dengan keystore rilis (`key.jks` + `android/key.properties` yang masuk `.gitignore`).
5. **Perintah build (setelah poin 1–4 selesai):**
   ```powershell
   flutter build apk --release `
     --dart-define=SUPABASE_URL=https://feshknthmfwfahlxpheq.supabase.co `
     --dart-define=SUPABASE_ANON_KEY=<PUBLISHABLE_OR_ANON_KEY>
   ```
   *(Atau `flutter build appbundle --release` untuk Play Store / `flutter build web --release` untuk distribusi web.)*
