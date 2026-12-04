import 'dart:async';
import 'dart:io';

import 'package:allamanda_hpp/core/config/app_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Explicit domain failure model used across repositories and UI states.
sealed class AppFailure implements Exception {
  const AppFailure({
    required this.message,
    this.actionHint,
    this.code,
  });

  /// Clear Indonesian message suitable for end users (non-accountants).
  final String message;

  /// Optional guidance directing the user to the next corrective screen/action.
  final String? actionHint;

  /// Optional technical error code (e.g., Postgres SQLSTATE or Auth code).
  final String? code;

  @override
  String toString() =>
      '$runtimeType(message: $message, code: $code, actionHint: $actionHint)';
}

final class AuthFailure extends AppFailure {
  const AuthFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

final class NetworkFailure extends AppFailure {
  const NetworkFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

final class ValidationFailure extends AppFailure {
  const ValidationFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

final class PermissionFailure extends AppFailure {
  const PermissionFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

final class DatabaseFailure extends AppFailure {
  const DatabaseFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

final class StorageFailure extends AppFailure {
  const StorageFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

final class ConfigurationFailure extends AppFailure {
  const ConfigurationFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

final class UnknownFailure extends AppFailure {
  const UnknownFailure({
    required super.message,
    super.actionHint,
    super.code,
  });
}

/// Centralized mapper converting infrastructure/Supabase errors to [AppFailure].
abstract final class AppErrorMapper {
  static AppFailure map(Object error) {
    if (error is AppFailure) return error;

    if (error is AppConfigurationException) {
      return ConfigurationFailure(message: error.message);
    }

    if (error is SocketException || error is TimeoutException) {
      return const NetworkFailure(
        message: 'Tidak dapat terhubung ke server.',
        actionHint: 'Periksa koneksi internet Anda lalu coba lagi.',
      );
    }

    if (error is AuthRetryableFetchException) {
      return NetworkFailure(
        message: 'Koneksi ke layanan autentikasi gagal.',
        actionHint: 'Periksa koneksi internet Anda lalu coba lagi.',
        code: error.statusCode,
      );
    }

    if (error is AuthException) {
      return _mapAuthException(error);
    }

    if (error is PostgrestException) {
      return _mapPostgrestException(error);
    }

    if (error is StorageException) {
      return _mapStorageException(error);
    }

    return const UnknownFailure(
      message: 'Terjadi kendala yang tidak terduga.',
      actionHint: 'Silakan coba kembali beberapa saat lagi.',
    );
  }

  static StorageFailure _mapStorageException(StorageException error) {
    final lower = error.message.toLowerCase();
    if (error.statusCode == '413' ||
        lower.contains('maximum allowed size') ||
        lower.contains('payload too large')) {
      return StorageFailure(
        message: 'Ukuran foto melebihi batas maksimal server (300 KB).',
        actionHint: 'Pilih foto lain atau ulangi kompresi gambar.',
        code: error.statusCode,
      );
    }
    if (lower.contains('mime type') || lower.contains('not supported')) {
      return StorageFailure(
        message: 'Format foto tidak didukung server.',
        actionHint: 'Gunakan gambar berformat WebP atau JPEG.',
        code: error.statusCode,
      );
    }
    if (error.statusCode == '403' || lower.contains('row-level security')) {
      return StorageFailure(
        message: 'Anda tidak memiliki izin mengakses penyimpanan foto workspace ini.',
        actionHint: 'Pastikan sesi login dan workspace Anda aktif.',
        code: error.statusCode,
      );
    }
    return StorageFailure(
      message: 'Gagal memproses foto di penyimpanan server.',
      actionHint: 'Periksa koneksi internet Anda lalu coba unggah ulang foto.',
      code: error.statusCode,
    );
  }

