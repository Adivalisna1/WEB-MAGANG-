import mysql.connector
from mysql.connector import pooling
import os
from pathlib import Path
from dotenv import load_dotenv

# Load .env dari root folder atau backend_py
env_path = Path(__file__).resolve().parent.parent / ".env"
if not env_path.exists():
    env_path = Path(__file__).resolve().parent / ".env"
load_dotenv(dotenv_path=env_path)

is_laragon = os.getenv("LARAGON_MODE") == "1"

db_config = {
    "host": "127.0.0.1" if is_laragon else os.getenv("MYSQL_HOST", "localhost"),
    "port": 3306 if is_laragon else int(os.getenv("MYSQL_PORT", 3307)),
    "database": os.getenv("MYSQL_DATABASE", "web_laporan"),
    "user": "root" if is_laragon else os.getenv("MYSQL_USER", "laporan_user"),
    "password": "" if is_laragon else os.getenv("MYSQL_PASSWORD", ""),
    "pool_name": "mypool",
    "pool_size": 15
}

# Create connection pool
connection_pool = mysql.connector.pooling.MySQLConnectionPool(**db_config)

def get_db():
    conn = connection_pool.get_connection()
    try:
        yield conn
    finally:
        conn.close()
