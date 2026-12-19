"""
Blood Bank Management System — Optional Local SQLite Preview
============================================================
NOTE: The primary implementation is MySQL 8.0 in the `sql/` folder:
  01_schema.sql -> 02_sample_data.sql -> 03_queries_verify.sql
  -> 04_stored_programs.sql -> 05_demo_tests.sql

This zero-dependency Python 3 script (standard library only) builds an
in-memory SQLite mirror of the 11-table schema, triggers, sample data,
Phase 3 verification queries, and Phase 4 stored-program equivalents
for anyone running locally without MySQL Server.
"""

from datetime import date, timedelta
import sqlite3

TODAY = date.today()


def rel_date(days: int) -> str:
    return (TODAY + timedelta(days=days)).isoformat()


def print_table(title: str, headers: list[str], rows: list[tuple]) -> None:
    print(f"\n=== {title} ===")
    if not rows:
        print("(no rows)")
        return
    str_rows = [[str(v) if v is not None else "NULL" for v in r] for r in rows]
    widths = [max(len(h), *(len(r[i]) for r in str_rows)) for i, h in enumerate(headers)]
    sep = "+-" + "-+-".join("-" * w for w in widths) + "-+"
    fmt = "| " + " | ".join(f"{{:<{w}}}" for w in widths) + " |"
    print(sep)
    print(fmt.format(*headers))
    print(sep)
    for r in str_rows:
        print(fmt.format(*r))
    print(sep)