  static AuthFailure _mapAuthException(AuthException error) {
    final lower = error.message.toLowerCase();
    final code = error.code?.toLowerCase();

    if (code == 'invalid_credentials' ||
        lower.contains('invalid login credentials')) {
      return AuthFailure(
        message: 'Email atau kata sandi salah.',
        actionHint: 'Periksa kembali email dan kata sandi Anda.',
        code: error.code,
      );
    }
    if (code == 'email_not_confirmed' ||
        lower.contains('email not confirmed')) {
      return AuthFailure(
        message: 'Email akun belum terverifikasi.',
        actionHint: 'Buka email Anda untuk menyelesaikan verifikasi akun.',
        code: error.code,
      );
    }
    if (code == 'over_email_send_rate_limit' ||
        code == 'over_request_rate_limit' ||
        error.statusCode == '429') {
      return AuthFailure(
        message: 'Terlalu banyak percobaan dalam waktu singkat.',
        actionHint: 'Tunggu beberapa menit lalu coba masuk kembali.',
        code: error.code ?? error.statusCode,
      );
    }
    if (lower.contains('network') || lower.contains('socket')) {
      return AuthFailure(
        message: 'Gagal menghubungi server autentikasi.',
        actionHint: 'Periksa koneksi internet Anda lalu coba lagi.',
        code: error.code,
      );
    }

    return AuthFailure(
      message: 'Gagal memproses autentikasi. (${error.message})',
      actionHint: 'Periksa kredensial Anda atau coba lagi.',
      code: error.code ?? error.statusCode,
    );
  }

  static AppFailure _mapPostgrestException(PostgrestException error) {
    final msg = error.message.trim();
    final code = error.code;

    if (code == '42501') {
      return PermissionFailure(
        message: 'Anda tidak memiliki izin untuk melakukan tindakan ini.',
        actionHint: 'Pastikan Anda masuk dengan akun anggota workspace yang benar.',
        code: code,
      );
    }
    if (code == '23503') {
      if (msg.contains('recipe_items')) {
        return ValidationFailure(
          message: 'Bahan tidak dapat dihapus karena masih digunakan pada resep.',
          actionHint: 'Gunakan tombol Arsipkan agar riwayat resep tetap aman.',
          code: code,
        );
      }
      if (msg.contains('ingredient_price_history')) {
        return ValidationFailure(
          message:
              'Bahan yang sudah memiliki riwayat harga tidak dapat dihapus permanen.',
          actionHint: 'Gunakan tombol Arsipkan agar riwayat harga tetap terjaga.',
          code: code,
        );
      }
      return ValidationFailure(
        message: 'Data masih direferensikan oleh catatan lain sehingga tidak dapat dihapus.',
        actionHint: 'Gunakan opsi arsip atau nonaktifkan data terlebih dahulu.',
        code: code,
      );
    }
    if (code == '23505') {
      return ValidationFailure(
        message: 'Data dengan nama atau kunci yang sama sudah ada.',
        actionHint: 'Gunakan nama yang berbeda atau perbarui data yang sudah ada.',
        code: code,
      );
    }
    if (code == '23514' && msg.contains('actual_requires_source_note')) {
      return ValidationFailure(
        message: 'Data berstatus Aktual wajib menyertakan catatan bukti/sumber.',
        actionHint: 'Isi kolom bukti/sumber (mis. nota atau hasil ukur) atau tandai sebagai Estimasi.',
        code: code,
      );
    }
    if (code == '23514' && msg.contains('not_blank')) {
      return ValidationFailure(
        message: 'Nama atau label tidak boleh kosong.',
        actionHint: 'Isi kolom teks wajib sebelum menyimpan.',
        code: code,
      );
    }
    if (msg.contains('not authenticated')) {
      return AuthFailure(
        message: 'Sesi login Anda telah berakhir.',
        actionHint: 'Silakan masuk kembali untuk melanjutkan.',
        code: code,
      );
    }

    // Preserve database calculation/validation messages verbatim and add actionable guidance.
    final hint = _hintForDatabaseMessage(msg);
    if (hint != null || code == 'P0001') {
      return ValidationFailure(
        message: msg.isEmpty ? 'Data belum lengkap atau tidak valid.' : msg,
        actionHint: hint,
        code: code,
      );
    }

    return DatabaseFailure(
      message: msg.isEmpty ? 'Permintaan ke database gagal diproses.' : msg,
      actionHint: 'Periksa kembali data yang dimasukkan lalu coba lagi.',
      code: code,
    );
  }

