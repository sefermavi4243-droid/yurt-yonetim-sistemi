import sys
from pathlib import Path

import pyodbc

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_sql  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SQL = ROOT / "sql"
DOCS = ROOT / "docs"

KURULUM = ["01_veritabani_ve_tablolar.sql", "02_triggerlar.sql", "03_stored_procedureler.sql", "04_ornek_veriler.sql"]
CIKTILI = {"05_sorgular.sql": "Cikti_05_Sorgular.txt",
           "06_transactionlar.sql": "Cikti_06_Transactionlar.txt",
           "07_test_senaryolari.sql": "Test_Sonuclari.txt"}


def run(conn, name, out=None):
    lines = []
    hata = run_sql.run_file(conn, SQL / name, lines.append)
    if out:
        DOCS.mkdir(exist_ok=True)
        (DOCS / out).write_text(f"===== {name} =====\n" + "\n".join(lines), encoding="utf-8")
    print(f"{name:32s} {'TAMAM' if not hata else f'{hata} HATALI BATCH'}")
    return hata


def main():
    run_sql.MAX_ROWS = 80
    conn = pyodbc.connect(run_sql.CONN_STR, autocommit=True)
    hata = 0
    for f in KURULUM:
        hata += run(conn, f)
    for f, out in CIKTILI.items():
        hata += run(conn, f, out)
    if "--koru" not in sys.argv:
        print("Veritabanı temiz örnek veriye döndürülüyor...")
        conn.close()
        conn = pyodbc.connect(run_sql.CONN_STR, autocommit=True)
        for f in KURULUM:
            hata += run(conn, f)
    print("Çıktılar:", DOCS)
    sys.exit(1 if hata else 0)


if __name__ == "__main__":
    main()
