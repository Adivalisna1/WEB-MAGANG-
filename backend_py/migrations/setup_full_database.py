import os
import sys
import glob

if hasattr(sys.stdout, 'reconfigure'):
    try:
        sys.stdout.reconfigure(encoding='utf-8')
        sys.stderr.reconfigure(encoding='utf-8')
    except Exception:
        pass

BACKEND_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROOT_DIR = os.path.dirname(BACKEND_DIR)
if BACKEND_DIR not in sys.path:
    sys.path.insert(0, BACKEND_DIR)

import db


def add_col_if_missing(cursor, table: str, col: str, definition: str):
    cursor.execute(f"SHOW COLUMNS FROM `{table}` LIKE %s", (col,))
    if not cursor.fetchone():
        cursor.execute(f"ALTER TABLE `{table}` ADD COLUMN `{col}` {definition}")
        print(f"  + Added `{table}`.`{col}`")


def run_all_migrations():
    print("=" * 64)
    print("SETUP FULL DATABASE SCHEMA & MASTER DATA (LARAGON / DOCKER)")
    print("=" * 64)

    conn = db.connection_pool.get_connection()
    cursor = conn.cursor(dictionary=True)

    try:
        # 1. Kolom tambahan di tabel `dokumen`
        print("\n[1/7] Sinkronisasi kolom tabel `dokumen`...")
        dokumen_cols = [
            ("nama_bank", "VARCHAR(100) NULL AFTER judul"),
            ("nomor_rekening", "VARCHAR(100) NULL AFTER nama_bank"),
            ("tanggal_surat", "DATE NULL AFTER nomor_rekening"),
            ("tenggat_waktu", "DATE NULL AFTER tanggal_surat"),
            ("status_piutang", "ENUM('belum_lunas', 'proses_cicilan', 'lunas') NOT NULL DEFAULT 'belum_lunas' AFTER tenggat_waktu"),
            ("nama_rekening", "VARCHAR(255) NULL AFTER judul"),
            ("nama_debitur", "VARCHAR(255) NULL AFTER nama_rekening"),
            ("dasar_temuan", "VARCHAR(255) NULL AFTER nama_debitur"),
            ("semester", "TINYINT UNSIGNED NULL AFTER bulan"),
            ("nomor_laporan", "VARCHAR(50) NULL AFTER semester"),
            ("nilai_rekening_koran", "DECIMAL(18,2) NULL"),
            ("nilai_excel", "DECIMAL(18,2) NULL"),
            ("catatan", "TEXT NULL"),
            ("catatan_oleh", "INT UNSIGNED NULL"),
            ("verified_by", "INT UNSIGNED NULL"),
            ("verified_at", "DATETIME NULL"),
            ("link_drive", "VARCHAR(500) NULL"),
        ]
        for col, definition in dokumen_cols:
            add_col_if_missing(cursor, "dokumen", col, definition)

        cursor.execute("""
            ALTER TABLE dokumen MODIFY COLUMN status ENUM(
                'draft', 'menunggu_verifikasi', 'lolos_admin', 'lolos_pimpinann',
                'terverifikasi', 'revisi', 'diarsipkan'
            ) NOT NULL DEFAULT 'draft'
        """)
        conn.commit()

        # 2. Kolom tambahan di `pencatatan`, `rekening_koran`, `users`, `satkers`
        print("\n[2/7] Sinkronisasi kolom `pencatatan`, `rekening_koran`, `users`, `satkers`...")
        pencatatan_cols = [
            ("periode", "VARCHAR(50) NULL AFTER tanggal"),
            ("satker_id", "INT UNSIGNED NULL AFTER id_kategori"),
            ("nomor_rekening", "VARCHAR(100) NULL AFTER satker_id"),
            ("nama_bank", "VARCHAR(100) NULL AFTER nomor_rekening"),
            ("nama_rekening", "VARCHAR(255) NULL AFTER nama_bank"),
            ("kode_bank", "VARCHAR(20) NULL"),
            ("is_active", "TINYINT(1) NOT NULL DEFAULT 1"),
        ]
        for col, definition in pencatatan_cols:
            add_col_if_missing(cursor, "pencatatan", col, definition)

        rk_cols = [
            ("nama_rekening", "VARCHAR(255) NULL AFTER nomor_rekening_bank"),
            ("tanggal_penutupan_rekening", "DATE NULL AFTER tanggal_pembukaan_rekening"),
            ("kode_bank", "VARCHAR(20) NULL"),
            ("is_active", "TINYINT(1) NOT NULL DEFAULT 1"),
        ]
        for col, definition in rk_cols:
            add_col_if_missing(cursor, "rekening_koran", col, definition)

        user_cols = [
            ("tingkat_id", "TINYINT UNSIGNED NULL AFTER role_id"),
            ("satker_id", "INT UNSIGNED NULL AFTER tingkat_id"),
            ("eselon_1_id", "INT UNSIGNED NULL AFTER satker_id"),
            ("foto_profil", "VARCHAR(255) NULL"),
            ("permissions", "TEXT NULL"),
            ("password_reset_at", "DATETIME NULL"),
            ("reset_password_token", "VARCHAR(255) NULL"),
            ("reset_password_expires_at", "DATETIME NULL"),
        ]
        for col, definition in user_cols:
            add_col_if_missing(cursor, "users", col, definition)

        satker_cols = [
            ("NO_Satker", "VARCHAR(50) NULL AFTER id"),
            ("eselon_1_id", "INT UNSIGNED NULL AFTER nama"),
        ]
        for col, definition in satker_cols:
            add_col_if_missing(cursor, "satkers", col, definition)
        conn.commit()

        # 3. Pastikan semua 12 kategori_dokumen dan master_bank terisi
        print("\n[3/7] Sinkronisasi `kategori_dokumen` dan `master_bank`...")
        categories = [
            ("Bukti Rekening Koran", "bukti-rekening-koran", "Bukti Rekening Koran Bank Satuan Kerja", 1, 1),
            ("Surat Pembukaan Rekening Koran", "surat-pembukaan-rekening-koran", "Surat Izin / Penetapan Pembukaan Rekening Koran Satker", 0, 2),
            ("Surat Penutupan Rekening Koran", "surat-penutupan-rekening-koran", "Surat Persetujuan / Penetapan Penutupan Rekening Koran Satker", 0, 3),
            ("SK Piutang Satker", "sk-piutang-satker", "Surat Keputusan Penetapan Piutang Negara / Satker beserta Lampiran Dasar Temuan BPK / SKTJM", 1, 4),
            ("Perolehan Aset Lainnya", "perolehan-lainnya", "Dokumen Berita Acara / SK Perolehan Barang Milik Negara (BMN)", 0, 5),
            ("BAP Kas", "bap-kas", "Berita Acara Pemeriksaan Kas (cash opname) Bendahara dan KPA", 0, 6),
            ("LPJ Bendahara", "lpj-bendahara", "Laporan Pertanggungjawaban Kas Bendahara berkala", 0, 7),
            ("Konfirmasi Saldo Bank", "konfirmasi-saldo-bank", "Surat Konfirmasi Saldo Kas resmi dari bank mitra", 0, 8),
            ("Bukti Setor Sisa UP (NTPN)", "bukti-setor-up", "Bukti Penerimaan Negara (BPN / NTPN) penyetoran kembali sisa kas ke Kas Negara", 0, 9),
            ("SK Penetapan / Kurang Bayar", "sk-penetapan-piutang", "SK Penetapan timbulnya piutang satker akibat temuan atau kelebihan bayar", 1, 10),
            ("SK Pembebanan / SKTJM", "sk-pembebanan-piutang", "Surat Keterangan Tanggung Jawab Mutlak (SKTJM) dan SK Pembebanan / SKP2K", 1, 11),
            ("SK Penghapusan Piutang", "sk-penghapusan-piutang", "Surat Keputusan Penghapusan Piutang Negara", 1, 12),
        ]
        for nama, slug, deskripsi, perlu_nominal, urutan in categories:
            cursor.execute("""
                INSERT INTO kategori_dokumen (nama, slug, deskripsi, perlu_nominal, urutan, is_active)
                SELECT %s, %s, %s, %s, %s, 1
                WHERE NOT EXISTS (SELECT 1 FROM kategori_dokumen WHERE slug = %s)
            """, (nama, slug, deskripsi, perlu_nominal, urutan, slug))

        cursor.execute("SELECT COUNT(*) AS cnt FROM master_bank")
        if cursor.fetchone()["cnt"] == 0:
            banks = [
                ("002", "Bank Rakyat Indonesia", "BRI"),
                ("008", "Bank Mandiri", "Mandiri"),
                ("009", "Bank Negara Indonesia", "BNI"),
                ("200", "Bank Tabungan Negara", "BTN"),
                ("451", "Bank Syariah Indonesia", "BSI"),
                ("014", "Bank Central Asia", "BCA"),
            ]
            cursor.executemany(
                "INSERT IGNORE INTO master_bank (kode_bank, nama_bank, singkatan, is_active) VALUES (%s, %s, %s, 1)",
                banks,
            )
        conn.commit()
    finally:
        cursor.close()
        conn.close()

    # 4. Tabel master_akun + import BAS Excel
    print("\n[4/7] Menyiapkan `master_akun` (BAS)...")
    from migrations.create_master_akun import run_migration as run_master_akun
    run_master_akun()

    # 5. Tabel kertas_kerja_* + kolom tipe_subtotal + kertas_kerja_koreksi_request
    print("\n[5/7] Menyiapkan semua tabel `kertas_kerja_*`...")
    from migrations.create_kertas_kerja_tables import run_migration as run_kk
    run_kk()

    conn = db.connection_pool.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        add_col_if_missing(
            cursor,
            "kertas_kerja_rumus_seksi",
            "tipe_subtotal",
            "ENUM('subtotal', 'total') NOT NULL DEFAULT 'subtotal'",
        )
        cursor.execute("""
            ALTER TABLE kertas_kerja_satker
            MODIFY COLUMN status ENUM('draft', 'diajukan', 'terverifikasi', 'revisi', 'permohonan_koreksi', 'koreksi_terbuka')
            NOT NULL DEFAULT 'draft'
        """)
        cursor.execute("""
            CREATE TABLE IF NOT EXISTS kertas_kerja_koreksi_request (
                id INT AUTO_INCREMENT PRIMARY KEY,
                satker_id INT NOT NULL,
                submission_id INT NOT NULL,
                rumus_id INT NOT NULL,
                tahun INT NOT NULL,
                bulan INT NOT NULL,
                nomor_surat VARCHAR(100) NOT NULL,
                tanggal_surat DATE NOT NULL,
                alasan TEXT NOT NULL,
                file_surat_path VARCHAR(255) NULL,
                status ENUM('menunggu_persetujuan', 'disetujui', 'ditolak') NOT NULL DEFAULT 'menunggu_persetujuan',
                catatan_pejabat TEXT NULL,
                approved_by_user_id INT NULL,
                approved_at DATETIME NULL,
                created_by_user_id INT NOT NULL,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                INDEX idx_satker (satker_id),
                INDEX idx_submission (submission_id),
                INDEX idx_status (status)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """)
        conn.commit()
    finally:
        cursor.close()
        conn.close()

    # 6. Import 153 Satker Binaan per Eselon 1 dari Excel
    print("\n[6/7] Mengimpor 153 Satker Binaan per Eselon 1...")
    import openpyxl

    conn = db.connection_pool.get_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("UPDATE unit_eselon_1 SET kode = '13901', nama = 'Sekretariat Jenderal', singkatan = 'Setjen' WHERE id = 1")
        cursor.execute("UPDATE unit_eselon_1 SET kode = '13903', nama = 'Direktorat Jenderal Pendidikan Tinggi', singkatan = 'Ditjen Dikti' WHERE id = 2")
        cursor.execute("UPDATE unit_eselon_1 SET kode = '13904', nama = 'Direktorat Jenderal Riset dan Pengembangan', singkatan = 'Ditjen Risbang' WHERE id = 4")
        cursor.execute("UPDATE unit_eselon_1 SET kode = '13902', nama = 'Inspektorat Jenderal', singkatan = 'Itjen' WHERE id = 5")

        cursor.execute("SELECT id FROM unit_eselon_1 WHERE kode = '13905' OR nama LIKE '%Sains dan Teknologi%'")
        row_6 = cursor.fetchone()
        if not row_6:
            cursor.execute("""
                INSERT INTO unit_eselon_1 (kode, nama, singkatan, deskripsi)
                VALUES ('13905', 'Direktorat Jenderal Sains dan Teknologi', 'Ditjen Saintek', 'Riset sains, teknologi, dan inovasi pendidikan tinggi')
            """)
            saintek_id = cursor.lastrowid
        else:
            saintek_id = row_6["id"]
            cursor.execute("UPDATE unit_eselon_1 SET kode = '13905', nama = 'Direktorat Jenderal Sains dan Teknologi', singkatan = 'Ditjen Saintek' WHERE id = %s", (saintek_id,))
        conn.commit()

        cursor.execute("SELECT id, kode FROM unit_eselon_1")
        unit_map = {str(u["kode"]).strip(): u["id"] for u in cursor.fetchall()}
        eselon_map = {
            "13901": unit_map.get("13901", 1),
            "13902": unit_map.get("13902", 5),
            "13903": unit_map.get("13903", 2),
            "13904": unit_map.get("13904", 4),
            "13905": saintek_id,
        }

        folder = os.path.join(ROOT_DIR, "Satker binaa masing2 esleon1")
        files = sorted(glob.glob(os.path.join(folder, "*.xlsx")))
        total_ins, total_upd = 0, 0
        for filepath in files:
            filename = os.path.basename(filepath)
            wb = openpyxl.load_workbook(filepath, data_only=True)
            rows = list(wb.active.iter_rows(values_only=True))
            if len(rows) <= 1:
                continue
            data_rows = rows[1:]
            e1_code = None
            for code in eselon_map:
                if f"[{code}]" in filename or code in filename:
                    e1_code = code
                    break
            if not e1_code and len(data_rows) > 0 and len(data_rows[0]) > 6:
                e1_code = str(data_rows[0][6]).strip()
            target_e1_id = eselon_map.get(e1_code)
            if not target_e1_id:
                continue
            for r in data_rows:
                kd_satker = str(r[0]).strip() if r[0] else None
                nm_satker = str(r[1]).strip() if r[1] else None
                if not nm_satker:
                    continue
                cursor.execute("SELECT id FROM satkers WHERE NO_Satker = %s", (kd_satker,))
                found = cursor.fetchone()
                if found:
                    cursor.execute("UPDATE satkers SET eselon_1_id = %s, nama = %s WHERE id = %s", (target_e1_id, nm_satker, found["id"]))
                    total_upd += 1
                else:
                    cursor.execute("SELECT id FROM satkers WHERE nama = %s", (nm_satker,))
                    found_name = cursor.fetchone()
                    if found_name:
                        cursor.execute("UPDATE satkers SET eselon_1_id = %s, NO_Satker = %s WHERE id = %s", (target_e1_id, kd_satker, found_name["id"]))
                        total_upd += 1
                    else:
                        cursor.execute("INSERT INTO satkers (NO_Satker, nama, eselon_1_id) VALUES (%s, %s, %s)", (kd_satker, nm_satker, target_e1_id))
                        total_ins += 1
        conn.commit()
        print(f"  [OK] Satker binaan: {total_ins} baru, {total_upd} di-update.")

        # Pastikan UGM tertaut ke operator_satker & admin_satker
        cursor.execute("SELECT id FROM satkers WHERE NO_Satker = '693410' OR nama LIKE '%GADJAH MADA%' LIMIT 1")
        ugm = cursor.fetchone()
        if ugm:
            cursor.execute("UPDATE users SET satker_id = %s WHERE username IN ('operator_satker', 'admin_satker')", (ugm["id"],))
        # Pastikan operator_eselon1 ada di Eselon 1 Ditjen Dikti
        cursor.execute("UPDATE users SET tingkat_id = 2, role_id = 1, satker_id = NULL, eselon_1_id = 2, nama = 'Operator Ditjen Dikti' WHERE username = 'operator_eselon1'")
        conn.commit()
    finally:
        cursor.close()
        conn.close()

    # 7. Seed semua akun Satker & Eselon 1
    print("\n[7/7] Menyiapkan akun Satker & Eselon 1...")
    from seed_all_satker_users import seed_users
    seed_users()

    print("\n" + "=" * 64)
    print("SEMUA TABEL, KOLOM, MASTER DATA & AKUN BERHASIL DISINKRONKAN!")
    print("=" * 64)


if __name__ == "__main__":
    run_all_migrations()