SCHEMA_SQL = """
PRAGMA foreign_keys = ON;

CREATE TABLE Blood_Group (
    blood_group_id   INTEGER PRIMARY KEY AUTOINCREMENT,
    blood_group_name TEXT NOT NULL UNIQUE
        CHECK (blood_group_name IN ('A+','A-','B+','B-','AB+','AB-','O+','O-'))
);

CREATE TABLE Blood_Bank (
    bank_id    INTEGER PRIMARY KEY AUTOINCREMENT,
    bank_name  TEXT NOT NULL,
    location   TEXT NOT NULL,
    contact_no TEXT NOT NULL
);

CREATE TABLE Donor (
    donor_id       INTEGER PRIMARY KEY AUTOINCREMENT,
    name           TEXT NOT NULL,
    age            INTEGER NOT NULL CHECK (age BETWEEN 0 AND 120),
    gender         TEXT NOT NULL CHECK (gender IN ('Female','Male','Other','Prefer not to say')),
    phone          TEXT NOT NULL,
    address        TEXT NOT NULL,
    blood_group_id INTEGER NOT NULL,
    FOREIGN KEY (blood_group_id) REFERENCES Blood_Group(blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE Donation (
    donation_id   INTEGER PRIMARY KEY AUTOINCREMENT,
    donor_id      INTEGER NOT NULL,
    bank_id       INTEGER NOT NULL,
    donation_date TEXT NOT NULL,
    quantity_ml   REAL NOT NULL CHECK (quantity_ml > 0),
    FOREIGN KEY (donor_id) REFERENCES Donor(donor_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (bank_id) REFERENCES Blood_Bank(bank_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE Blood_Unit (
    unit_id         INTEGER PRIMARY KEY AUTOINCREMENT,
    donation_id     INTEGER NOT NULL,
    blood_group_id  INTEGER NOT NULL,
    collection_date TEXT NOT NULL,
    expiry_date     TEXT NOT NULL,
    status          TEXT NOT NULL
        CHECK (status IN ('available','reserved','issued','discarded','expired','quarantined')),
    CHECK (expiry_date > collection_date),
    FOREIGN KEY (donation_id) REFERENCES Donation(donation_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (blood_group_id) REFERENCES Blood_Group(blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE Patient (
    patient_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    name           TEXT NOT NULL,
    age            INTEGER NOT NULL CHECK (age BETWEEN 0 AND 120),
    gender         TEXT NOT NULL CHECK (gender IN ('Female','Male','Other','Prefer not to say')),
    blood_group_id INTEGER NOT NULL,
    FOREIGN KEY (blood_group_id) REFERENCES Blood_Group(blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE Hospital (
    hospital_id   INTEGER PRIMARY KEY AUTOINCREMENT,
    hospital_name TEXT NOT NULL,
    location      TEXT NOT NULL,
    contact_no    TEXT NOT NULL
);

CREATE TABLE Blood_Request (
    request_id     INTEGER PRIMARY KEY AUTOINCREMENT,
    patient_id     INTEGER NOT NULL,
    hospital_id    INTEGER NOT NULL,
    blood_group_id INTEGER NOT NULL,
    quantity       INTEGER NOT NULL CHECK (quantity > 0),
    request_date   TEXT NOT NULL,
    status         TEXT NOT NULL DEFAULT 'pending'
        CHECK (status IN ('pending','approved','partially_fulfilled','fulfilled','cancelled')),
    FOREIGN KEY (patient_id) REFERENCES Patient(patient_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (hospital_id) REFERENCES Hospital(hospital_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    FOREIGN KEY (blood_group_id) REFERENCES Blood_Group(blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE Staff (
    staff_id INTEGER PRIMARY KEY AUTOINCREMENT,
    name     TEXT NOT NULL,
    role     TEXT NOT NULL,
    phone    TEXT NOT NULL,
    bank_id  INTEGER NOT NULL,
    FOREIGN KEY (bank_id) REFERENCES Blood_Bank(bank_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE Test (
    test_id   INTEGER PRIMARY KEY AUTOINCREMENT,
    unit_id   INTEGER NOT NULL,
    test_date TEXT NOT NULL,
    result    TEXT NOT NULL CHECK (result IN ('pass','fail','pending','inconclusive')),
    FOREIGN KEY (unit_id) REFERENCES Blood_Unit(unit_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
);

CREATE TABLE Request_Unit (
    request_id        INTEGER NOT NULL,
    unit_id           INTEGER NOT NULL,
    allocation_status TEXT NOT NULL DEFAULT 'considered'
        CHECK (allocation_status IN ('considered','reserved','issued','released','rejected')),
    allocated_date    TEXT NOT NULL,
    issued_date       TEXT NULL,
    PRIMARY KEY (request_id, unit_id),
    CHECK (issued_date IS NULL OR issued_date >= allocated_date),
    FOREIGN KEY (request_id) REFERENCES Blood_Request(request_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    FOREIGN KEY (unit_id) REFERENCES Blood_Unit(unit_id)
        ON UPDATE CASCADE ON DELETE CASCADE
);

-- Trigger 1: Auto-update Blood_Unit status after inserting a Test result
CREATE TRIGGER trg_update_unit_after_test
AFTER INSERT ON Test
FOR EACH ROW
BEGIN
    SELECT CASE
        WHEN (SELECT status FROM Blood_Unit WHERE unit_id = NEW.unit_id) IN ('issued', 'discarded', 'expired')
        THEN RAISE(ABORT, 'Cannot record a test result for an issued, discarded, or expired blood unit.')
    END;

    UPDATE Blood_Unit
    SET status = CASE NEW.result
        WHEN 'pass' THEN 'available'
        WHEN 'fail' THEN 'discarded'
        ELSE 'quarantined'
    END
    WHERE unit_id = NEW.unit_id;
END;

-- Trigger 2: Validate Blood_Unit status transitions before update
CREATE TRIGGER trg_validate_unit_status_update
BEFORE UPDATE ON Blood_Unit
FOR EACH ROW
BEGIN
    SELECT CASE
        WHEN OLD.status IN ('issued', 'discarded') AND NEW.status <> OLD.status
        THEN RAISE(ABORT, 'Cannot change status of an already issued or discarded blood unit.')
        WHEN NEW.status IN ('available', 'reserved', 'issued')
             AND (SELECT COUNT(*) FROM Test WHERE unit_id = NEW.unit_id AND result = 'pass') = 0
        THEN RAISE(ABORT, 'Blood unit must have a passed lab test before becoming available, reserved, or issued.')
    END;
END;
"""


