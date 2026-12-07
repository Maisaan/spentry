// Append only; never edit or reorder. The phone's database already ran these exactly as written.
public let migrations: [String] = [
  #"""

  CREATE TABLE sms_messages (
    id INTEGER PRIMARY KEY,
    body TEXT NOT NULL UNIQUE,
    received_at TEXT NOT NULL
  );

  CREATE TABLE transactions (
    id INTEGER PRIMARY KEY,
    sms_id INTEGER NOT NULL UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
    bank TEXT NOT NULL,
    card_last4 TEXT NOT NULL,
    occurred_at TEXT NOT NULL,
    currency TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    merchant TEXT NOT NULL,
    merchant_country TEXT,
    reference_no TEXT,
    approval_code TEXT NOT NULL
  );

  CREATE INDEX transactions_occurred_at ON transactions (occurred_at DESC, id DESC);
  
"""#,
  #"""

  CREATE TABLE transactions_v2 (
    id INTEGER PRIMARY KEY,
    sms_id INTEGER NOT NULL UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('card', 'transfer')),
    bank TEXT NOT NULL,
    card_last4 TEXT,
    occurred_at TEXT NOT NULL,
    currency TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    merchant TEXT NOT NULL,
    merchant_country TEXT,
    reference_no TEXT,
    approval_code TEXT,
    CHECK (kind = 'transfer' OR (card_last4 IS NOT NULL AND approval_code IS NOT NULL))
  );

  INSERT INTO transactions_v2 (
    id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
    merchant_country, reference_no, approval_code
  )
  SELECT id, sms_id, 'card', bank, card_last4, occurred_at, currency, amount_minor, merchant,
         merchant_country, reference_no, approval_code
  FROM transactions;

  DROP TABLE transactions;
  ALTER TABLE transactions_v2 RENAME TO transactions;
  CREATE INDEX transactions_occurred_at ON transactions (occurred_at DESC, id DESC);
  
"""#,
  #"""

  CREATE TABLE merchant_names (
    merchant_in_sms TEXT PRIMARY KEY,
    display_name TEXT NOT NULL
  );
  
"""#,
  #"""

  CREATE TABLE transactions_v4 (
    id INTEGER PRIMARY KEY,
    sms_id INTEGER UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('card', 'transfer', 'cash')),
    bank TEXT,
    card_last4 TEXT,
    occurred_at TEXT NOT NULL,
    currency TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    merchant TEXT NOT NULL,
    merchant_country TEXT,
    reference_no TEXT,
    approval_code TEXT,
    category TEXT,
    CHECK (kind = 'cash' OR (sms_id IS NOT NULL AND bank IS NOT NULL)),
    CHECK (kind <> 'card' OR (card_last4 IS NOT NULL AND approval_code IS NOT NULL))
  );

  INSERT INTO transactions_v4 (
    id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
    merchant_country, reference_no, approval_code
  )
  SELECT id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
         merchant_country, reference_no, approval_code
  FROM transactions;

  DROP TABLE transactions;
  ALTER TABLE transactions_v4 RENAME TO transactions;
  CREATE INDEX transactions_occurred_at ON transactions (occurred_at DESC, id DESC);

  CREATE TABLE merchant_profiles (
    merchant_in_sms TEXT PRIMARY KEY,
    display_name TEXT,
    category TEXT
  );
  INSERT INTO merchant_profiles (merchant_in_sms, display_name) SELECT merchant_in_sms, display_name FROM merchant_names;
  DROP TABLE merchant_names;
  
"""#,
  #"""

  CREATE TABLE loans (
    transaction_id INTEGER PRIMARY KEY REFERENCES transactions (id) ON DELETE CASCADE
  );

  CREATE TABLE loan_returns (
    id INTEGER PRIMARY KEY,
    loan_id INTEGER NOT NULL REFERENCES loans (transaction_id) ON DELETE CASCADE,
    returned_at TEXT NOT NULL,
    amount_minor INTEGER NOT NULL CHECK (amount_minor > 0)
  );
  CREATE INDEX loan_returns_loan_id ON loan_returns (loan_id, returned_at);
  
"""#,
  #"""

  CREATE TEMP TABLE loans_backup AS SELECT * FROM loans;
  CREATE TEMP TABLE loan_returns_backup AS SELECT * FROM loan_returns;

  CREATE TABLE transactions_v6 (
    id INTEGER PRIMARY KEY,
    sms_id INTEGER UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('card', 'transfer', 'cash')),
    bank TEXT,
    card_last4 TEXT,
    occurred_at TEXT NOT NULL,
    currency TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    merchant TEXT NOT NULL,
    merchant_country TEXT,
    reference_no TEXT,
    approval_code TEXT,
    category TEXT,
    CHECK (kind = 'cash' OR (sms_id IS NOT NULL AND bank IS NOT NULL))
  );

  INSERT INTO transactions_v6 (
    id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
    merchant_country, reference_no, approval_code, category
  )
  SELECT id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
         merchant_country, reference_no, approval_code, category
  FROM transactions;

  DROP TABLE transactions;
  ALTER TABLE transactions_v6 RENAME TO transactions;
  CREATE INDEX transactions_occurred_at ON transactions (occurred_at DESC, id DESC);

  INSERT INTO loans SELECT * FROM loans_backup;
  INSERT INTO loan_returns SELECT * FROM loan_returns_backup;
  DROP TABLE loans_backup;
  DROP TABLE loan_returns_backup;
  
