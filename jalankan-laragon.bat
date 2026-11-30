@echo off
title Launcher Web SIP - Mode Laragon / Lokal [Port 3306]
color 0B
cd /d "%~dp0"

echo ========================================================
echo   SISTEM INFORMASI PELAPORAN [SIP] - LARAGON LAUNCHER
echo ========================================================
echo.

:: 0. Pastikan file .env ada (otomatis salin dari .env.example untuk user baru)
if not exist ".env" (
    if exist ".env.example" (
        copy ".env.example" ".env" >nul
        echo   [OK] File .env dibuat otomatis dari .env.example
    )
)

:: 1. Cari lokasi MySQL Laragon di drive C, D, E atau PATH sistem
set "LARAGON_MYSQL_BIN="
for %%R in ("C:\laragon" "D:\laragon" "E:\laragon") do (
    if not defined LARAGON_MYSQL_BIN (
        for /d %%D in ("%%~R\bin\mysql\mysql*") do (
            if exist "%%D\bin\mysqld.exe" set "LARAGON_MYSQL_BIN=%%D\bin"
        )
    )
)

echo [1/6] Mengecek koneksi MySQL Lokal di Port 3306...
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
echo   [X] ERROR: MYSQL BELUM MENYALA - PORT 3306 TIDAK AKTIF
echo   --------------------------------------------------------
echo   Solusi:
echo   1. Buka aplikasi Laragon [atau XAMPP]
echo   2. Klik tombol "Start All" sampai MySQL berjalan di port 3306
echo   3. Jalankan ulang file jalankan-laragon.bat ini
echo.
pause
exit /b 1

:MYSQL_READY
echo   [OK] MySQL aktif di port 3306.
echo.

:: 2. Siapkan Python Virtual Environment otomatis di laptop user
echo [2/6] Menyiapkan environment Python Backend...
set "PY_CMD=python"
if exist "backend_py\venv\Scripts\python.exe" goto VENV_READY
if exist ".venv\Scripts\python.exe" (
    set "PY_CMD=%~dp0.venv\Scripts\python.exe"
    goto PYTHON_READY
)

echo   [*] Membuat virtual environment Python baru [backend_py\venv]...
python -m venv "backend_py\venv"
if %errorlevel% neq 0 (
    echo   [!] Gagal membuat venv, mencoba menggunakan Python global...
    goto PYTHON_READY
)
echo   [*] Menginstall package Python dari backend_py\requirements.txt...
"%~dp0backend_py\venv\Scripts\python.exe" -m pip install --upgrade pip >nul 2>&1
"%~dp0backend_py\venv\Scripts\python.exe" -m pip install -r "backend_py\requirements.txt"

:VENV_READY
set "PY_CMD=%~dp0backend_py\venv\Scripts\python.exe"

:PYTHON_READY
echo   [OK] Menggunakan Python: %PY_CMD%
echo.

:: 3. Aktifkan LARAGON_MODE=1 agar backend_py/db.py otomatis konek ke 127.0.0.1:3306 user root tanpa password
echo [3/6] Mengatur koneksi Database ke MySQL Lokal [127.0.0.1:3306]...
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

:: 4. Inisialisasi Database, User, & Seluruh Tabel secara otomatis
echo [4/6] Mengecek dan menyiapkan database 'web_laporan' di MySQL...
if defined LARAGON_MYSQL_BIN (
    "%LARAGON_MYSQL_BIN%\mysql.exe" -h 127.0.0.1 -P 3306 -u root -e "CREATE DATABASE IF NOT EXISTS web_laporan CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci; CREATE USER IF NOT EXISTS 'laporan_user'@'localhost' IDENTIFIED BY '#user223'; CREATE USER IF NOT EXISTS 'laporan_user'@'127.0.0.1' IDENTIFIED BY '#user223'; GRANT ALL PRIVILEGES ON web_laporan.* TO 'laporan_user'@'localhost'; GRANT ALL PRIVILEGES ON web_laporan.* TO 'laporan_user'@'127.0.0.1'; FLUSH PRIVILEGES;"
    "%LARAGON_MYSQL_BIN%\mysql.exe" -h 127.0.0.1 -P 3306 -u root web_laporan -e "SELECT COUNT(*) FROM users;" >nul 2>&1
    if errorlevel 1 (
        echo   [*] Database masih kosong. Mengimport schema dasar ke MySQL...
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
    goto DB_READY
)

:: Fallback jika mysql.exe tidak ditemukan di folder default Laragon
"%PY_CMD%" -c "import mysql.connector; c=mysql.connector.connect(host='127.0.0.1',port=3306,user='root',password=''); cur=c.cursor(); cur.execute('CREATE DATABASE IF NOT EXISTS web_laporan CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci'); c.commit(); c.close()"
pushd "%~dp0backend_py"
"%PY_CMD%" migrations\setup_full_database.py
popd

:DB_READY
echo   [OK] Database 'web_laporan' siap digunakan.
echo.

:: 5. Cek Node Modules & Build Production Frontend (biar ngebut seperti Docker, tidak compile ulang tiap buka halaman)
echo [5/6] Mengecek kesiapan Frontend Next.js...
if exist "frontend\node_modules" goto CHECK_FRONTEND_BUILD
echo   [*] Menginstall package frontend via npm install...
pushd "%~dp0frontend"
call npm install
popd

:CHECK_FRONTEND_BUILD
if exist "frontend\.next\BUILD_ID" goto FRONTEND_READY
echo   [*] Mem-build Frontend Next.js mode production [1x saja, biar web ngebut]...
pushd "%~dp0frontend"
set "NEXT_TELEMETRY_DISABLED=1"
call npm run build
popd

:FRONTEND_READY
echo   [OK] Frontend siap dijalankan [Mode Production].
echo.

:: 6. Menjalankan Backend (Port 5000) & Frontend (Port 3000)
echo [6/6] Menyalakan Server Backend FastAPI dan Frontend Next.js...
start "SIP Backend - FastAPI Laragon" /D "%~dp0backend_py" cmd /k "set LARAGON_MODE=1&& "%PY_CMD%" -m uvicorn main:app --host 0.0.0.0 --port 5000"
timeout /t 3 /nobreak >nul
start "SIP Frontend - Next.js Laragon" /D "%~dp0frontend" cmd /k "set NEXT_TELEMETRY_DISABLED=1&& npm run start"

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
