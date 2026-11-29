# AGENTS.md — Allamanda HPP

> Dibaca pertama oleh setiap AI agent (Claude Code, Cursor, Copilot, dll). Jika ada konflik antara file ini dan file lain, file ini menang untuk **aturan kerja**, `docs/02-CALCULATION-SPEC.md` menang untuk **rumus**.

## 1. Misi

Membangun aplikasi **mobile** untuk **Allamanda Kopi Bintaro** yang menghitung **Harga Pokok Produksi (HPP) per menu** dengan metode **Activity Based Costing (ABC)**, lalu memberi **rekomendasi harga jual**, **riwayat**, dan **laporan**. Aplikasi ini menggantikan perhitungan manual di Excel yang rawan salah input dan sulit diperbarui saat harga bahan berubah.

Pengguna: pemilik usaha dan admin/pengelola. **Bukan akuntan** — UI harus sederhana, bahasa Indonesia, tanpa jargon akuntansi tanpa penjelasan.

Inti masalah: ini **bukan aplikasi CRUD**; bagian terpenting adalah ketepatan alokasi biaya dengan ABC dua tahap. (1) Biaya sumber daya (listrik, gaji, sewa, penyusutan) dialokasikan ke **aktivitas** dengan persentase yang totalnya tepat 100%. (2) Tiap aktivitas punya **tarif** per cost driver (pool ÷ kapasitas), dan tiap menu membebankan aktivitas sesuai **pemakaian driver per batch**. HPP = bahan baku (dengan susut) + tenaga kerja + overhead, dibagi hasil per batch, lalu harga jual via markup atau margin. Setiap rupiah biaya harus terlacak: terserap oleh menu atau dilaporkan sebagai kapasitas menganggur (rekonsiliasi).

Contoh dari klien (Es Kopi Gula Aren): kopi 18 g (harga kopi Rp300.000/kg), susu 50 ml (Rp80.000/liter), gula aren, air mineral, es batu → HPP sekitar Rp20.000, saran harga jual Rp25.000. Angka klien dibulatkan; aplikasi menghitung eksak (kopi 18 g = Rp5.400).

## 2. Urutan baca dokumen

| # | File | Isi |
|---|------|-----|
| 1 | `docs/01-DOMAIN-ABC.md` | Konsep, contoh hitung, glosarium |
| 2 | `docs/02-CALCULATION-SPEC.md` | Model ABC dua tahap, rumus, contoh hitung tangan |
| 2b | `docs/09-ACCURACY-AND-VALIDATION.md` | Arti akurasi, perintah verifikasi, gerbang Go/No-Go |
| 2c | `docs/templates/*.xlsx`, `tools/import_template.py` | Template data klien + pembanding independen; FX-02 dari data klien |
| 3 | `docs/08-DECISIONS-AND-OPEN-QUESTIONS.md` | Asumsi & pertanyaan klien (jangan mengarang aturan bisnis) |
| 4 | `docs/03-ARCHITECTURE.md` | Stack, struktur folder, batas free tier |
| 5 | `docs/04-DATABASE.md` + `supabase/migrations/` | Skema, RLS |
| 6 | `docs/05-UI-GUIDE.md` | Desain, token, komponen |
| 7 | `docs/06-BACKLOG.md` | Sprint, user story, acceptance criteria |
| 8 | `docs/07-WORKFLOW-TESTING.md` | Git, test, CI, definition of done |

PRD asli (v0.1) adalah sumber kebutuhan; dokumen di atas menajamkannya.

## 3. Aturan emas