def seed_data(conn: sqlite3.Connection) -> None:
    cur = conn.cursor()
    cur.executemany(
        "INSERT INTO Blood_Group (blood_group_id, blood_group_name) VALUES (?, ?)",
        [(1,"A+"), (2,"A-"), (3,"B+"), (4,"B-"), (5,"AB+"), (6,"AB-"), (7,"O+"), (8,"O-")],
    )
    cur.executemany(
        "INSERT INTO Blood_Bank (bank_id, bank_name, location, contact_no) VALUES (?, ?, ?, ?)",
        [
            (1, "City Central Blood Bank", "Sector 17, Chandigarh", "0172-2700101"),
            (2, "Metro Life Blood Center", "Civil Lines, Ludhiana", "0161-2400202"),
        ],
    )
    # Donor 9 (B+) supplies B+ units so Donor 3 (Aman Gill, age 17) stays with NO donations.
    cur.executemany(
        "INSERT INTO Donor (donor_id, name, age, gender, phone, address, blood_group_id) VALUES (?, ?, ?, ?, ?, ?, ?)",
        [
            (1, "Rahul Sharma", 24, "Male",   "9876500001", "Sector 22, Chandigarh", 7),
            (2, "Neha Verma",   29, "Female", "9876500002", "Sector 15, Chandigarh", 1),
            (3, "Aman Gill",    17, "Male",   "9876500003", "Phase 7, Mohali",       3),
            (4, "Priya Nair",   31, "Female", "9876500004", "Sector 35, Chandigarh", 2),
            (5, "Vikram Rao",   27, "Male",   "9876500005", "Model Town, Ludhiana",  5),
            (6, "Ananya Sen",   26, "Female", "9876500006", "Sector 11, Panchkula",  8),
            (7, "Karan Mehta",  34, "Male",   "9876500007", "Sector 44, Chandigarh", 1),
            (8, "Sneha Iyer",   28, "Female", "9876500008", "Sarabha Nagar, Ludhiana", 7),
            (9, "Rohan Kapoor", 30, "Male",   "9876500009", "Sector 8, Chandigarh",  3),
        ],
    )
    # Each donation matches the blood group of its donor and resulting Blood_Unit(s).
    # Donor 1 latest = -30d, Donor 2 latest = -120d, Donor 3 = no donations.
    cur.executemany(
        "INSERT INTO Donation (donation_id, donor_id, bank_id, donation_date, quantity_ml) VALUES (?, ?, ?, ?, ?)",
        [
            (1,  7, 1, rel_date(-10),  450),  # A+ -> unit 1, 2, 3
            (2,  4, 1, rel_date(-10),  450),  # A- -> unit 4
            (3,  9, 1, rel_date(-10),  450),  # B+ -> unit 5, 6
            (4,  5, 2, rel_date(-10),  450),  # AB+ -> unit 7
            (5,  8, 1, rel_date(-10),  450),  # O+ -> unit 8, 9, 10, 11
            (6,  6, 2, rel_date(-10),  450),  # O- -> unit 12
            (7,  1, 1, rel_date(-30),  450),  # O+ (Rahul latest: 30d ago)
            (8,  2, 1, rel_date(-120), 450),  # A+ (Neha latest: 120d ago)
            (9,  8, 2, rel_date(-50),  450),  # O+ -> expired unit 13
            (10, 7, 2, rel_date(-50),  450),  # A+ -> expired unit 14
            (11, 9, 1, rel_date(-2),   450),  # B+ -> quarantined unit 15
            (12, 7, 1, rel_date(-2),   450),  # A+ -> quarantined unit 16
        ],
    )
    d10, d32, d50, d8, d2, d40 = (rel_date(x) for x in (-10, 32, -50, -8, -2, 40))
    units = [
        (1,  1, 1, d10, d32, "available"),   # A+
        (2,  1, 1, d10, d32, "available"),   # A+
        (3,  1, 1, d10, d32, "available"),   # A+
        (4,  2, 2, d10, d32, "available"),   # A-
        (5,  3, 3, d10, d32, "available"),   # B+
        (6,  3, 3, d10, d32, "available"),   # B+
        (7,  4, 5, d10, d32, "available"),   # AB+
        (8,  5, 7, d10, d32, "available"),   # O+
        (9,  5, 7, d10, d32, "available"),   # O+
        (10, 5, 7, d10, d32, "available"),   # O+
        (11, 5, 7, d10, d32, "available"),   # O+
        (12, 6, 8, d10, d32, "available"),   # O-
        (13, 9, 7, d50, d8,  "available"),   # O+ expired
        (14, 10, 1, d50, d8, "available"),   # A+ expired
        (15, 11, 3, d2, d40, "quarantined"), # B+ untested
        (16, 12, 1, d2, d40, "quarantined"), # A+ untested
    ]
    cur.executemany(
        "INSERT INTO Blood_Unit (unit_id, donation_id, blood_group_id, collection_date, expiry_date, status) VALUES (?, ?, ?, ?, ?, ?)",
        units,
    )
    # Test rows for units 1..12 only; units 15 & 16 remain untested.
    cur.executemany(
        "INSERT INTO Test (test_id, unit_id, test_date, result) VALUES (?, ?, ?, ?)",
        [(i, i, d10, "pass") for i in range(1, 13)],
    )
    cur.executemany(
        "INSERT INTO Patient (patient_id, name, age, gender, blood_group_id) VALUES (?, ?, ?, ?, ?)",
        [
            (1, "Riya Kapoor",    27, "Female", 1),  # A+
            (2, "Arjun Malhotra", 45, "Male",   3),  # B+
            (3, "Meera Joshi",    36, "Female", 7),  # O+
            (4, "Dev Patel",      52, "Male",   2),  # A-
        ],
    )
    cur.executemany(
        "INSERT INTO Hospital (hospital_id, hospital_name, location, contact_no) VALUES (?, ?, ?, ?)",
        [
            (1, "PGIMER Chandigarh",    "Sector 12, Chandigarh", "0172-2747585"),
            (2, "Fortis Hospital",      "Phase 8, Mohali",       "0172-4692222"),
            (3, "CMC Hospital Ludhiana","Brown Road, Ludhiana",  "0161-2115000"),
        ],
    )
    cur.executemany(
        "INSERT INTO Blood_Request (request_id, patient_id, hospital_id, blood_group_id, quantity, request_date, status) VALUES (?, ?, ?, ?, ?, ?, ?)",
        [
            (1, 1, 1, 1, 1, rel_date(-1), "pending"),
            (2, 2, 2, 3, 1, rel_date(-2), "pending"),
            (3, 3, 3, 7, 2, rel_date(-2), "approved"),
            (4, 4, 1, 2, 1, rel_date(-1), "pending"),
        ],
    )
    cur.executemany(
        "INSERT INTO Staff (staff_id, name, role, phone, bank_id) VALUES (?, ?, ?, ?, ?)",
        [
            (1, "Dr. Anil Kumar", "Medical Officer", "9814000001", 1),
            (2, "Pooja Sharma",   "Lab Technician",  "9814000002", 1),
            (3, "Rajesh Verma",   "Store Manager",   "9814000003", 2),
            (4, "Nisha Gupta",    "Lab Technician",  "9814000004", 2),
        ],
    )
    cur.executemany(
        "INSERT INTO Request_Unit (request_id, unit_id, allocation_status, allocated_date, issued_date) VALUES (?, ?, ?, ?, ?)",
        [
            (2, 5, "considered", rel_date(-1), None),
            (3, 8, "reserved",   rel_date(-1), None),
        ],
    )
    conn.commit()


