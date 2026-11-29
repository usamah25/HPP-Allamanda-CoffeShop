# 04 — Database

Skema lengkap: `supabase/migrations/0001_init.sql` (baseline beku) dan `supabase/migrations/0002_estimate_metadata.sql` (metadata Estimasi/Aktual). Demo seed dipisahkan di `supabase/seeds/demo_seed.sql` dan tidak dijalankan sebagai migrasi otomatis. Dokumen ini menjelaskan niatnya.

## Entitas
- **workspaces** (+ `rounding_step`, `capacity_mode`), **workspace_members**: batas data per usaha; RLS `is_member(workspace_id)`. Pembuatan workspace baru dilakukan melalui RPC `create_workspace(p_name)` yang memvalidasi autentikasi (`auth.uid()`) dan nama tidak kosong, lalu otomatis memberi peran `owner`.
- **ingredients** (+ `waste_pct`, `is_estimate`, `source_note`), **ingredient_categories**, **ingredient_price_history** (trigger saat harga berubah).
- **products** (`yield_qty`, `is_active`), **recipe_items** (takaran satuan dasar). Produk yang sudah memiliki riwayat perhitungan tidak dihapus permanen melalui aplikasi; gunakan `is_active = false`.
- **activities** (jenis labor/overhead, nama driver).
- **resource_costs** (biaya sumber daya per bulan, + `is_estimate`, `source_note`) dan **resource_allocations** (persentase ke aktivitas; total per biaya wajib tepat 100% lewat constraint trigger).
- **activity_capacity** (kapasitas driver per aktivitas per bulan, + `is_estimate`, `source_note`).
- **product_activity_usage** (driver per batch menu, + `is_estimate`, `source_note`) dan **production_volumes** (unit per bulan; untuk rekonsiliasi dan mode absorb_all, + `is_estimate`, `source_note`).
- **calculations**: riwayat immutable + snapshot JSONB.
- Fungsi: `create_workspace`, `activity_rates`, `hpp_calculate`, `price_suggest`, `save_calculation`, `period_reconciliation`.

## Aturan
- Semua tabel punya `workspace_id`; **foreign key komposit** `(workspace_id, id)` pada seluruh relasi lintas tabel mencegah data satu usaha menunjuk data usaha lain.
- **Metadata Estimasi vs Aktual** (`0002_estimate_metadata.sql`): pada 5 tabel input kuantitatif (`ingredients`, `resource_costs`, `activity_capacity`, `product_activity_usage`, `production_volumes`), `is_estimate` bernilai default `true`. Jika `is_estimate = false` (Aktual), `CHECK` constraint mewajibkan `source_note` terisi (tidak `null`/kosong) sebagai bukti fisik.
- RLS wajib di semua tabel. Pada `calculations`, klien `authenticated` hanya memiliki policy `SELECT`: **tidak ada `INSERT`, `UPDATE`, maupun `DELETE` langsung dari klien**. Penulisan snapshot hanya dilakukan server-side melalui RPC `save_calculation` (`SECURITY DEFINER` dengan validasi autentikasi dan membership), dan trigger `forbid_update` mencegah segala `UPDATE`.
- Hapus bahan yang dipakai resep ditolak (`on delete restrict`); gunakan `is_archived`. Produk dengan riwayat perhitungan dinonaktifkan via `is_active = false`.
- Setiap migrasi baru: tabel/kolom + RLS + constraint + indeks pada kolom FK/filter. Baseline `0001_init.sql` dibekukan setelah commit awal.
- Tidak ada `float`/`double precision`; kolom uang/kuantitas `NUMERIC` tak terbatas.

## Storage
Bucket privat `product-photos`; path `"{workspace_id}/{product_id}.jpg"`; kebijakan RLS memvalidasi format UUID pada segmen folder pertama (`CASE WHEN`) sebelum memanggil `is_member(...)`.
