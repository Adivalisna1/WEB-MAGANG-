import os
import traceback
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse
from fastapi.middleware.cors import CORSMiddleware
from routers import satker, auth, pencatatan, rekening_koran, dokumen, pimpinan, eselon_1, admin_it, stats, export

is_prod = os.getenv("APP_ENV") == "production"

app = FastAPI(
    title="SIP - Sistem Informasi Pelaporan API",
    version="1.0.0",
    docs_url=None if is_prod else "/docs",
    redoc_url=None if is_prod else "/redoc",
    openapi_url=None if is_prod else "/openapi.json",
)

# Setup CORS aman (mendukung localhost dev, domain kustom, & jaringan lokal Wi-Fi saat non-production)
raw_origins = os.getenv("ALLOWED_ORIGINS", "") or os.getenv("CORS_ORIGIN", "")
allowed_origins = [o.strip() for o in raw_origins.split(",") if o.strip()] if raw_origins else [
    "http://localhost:3000",
    "http://127.0.0.1:3000",
    "http://localhost:80",
    "http://localhost",
]

app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins,
    allow_origin_regex=None if is_prod else r"^https?://(localhost|127\.0\.0\.1|192\.168\.\d+\.\d+|172\.(1[6-9]|2\d|3[0-1])\.\d+\.\d+|10\.\d+\.\d+\.\d+)(:\d+)?$",
    allow_credentials=True,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type", "Accept", "Origin", "X-Requested-With", "x-bot-api-key"],
)

app.include_router(auth.router)
app.include_router(satker.router)
app.include_router(pencatatan.router)
app.include_router(rekening_koran.router)
app.include_router(dokumen.router)
app.include_router(pimpinan.router, prefix="/api/pimpinan", tags=["pimpinan"])
app.include_router(eselon_1.router, prefix="/api/eselon-1", tags=["eselon_1"])
app.include_router(admin_it.router, prefix="/api/admin-it", tags=["admin_it"])
app.include_router(stats.router, prefix="/api/stats", tags=["stats"])
app.include_router(export.router)
from routers import notifikasi, user, kertas_kerja
app.include_router(notifikasi.router, prefix="/api/notifikasi", tags=["notifikasi"])
app.include_router(user.router, prefix="/api/user", tags=["user"])
app.include_router(kertas_kerja.router)

@app.on_event("startup")
def run_startup_migrations():
    try:
        from migrations.add_sk_piutang import run_migration as migrate_sk_piutang
        migrate_sk_piutang()
    except Exception as e:
        print(f"Startup migration notice (sk_piutang): {e}")
    try:
        from migrations.add_aset_category import run_migration as migrate_aset_category
        migrate_aset_category()
    except Exception as e:
        print(f"Startup migration notice (aset_category): {e}")
    try:
        from migrations.add_staff_eselon1_role import run_migration as migrate_staff_eselon1_role
        migrate_staff_eselon1_role()
    except Exception as e:
        print(f"Startup migration notice (staff_eselon1_role): {e}")
    try:
        from migrations.add_tagihan_dokumen import run_migration as migrate_tagihan_dokumen
        migrate_tagihan_dokumen()
    except Exception as e:
        print(f"Startup migration notice (tagihan_dokumen): {e}")

@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    traceback.print_exc()
    return JSONResponse(
        status_code=500,
        content={
            "success": False,
            "message": "Terjadi kesalahan internal server." if is_prod else f"Internal error: {str(exc)}",
        },
    )

@app.get("/")
def read_root():
    return {"success": True, "message": "Backend FastAPI berhasil nyala! Ngebut banget kan? 🔥"}

@app.get("/api/health")
def health_check():
    return {"status": "ok", "framework": "FastAPI"}
