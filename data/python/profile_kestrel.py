"""Profile the Kestrel & Co. data pack before governing it.

Usage:
    python python/profile_kestrel.py

Writes:
    profile/profile.md      human-readable baseline
    profile/profile.json    machine-readable baseline

The point is not to produce a beautiful report. It is to establish the
"before" numbers that every later claim is measured against.
"""

from __future__ import annotations

import json
import re
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "profile"
OUT.mkdir(exist_ok=True)

TABLES = [
    "invoices.csv",
    "customers.csv",
    "products.csv",
    "suppliers.csv",
    "payments.csv",
    "shipments.csv",
    "reviews.csv",
    "invoices_dirty.csv",
]

EMAIL = re.compile(r"[\w.+-]+@[\w-]+\.[\w.]+")
PHONE = re.compile(r"\+?\d[\d\s()\-]{7,}\d")
POSTCODE = re.compile(r"\b[A-Z]{1,2}\d[A-Z\d]?\s*\d[A-Z]{2}\b", re.IGNORECASE)

VALID_COUNTRIES = {
    "United Kingdom", "EIRE", "Ireland", "Spain", "Germany", "Finland",
    "France", "Netherlands", "Belgium", "Norway", "Sweden", "Denmark",
    "Italy", "Portugal", "Austria", "Switzerland", "Channel Islands",
    "United States", "Canada", "Australia", "Japan",
}


def read(name: str) -> pd.DataFrame:
    return pd.read_csv(ROOT / name, dtype=str, keep_default_na=False, encoding="utf-8")


def table_profile(name: str, frame: pd.DataFrame) -> dict:
    missing = {col: int((frame[col].str.strip() == "").sum()) for col in frame.columns}
    return {
        "table": name,
        "rows": int(len(frame)),
        "columns": int(frame.shape[1]),
        "duplicate_rows": int(frame.duplicated().sum()),
        "missing_cells": int(sum(missing.values())),
        "missing_by_column": {k: v for k, v in missing.items() if v},
    }


