"""Load the Kestrel & Co. CSVs into SQL Server staging tables.

Usage:
    $env:KESTREL_SQL = "mssql+pyodbc://localhost/KestrelGovernance?driver=ODBC+Driver+18+for+SQL+Server&trusted_connection=yes&TrustServerCertificate=yes"
    python python/load_kestrel.py

The loader is deliberately dumb: every column is text in staging. Typed
landing, rejection and quality rules are SQL, so the logic is reviewable and
can run in a scheduled job without Python.
"""

from __future__ import annotations

import os
import sys
from pathlib import Path

import pandas as pd
from sqlalchemy import create_engine, text
from sqlalchemy.engine import Engine

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_CONNECTION = (
    "mssql+pyodbc://localhost/KestrelGovernance"
    "?driver=ODBC+Driver+18+for+SQL+Server"
    "&trusted_connection=yes&TrustServerCertificate=yes"
)

FILES = {
    "invoices_raw": "invoices_dirty.csv",  # switch to invoices.csv for the clean run
    "customers_raw": "customers.csv",
    "products_raw": "products.csv",
    "suppliers_raw": "suppliers.csv",
    "payments_raw": "payments.csv",
    "shipments_raw": "shipments.csv",
    "reviews_raw": "reviews.csv",
}

# Columns that exist in one feed but not another. Adding them here keeps the
# staging schema stable when readers switch between the clean and dirty files.
OPTIONAL_COLUMNS = {
    "test_note": "",
    "record_origin": "real",
}


def get_engine() -> Engine:
    connection = os.environ.get("KESTREL_SQL", DEFAULT_CONNECTION)
    return create_engine(connection, fast_executemany=True)


def main() -> int:
    engine = get_engine()
    with engine.begin() as conn:
        conn.execute(text("SELECT 1"))

    for table, filename in FILES.items():
        path = ROOT / filename
        if not path.exists():
            print(f"skip {filename}: not found")
            continue
        frame = pd.read_csv(path, dtype=str, keep_default_na=False, encoding="utf-8")
        for column, default in OPTIONAL_COLUMNS.items():
            if column not in frame.columns:
                frame[column] = default
        frame["load_batch_id"] = pd.Timestamp.utcnow().strftime("LOAD-%Y%m%d-%H%M%S")
        frame.to_sql(
            table,
            schema="stg",
            con=engine,
            if_exists="replace",
            index=False,
            chunksize=1000,
        )
        print(f"{filename:28s} -> stg.{table:16s} {len(frame):>6,} rows")

    print("\nStaging load complete. Next: sql/02_typed_landing.sql")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:  # noqa: BLE001 - show a useful setup error
        print(f"Load failed: {exc}", file=sys.stderr)
        print(
            "Check the KESTREL_SQL connection string, that SQL Server is running, "
            "and that the ODBC Driver 18 is installed.",
            file=sys.stderr,
        )
        raise SystemExit(1)