# --- Phase 4 stored-program equivalents (Python wrappers over SQLite) ---

def mark_expired_blood_units(conn: sqlite3.Connection) -> str:
    cur = conn.execute(
        "UPDATE Blood_Unit SET status = 'expired' WHERE status = 'available' AND expiry_date < ?",
        (TODAY.isoformat(),),
    )
    conn.commit()
    return f"{cur.rowcount} expired blood unit(s) updated successfully."


def check_low_blood_stock(conn: sqlite3.Connection, min_limit: int) -> list[tuple]:
    if min_limit is None or min_limit < 0:
        raise ValueError("Minimum stock limit must be a non-negative integer.")
    rows = conn.execute(
        """
        SELECT bg.blood_group_name,
               COUNT(bu.unit_id) AS available_units
        FROM Blood_Group bg
        LEFT JOIN Blood_Unit bu
          ON bg.blood_group_id = bu.blood_group_id
         AND bu.status = 'available'
         AND bu.expiry_date >= ?
        GROUP BY bg.blood_group_id, bg.blood_group_name
        ORDER BY bg.blood_group_id
        """,
        (TODAY.isoformat(),),
    ).fetchall()
    return [(bg, cnt, "LOW STOCK" if cnt < min_limit else "SUFFICIENT") for bg, cnt in rows]


