# 08 — Keputusan, Asumsi, dan Pertanyaan Klien

Status: `ASUMSI` (dipakai sampai klien menjawab), `FINAL` (sudah dikonfirmasi). Agen **tidak boleh** mengubah status ke FINAL tanpa konfirmasi manusia.

## Keputusan teknis
| ID | Keputusan | Status |
|---|---|---|
| D-01 | Flutter + Supabase Free Plan | FINAL (permintaan pengembang) |
| D-02 | Mesin hitung di Postgres (NUMERIC eksak), snapshot server-side via `save_calculation`, tanpa `INSERT`/`UPDATE`/`DELETE` langsung klien pada `calculations` | FINAL (konfirmasi pemilik proyek, GATE 1) |
| D-03 | Tenaga kerja = aktivitas berjenis `labor`; gaji dialokasikan ke aktivitas | ASUMSI |
| D-04 | Mode tarif: `capacity` (default, sesuai PRD) atau `absorb_all`; klien memilih | ASUMSI |
| D-05 | Online-only v1; Android dulu | ASUMSI |
| D-06 | Pembulatan harga jual ke atas, kelipatan `rounding_step` (default 1; 100/500/1000) | ASUMSI |
| D-07 | Susut bahan (`waste_pct`) dimasukkan ke biaya bahan | ASUMSI |
| D-08 | Harga bahan = harga pembelian terakhir (riwayat tersimpan); rata-rata tertimbang ditunda | ASUMSI |
| D-09 | Jenis biaya (`labor`/`overhead`) melekat pada aktivitas | ASUMSI |
| D-10 | Nilai dalam 1e-6 dari kelipatan step dianggap kelipatan itu | FINAL (teknis) |
| D-11 | Hitung ditolak bila data tidak lengkap (fail loudly) | FINAL (teknis) |
| D-12 | Excel klien TIDAK wajib; validasi memakai template independen, bukti fisik, dan persetujuan pemilik (docs 09 §4) | ASUMSI |
| D-13 | Produk yang sudah memiliki riwayat perhitungan tidak dihapus permanen melalui aplikasi (gunakan `is_active = false`) | FINAL (konfirmasi pemilik proyek, GATE 1) |
| D-14 | Metadata `is_estimate` (default `true`) & `source_note` pada 5 tabel input biaya (`ingredients`, `resource_costs`, `activity_capacity`, `product_activity_usage`, `production_volumes`); jika `is_estimate = false`, `source_note` wajib tidak kosong (`0002_estimate_metadata.sql`) | FINAL (konfirmasi pemilik proyek, GATE 1) |
| D-15 | `seed_demo_data` disediakan sebagai RPC on-demand di `supabase/migrations/0005_seed_demo_data.sql` (auto-generated oleh `tools/gen_demo_seed.py`, terverifikasi `git diff --exit-code` di CI) yang **tidak** menyisipkan data otomatis saat migrasi; hanya dapat dijalankan pada workspace kosong melalui tombol "Muat data contoh" (US-407, selaras D-18) | FINAL (diperbarui pemilik proyek, GATE 3.5) |
| D-16 | Bahan baku yang sudah memiliki riwayat harga (`ingredient_price_history`) atau digunakan pada resep tidak dihapus permanen (gunakan arsip `is_archived = true`, FK `ON DELETE RESTRICT`); `log_ingredient_price()` mencatat baris historis baru secara append-only ketika `purchase_price`, `purchase_qty_base`, `purchased_at`, `is_estimate`, atau `source_note` berubah (`IS DISTINCT FROM`) | FINAL (konfirmasi pemilik proyek, FASE 3) |
| D-17 | Foto produk bersifat opsional; format utama WebP (fallback JPEG), target kompresi klien ≤ 200 KB, batas server Storage 300 KB (`307200` byte), penamaan file unik ber-UUID (`{workspace_id}/{product_id}_{uuid}.{ext}`) dengan ekstensi dan MIME sesuai hasil kompresi, cleanup file baru bila update DB gagal setelah upload, dan kegagalan hapus foto lama tidak membatalkan perubahan yang sudah berhasil | FINAL (konfirmasi pemilik proyek, FASE 3) |
| D-18 | Konteks proyek tugas kuliah: "klien" adalah karyawan (bukan pemilik) dan tidak mau mengisi Excel; seluruh masukan diisi langsung lewat aplikasi secara bertahap dan dinamis. Konsekuensi: (1) alur input terpandu untuk non-akuntan dengan pesan jelas & nilai awal masuk akal; (2) hitung HPP dikunci sampai data lengkap (`data_readiness` readiness gate); (3) angka perkiraan boleh dimasukkan dengan `is_estimate = true` beserta `source_note` dan aplikasi menampilkan porsi masukan yang masih estimasi; (4) template Excel (`docs/templates`) hanya alat bantu pengembang, bukan alat klien | FINAL (konfirmasi pemilik proyek, GATE 3) |
| D-19 | Keterbatasan disengaja: constraint DB `0002` tidak memaksa `source_note` pada baris `is_estimate = true` demi menjaga kompatibilitas berkas beku `golden_abc.sql`. Kewajiban `source_note` untuk seluruh input baru (termasuk estimasi) ditegakkan di UI & repository Flutter (dengan chip saran cepat), sementara `data_readiness` melaporkan jumlah masukan tanpa catatan sumber secara transparan | FINAL (konfirmasi pemilik proyek, GATE 3.5) |

