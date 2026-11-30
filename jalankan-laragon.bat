@echo off
title Menjalankan Web SIP via Laragon (Tanpa Docker)...
cls

echo ==============================================================================
echo   MENJALANKAN SIP (SISTEM INFORMASI PELAPORAN) VIA LARAGON
echo ==============================================================================
echo.

:: 1. Cek apakah MySQL Laragon (port 3306) sudah berjalan
netstat -ano | findstr ":3306 " | findstr "LISTENING" >nul 2>&1
if %errorlevel% neq 0 (
    echo ==============================================================================
    echo   [ERROR] MYSQL LARAGON BELUM MENYALA - PORT 3306 TIDAK AKTIF!
    echo ==============================================================================
    echo.
    echo   Silakan buka aplikasi Laragon terlebih dahulu, klik tombol "Start All",
    echo   pastikan MySQL aktif di port 3306, lalu jalankan ulang file ini.
    echo.
    pause
    exit /b 1
)
echo   [OK] MySQL Laragon terdeteksi aktif di port 3306.

:: 2. Cari executable mysql.exe milik Laragon (opsional untuk auto-init DB)
set "MYSQL_EXE="
for /d %%D in ("C:\laragon\bin\mysql\mysql*") do (
    if exist "%%D\bin\mysql.exe" set "MYSQL_EXE=%%D\bin\mysql.exe"
)
if "%MYSQL_EXE%"=="" (
    where mysql >nul 2>&1
    if not errorlevel 1 set "MYSQL_EXE=mysql"
)

if not "%MYSQL_EXE%"=="" (
    echo   [*] Memeriksa database "web_laporan" di MySQL Laragon...
    "%MYSQL_EXE%" -h 127.0.0.1 -P 3306 -u root -e "CREATE DATABASE IF NOT EXISTS web_laporan CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;" >nul 2>&1
    if %errorlevel% equ 0 (
        "%MYSQL_EXE%" -h 127.0.0.1 -P 3306 -u root web_laporan -e "SHOW TABLES LIKE 'users';" 2>nul | findstr "users" >nul
        if errorlevel 1 (
            echo   [*] Database masih kosong. Mengimpor schema dan data awal...
            if exist "database\init\01_schema.sql" "%MYSQL_EXE%" -h 127.0.0.1 -P 3306 -u root web_laporan < "database\init\01_schema.sql"
            if exist "database\init\02_seed.sql" "%MYSQL_EXE%" -h 127.0.0.1 -P 3306 -u root web_laporan < "database\init\02_seed.sql"
            echo   [OK] Import database awal selesai.
        ) else (
            echo   [OK] Tabel database "web_laporan" sudah siap.
        )
        "%MYSQL_EXE%" -h 127.0.0.1 -P 3306 -u root -e "CREATE USER IF NOT EXISTS 'laporan_user'@'localhost' IDENTIFIED BY '#user223'; CREATE USER IF NOT EXISTS 'laporan_user'@'127.0.0.1' IDENTIFIED BY '#user223'; GRANT ALL PRIVILEGES ON web_laporan.* TO 'laporan_user'@'localhost'; GRANT ALL PRIVILEGES ON web_laporan.* TO 'laporan_user'@'127.0.0.1'; FLUSH PRIVILEGES;" >nul 2>&1
    )
) else (
    echo   [!] mysql.exe tidak ditemukan otomatis. Pastikan database "web_laporan" sudah diimpor via HeidiSQL/phpMyAdmin Laragon.
)

:: 3. Cek Python & Node.js
set "PY_CMD=python"
if exist "backend_py\venv\Scripts\python.exe" set "PY_CMD=%CD%\backend_py\venv\Scripts\python.exe"

"%PY_CMD%" --version >nul 2>&1
if %errorlevel% neq 0 (
    echo   [ERROR] Python tidak ditemukan! Pastikan Python 3.10+ sudah terpasang.
    pause
    exit /b 1
)

where npm >nul 2>&1
if %errorlevel% neq 0 (
    echo   [ERROR] Node.js / npm tidak ditemukan! Pastikan Node.js 18+ sudah terpasang.
    pause
    exit /b 1
)

:: 4. Install dependencies otomatis jika belum ada
if not exist "frontend\node_modules" (
    echo   [*] Menginstall package frontend (npm install)...
    pushd frontend
    call npm install
    popd
)

"%PY_CMD%" -c "import fastapi, uvicorn, mysql.connector" >nul 2>&1
if %errorlevel% neq 0 (
    echo   [*] Menginstall package backend Python...
    "%PY_CMD%" -m pip install -r backend_py\requirements.txt
)

:: 5. Siapkan variabel environment untuk mode Laragon (tidak menimpa .env Docker)
set "MYSQL_HOST=127.0.0.1"
set "MYSQL_PORT=3306"
set "MYSQL_DATABASE=web_laporan"
set "MYSQL_USER=laporan_user"
set "MYSQL_PASSWORD=#user223"
if "%JWT_SECRET%"=="" set "JWT_SECRET=sip_laragon_local_secret_key_minimal_32_karakter_aman"
set "UPLOAD_DIR=%CD%\backend_py\uploads"
set "UPLOAD_DIR_AKUNTANSI=%CD%\backend_py\uploads\akuntansi"
set "API_URL_INTERNAL=http://127.0.0.1:5000/api"

:: 6. Jalankan Backend FastAPI & Frontend Next.js di jendela terpisah
echo.
echo   [*] Menjalankan Backend FastAPI (Port 5000)...
start "SIP Backend - FastAPI (Laragon)" cmd /k "cd /d "%CD%\backend_py" && "%PY_CMD%" -m uvicorn main:app --host 0.0.0.0 --port 5000 --reload"

echo   [*] Menjalankan Frontend Next.js (Port 3000)...
start "SIP Frontend - Next.js (Laragon)" cmd /k "cd /d "%CD%\frontend" && npm run dev"

:: 7. Deteksi IP Wi-Fi untuk akses dari perangkat lain
setlocal enabledelayedexpansion
set IP_WIFI=
for /f "tokens=2 delims=:" %%a in ('ipconfig ^| findstr /c:"IPv4 Address"') do (
    set temp_ip=%%a
    set temp_ip=!temp_ip: =!
    if not "!temp_ip!"=="" (
        echo !temp_ip! | findstr /v "192.168.56. 127.0.0.1 169.254." >nul
        if not errorlevel 1 (
            if "!IP_WIFI!"=="" set IP_WIFI=!temp_ip!
        )
    )
)

echo.
echo ==============================================================================
echo   [OK] WEB SIP BERJALAN VIA LARAGON!
echo ==============================================================================
echo.
echo   [1] AKSES DARI LAPTOP INI:
echo       - Web Dashboard   : http://localhost:3000
echo       - Backend API Doc : http://localhost:5000/docs
echo.
echo   [2] AKSES DARI HP / LAPTOP LAIN (SATU WI-FI):
if "%IP_WIFI%"=="" (
    echo       [!] IP Wi-Fi tidak terdeteksi. Gunakan http://localhost:3000
) else (
    echo       - Web Dashboard   : http://%IP_WIFI%:3000
    echo       - Backend API     : http://%IP_WIFI%:5000/docs
)
echo.
echo   CATATAN:
echo   - Jendela "SIP Backend" dan "SIP Frontend" jangan ditutup selama web dipakai.
echo   - Untuk mematikan web, cukup tutup kedua jendela tersebut.
echo ==============================================================================
echo.
pause
