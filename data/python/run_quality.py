"""Run the ten Kestrel quality rules without a database.

Usage:
    python python/run_quality.py --feed dirty
    python python/run_quality.py --feed clean

Writes:
    quality/scorecard.csv
    quality/exceptions.csv
    quality/structural_rejects.csv
    quality/summary.json

This mirrors sql/04_quality.sql. The SQL version is the production control;
the Python version is the fast local check and the CI fallback.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "quality"
OUT.mkdir(exist_ok=True)

VALID_COUNTRIES = {
    "United Kingdom", "EIRE", "Ireland", "Spain", "Germany", "Finland",
    "France", "Netherlands", "Belgium", "Norway", "Sweden", "Denmark",
    "Italy", "Portugal", "Austria", "Switzerland", "Channel Islands",
    "United States", "Canada", "Australia", "Japan",
}

RULES = [
    ("DQ-001", "Invoice number present", "Completeness", 100.0),
    ("DQ-002", "Stock code present", "Completeness", 100.0),
    ("DQ-003", "Description present", "Completeness", 99.5),
    ("DQ-004", "No duplicate invoice line", "Uniqueness", 100.0),
    ("DQ-005", "Quantity valid", "Validity", 100.0),
    ("DQ-006", "Unit price non-negative", "Validity", 100.0),
    ("DQ-007", "Invoice date in range", "Timeliness", 100.0),
    ("DQ-008", "Country in reference list", "Validity", 99.5),
    ("DQ-009", "Customer exists or is guest", "Referential", 100.0),
    ("DQ-010", "Product exists", "Referential", 100.0),
]


def read_csv(name: str) -> pd.DataFrame:
    return pd.read_csv(ROOT / name, dtype=str, keep_default_na=False, encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--feed", choices=["dirty", "clean"], default="dirty")
    args = parser.parse_args()

    filename = "invoices_dirty.csv" if args.feed == "dirty" else "invoices.csv"
    frame = read_csv(filename)
    for optional in ("test_note", "record_origin"):
        if optional not in frame.columns:
            frame[optional] = ""
    frame["quantity"] = pd.to_numeric(frame.get("quantity"), errors="coerce")
    frame["unit_price"] = pd.to_numeric(frame.get("unit_price"), errors="coerce")
    frame["invoice_date"] = pd.to_datetime(frame.get("invoice_date"), errors="coerce")

    customers = read_csv("customers.csv")
    products = read_csv("products.csv")
    valid_customers = set(customers["customer_id"].str.strip())
    valid_products = set(products["stock_code"].str.strip())

    structural_mask = (
        (frame["invoice_no"].str.strip() == "")
        | (frame["stock_code"].str.strip() == "")
        | frame["invoice_date"].isna()
    )
    structural = frame.loc[structural_mask].copy()
    if len(structural):
        structural["reason"] = structural.apply(
            lambda r: "; ".join(
                reason for reason, bad in [
                    ("invoice_no missing", str(r["invoice_no"]).strip() == ""),
                    ("stock_code missing", str(r["stock_code"]).strip() == ""),
                    ("invoice_date not ISO", pd.isna(r["invoice_date"])),
                ] if bad
            ),
            axis=1,
        )
    else:
        structural["reason"] = ""
    structural[
        ["source_row_id", "invoice_no", "stock_code", "invoice_date", "test_note", "reason"]
    ].to_csv(OUT / "structural_rejects.csv", index=False, encoding="utf-8")

    work = frame.loc[~structural_mask].copy()
    work["line_copies"] = work.groupby(["invoice_no", "stock_code"])["stock_code"].transform("size")

    checks = {
        "DQ-001": work["invoice_no"].str.strip() == "",
        "DQ-002": work["stock_code"].str.strip() == "",
        "DQ-003": work["description"].str.strip() == "",
        "DQ-004": work["line_copies"] > 1,
        "DQ-005": (work["quantity"] == 0) | (work["quantity"].abs() > 100_000),
        "DQ-006": work["unit_price"] < 0,
        "DQ-007": (work["invoice_date"] < "2009-12-01") | (work["invoice_date"] > pd.Timestamp.now()),
        "DQ-008": ~work["country"].isin(VALID_COUNTRIES),
        "DQ-009": (work["customer_id"].str.strip() == "-1")
        | (
            (work["customer_id"].str.strip() != "")
            & (~work["customer_id"].str.strip().isin(valid_customers))
        ),
        "DQ-010": ~work["stock_code"].str.strip().isin(valid_products),
    }

    score_rows = []
    for rule_id, rule_name, dimension, threshold in RULES:
        failed = checks[rule_id].fillna(False)
        checked = len(work)
        failed_count = int(failed.sum())
        pass_rate = round(100 * (1 - failed_count / checked), 2) if checked else 0.0
        score_rows.append(
            {
                "rule_id": rule_id,
                "rule_name": rule_name,
                "dimension": dimension,
                "records_checked": checked,
                "records_failed": failed_count,
                "pass_rate": pass_rate,
                "threshold_pct": threshold,
                "status": "pass" if pass_rate >= threshold else "fail",
            }
        )

    scorecard = pd.DataFrame(score_rows)
    scorecard.to_csv(OUT / "scorecard.csv", index=False, encoding="utf-8")

    failed_matrix = pd.DataFrame(checks, index=work.index).fillna(False)
    work["failure_count"] = failed_matrix.sum(axis=1)
    work["failed_rules"] = failed_matrix.apply(
        lambda row: ", ".join(rule for rule in checks if bool(row[rule])), axis=1
    )
    exceptions = work.loc[work["failure_count"] > 0].copy()
    exceptions[
        ["source_row_id", "invoice_no", "stock_code", "test_note", "failure_count", "failed_rules"]
    ].to_csv(OUT / "exceptions.csv", index=False, encoding="utf-8")

    row_pass_rate = round(100 * (1 - len(exceptions) / len(work)), 2) if len(work) else 0.0
    summary = {
        "feed": args.feed,
        "source_file": filename,
        "rows_in": int(len(frame)),
        "structural_rejects": int(len(structural)),
        "rows_checked": int(len(work)),
        "rows_failed": int(len(exceptions)),
        "row_pass_rate": row_pass_rate,
        "rules_failed": int((scorecard["status"] == "fail").sum()),
        "average_rule_pass_rate": round(float(scorecard["pass_rate"].mean()), 2),
        "rules": score_rows,
    }
    (OUT / "summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")

    print(f"feed                 {args.feed} ({filename})")
    print(f"rows in              {len(frame)}")
    print(f"structural rejects   {len(structural)}")
    print(f"rows checked         {len(work)}")
    print(f"rows failed          {len(exceptions)}")
    print(f"row pass rate        {row_pass_rate:.2f}%")
    print(f"rules failed         {int((scorecard['status'] == 'fail').sum())} of {len(scorecard)}")
    print()
    print(scorecard.to_string(index=False))
    print()
    print(f"written              {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