## Keputusan teknis FASE 5 (detail: `docs/10-FASE5-PLAN.md`)
| ID | Keputusan | Status |
|---|---|---|
| D-20 | Hasil RPC `hpp_calculate` / `period_reconciliation` (jsonb) hanya untuk tampilan. `postgrest` mendekode angka JSON berpecahan menjadi `double` sebelum kode aplikasi berjalan (diverifikasi di `test/core/json/jsonb_precision_test.dart`), sehingga presisi `NUMERIC` tidak terjamin. Hasil tidak dipakai untuk perhitungan, tidak dikirim balik, tidak disimpan; perhitungan dan riwayat tetap di PostgreSQL `NUMERIC`. Tidak ada migrasi wrapper | FINAL (konfirmasi pemilik proyek, GATE 4) |
| D-21 | Validasi FX-02 memisahkan tiga toleransi: Tingkat 1 oracle↔PostgreSQL `≤ Rp0,000001` dan identitas `resource_total = allocated_total + unallocated_total`, `allocated_total = absorbed_total + unused_total`; Tingkat 2 Excel template `≤ Rp1`; Tingkat 3 bisnis/lapangan | Tingkat 1–2 FINAL (konfirmasi pemilik proyek, GATE 4); toleransi Tingkat 3 (`≤ 5%`, ideal `≤ 1–2%`) **ASUMSI** sampai Q-21 dijawab |

## Pertanyaan PRD §8 (dengan asumsi sementara)
| ID | Pertanyaan | Asumsi sementara |
|---|---|---|
| Q-01 | Punya data biaya operasional bulanan? | Ada; diinput manual per bulan |
| Q-02 | HPP saat ini hanya bahan atau sudah dengan tenaga kerja/overhead? | Bahan saja → ABC menambah dua komponen lain |
| Q-03 | Aktivitas apa saja yang dihitung? | Persiapan, mesin kopi, pembuatan, pengemasan |
| Q-04 | Setiap menu sudah punya resep tetap? Angka dibulatkan klien (5rb) vs eksak (5.400)? | Ada; app memakai eksak |
| Q-05 | Satu gelas, satu batch, atau keduanya? | Keduanya via `yield_qty` |
| Q-06 | Markup, profit margin, atau keduanya? | Keduanya |
| Q-07 | Siapa pengguna dan hak aksesnya? | Owner dan admin; keduanya CRUD |
| Q-08 | Laporan perlu PDF/Excel? | PDF dan Excel |
| Q-09 | Satu cabang saja? | Satu (skema siap multi-workspace) |
| Q-10 | Perlu riwayat harga/pembelian? | Ya, riwayat harga bahan |

## Pertanyaan baru dari analisis
| ID | Pertanyaan | Mengapa penting |
|---|---|---|
| Q-11 | Berapa cost driver yang dipakai tiap menu per aktivitas (mis. berapa shot, menit)? | ABC tidak bisa jalan tanpa ini |
| Q-12 | Total kuantitas driver per bulan dari mana (aktual atau target)? | Menentukan tarif |
| Q-13 | (Opsional) Apakah ada file Excel/catatan hitung yang dipakai sekarang? | Jika ada: pembanding tambahan. Jika tidak: pakai template di docs/templates |
| Q-14 | Total HPP Rp20.000 pada contoh itu mencakup tenaga kerja dan overhead? Rinciannya? | Memverifikasi rumus |
| Q-15 | Harga jual dibulatkan ke kelipatan berapa? | Pembulatan |
| Q-16 | Bagaimana biaya listrik/air/gaji dibagi ke aktivitas (persentase, meteran, jam kerja)? | Alokasi tahap 1 |
| Q-17 | Volume produksi per menu per bulan (angka nyata)? | Rekonsiliasi dan mode absorb_all |
| Q-18 | Kapasitas bulanan tiap aktivitas (jam mesin, menit barista)? | Tarif mode capacity |
| Q-19 | Persentase susut tiap bahan (es mencair, tumpah, sisa)? | Akurasi bahan |
| Q-20 | Kemasan (cup, tutup, sedotan) dicatat sebagai bahan per unit? | Hindari hitung ganda |
| Q-21 | Toleransi selisih yang dianggap cocok (usulan: ≤ Rp1 atau ≤ 1%)? | Kriteria penerimaan docs 09 |
| Q-22 | Siapa yang menyetujui hasil hitung tangan (pemilik/manajer) dan kapan? | Persetujuan FX-02 |
| Q-23 | Siapa mengumpulkan data pilot (volume harian, stopwatch) dan berapa minggu? | Kualitas data tingkat C |
