/// مخطط قاعدة بيانات SAM v0.15.0 كما هو في تطبيق الكمبيوتر
/// (src/main/db.js) مع أعمدة الترقيات اللاحقة (sign / updated_at / breaks).
///
/// التطبيق يستخدم نفس ملف sam.db ونفس أسماء الجداول والأعمدة، لذلك:
/// - نسخة sam.db من الكمبيوتر تُفتح مباشرة على أندرويد.
/// - نسخة sam.db من أندرويد تُفتح مباشرة على الكمبيوتر.
library;

const List<String> samSchema = [
  '''
CREATE TABLE IF NOT EXISTS meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS print_templates (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  title TEXT NOT NULL,
  subtitle TEXT NOT NULL DEFAULT '',
  columns_json TEXT NOT NULL,
  row_count INTEGER NOT NULL DEFAULT 8,
  landscape INTEGER NOT NULL DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS fiscal_years (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL UNIQUE,
  start_date TEXT NOT NULL,
  end_date TEXT NOT NULL,
  is_active INTEGER NOT NULL DEFAULT 0 CHECK (is_active IN (0,1)),
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  CHECK (start_date <= end_date)
)''',
  '''
CREATE TABLE IF NOT EXISTS fiscal_rollovers (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  year_id INTEGER NOT NULL UNIQUE,
  source_year_id INTEGER,
  year_name TEXT NOT NULL,
  start_date TEXT NOT NULL,
  item_count INTEGER NOT NULL DEFAULT 0,
  party_count INTEGER NOT NULL DEFAULT 0,
  total_pieces REAL NOT NULL DEFAULT 0,
  opening_json TEXT NOT NULL DEFAULT '[]',
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS warehouses (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('main','sub')),
  location TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  code TEXT NOT NULL UNIQUE,
  name TEXT NOT NULL,
  base_unit TEXT NOT NULL DEFAULT 'حبة',
  category TEXT,
  pieces_per_carton INTEGER NOT NULL DEFAULT 0,
  pieces_per_bag INTEGER NOT NULL DEFAULT 0,
  unit_label TEXT,
  unit_pieces INTEGER NOT NULL DEFAULT 0,
  image TEXT,
  min_good_alert INTEGER NOT NULL DEFAULT 0,
  max_defect_alert INTEGER NOT NULL DEFAULT 0,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS parties (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  phone TEXT,
  type TEXT NOT NULL DEFAULT 'customer' CHECK (type IN ('customer','supplier','both')),
  notes TEXT,
  is_active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS stock_moves (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  warehouse_id INTEGER NOT NULL REFERENCES warehouses(id) ON DELETE CASCADE,
  bucket TEXT NOT NULL CHECK (bucket IN ('good','defect')),
  piece_delta INTEGER NOT NULL,
  carton_qty INTEGER NOT NULL DEFAULT 0,
  bag_qty INTEGER NOT NULL DEFAULT 0,
  doc_type TEXT NOT NULL DEFAULT 'opening',
  doc_id INTEGER,
  doc_no TEXT,
  party_id INTEGER REFERENCES parties(id) ON DELETE RESTRICT,
  is_customer INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  move_date TEXT NOT NULL DEFAULT (date('now','localtime')),
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS documents (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL CHECK (kind IN ('purchase','sale','sale_return','purchase_return','transfer','prod_receipt','prod_issue','gate_in','gate_out','adjustment','tolling_in')),
  doc_no TEXT NOT NULL,
  external_no TEXT,
  doc_date TEXT NOT NULL DEFAULT (date('now','localtime')),
  party_id INTEGER REFERENCES parties(id) ON DELETE RESTRICT,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE RESTRICT,
  dest_warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE RESTRICT,
  invoice_value TEXT,
  blowing_fee TEXT,
  batch_id INTEGER REFERENCES tolling_orders(id) ON DELETE SET NULL,
  notes TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS doc_lines (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  document_id INTEGER NOT NULL REFERENCES documents(id) ON DELETE CASCADE,
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  warehouse_id INTEGER REFERENCES warehouses(id),
  dest_warehouse_id INTEGER REFERENCES warehouses(id),
  bucket TEXT NOT NULL DEFAULT 'good' CHECK (bucket IN ('good','defect')),
  pieces INTEGER NOT NULL DEFAULT 0,
  cartons INTEGER NOT NULL DEFAULT 0,
  bags INTEGER NOT NULL DEFAULT 0,
  cartons_part INTEGER NOT NULL DEFAULT 0,
  bags_part INTEGER NOT NULL DEFAULT 0,
  unit_count INTEGER NOT NULL DEFAULT 0,
  unit_part INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  sign INTEGER NOT NULL DEFAULT 1
)''',
  '''
CREATE TABLE IF NOT EXISTS users (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  username TEXT NOT NULL UNIQUE,
  full_name TEXT,
  salt TEXT NOT NULL,
  password_hash TEXT NOT NULL,
  role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('admin','user')),
  is_active INTEGER NOT NULL DEFAULT 1,
  screens TEXT,
  perms TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  last_login TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
  '''
CREATE TABLE IF NOT EXISTS prod_issues (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  doc_no TEXT NOT NULL UNIQUE,
  doc_date TEXT NOT NULL DEFAULT (date('now','localtime')),
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  warehouse_id INTEGER NOT NULL REFERENCES warehouses(id) ON DELETE CASCADE,
  cartons INTEGER NOT NULL DEFAULT 0,
  pieces INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS prod_receipts (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  doc_no TEXT NOT NULL UNIQUE,
  doc_date TEXT NOT NULL DEFAULT (date('now','localtime')),
  issue_id INTEGER REFERENCES prod_issues(id) ON DELETE SET NULL,
  raw_item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  carton_no TEXT,
  carton_pieces INTEGER NOT NULL DEFAULT 0,
  bags_used INTEGER NOT NULL DEFAULT 0,
  produced_total INTEGER NOT NULL DEFAULT 0,
  shortage INTEGER NOT NULL DEFAULT 0,
  surplus INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS prod_receipt_lines (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  receipt_id INTEGER NOT NULL REFERENCES prod_receipts(id) ON DELETE CASCADE,
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  good INTEGER NOT NULL DEFAULT 0,
  defect_cans INTEGER NOT NULL DEFAULT 0,
  defect_ampoules INTEGER NOT NULL DEFAULT 0,
  bags_used INTEGER NOT NULL DEFAULT 0,
  breaks INTEGER NOT NULL DEFAULT 0,
  note TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS prod_archive (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  doc_no TEXT NOT NULL UNIQUE,
  doc_date TEXT NOT NULL DEFAULT (date('now','localtime')),
  shift TEXT,
  machine TEXT,
  raw_item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
  product_item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
  cartons INTEGER NOT NULL DEFAULT 0,
  bags INTEGER NOT NULL DEFAULT 0,
  good INTEGER NOT NULL DEFAULT 0,
  defect INTEGER NOT NULL DEFAULT 0,
  pieces INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS tolling_orders (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  doc_no TEXT NOT NULL UNIQUE,
  doc_date TEXT NOT NULL DEFAULT (date('now','localtime')),
  party_id INTEGER NOT NULL REFERENCES parties(id) ON DELETE RESTRICT,
  raw_item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE SET NULL,
  pieces_in INTEGER NOT NULL DEFAULT 0,
  bags_in INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS tolling_lines (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  order_id INTEGER NOT NULL REFERENCES tolling_orders(id) ON DELETE CASCADE,
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
  good INTEGER NOT NULL DEFAULT 0,
  defect INTEGER NOT NULL DEFAULT 0,
  bags INTEGER NOT NULL DEFAULT 0,
  note TEXT
)''',
  '''
CREATE TABLE IF NOT EXISTS scrap_movements (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source TEXT NOT NULL DEFAULT 'tolling' CHECK (source IN ('tolling','production','internal')),
  is_customer INTEGER NOT NULL DEFAULT 0,
  party_id INTEGER REFERENCES parties(id) ON DELETE SET NULL,
  item_id INTEGER REFERENCES items(id) ON DELETE SET NULL,
  warehouse_id INTEGER REFERENCES warehouses(id) ON DELETE SET NULL,
  pieces INTEGER NOT NULL DEFAULT 0,
  bucket TEXT NOT NULL DEFAULT 'defect' CHECK (bucket IN ('good','defect')),
  doc_type TEXT,
  doc_id INTEGER,
  doc_no TEXT,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS smart_profiles (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  name TEXT NOT NULL,
  size_label TEXT,
  tolerance INTEGER NOT NULL DEFAULT 0,
  active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS smart_profile_items (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  profile_id INTEGER NOT NULL REFERENCES smart_profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('raw_new','raw_reworked','raw_return','good','defect_pre','defect_post','ready_made','excluded')),
  item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE RESTRICT,
  source_kind TEXT NOT NULL,
  active INTEGER NOT NULL DEFAULT 1,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  UNIQUE(profile_id, role, item_id, source_kind)
)''',
  '''
CREATE TABLE IF NOT EXISTS smart_prices (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  profile_id INTEGER NOT NULL REFERENCES smart_profiles(id) ON DELETE CASCADE,
  role TEXT NOT NULL CHECK (role IN ('raw_new_cost','raw_reworked_cost','good_sale_price','ready_cost','ready_sale_price')),
  amount REAL NOT NULL CHECK (amount >= 0),
  valid_from TEXT NOT NULL,
  valid_to TEXT,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  '''
CREATE TABLE IF NOT EXISTS smart_periods (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  profile_id INTEGER NOT NULL REFERENCES smart_profiles(id) ON DELETE CASCADE,
  date_from TEXT NOT NULL,
  date_to TEXT NOT NULL,
  is_closed INTEGER NOT NULL DEFAULT 0,
  mapping_json TEXT,
  allocation_json TEXT,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  UNIQUE(profile_id, date_from, date_to)
)''',
  '''
CREATE TABLE IF NOT EXISTS smart_targets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  profile_id INTEGER NOT NULL REFERENCES smart_profiles(id) ON DELETE CASCADE,
  item_id INTEGER REFERENCES items(id) ON DELETE RESTRICT,
  condition TEXT NOT NULL CHECK (condition IN ('new','reworked')),
  defect_rate REAL NOT NULL CHECK (defect_rate >= 0 AND defect_rate <= 1),
  valid_from TEXT NOT NULL,
  valid_to TEXT,
  note TEXT,
  created_at TEXT NOT NULL DEFAULT (datetime('now','localtime')),
  updated_at TEXT NOT NULL DEFAULT (datetime('now','localtime'))
)''',
  'CREATE INDEX IF NOT EXISTS idx_moves_item ON stock_moves(item_id, warehouse_id, bucket)',
  'CREATE INDEX IF NOT EXISTS idx_moves_doc ON stock_moves(doc_type, doc_id)',
  'CREATE INDEX IF NOT EXISTS idx_moves_created ON stock_moves(created_at DESC)',
  'CREATE INDEX IF NOT EXISTS idx_moves_date ON stock_moves(move_date)',
  'CREATE INDEX IF NOT EXISTS idx_parties_name ON parties(name)',
  'CREATE INDEX IF NOT EXISTS idx_scrap_party ON scrap_movements(party_id, is_customer)',
  'CREATE INDEX IF NOT EXISTS idx_scrap_doc ON scrap_movements(doc_type, doc_id)',
  'CREATE UNIQUE INDEX IF NOT EXISTS idx_fiscal_year_active ON fiscal_years(is_active) WHERE is_active=1',
];
