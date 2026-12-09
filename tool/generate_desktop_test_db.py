"""Generate a small SAM desktop-compatible sam.db test file.

The DDL below mirrors the core tables in the desktop repository
sam-management-system v0.15.0 (src/main/db.js). It exists so the Android
bidirectional sam.db compatibility can be tested without any real user data.
Usage: python tool/generate_desktop_test_db.py [output-path]
"""
import sqlite3
import sys
from pathlib import Path

DDL = [
    "CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)",
    """CREATE TABLE IF NOT EXISTS warehouses (
      id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
      kind TEXT NOT NULL CHECK (kind IN ('main','sub')), location TEXT,
      is_active INTEGER NOT NULL DEFAULT 1, note TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')))""",
    """CREATE TABLE IF NOT EXISTS items (
      id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL UNIQUE, name TEXT NOT NULL,
      base_unit TEXT NOT NULL DEFAULT 'حبة', category TEXT,
      pieces_per_carton INTEGER NOT NULL DEFAULT 0, pieces_per_bag INTEGER NOT NULL DEFAULT 0,
      unit_label TEXT, unit_pieces INTEGER NOT NULL DEFAULT 0, image TEXT,
      min_good_alert INTEGER NOT NULL DEFAULT 0, max_defect_alert INTEGER NOT NULL DEFAULT 0,
      is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime')))""",
    """CREATE TABLE IF NOT EXISTS parties (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT,
      type TEXT NOT NULL DEFAULT 'customer' CHECK (type IN ('customer','supplier','both')),
      notes TEXT, is_active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime')))""",
    """CREATE TABLE IF NOT EXISTS stock_moves (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
      warehouse_id INTEGER NOT NULL REFERENCES warehouses(id) ON DELETE CASCADE,
      bucket TEXT NOT NULL CHECK (bucket IN ('good','defect')), piece_delta INTEGER NOT NULL,
      carton_qty INTEGER NOT NULL DEFAULT 0, bag_qty INTEGER NOT NULL DEFAULT 0,
      doc_type TEXT NOT NULL DEFAULT 'opening', doc_id INTEGER, doc_no TEXT,
      party_id INTEGER REFERENCES parties(id) ON DELETE RESTRICT,
      is_customer INTEGER NOT NULL DEFAULT 0, note TEXT,
      move_date TEXT NOT NULL DEFAULT (date('now','localtime')),
      created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')))""",
    """CREATE TABLE IF NOT EXISTS documents (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL CHECK (kind IN ('purchase','sale','sale_return','purchase_return','transfer','prod_receipt','prod_issue','gate_in','gate_out','adjustment')),
      doc_no TEXT NOT NULL, external_no TEXT,
      doc_date TEXT NOT NULL DEFAULT (date('now','localtime')),
      party_id INTEGER REFERENCES parties(id) ON DELETE RESTRICT,
      warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE RESTRICT,
      dest_warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE RESTRICT,
      invoice_value TEXT, blowing_fee TEXT,
      batch_id INTEGER REFERENCES tolling_orders(id) ON DELETE SET NULL, notes TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')))""",
    """CREATE TABLE IF NOT EXISTS doc_lines (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      document_id INTEGER NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
      item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
      warehouse_id INTEGER REFERENCES warehouses(id),
      dest_warehouse_id INTEGER REFERENCES warehouses(id),
      bucket TEXT NOT NULL DEFAULT 'good' CHECK (bucket IN ('good','defect')),
      pieces INTEGER NOT NULL DEFAULT 0, cartons INTEGER NOT NULL DEFAULT 0,
      bags INTEGER NOT NULL DEFAULT 0, cartons_part INTEGER NOT NULL DEFAULT 0,
      bags_part INTEGER NOT NULL DEFAULT 0, unit_count INTEGER NOT NULL DEFAULT 0,
      unit_part INTEGER NOT NULL DEFAULT 0, note TEXT)""",
    """CREATE TABLE IF NOT EXISTS users (
      id INTEGER PRIMARY KEY AUTOINCREMENT, username TEXT NOT NULL UNIQUE, full_name TEXT,
      salt TEXT NOT NULL, password_hash TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('admin','user')),
      is_active INTEGER NOT NULL DEFAULT 1, screens TEXT, perms TEXT,
      created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')), last_login TEXT)""",
    "CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)",
    """CREATE TABLE IF NOT EXISTS fiscal_years (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE,
      start_date TEXT NOT NULL, end_date TEXT NOT NULL,
      is_active INTEGER NOT NULL DEFAULT 0 CHECK (is_active IN (0,1)),
      created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
      updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
      CHECK (start_date <= end_date))""",
]


def main() -> None:
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("testdata/sam_test.db")
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        out.unlink()
    con = sqlite3.connect(out)
    try:
        cur = con.cursor()
        for stmt in DDL:
            cur.execute(stmt)
        cur.execute(
            "INSERT INTO warehouses(code,name,kind,location,note) VALUES(?,?,?,?,?)",
            ("MAIN", "المخزن الرئيسي", "main", "", "قاعدة تجريبية"),
        )
        warehouse_id = cur.lastrowid
        cur.execute(
            """INSERT INTO items(code,name,base_unit,category,pieces_per_carton)
               VALUES(?,?,?,?,?)""",
            ("ITM-001", "سكر 1 كجم", "كيس", "تجريبي", 10),
        )
        item_id = cur.lastrowid
        cur.execute(
            """INSERT INTO stock_moves(item_id,warehouse_id,bucket,piece_delta,
               carton_qty,doc_type,note,move_date) VALUES(?,?,?,?,?,?,?,?)""",
            (item_id, warehouse_id, "good", 50, 5, "opening",
             "رصيد افتتاحي تجريبي", "2026-01-01"),
        )
        cur.execute(
            "INSERT INTO meta(key,value) VALUES(?,?)",
            ("generated_by", "tool/generate_desktop_test_db.py (test data only)"),
        )
        con.commit()
        print(f"created {out} warehouses=1 items=1 stock_moves=1")
    finally:
        con.close()


if __name__ == "__main__":
    main()