  static String? _hintForDatabaseMessage(String message) {
    if (message.contains('Resep minimal')) {
      return 'Buka tab Resep untuk menambahkan minimal 1 bahan baku.';
    }
    if (message.contains('belum dialokasikan') ||
        message.contains('tepat 100 persen')) {
      return 'Buka tab ABC untuk melengkapi alokasi biaya sumber daya tepat 100%.';
    }
    if (message.contains('Kapasitas atau volume driver')) {
      return 'Buka tab ABC untuk mengisi kapasitas atau volume driver periode tersebut.';
    }
    if (message.contains('Nama usaha wajib diisi')) {
      return 'Masukkan nama usaha terlebih dahulu sebelum menyimpan.';
    }
    if (message.contains('Satuan dasar bahan tidak dapat diubah')) {
      return 'Satuan dasar terkunci karena bahan sudah dipakai pada resep. Anda tetap dapat mengubah kemasan dalam satuan sejenis.';
    }
    if (message.contains('Riwayat harga bahan tidak boleh')) {
      return 'Riwayat harga bahan bersifat permanen. Ubah harga pada data bahan untuk menambah catatan baru.';
    }
    if (message.contains('tidak boleh diubah') ||
        message.contains('tidak boleh dihapus')) {
      return 'Riwayat perhitungan bersifat permanen dan tidak dapat diubah atau dihapus. Lakukan perhitungan baru untuk menyimpan revisi.';
    }
    if (message.contains('Margin harus di bawah')) {
      return 'Gunakan target profit margin di bawah 100% (mis. 20% hingga 60%).';
    }
    if (message.contains('Persentase tidak boleh negatif')) {
      return 'Masukkan persentase 0% atau lebih besar.';
    }
    if (message.contains('Langkah pembulatan minimal')) {
      return 'Pilih langkah pembulatan minimal Rp1 (mis. Rp1, Rp100, Rp500, atau Rp1.000).';
    }
    if (message.contains('Aktivitas tidak boleh dobel')) {
      return 'Pilih aktivitas yang berbeda pada setiap baris alokasi.';
    }
    if (message.contains('Workspace tidak kosong')) {
      return 'Data contoh FX-01 hanya dapat dimuat ke workspace yang belum memiliki data.';
    }
    if (message.contains('Periode harus tanggal 1 bulan')) {
      return 'Pilih periode bulan yang valid lalu coba kembali.';
    }
    if (message.contains('Biaya sumber daya tidak ditemukan')) {
      return 'Muat ulang daftar biaya sumber daya lalu coba lagi.';
    }
    if (message.contains('dikelola dari Pengeluaran Operasional')) {
      return 'Buka tab Biaya → Pengeluaran untuk mengubah atau menghapus transaksi sumbernya.';
    }
    if (message.contains('Hanya workspace demo')) {
      return 'Workspace produksi dilindungi dan tidak dapat dihapus melalui aksi reset demo.';
    }
    if (message.contains('Pemilik workspace')) {
      return 'Minta pemilik workspace untuk menjalankan tindakan ini.';
    }
    if (message.contains('Total alokasi default kategori')) {
      return 'Sesuaikan persentase alokasi default kategori hingga tepat 100%, atau kosongkan semua baris.';
    }
    if (message.contains('Nominal pengeluaran harus lebih dari 0')) {
      return 'Masukkan nominal pengeluaran yang lebih besar dari Rp0.';
    }
    if (message.contains('Transaksi pengeluaran tidak ditemukan') ||
        message.contains('Kategori pengeluaran tidak ditemukan')) {
      return 'Muat ulang daftar pengeluaran lalu coba kembali.';
    }
    if (message.contains('data demo Okt-Nov 2026') ||
        message.contains('sudah memiliki data')) {
      return 'Gunakan tombol "Buat Demo Okt–Nov 2026" untuk membuat workspace simulasi baru yang terpisah.';
    }
    return null;
  }
}