1. **Rumus hanya hidup di satu tempat**: fungsi Postgres di `supabase/migrations` (`hpp_calculate`, `activity_rates`, `price_suggest`, `save_calculation`, `period_reconciliation`). Flutter hanya memanggil RPC dan menampilkan; boleh meniru rumus harga jual *hanya* untuk slider langsung, dan wajib lulus test yang sama. Riwayat disimpan server-side lewat `save_calculation`, tidak pernah angka dari klien.
2. **Uang tidak boleh `double`.** `NUMERIC` tak terbatas di Postgres, `Decimal` di Dart. Pembulatan hanya di langkah akhir sesuai docs 02.
2a. **Akurasi adalah syarat, bukan fitur.** Perubahan pada SQL/rumus wajib lulus `tools/test_reference.py` dan `supabase/tests/golden_abc.sql` ("ALL GOLDEN TESTS PASSED"). Jangan mengubah angka emas agar test lulus; jika rumus berubah, ubah docs 02, oracle, naikkan `formula_version`, dan jelaskan di PR.
2b. **Gagal dengan keras.** Data tidak lengkap (alokasi ≠ 100%, kapasitas kosong, resep kosong) harus ditolak dengan pesan jelas, bukan dihitung diam-diam.
3. **Riwayat bersifat immutable.** Setiap perhitungan disimpan sebagai snapshot lengkap (JSONB) melalui RPC server-side `save_calculation`. Tidak ada `INSERT` langsung klien, `UPDATE`, maupun `DELETE` pada tabel `calculations`; perubahan harga bahan tidak boleh mengubah riwayat. Produk dengan riwayat dinonaktifkan via `is_active = false`.
4. **RLS aktif di semua tabel.** Aplikasi memakai anon key + JWT pengguna. `service_role` key **tidak pernah** ada di app, repo, atau log.
5. **Jangan mengarang aturan bisnis.** Jika aturan belum ada di docs 02/08, tulis asumsi di docs 08 (status `ASUMSI`) dan beri tahu pengguna; jangan diam-diam memutuskan.
6. **Satuan dasar**: `g`, `ml`, `pcs`. Konversi (kg→g, L→ml) di satu fungsi saja.
7. **Scope guard**: tidak ada POS, transaksi penjualan, pelanggan, penggajian, akuntansi lengkap, pembayaran digital, stok real-time (PRD §2.2). Tolak/tanyakan jika diminta.
8. **Gratis dulu**: Flutter + Supabase Free. Jangan menambah layanan berbayar tanpa persetujuan (lihat batas di docs 03 §6).
9. **Bahasa**: teks UI Indonesia; kode, nama variabel, komentar, commit dalam bahasa Inggris. Format uang `Rp13.315` (titik ribuan, koma desimal).
10. **Ubah rumus = ubah docs 02 + test** dalam PR yang sama.

## 4. Stack dan perintah

Flutter (stable), Dart, `supabase_flutter`, Riverpod, go_router, `decimal`, `fl_chart`, `pdf` + `printing`, `excel`, `intl`, `google_fonts` (Outfit). Tambahkan paket dengan `flutter pub add <nama>` (versi terbaru), jangan menebak nomor versi.

```bash
flutter pub get
flutter analyze
flutter test
flutter run --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
supabase start            # Supabase lokal (butuh Docker)
supabase db reset         # terapkan migrations + seed
supabase migration new <nama>
supabase db push          # ke project cloud
python3 tools/test_reference.py   # oracle eksak (harus OK)
psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -v ON_ERROR_STOP=1 -f supabase/tests/golden_abc.sql
```

## 5. Struktur repo

```
lib/
  core/            # theme, router, formatters (Rp), errors, units
  features/
    auth/ dashboard/ ingredients/ products/ recipes/
    activities/ costs/ calculation/ pricing/ history/ reports/
      data/ domain/ presentation/    # tiap fitur
supabase/migrations/  supabase/tests/golden_abc.sql  supabase/tests/rls_test.sql
supabase/seeds/demo_seed.sql   # demo seed terpisah, hanya dijalankan eksplisit di dev/test
tools/                # abc_reference.py (oracle eksak), fixtures.py, test_reference.py, gen_golden.py,
                      # build_template.py, import_template.py (template Excel <-> oracle), gen_demo_seed.py
test/                 # cerminkan struktur lib/
docs/
```

## 6. Cara mengerjakan satu tugas

1. Baca story di `docs/06-BACKLOG.md` dan acceptance criteria-nya.
2. Untuk logika domain: **tulis test dulu** (pakai test vector docs 02).
3. Implementasi kecil dan terfokus; satu fitur per branch/PR.
4. Jalankan `flutter analyze` dan `flutter test` sampai bersih.
5. Perbarui docs bila perilaku/skema berubah.
6. Ringkas di PR: apa yang berubah, asumsi yang diambil, apa yang belum.

## 7. Definition of Done

- Acceptance criteria terpenuhi; analyze dan test hijau.
- Perubahan SQL/rumus: oracle dan test emas hijau; data emas tidak diubah demi meloloskan test.
- Tidak ada `double` pada jalur uang; tidak ada rahasia di kode.
- Migrasi SQL baru + kebijakan RLS ikut dibuat untuk tabel baru.
- UI mengikuti `docs/05-UI-GUIDE.md`; semua state ditangani (loading, kosong, error).

## 8. Berhenti dan tanya jika

- Aturan bisnis/rumus ambigu atau tidak ada di docs.
- Perubahan akan mengubah hasil HPP yang sudah divalidasi klien.
- Butuh layanan berbayar, paket baru yang besar, atau akses `service_role`.
- Permintaan masuk daftar out-of-scope.

## 9. Gaya kode

Feature-first; domain murni; repository menyembunyikan Supabase; model immutable; error dimodelkan eksplisit (`AsyncValue`/tipe hasil), bukan `try/catch` kosong; widget kecil dan tanpa logika bisnis; nama berarti, bukan singkatan.
