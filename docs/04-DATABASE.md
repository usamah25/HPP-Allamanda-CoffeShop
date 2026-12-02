# 04 — Database

Skema lengkap: `supabase/migrations/0001_init.sql` (baseline beku), `supabase/migrations/0002_estimate_metadata.sql` (metadata Estimasi/Aktual), `supabase/migrations/0003_catalog_and_recipe_hardening.sql` (pengerasan katalog, riwayat harga append-only, proteksi satuan, indeks, dan batas Storage), `supabase/migrations/0004_data_entry_support.sql` (RPC dukungan input data `save_allocations`, `data_readiness`, `recipe_material_breakdown`, constraint non-blank & indeks ABC), `supabase/migrations/0005_seed_demo_data.sql` (auto-generated oleh `tools/gen_demo_seed.py`: RPC on-demand `seed_demo_data` untuk workspace kosong tanpa auto-insert saat migrasi), dan `supabase/migrations/0006_phase6_history_hardening.sql` (indeks komposit riwayat `calculations` dan trigger proteksi `BEFORE DELETE` untuk melarang penghapusan langsung baris riwayat sambil tetap mempertahankan `ON DELETE CASCADE` penghapusan workspace). Dokumen ini menjelaskan niatnya.

## Entitas
- **workspaces** (+ `rounding_step`, `capacity_mode`), **workspace_members**: batas data per usaha; RLS `is_member(workspace_id)`. Pembuatan workspace baru dilakukan melalui RPC `create_workspace(p_name)` yang memvalidasi autentikasi (`auth.uid()`) dan nama tidak kosong, lalu otomatis memberi peran `owner`.
- **ingredients** (+ `waste_pct`, `is_estimate`, `source_note`), **ingredient_categories**, **ingredient_price_history** (+ `is_estimate`, `source_note`; append-only via trigger `SECURITY DEFINER` saat `INSERT` atau perubahan `purchase_price`, `purchase_qty_base`, `purchased_at`, `is_estimate`, atau `source_note`).
- **products** (`yield_qty`, `yield_label`, `is_active`, `photo_path`), **recipe_items** (takaran satuan dasar). Produk yang sudah memiliki riwayat perhitungan tidak dihapus permanen melalui aplikasi; gunakan `is_active = false`.
- **activities** (jenis labor/overhead, nama driver).
- **resource_costs** (biaya sumber daya per bulan, + `is_estimate`, `source_note`) dan **resource_allocations** (persentase ke aktivitas; total per biaya wajib tepat 100% lewat constraint trigger).
- **activity_capacity** (kapasitas driver per aktivitas per bulan, + `is_estimate`, `source_note`).
- **product_activity_usage** (driver per batch menu, + `is_estimate`, `source_note`) dan **production_volumes** (unit per bulan; untuk rekonsiliasi dan mode absorb_all, + `is_estimate`, `source_note`).
- **calculations**: riwayat immutable + snapshot JSONB.
- Fungsi: `create_workspace`, `activity_rates`, `hpp_calculate`, `price_suggest`, `save_calculation`, `period_reconciliation`, `save_allocations`, `data_readiness`, `recipe_material_breakdown`, `seed_demo_data`.

## Aturan
- Semua tabel punya `workspace_id`; **foreign key komposit** `(workspace_id, id)` pada seluruh relasi lintas tabel mencegah data satu usaha menunjuk data usaha lain.
- **Metadata Estimasi vs Aktual** (`0002_estimate_metadata.sql`): pada 5 tabel input kuantitatif (`ingredients`, `resource_costs`, `activity_capacity`, `product_activity_usage`, `production_volumes`), `is_estimate` bernilai default `true`. Jika `is_estimate = false` (Aktual), `CHECK` constraint mewajibkan `source_note` terisi (tidak `null`/kosong) sebagai bukti fisik.
- **Riwayat harga bahan append-only** (`0003_catalog_and_recipe_hardening.sql`): pada `ingredient_price_history`, klien `authenticated` hanya memiliki policy `SELECT` (tidak ada `INSERT`, `UPDATE`, maupun `DELETE` langsung). Trigger melarang `UPDATE`/`DELETE`, dan composite FK `(workspace_id, ingredient_id)` memakai `ON DELETE RESTRICT` sehingga bahan yang sudah memiliki riwayat harga tidak dapat dihapus permanen (gunakan `is_archived = true`).
- **Proteksi satuan bahan terpakai resep** (`0003_catalog_and_recipe_hardening.sql`): `ingredients.base_unit` tidak dapat diubah bila bahan sudah dipakai pada `recipe_items`.
- RLS wajib di semua tabel. Pada `calculations`, klien `authenticated` hanya memiliki policy `SELECT`: **tidak ada `INSERT`, `UPDATE`, maupun `DELETE` langsung dari klien**. Penulisan snapshot hanya dilakukan server-side melalui RPC `save_calculation` (`SECURITY DEFINER` dengan validasi autentikasi dan membership), trigger `forbid_update` mencegah segala `UPDATE`, dan trigger `trg_calc_no_delete` (`0006_phase6_history_hardening.sql`) menolak `DELETE` langsung sambil mempertahankan `ON DELETE CASCADE` ketika workspace dihapus.
- Hapus bahan yang dipakai resep atau memiliki riwayat harga ditolak (`on delete restrict`); gunakan `is_archived`. Produk dengan riwayat perhitungan dinonaktifkan via `is_active = false`.
- Setiap migrasi baru: tabel/kolom + RLS + constraint + indeks pada kolom FK/filter. Baseline `0001_init.sql` dibekukan setelah commit awal.
- Tidak ada `float`/`double precision`; kolom uang/kuantitas `NUMERIC` tak terbatas.

## Storage
Bucket privat `product-photos`; batas ukuran server 300 KB (`file_size_limit = 307200`) dengan MIME `image/webp` dan `image/jpeg` (klien mengompresi target ≤ 200 KB WebP, fallback JPEG); path `"{workspace_id}/{product_id}_{uuid}.{ext}"`; kebijakan RLS memvalidasi format UUID pada segmen folder pertama (`CASE WHEN`) sebelum memanggil `is_member(...)`.
