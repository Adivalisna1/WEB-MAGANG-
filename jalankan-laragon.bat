@echo off
title Launcher Web SIP - Mode Laragon [Port 3306]
color 0B
cd /d "%~dp0"

echo ========================================================
echo   SISTEM INFORMASI PELAPORAN [SIP] - LARAGON LAUNCHER
echo ========================================================
echo.

:: 1. Cek apakah MySQL Laragon (Port 3306) sudah nyala
echo [1/6] Mengecek koneksi MySQL Laragon di Port 3306...
netstat -ano | findstr ":3306 " | findstr "LISTENING" >nul 2>&1
if %errorlevel% equ 0 goto MYSQL_READY

:: Coba nyalakan MySQL Laragon secara otomatis jika ada di C:\laragon
set "LARAGON_MYSQLD="
for /d %%D in ("C:\laragon\bin\mysql\mysql*") do (
    if exist "%%D\bin\mysqld.exe" set "LARAGON_MYSQLD=%%D\bin\mysqld.exe"
)

if defined LARAGON_MYSQLD (
    echo   [*] MySQL Laragon belum aktif. Menyalakan MySQL Laragon secara otomatis...
    start "Laragon MySQL" /MIN "%LARAGON_MYSQLD%"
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

:: 3. Konfigurasi Env Mode Laragon (MySQL Port 3306, user root, tanpa password)
echo [3/6] Mengatur koneksi Database ke Laragon MySQL...
set "DB_HOST=127.0.0.1"
set "DB_PORT=3306"
set "DB_USER=root"
set "DB_PASSWORD="
set "DB_NAME=web_laporan"
set "APP_ENV=development"
set "CORS_ORIGIN=http://localhost:3000"
set "FRONTEND_URL=http://localhost:3000"

:: Buat atau update backend_py\.env.laragon sebagai referensi
(
    echo DB_HOST=127.0.0.1
    echo DB_PORT=3306
    echo DB_USER=root
    echo DB_PASSWORD=
    echo DB_NAME=web_laporan
    echo APP_ENV=development
    echo CORS_ORIGIN=http://localhost:3000
    echo FRONTEND_URL=http://localhost:3000
) > "backend_py\.env.laragon"
echo   [OK] Konfigurasi Laragon tersimpan di backend_py\.env.laragon
echo.

:: 4. Inisialisasi Database & Tabel otomatis di MySQL Laragon
echo [4/6] Mengecek dan membuat database 'web_laporan' di MySQL Laragon...
pushd "%~dp0backend_py"
"%PY_CMD%" -c "import pymysql, os; conn = pymysql.connect(host='127.0.0.1', port=3306, user='root', password=''); cur = conn.cursor(); cur.execute('CREATE DATABASE IF NOT EXISTS web_laporan CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;'); conn.commit(); conn.close(); print('  [OK] Database web_laporan siap digunakan.')"
if %errorlevel% neq 0 (
    echo   [*] Menginstall dependencies Python dari requirements.txt...
    "%PY_CMD%" -m pip install -r requirements.txt
    "%PY_CMD%" -c "import pymysql; conn = pymysql.connect(host='127.0.0.1', port=3306, user='root', password=''); cur = conn.cursor(); cur.execute('CREATE DATABASE IF NOT EXISTS web_laporan CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;'); conn.commit(); conn.close(); print('  [OK] Database web_laporan siap digunakan.')"
)

echo   [*] Menjalankan migrasi tabel dan akun default...
"%PY_CMD%" -c "from database import init_db; init_db(); print('  [OK] Semua tabel dan akun default berhasil disinkronkan ke Laragon.')"
popd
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
start "SIP Backend - FastAPI Laragon" /D "%~dp0backend_py" cmd /k ""%PY_CMD%" -m uvicorn main:app --host 0.0.0.0 --port 5000 --reload"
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
