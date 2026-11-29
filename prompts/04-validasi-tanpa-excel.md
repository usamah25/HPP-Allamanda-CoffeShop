# Prompt — Validasi tingkat C tanpa Excel klien (FX-02 dari template)

```text
KONTEKS
Klien tidak memiliki Excel perhitungan HPP. Sumber kebenaran pengganti adalah template
docs/templates/Allamanda_HPP_Template_Pengumpulan_Data.xlsx (Excel berumus independen yang sudah
dicocokkan dengan oracle), data yang dikumpulkan dengan bukti fisik, dan persetujuan pemilik.
Baca docs/09-ACCURACY-AND-VALIDATION.md §4 dan docs/08 (D-12, Q-13, Q-21..Q-23) lebih dulu.

TUGAS
Saya melampirkan template yang SUDAH DIISI klien: <nama_file.xlsx>.
1. Jalankan: python3 tools/import_template.py <file> --json docs/golden/fx02.json
   Laporkan hasilnya apa adanya. Bila ada menu atau rekonsiliasi yang DITOLAK, jelaskan data apa yang
   kurang atau tidak konsisten; jangan memperbaiki data sendiri.
2. Audit kualitas data (jangan menghitung dulu sebelum ini selesai):
   - Rekonsiliasi: total sumber daya = dialokasikan? terserap + menganggur = pool?
   - Utilisasi kapasitas per aktivitas (< 60% atau > 100% = peringatan), menganggur > 20% pool.
   - Kolom bukti kosong, angka bulat mencurigakan (mis. semua pemakaian driver "1"), harga bahan
     yang tampak tidak wajar, kemasan yang tercatat ganda (bahan DAN sumber daya).
   - Daftar angka yang jelas berupa estimasi.
3. Tambahkan FX-02 ke tools/fixtures.py (data apa adanya dari file), hasilkan oracle FX-02, lalu
   perluas tools/gen_golden.py agar membuat test emas FX-02 terpisah (jangan mengubah FX-01).
4. Masukkan data yang sama ke aplikasi/database, hitung dengan hpp_calculate, dan bandingkan:
   oracle vs SQL vs sheet Validasi di template. Tabel per menu: oracle, SQL, template, selisih.
5. Evaluasi terhadap kriteria penerimaan docs/09 §4.2 (>= 95% COCOK/DEKAT; ideal 99%).
   Untuk setiap menu BEDA: tentukan penyebab (data, pembulatan, rumus), jangan mengubah rumus agar
   cocok. Bila rumus dicurigai salah, berhenti dan laporkan sebelum mengubah apa pun.

LARANGAN
- Jangan mengubah FX-01, oracle, atau rumus demi mencocokkan FX-02.
- Jangan menyatakan "akurat 99%" bila yang terukur hanya kecocokan mesin hitung; bedakan tingkat A, B, C.
- Jangan mengisi data yang kosong dengan tebakan; tandai sebagai pertanyaan untuk klien.

KELUARAN
Laporan format <report_format>: ringkasan, tabel perbandingan per menu, daftar temuan kualitas data
(berurutan menurut dampak terhadap HPP), daftar pertanyaan ke klien, rekomendasi lulus/tidak lulus
validasi beserta alasannya.
```

## Bila klien tidak punya catatan sama sekali (pilot)
```text
Rancang protokol pilot 3 minggu untuk mengumpulkan data nyata: (a) lembar catatan harian volume per
menu, (b) prosedur stopwatch (10 gelas per menu, rata-rata), (c) cara menimbang takaran, (d) cara
mengumpulkan nota harga bahan, tagihan PLN, slip gaji, (e) jadwal hitung ulang tiap minggu dan
indikator kualitas data yang dipantau. Buat dalam bahasa sederhana untuk barista dan pemilik, satu
halaman, dan sebutkan siapa mengisi apa. Jangan menjanjikan akurasi tertentu sebelum data terkumpul.
```
