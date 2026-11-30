@echo off
title Launcher Web SIP - Mode Laragon [Port 3306]
color 0B
cd /d "%~dp0"

echo ========================================================
echo   SISTEM INFORMASI PELAPORAN [SIP] - LARAGON LAUNCHER
echo ========================================================
echo.

:: 1. Cari lokasi MySQL Laragon
set "LARAGON_MYSQL_BIN="
for /d %%D in ("C:\laragon\bin\mysql\mysql*") do (
    if exist "%%D\bin\mysqld.exe" set "LARAGON_MYSQL_BIN=%%D\bin"
)

echo [1/6] Mengecek koneksi MySQL Laragon di Port 3306...
netstat -ano | findstr ":3306 " | findstr "LISTENING" >nul 2>&1
if %errorlevel% equ 0 goto MYSQL_READY

if defined LARAGON_MYSQL_BIN (
    echo   [*] MySQL Laragon belum aktif. Menyalakan MySQL Laragon secara otomatis...
    start "Laragon MySQL" /MIN "%LARAGON_MYSQL_BIN%\mysqld.exe"
    timeout /t 4 /nobreak >nul
    netstat -ano | findstr ":3306 " | findstr "LISTENING" >nul 2>&1
    if %errorlevel% equ 0 goto MYSQL_READY
)

color 0C
echo.
echo   [X] ERROR: MYSQL LARAGON BELUM MENYALA - PORT 3306 TIDAK AKTIF
echo   --------------------------------------------------------
echo   Solusi:
echo   1. Buka aplikasi Laragon
echo   2. Klik tombol "Start All" sampai MySQL berjalan di port 3306
echo   3. Jalankan ulang file jalankan-laragon.bat ini
echo.
pause
exit /b 1

:MYSQL_READY
echo   [OK] MySQL Laragon aktif di port 3306.
echo.

:: 2. Cek Python / Virtual Environment
echo [2/6] Menyiapkan environment Python Backend...
set "PY_CMD=python"
if exist "backend_py\venv\Scripts\python.exe" set "PY_CMD=%~dp0backend_py\venv\Scripts\python.exe"
if exist ".venv\Scripts\python.exe" set "PY_CMD=%~dp0.venv\Scripts\python.exe"
echo   [OK] Menggunakan Python: %PY_CMD%
echo.

:: 3. Aktifkan LARAGON_MODE=1 agar backend_py/db.py otomatis konek ke 127.0.0.1:3306 user root tanpa password
echo [3/6] Mengatur koneksi Database ke Laragon MySQL [127.0.0.1:3306]...
set "LARAGON_MODE=1"
set "MYSQL_HOST=127.0.0.1"
set "MYSQL_PORT=3306"
set "MYSQL_DATABASE=web_laporan"
set "MYSQL_USER=root"
set "APP_ENV=development"
set "CORS_ORIGIN=http://localhost:3000"
set "FRONTEND_URL=http://localhost:3000"
echo   [OK] Mode Laragon aktif: Host=127.0.0.1, Port=3306, User=root, DB=web_laporan
echo.

:: 4. Inisialisasi Database & Tabel otomatis di MySQL Laragon
echo [4/6] Mengecek dan menyiapkan database 'web_laporan' di MySQL Laragon...
if defined LARAGON_MYSQL_BIN (
    "%LARAGON_MYSQL_BIN%\mysql.exe" -h 127.0.0.1 -P 3306 -u root -e "CREATE DATABASE IF NOT EXISTS web_laporan CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; CREATE USER IF NOT EXISTS 'laporan_user'@'localhost' IDENTIFIED BY '#user223'; CREATE USER IF NOT EXISTS 'laporan_user'@'127.0.0.1' IDENTIFIED BY '#user223'; GRANT ALL PRIVILEGES ON web_laporan.* TO 'laporan_user'@'localhost'; GRANT ALL PRIVILEGES ON web_laporan.* TO 'laporan_user'@'127.0.0.1'; FLUSH PRIVILEGES;"
    "%LARAGON_MYSQL_BIN%\mysql.exe" -h 127.0.0.1 -P 3306 -u root web_laporan -e "SELECT COUNT(*) FROM users;" >nul 2>&1
    if errorlevel 1 (
        echo   [*] Database masih kosong. Mengimport schema dasar ke Laragon...
        "%LARAGON_MYSQL_BIN%\mysql.exe" -h 127.0.0.1 -P 3306 -u root web_laporan < "database\railway_01_schema.sql"
        "%LARAGON_MYSQL_BIN%\mysql.exe" -h 127.0.0.1 -P 3306 -u root web_laporan < "database\railway_02_seed.sql"
        pushd "%~dp0backend_py"
        "%PY_CMD%" migrations\complete_schema.py
        "%PY_CMD%" migrations\overhaul_database.py
        popd
    )
    "%LARAGON_MYSQL_BIN%\mysql.exe" -h 127.0.0.1 -P 3306 -u root web_laporan -e "SELECT COUNT(*) FROM master_akun;" >nul 2>&1
    if errorlevel 1 (
        echo   [*] Menyinkronkan semua tabel lanjutan, BAS 3795 akun, dan 161 Satker...
        pushd "%~dp0backend_py"
        "%PY_CMD%" migrations\setup_full_database.py
        popd
    )
)
echo   [OK] Database 'web_laporan' di Laragon siap digunakan.
echo.

:: 5. Cek Node Modules Frontend
echo [5/6] Mengecek kesiapan Frontend Next.js...
if exist "frontend\node_modules" goto FRONTEND_READY
echo   [*] Menginstall package frontend via npm install...
pushd "%~dp0frontend"
call npm install
popd

:FRONTEND_READY
echo   [OK] Frontend siap dijalankan.
echo.

:: 6. Menjalankan Backend (Port 5000) & Frontend (Port 3000)
echo [6/6] Menyalakan Server Backend FastAPI dan Frontend Next.js...
start "SIP Backend - FastAPI Laragon" /D "%~dp0backend_py" cmd /k "set LARAGON_MODE=1&& "%PY_CMD%" -m uvicorn main:app --host 0.0.0.0 --port 5000 --reload"
timeout /t 3 /nobreak >nul
start "SIP Frontend - Next.js Laragon" /D "%~dp0frontend" cmd /k "npm run dev"

echo.
echo ========================================================
echo   [OK] WEB SIP BERJALAN VIA LARAGON
echo ========================================================
echo   - Database MySQL : 127.0.0.1:3306 [Laragon - web_laporan]
echo   - Backend API    : http://localhost:5000
echo   - Frontend Web   : http://localhost:3000
echo.
echo   [*] Membuka browser http://localhost:3000 dalam 5 detik...
timeout /t 5 /nobreak >nul
start http://localhost:3000
echo.
echo   Dua jendela terminal Backend dan Frontend sudah terbuka.
echo   Jangan tutup kedua jendela tersebut selama menggunakan web.
echo ========================================================
pause