def get_available_stock(conn: sqlite3.Connection, blood_group: str) -> int:
    row = conn.execute(
        "SELECT blood_group_id FROM Blood_Group WHERE blood_group_name = ?", (blood_group,)
    ).fetchone()
    if not row:
        return -1
    (count,) = conn.execute(
        "SELECT COUNT(*) FROM Blood_Unit WHERE blood_group_id = ? AND status = 'available' AND expiry_date >= ?",
        (row[0], TODAY.isoformat()),
    ).fetchone()
    return count


def check_donor_eligibility(conn: sqlite3.Connection, donor_id: int) -> str:
    row = conn.execute("SELECT age FROM Donor WHERE donor_id = ?", (donor_id,)).fetchone()
    if not row:
        return "Donor Not Found"
    age = row[0]
    if age < 18 or age > 65:
        return "Not Eligible (Age Limit)"
    (last_date,) = conn.execute(
        "SELECT MAX(donation_date) FROM Donation WHERE donor_id = ?", (donor_id,)
    ).fetchone()
    if last_date and (TODAY - date.fromisoformat(last_date)).days < 90:
        return "Not Eligible (90-Day Wait)"
    return "Eligible"


def add_donation_and_unit(conn: sqlite3.Connection, donor_id: int, bank_id: int, quantity_ml: float) -> tuple[int, str]:
    if quantity_ml <= 0:
        raise ValueError("Donation quantity must be greater than 0 ml.")
    donor = conn.execute("SELECT age, blood_group_id FROM Donor WHERE donor_id = ?", (donor_id,)).fetchone()
    if not donor:
        raise ValueError(f"Donor ID {donor_id} does not exist.")
    donor_age, donor_bg = donor
    if donor_age < 18 or donor_age > 65:
        raise ValueError("Donor is not eligible due to age limit (18-65 required).")
    bank = conn.execute("SELECT 1 FROM Blood_Bank WHERE bank_id = ?", (bank_id,)).fetchone()
    if not bank:
        raise ValueError(f"Bank ID {bank_id} does not exist.")
    (last_date,) = conn.execute(
        "SELECT MAX(donation_date) FROM Donation WHERE donor_id = ?", (donor_id,)
    ).fetchone()
    if last_date and (TODAY - date.fromisoformat(last_date)).days < 90:
        raise ValueError("Donor must wait at least 90 days between donations.")
    cur = conn.cursor()
    cur.execute(
        "INSERT INTO Donation (donor_id, bank_id, donation_date, quantity_ml) VALUES (?, ?, ?, ?)",
        (donor_id, bank_id, TODAY.isoformat(), quantity_ml),
    )
    donation_id = cur.lastrowid
    cur.execute(
        "INSERT INTO Blood_Unit (donation_id, blood_group_id, collection_date, expiry_date, status) VALUES (?, ?, ?, ?, 'quarantined')",
        (donation_id, donor_bg, TODAY.isoformat(), rel_date(42)),
    )
    conn.commit()
    return cur.lastrowid, "Donation and quarantined blood unit recorded successfully."


