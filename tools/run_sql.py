import re
import sys
from pathlib import Path

import pyodbc

SERVER = r"localhost\SQLEXPRESS"
CONN_STR = (
    "DRIVER={ODBC Driver 18 for SQL Server};"
    f"SERVER={SERVER};DATABASE=master;Trusted_Connection=yes;TrustServerCertificate=yes"
)
MAX_ROWS = 25

GO_RE = re.compile(r"^\s*GO\s*$", re.IGNORECASE | re.MULTILINE)
ERR_RE = re.compile(r"\[SQL Server\](.*?)(?: \(\d+\) \(SQL\w+\))?$", re.DOTALL)


def clean_message(text: str) -> str:
    m = ERR_RE.search(text)
    return (m.group(1) if m else text).strip()


def format_rows(cursor, rows):
    cols = [c[0] for c in cursor.description]
    data = [["NULL" if v is None else str(v) for v in r] for r in rows]
    widths = [max(len(c), *(len(r[i]) for r in data)) if data else len(c) for i, c in enumerate(cols)]
    widths = [min(w, 40) for w in widths]
    line = " | ".join(c.ljust(w)[:w] for c, w in zip(cols, widths))
    out = [line, "-+-".join("-" * w for w in widths)]
    for r in data:
        out.append(" | ".join(v.ljust(w)[:w] for v, w in zip(r, widths)))
    return out


def run_batch(cursor, batch, emit):
    try:
        cursor.execute(batch)
    except pyodbc.Error as e:
        emit(f"!! HATA: {clean_message(str(e.args[1] if len(e.args) > 1 else e))}")
        return False
    while True:
        for _, msg in cursor.messages:
            emit(clean_message(msg))
        if cursor.description:
            rows = cursor.fetchall()
            out = format_rows(cursor, rows[:MAX_ROWS])
            for l in out:
                emit("   " + l)
            more = f" (ilk {MAX_ROWS} gösterildi)" if len(rows) > MAX_ROWS else ""
            emit(f"   ({len(rows)} satır){more}")
            emit("")
        try:
            if not cursor.nextset():
                break
        except pyodbc.Error as e:
            for _, msg in cursor.messages:
                emit(clean_message(msg))
            emit(f"!! HATA: {clean_message(str(e.args[1] if len(e.args) > 1 else e))}")
            return False
    return True


def run_file(conn, path: Path, emit):
    text = path.read_text(encoding="utf-8-sig")
    batches = [b for b in GO_RE.split(text) if b.strip()]
    cursor = conn.cursor()
    errors = 0
    for b in batches:
        if not run_batch(cursor, b, emit):
            errors += 1
    return errors


def main():
    args = sys.argv[1:]
    out_file = None
    if "--out" in args:
        i = args.index("--out")
        out_file = Path(args[i + 1])
        del args[i:i + 2]
    lines = []

    def emit(s):
        print(s)
        lines.append(s)

    conn = pyodbc.connect(CONN_STR, autocommit=True)
    total = 0
    for f in args:
        emit(f"===== {f} =====")
        total += run_file(conn, Path(f), emit)
    if out_file:
        out_file.parent.mkdir(parents=True, exist_ok=True)
        out_file.write_text("\n".join(lines), encoding="utf-8")
    sys.exit(1 if total else 0)


if __name__ == "__main__":
    main()
