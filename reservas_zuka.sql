SET NAMES utf8mb4;
SET SQL_MODE = 'NO_AUTO_VALUE_ON_ZERO';
SET time_zone = '+07:00';

CREATE TABLE `jenis_reservasi` (
    `id_jenis` INT(11) NOT NULL AUTO_INCREMENT,
    `nama_jenis` VARCHAR(30) NOT NULL,
    `kapasitas_min` INT(11) NOT NULL,
    `kapasitas_maks` INT(11) NOT NULL,
    `mode_pesan` ENUM('per_jam', 'per_shift') NOT NULL,
    `minimal_po` DECIMAL(12,0) NOT NULL,
    PRIMARY KEY (`id_jenis`),
    UNIQUE KEY `uq_jenis_reservasi_nama` (`nama_jenis`),
    CONSTRAINT `chk_jenis_kapasitas_min` CHECK (`kapasitas_min` > 0),
    CONSTRAINT `chk_jenis_kapasitas_range` CHECK (`kapasitas_min` <= `kapasitas_maks`),
    CONSTRAINT `chk_jenis_minimal_po` CHECK (`minimal_po` >= 0)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `pengguna` (
    `id_pengguna` INT(11) NOT NULL AUTO_INCREMENT,
    `nama_lengkap` VARCHAR(100) NOT NULL,
    `no_whatsapp` VARCHAR(20) NOT NULL,
    `email` VARCHAR(100) NOT NULL,
    `kata_sandi` VARCHAR(255) NOT NULL,
    PRIMARY KEY (`id_pengguna`),
    UNIQUE KEY `uq_pengguna_no_whatsapp` (`no_whatsapp`),
    UNIQUE KEY `uq_pengguna_email` (`email`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `shift` (
    `id_shift` INT(11) NOT NULL AUTO_INCREMENT,
    `nama_shift` VARCHAR(30) NOT NULL,
    `jam_mulai` TIME NOT NULL,
    `jam_selesai` TIME NOT NULL,
    PRIMARY KEY (`id_shift`),
    UNIQUE KEY `uq_shift_nama` (`nama_shift`),
    CONSTRAINT `chk_shift_jam` CHECK (`jam_mulai` < `jam_selesai`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `reservasi` (
    `id_reservasi` INT(11) NOT NULL AUTO_INCREMENT,
    `kode_reservasi` VARCHAR(9) NOT NULL,
    `kunci_alur` CHAR(64) DEFAULT NULL,
    `id_pengguna` INT(11) NOT NULL,
    `id_jenis` INT(11) NOT NULL,
    `id_shift` INT(11) NOT NULL,
    `tanggal` DATE NOT NULL,
    `jam_mulai` TIME NOT NULL,
    `jam_selesai` TIME NOT NULL,
    `status` ENUM('draf', 'menunggu_pembayaran', 'terkonfirmasi', 'selesai', 'dibatalkan', 'kedaluwarsa') NOT NULL DEFAULT 'draf',
    `jumlah_pengunjung` INT(11) DEFAULT NULL,
    `nama_acara` VARCHAR(150) DEFAULT NULL,
    `jenis_acara` VARCHAR(30) DEFAULT NULL,
    `no_whatsapp` VARCHAR(20) NOT NULL,
    `email` VARCHAR(100) NOT NULL,
    `catatan` VARCHAR(255) DEFAULT NULL,
    `deposit_nominal` DECIMAL(12,0) NOT NULL DEFAULT 50000,
    `status_deposit` ENUM('belum_dibayar', 'lunas', 'hangus') NOT NULL DEFAULT 'belum_dibayar',
    `batas_bayar` DATETIME DEFAULT NULL,
    `dibuat_pada` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP(),
    `diperbarui_pada` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP() ON UPDATE CURRENT_TIMESTAMP(),
    `waktu_checkin` DATETIME DEFAULT NULL,
    `metode_checkin` ENUM('scan_qr', 'manual') DEFAULT NULL,
    PRIMARY KEY (`id_reservasi`),
    UNIQUE KEY `uq_reservasi_kode` (`kode_reservasi`),
    UNIQUE KEY `uq_reservasi_kunci_alur` (`kunci_alur`),
    KEY `idx_reservasi_pengguna` (`id_pengguna`),
    KEY `idx_reservasi_jenis` (`id_jenis`),
    KEY `idx_reservasi_shift` (`id_shift`),
    CONSTRAINT `chk_reservasi_jam` CHECK (`jam_mulai` < `jam_selesai`),
    CONSTRAINT `chk_reservasi_jumlah_pengunjung` CHECK (`jumlah_pengunjung` IS NULL OR `jumlah_pengunjung` > 0),
    CONSTRAINT `chk_reservasi_deposit` CHECK (`deposit_nominal` >= 0),
    CONSTRAINT `fk_reservasi_pengguna`
        FOREIGN KEY (`id_pengguna`) REFERENCES `pengguna` (`id_pengguna`),
    CONSTRAINT `fk_reservasi_jenis`
        FOREIGN KEY (`id_jenis`) REFERENCES `jenis_reservasi` (`id_jenis`),
    CONSTRAINT `fk_reservasi_shift`
        FOREIGN KEY (`id_shift`) REFERENCES `shift` (`id_shift`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE TABLE `pembayaran` (
    `id_pembayaran` INT(11) NOT NULL AUTO_INCREMENT,
    `id_reservasi` INT(11) NOT NULL,
    `metode` ENUM('qris') NOT NULL DEFAULT 'qris',
    `nominal` DECIMAL(12,0) NOT NULL,
    `status` ENUM('menunggu', 'berhasil', 'gagal', 'kedaluwarsa') NOT NULL DEFAULT 'menunggu',
    `referensi_qris` VARCHAR(100) DEFAULT NULL,
    `dibayar_pada` DATETIME DEFAULT NULL,
    PRIMARY KEY (`id_pembayaran`),
    UNIQUE KEY `uq_pembayaran_referensi_qris` (`referensi_qris`),
    KEY `idx_pembayaran_reservasi` (`id_reservasi`),
    CONSTRAINT `chk_pembayaran_nominal` CHECK (`nominal` > 0),
    CONSTRAINT `fk_pembayaran_reservasi`
        FOREIGN KEY (`id_reservasi`) REFERENCES `reservasi` (`id_reservasi`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

CREATE OR REPLACE ALGORITHM=UNDEFINED
SQL SECURITY INVOKER VIEW `v_pengingat_pembayaran` AS
SELECT
    r.id_reservasi,
    r.kode_reservasi,
    r.no_whatsapp,
    r.email,
    r.batas_bayar,
    TIMESTAMPDIFF(MINUTE, CURRENT_TIMESTAMP(), r.batas_bayar) AS sisa_menit
FROM reservasi AS r
WHERE r.status = 'menunggu_pembayaran'
  AND r.batas_bayar IS NOT NULL
  AND EXISTS (
      SELECT 1
      FROM pembayaran AS p
      WHERE p.id_reservasi = r.id_reservasi
        AND p.status = 'menunggu'
  );

CREATE OR REPLACE ALGORITHM=UNDEFINED
SQL SECURITY INVOKER VIEW `v_rekap_jenis_acara` AS
SELECT
    j.nama_jenis,
    r.jenis_acara,
    COUNT(r.id_reservasi) AS jumlah_acara,
    ROUND(AVG(r.jumlah_pengunjung), 2) AS rata_rata_pengunjung
FROM reservasi AS r
JOIN jenis_reservasi AS j
    ON j.id_jenis = r.id_jenis
WHERE r.status = 'selesai'
  AND r.jenis_acara IS NOT NULL
  AND r.jumlah_pengunjung IS NOT NULL
GROUP BY j.id_jenis, j.nama_jenis, r.jenis_acara;

CREATE OR REPLACE ALGORITHM=UNDEFINED
SQL SECURITY INVOKER VIEW `v_reservasi_belum_checkin` AS
SELECT
    r.id_reservasi,
    r.kode_reservasi,
    r.tanggal,
    r.jam_mulai,
    r.no_whatsapp,
    TIMESTAMPADD(MINUTE, 50, TIMESTAMP(r.tanggal, r.jam_mulai)) AS awal_pengingat,
    TIMESTAMPADD(HOUR, 1, TIMESTAMP(r.tanggal, r.jam_mulai)) AS batas_toleransi
FROM reservasi AS r
WHERE r.status = 'terkonfirmasi'
  AND r.waktu_checkin IS NULL;

CREATE OR REPLACE ALGORITHM=UNDEFINED
SQL SECURITY INVOKER VIEW `v_reservasi_terkonfirmasi` AS
SELECT
    r.id_reservasi,
    r.kode_reservasi,
    r.tanggal,
    r.jam_mulai,
    r.jam_selesai,
    s.nama_shift,
    jr.nama_jenis,
    p.nama_lengkap AS nama_pelanggan,
    r.jumlah_pengunjung,
    r.nama_acara,
    r.jenis_acara,
    r.catatan,
    r.status_deposit
FROM reservasi AS r
JOIN pengguna AS p
    ON r.id_pengguna = p.id_pengguna
JOIN jenis_reservasi AS jr
    ON r.id_jenis = jr.id_jenis
LEFT JOIN shift AS s
    ON r.id_shift = s.id_shift
WHERE r.status = 'terkonfirmasi'
  AND (
      r.tanggal > CURDATE()
      OR (r.tanggal = CURDATE() AND r.jam_mulai >= CURTIME())
  );