def issue_blood_unit(conn: sqlite3.Connection, request_id: int, unit_id: int) -> str:
    req = conn.execute("SELECT blood_group_id, quantity, status FROM Blood_Request WHERE request_id = ?", (request_id,)).fetchone()
    if not req:
        raise ValueError(f"Request ID {request_id} not found.")
    req_bg, req_qty, req_status = req
    if req_status in ("fulfilled", "cancelled"):
        raise ValueError(f"Request ID {request_id} is already {req_status}.")
    unit = conn.execute("SELECT blood_group_id, status, expiry_date FROM Blood_Unit WHERE unit_id = ?", (unit_id,)).fetchone()
    if not unit:
        raise ValueError(f"Unit ID {unit_id} not found.")
    unit_bg, unit_status, expiry = unit
    if unit_status not in ("available", "reserved") or expiry < TODAY.isoformat():
        raise ValueError(f"Unit ID {unit_id} is not available for issue (status={unit_status}).")
    if req_bg != unit_bg:
        raise ValueError("Blood group mismatch between request and unit.")
    (passed,) = conn.execute("SELECT COUNT(*) FROM Test WHERE unit_id = ? AND result = 'pass'", (unit_id,)).fetchone()
    if passed == 0:
        raise ValueError(f"Unit ID {unit_id} has not passed lab testing.")
    (already_issued,) = conn.execute(
        "SELECT COUNT(*) FROM Request_Unit WHERE unit_id = ? AND allocation_status = 'issued'", (unit_id,)
    ).fetchone()
    if already_issued > 0:
        raise ValueError(f"Unit ID {unit_id} is already issued.")
    today_s = TODAY.isoformat()
    conn.execute(
        """
        INSERT INTO Request_Unit (request_id, unit_id, allocation_status, allocated_date, issued_date)
        VALUES (?, ?, 'issued', ?, ?)
        ON CONFLICT(request_id, unit_id) DO UPDATE SET allocation_status = 'issued', issued_date = excluded.issued_date
        """,
        (request_id, unit_id, today_s, today_s),
    )
    conn.execute("UPDATE Blood_Unit SET status = 'issued' WHERE unit_id = ?", (unit_id,))
    (issued_cnt,) = conn.execute(
        "SELECT COUNT(*) FROM Request_Unit WHERE request_id = ? AND allocation_status = 'issued'", (request_id,)
    ).fetchone()
    new_req_status = "fulfilled" if issued_cnt >= req_qty else "partially_fulfilled"
    conn.execute("UPDATE Blood_Request SET status = ? WHERE request_id = ?", (new_req_status, request_id))
    conn.commit()
    return "Blood unit issued and request status updated."


def expect_error(label: str, fn) -> None:
    try:
        fn()
    except Exception as exc:
        print(f"  [BLOCKED as expected] {label}: {exc}")
    else:
        raise AssertionError(f"Expected error for: {label}")