"""#,
  #"""

  ALTER TABLE sms_messages ADD COLUMN was_pasted INTEGER NOT NULL DEFAULT 0 CHECK (was_pasted IN (0, 1));
  
"""#,
  #"""

  CREATE TEMP TABLE loans_backup AS SELECT * FROM loans;
  CREATE TEMP TABLE loan_returns_backup AS SELECT * FROM loan_returns;

  CREATE TABLE transactions_v8 (
    id INTEGER PRIMARY KEY,
    sms_id INTEGER UNIQUE REFERENCES sms_messages (id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('card', 'transfer', 'cash')),
    bank TEXT,
    card_last4 TEXT,
    occurred_at TEXT NOT NULL,
    currency TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    merchant TEXT NOT NULL,
    merchant_country TEXT,
    reference_no TEXT,
    approval_code TEXT,
    category TEXT,
    slip_text TEXT,
    CHECK (kind = 'cash' OR bank IS NOT NULL),
    CHECK (kind = 'cash' OR sms_id IS NOT NULL OR (kind = 'transfer' AND slip_text IS NOT NULL))
  );

  INSERT INTO transactions_v8 (
    id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
    merchant_country, reference_no, approval_code, category
  )
  SELECT id, sms_id, kind, bank, card_last4, occurred_at, currency, amount_minor, merchant,
         merchant_country, reference_no, approval_code, category
  FROM transactions;

  DROP TABLE transactions;
  ALTER TABLE transactions_v8 RENAME TO transactions;
  CREATE INDEX transactions_occurred_at ON transactions (occurred_at DESC, id DESC);

  INSERT INTO loans SELECT * FROM loans_backup;
  INSERT INTO loan_returns SELECT * FROM loan_returns_backup;
  DROP TABLE loans_backup;
  DROP TABLE loan_returns_backup;
  
"""#,
  #"""

  ALTER TABLE transactions ADD COLUMN is_self_transfer INTEGER NOT NULL DEFAULT 0 CHECK (is_self_transfer IN (0, 1));
  
"""#,
  #"""

  ALTER TABLE loans RENAME TO lendings;
  ALTER TABLE loan_returns RENAME TO lending_repayments;
  ALTER TABLE lending_repayments RENAME COLUMN loan_id TO lending_id;
  ALTER TABLE lending_repayments RENAME COLUMN returned_at TO repaid_at;
  DROP INDEX loan_returns_loan_id;
  CREATE INDEX lending_repayments_lending_id ON lending_repayments (lending_id, repaid_at);
  
"""#,
  #"""

  ALTER TABLE transactions ADD COLUMN household_visibility TEXT CHECK (household_visibility IN ('visible', 'hidden'));
  ALTER TABLE transactions ADD COLUMN household_record_name TEXT;
  CREATE UNIQUE INDEX transactions_household_record_name ON transactions (household_record_name);

  CREATE TABLE household (
    id INTEGER PRIMARY KEY CHECK (id = 1),
    name TEXT NOT NULL,
    my_member_id TEXT NOT NULL,
    is_head INTEGER NOT NULL CHECK (is_head IN (0, 1)),
    activated_at TEXT,
    settings_revision INTEGER NOT NULL DEFAULT 0,
    settings_pushed_revision INTEGER NOT NULL DEFAULT 0
  );

  CREATE TABLE household_members (
    member_id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    is_head INTEGER NOT NULL DEFAULT 0 CHECK (is_head IN (0, 1)),
    is_active INTEGER NOT NULL DEFAULT 0 CHECK (is_active IN (0, 1)),
    local_revision INTEGER NOT NULL DEFAULT 0,
    pushed_revision INTEGER NOT NULL DEFAULT 0
  );

  CREATE TABLE household_ratios (
    member_id TEXT PRIMARY KEY,
    basis_points INTEGER NOT NULL CHECK (basis_points BETWEEN 0 AND 10000)
  );

  CREATE TABLE household_entries (
    record_name TEXT PRIMARY KEY,
    member_id TEXT NOT NULL,
    is_local INTEGER NOT NULL CHECK (is_local IN (0, 1)),
    occurred_at TEXT NOT NULL,
    kind TEXT NOT NULL,
    currency TEXT NOT NULL,
    amount_minor INTEGER NOT NULL,
    title TEXT NOT NULL,
    category TEXT NOT NULL,
    split_json TEXT,
    lent_repaid_minor INTEGER,
    is_deleted INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1)),
    local_revision INTEGER NOT NULL DEFAULT 0,
    pushed_revision INTEGER NOT NULL DEFAULT 0
  );
  CREATE INDEX household_entries_occurred_at ON household_entries (occurred_at DESC);
  
"""#,
]