def main() -> int:
    profiles = []
    frames = {}
    for name in TABLES:
        frame = read(name)
        frames[name] = frame
        profiles.append(table_profile(name, frame))

    inv = frames["invoices.csv"].copy()
    inv["quantity"] = pd.to_numeric(inv["quantity"], errors="coerce")
    inv["unit_price"] = pd.to_numeric(inv["unit_price"], errors="coerce")
    inv["invoice_date"] = pd.to_datetime(inv["invoice_date"], errors="coerce")
    inv["line_total"] = inv["quantity"] * inv["unit_price"]
    inv["is_cancellation"] = inv["invoice_no"].str.startswith("C")
    inv["is_return"] = (inv["quantity"] < 0) & (~inv["is_cancellation"])

    gross = float(inv.loc[inv["line_total"] > 0, "line_total"].sum())
    cancellations = float(inv.loc[inv["is_cancellation"], "line_total"].sum())
    returns = float(inv.loc[inv["is_return"], "line_total"].sum())
    net = float(inv["line_total"].sum())

    customer_values = inv.loc[inv["customer_id"].str.strip() != "", "customer_id"].str.strip()
    invoice_customers = set(customer_values)
    crm_customers = set(frames["customers.csv"]["customer_id"].str.strip())
    orphan_customer_lines = int(
        inv.loc[
            (inv["customer_id"].str.strip() != "")
            & (~inv["customer_id"].str.strip().isin(crm_customers))
        ].shape[0]
    )

    product_codes = set(frames["products.csv"]["stock_code"].str.strip())
    orphan_product_lines = int((~inv["stock_code"].str.strip().isin(product_codes)).sum())

    dirty = frames["invoices_dirty.csv"].copy()
    dirty["invoice_date"] = pd.to_datetime(dirty["invoice_date"], errors="coerce")
    structural = (
        (dirty["invoice_no"].str.strip() == "")
        | (dirty["stock_code"].str.strip() == "")
        | dirty["invoice_date"].isna()
    )

    reviews = frames["reviews.csv"]
    pii_rows = []
    for _, row in reviews.iterrows():
        text = row["comment"]
        found = []
        if EMAIL.search(text):
            found.append("email")
        if PHONE.search(text):
            found.append("phone")
        if POSTCODE.search(text):
            found.append("postcode")
        if found:
            pii_rows.append({"review_id": row["review_id"], "findings": found})

    profile = {
        "tables": profiles,
        "invoices": {
            "rows": int(len(inv)),
            "invoices": int(inv["invoice_no"].nunique()),
            "customers": int(customer_values.nunique()),
            "products": int(inv["stock_code"].nunique()),
            "countries": int(inv["country"].nunique()),
            "date_min": str(inv["invoice_date"].min()),
            "date_max": str(inv["invoice_date"].max()),
            "gross_gbp": round(gross, 2),
            "cancellations_gbp": round(cancellations, 2),
            "returns_gbp": round(returns, 2),
            "net_revenue_gbp": round(net, 2),
            "guest_lines": int((inv["customer_id"].str.strip() == "").sum()),
            "guest_invoices": int(inv.loc[inv["customer_id"].str.strip() == "", "invoice_no"].nunique()),
            "cancellation_invoices": int(inv.loc[inv["is_cancellation"], "invoice_no"].nunique()),
            "orphan_customer_lines": orphan_customer_lines,
            "orphan_product_lines": orphan_product_lines,
            "invoice_customers_not_in_crm": sorted(invoice_customers - crm_customers),
        },
        "dirty_feed": {
            "rows": int(len(dirty)),
            "structural_rejects": int(structural.sum()),
            "structural_reject_notes": dirty.loc[structural, "test_note"].tolist(),
            "business_rule_candidates": int(len(dirty) - structural.sum()),
        },
        "reviews": {
            "rows": int(len(reviews)),
            "avg_score": round(float(pd.to_numeric(reviews["score"]).mean()), 2),
            "low_scores": int((pd.to_numeric(reviews["score"]) <= 2).sum()),
            "blank_comments": int((reviews["comment"].str.strip() == "").sum()),
            "pii_rows": pii_rows,
        },
    }

    (OUT / "profile.json").write_text(json.dumps(profile, indent=2), encoding="utf-8")

    lines = [
        "# Kestrel & Co. — profiling baseline",
        "",
        "Generated by `python/python/profile_kestrel.py`. This is the **before** picture:",
        "no definitions, no rules, no ownership. Save it before you clean anything.",
        "",
        "## Tables",
        "",
        "| Table | Rows | Columns | Duplicate rows | Missing cells |",
        "|---|---:|---:|---:|---:|",
    ]
    for p in profiles:
        lines.append(f"| `{p['table']}` | {p['rows']:,} | {p['columns']} | {p['duplicate_rows']} | {p['missing_cells']} |")

    lines += [
        "",
        "## Order data",
        "",
        f"- **{profile['invoices']['rows']:,} invoice lines** across **{profile['invoices']['invoices']} invoices** and **{profile['invoices']['customers']} customer numbers**.",
        f"- Date range: **{profile['invoices']['date_min']}** to **{profile['invoices']['date_max']}**.",
        f"- Gross revenue: **£{profile['invoices']['gross_gbp']:,.2f}**.",
        f"- Cancellations: **£{profile['invoices']['cancellations_gbp']:,.2f}**; returns: **£{profile['invoices']['returns_gbp']:,.2f}**.",
        f"- Net revenue: **£{profile['invoices']['net_revenue_gbp']:,.2f}**.",
        f"- Guest checkout: **{profile['invoices']['guest_lines']} lines** across **{profile['invoices']['guest_invoices']} invoices**.",
        f"- Orphan customer lines: **{profile['invoices']['orphan_customer_lines']}**; orphan product lines: **{profile['invoices']['orphan_product_lines']}**.",
        "",
        "## Dirty feed (landing lab)",
        "",
        f"- **{profile['dirty_feed']['rows']} rows**; **{profile['dirty_feed']['structural_rejects']} structural rejects**.",
        f"- Reject notes: {', '.join(profile['dirty_feed']['structural_reject_notes'])}.",
        "",
        "## Reviews and PII",
        "",
        f"- **{profile['reviews']['rows']} reviews**; average **{profile['reviews']['avg_score']}**; **{profile['reviews']['low_scores']}** at 2 stars or below.",
        f"- **{profile['reviews']['blank_comments']} blank comment(s)**.",
        f"- PII patterns found in **{len(pii_rows)} review(s)**: {', '.join(r['review_id'] for r in pii_rows) or 'none'}.",
        "",
        "> A profile is not a quality score. It tells you where to look; the rules chapter turns it into a testable control.",
    ]
    (OUT / "profile.md").write_text("\n".join(lines), encoding="utf-8")

    print(f"tables profiled      {len(profiles)}")
    print(f"invoice lines        {profile['invoices']['rows']}")
    print(f"invoices             {profile['invoices']['invoices']}")
    print(f"customers            {profile['invoices']['customers']}")
    print(f"net revenue          GBP {profile['invoices']['net_revenue_gbp']:,.2f}")
    print(f"structural rejects   {profile['dirty_feed']['structural_rejects']}")
    print(f"PII review rows      {len(pii_rows)}")
    print(f"written              {OUT / 'profile.md'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