def main() -> None:
    print("=" * 72)
    print("BLOOD BANK MANAGEMENT SYSTEM — LOCAL SQLITE PREVIEW")
    print("Primary implementation: MySQL 8.0 in sql/ (this is a zero-dep preview)")
    print("=" * 72)

    conn = sqlite3.connect(":memory:")
    conn.executescript(SCHEMA_SQL)
    seed_data(conn)

    # 1. Phase 3 verification JOINs + FK rejection
    print_table(
        "Phase 3 JOIN 1: Donors & Blood Groups",
        ["donor_id", "name", "age", "blood_group"],
        conn.execute(
            "SELECT d.donor_id, d.name, d.age, bg.blood_group_name "
            "FROM Donor d JOIN Blood_Group bg ON d.blood_group_id = bg.blood_group_id ORDER BY d.donor_id"
        ).fetchall(),
    )
    print_table(
        "Phase 3 JOIN 2: Blood Requests, Patient & Hospital",
        ["request_id", "patient", "hospital", "blood_group", "qty", "status"],
        conn.execute(
            "SELECT br.request_id, p.name, h.hospital_name, bg.blood_group_name, br.quantity, br.status "
            "FROM Blood_Request br "
            "JOIN Patient p ON br.patient_id = p.patient_id "
            "JOIN Hospital h ON br.hospital_id = h.hospital_id "
            "JOIN Blood_Group bg ON br.blood_group_id = bg.blood_group_id ORDER BY br.request_id"
        ).fetchall(),
    )
    print_table(
        "Phase 3 JOIN 3: Request_Unit Allocations",
        ["request_id", "unit_id", "allocation_status", "unit_status"],
        conn.execute(
            "SELECT ru.request_id, ru.unit_id, ru.allocation_status, bu.status "
            "FROM Request_Unit ru JOIN Blood_Unit bu ON ru.unit_id = bu.unit_id ORDER BY ru.request_id, ru.unit_id"
        ).fetchall(),
    )
    print("\n--- Phase 3 FK Check ---")
    expect_error(
        "Donation with donor_id=9999",
        lambda: conn.execute(
            "INSERT INTO Donation (donor_id, bank_id, donation_date, quantity_ml) VALUES (9999, 1, ?, 450)",
            (TODAY.isoformat(),),
        ),
    )

    # 2. Phase 4 stored programs & trigger tests
    print("\n--- Cursor 1: mark_expired_blood_units() ---")
    print(" ", mark_expired_blood_units(conn))
    print_table(
        "Expired Blood Units",
        ["unit_id", "blood_group_id", "expiry_date", "status"],
        conn.execute("SELECT unit_id, blood_group_id, expiry_date, status FROM Blood_Unit WHERE status = 'expired'").fetchall(),
    )

    print_table(
        "Cursor 2: check_low_blood_stock(2)",
        ["blood_group", "available_units", "stock_status"],
        check_low_blood_stock(conn, 2),
    )
    expect_error("check_low_blood_stock(-1)", lambda: check_low_blood_stock(conn, -1))

    bg_names = [r[0] for r in conn.execute("SELECT blood_group_name FROM Blood_Group ORDER BY blood_group_id").fetchall()]
    print_table(
        "Function 1: get_available_stock()",
        ["blood_group", "available_stock"],
        [(bg, get_available_stock(conn, bg)) for bg in bg_names] + [("X+", get_available_stock(conn, "X+"))],
    )

    print_table(
        "Function 2: check_donor_eligibility()",
        ["donor_id", "eligibility"],
        [(did, check_donor_eligibility(conn, did)) for did in (1, 2, 3, 9999)],
    )

    print("\n--- Procedure 1: add_donation_and_unit() ---")
    new_uid, msg = add_donation_and_unit(conn, 2, 1, 450.00)
    print(f"  Created unit_id={new_uid} (Donor 2): {msg}")
    expect_error("add_donation_and_unit(1, 1, 450) [90-day wait]", lambda: add_donation_and_unit(conn, 1, 1, 450.00))
    expect_error("add_donation_and_unit(9999, 1, 450)", lambda: add_donation_and_unit(conn, 9999, 1, 450.00))

    print("\n--- Procedure 2: issue_blood_unit() ---")
    print(" ", issue_blood_unit(conn, 1, 2))
    print_table(
        "Request 1 & Unit 2 after issue",
        ["request_id", "request_status", "unit_id", "unit_status"],
        conn.execute(
            "SELECT br.request_id, br.status, bu.unit_id, bu.status "
            "FROM Blood_Request br JOIN Request_Unit ru ON br.request_id = ru.request_id "
            "JOIN Blood_Unit bu ON ru.unit_id = bu.unit_id WHERE br.request_id = 1"
        ).fetchall(),
    )
    expect_error("Re-issue (1, 2)", lambda: issue_blood_unit(conn, 1, 2))

    print("\n--- Trigger 1: trg_update_unit_after_test ---")
    conn.execute("INSERT INTO Test (unit_id, test_date, result) VALUES (15, ?, 'pass')", (TODAY.isoformat(),))
    (u15_status,) = conn.execute("SELECT status FROM Blood_Unit WHERE unit_id = 15").fetchone()
    print(f"  Inserted pass test for unit_id=15 -> status is now '{u15_status}'")
    expect_error(
        "Insert test on issued unit_id=2",
        lambda: conn.execute("INSERT INTO Test (unit_id, test_date, result) VALUES (2, ?, 'pass')", (TODAY.isoformat(),)),
    )

    print("\n--- Trigger 2: trg_validate_unit_status_update ---")
    expect_error(
        "Issue untested unit_id=16",
        lambda: conn.execute("UPDATE Blood_Unit SET status = 'issued' WHERE unit_id = 16"),
    )
    expect_error(
        "Revert issued unit_id=2 to available",
        lambda: conn.execute("UPDATE Blood_Unit SET status = 'available' WHERE unit_id = 2"),
    )

    print("\nALL SQLITE PREVIEW CHECKS PASSED.")


if __name__ == "__main__":
    main()
