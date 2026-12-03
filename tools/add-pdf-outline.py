"""Add PDF bookmarks and document metadata to the print edition.

Usage:
    python tools/add-pdf-outline.py [The-Data-Governance-Playbook.pdf]

Requires PyMuPDF (pip install pymupdf). The build script runs this
automatically when Python and PyMuPDF are available; the PDF is still
valid without it, just without a navigation outline.
"""

import re
import sys
from pathlib import Path

import pymupdf

PDF = Path(sys.argv[1] if len(sys.argv) > 1 else "The-Data-Governance-Playbook.pdf")
if not PDF.exists():
    raise SystemExit(f"PDF not found: {PDF}")

doc = pymupdf.open(PDF)
texts = [re.sub(r"\s+", " ", page.get_text()).strip() for page in doc]


def find(needle, start=1, prefer_last=False):
    """Return the 1-based page number of the first/last page containing needle."""
    hits = [i for i, text in enumerate(texts) if needle.lower() in text.lower()]
    hits = [i for i in hits if i >= start - 1]
    if not hits:
        return None
    return (hits[-1] if prefer_last else hits[0]) + 1


chapters = [
    ("01", "The trust problem"),
    ("02", "Frameworks that fit"),
    ("03", "Who decides, who does"),
    ("04", "Domains, CDEs and ownership"),
    ("05", "One language, one definition"),
    ("06", "Metadata is the product"),
    ("07", "Follow the number"),
    ("08", "Quality you can measure"),
    ("09", "One customer, one record"),
    ("10", "Make data findable"),
    ("11", "Protect the person in the data"),
    ("12", "Keep it, archive it, delete it"),
    ("13", "Rules that actually bind"),
    ("14", "Prove it or lose it"),
    ("15", "Federate without fragmenting"),
    ("16", "Govern the data behind the model"),
    ("17", "The tool landscape, without the sales pitch"),
    ("18", "The first 90 days"),
    ("19", "The interview playbook"),
    ("20", "Templates, checklists and the one-page artefacts"),
    ("21", "A real company, a real extract, a working pipeline"),
    ("22", "Four domains, ten CDEs, one accountable name per decision"),
    ("23", "One column, three descriptions, one search result"),
    ("24", "Follow the pound: lineage, impact and the shortcut it found"),
    ("25", "Quality you can put in a release gate"),
    ("26", "Two records, one customer, and a consent that cannot be averaged"),
    ("27", "Privacy is a path, not a policy"),
    ("28", "The number, the contract and the evidence behind it"),
    ("29", "Data Governance & Data Quality interview questions"),
    ("30", "Metadata, Lineage & Master Data interview questions"),
    ("31", "Privacy, Compliance & DPDP/GDPR interview questions"),
    ("32", "AI Governance, Tools & Stack interview questions"),
    ("33", "Scenario-Based Case Study interview questions"),
    ("34", "Behavioral & India-Specific interview questions"),
]

parts = [
    ("Part I — Foundations", "Decide how decisions get made", chapters[:3]),
    ("Part II — The backbone", "Make the invisible visible", chapters[3:13]),
    ("Part III — Scale and prove value", "Turn control into growth", chapters[13:20]),
    ("Part IV — Run it live", "Run it live: one company, one dataset, every control", chapters[20:28]),
    ("Part V — Interview Mastery", "Crack the data governance interview", chapters[28:]),
]

toc = []


def add(level, title, page):
    if page:
        toc.append([level, title, page])
        print(f"{page:3d}  {'  ' * (level - 1)}{title}")
    else:
        print(f"  ?  {'  ' * (level - 1)}{title}  (not found)")


add(1, "Cover", 1)
add(1, "How to use this book", find("How to use this book", 2))
add(1, "About the author", find("Analyst first. Governance in practice.", 2))

for part_title, part_marker, subset in parts:
    part_page = find(part_marker, 2)
    add(1, part_title, part_page)
    for num, title in subset:
        add(2, f"{num} — {title}", find(title, part_page or 2))

add(1, "Appendix A — Glossary", find("A P P E N D I X A", 2, prefer_last=True))
add(1, "Appendix B — References and video library", find("A P P E N D I X B", 2, prefer_last=True))

doc.set_toc(toc)
doc.set_metadata({
    "title": "The Data Governance Playbook — Concepts, Implementations & Interview Edge",
    "author": "Bhagabata Brahma",
    "subject": "A practical handbook of data governance: concepts, Collibra and SQL implementations, business cases and interview preparation.",
    "keywords": "data governance, Collibra, data quality, data lineage, metadata, master data, DPDP, data mesh, SQL, interview",
    "creator": "Bhagabata Brahma",
    "producer": "Headless Chrome / Skia PDF",
})
doc.saveIncr()
doc.close()
print(f"Saved {len(toc)} bookmarks to {PDF}")
