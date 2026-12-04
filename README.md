# The Data Governance Playbook

**Concepts, implementations and the interview edge — 2026 edition**  
by Bhagabata Brahma

> **🔗 Read the live handbook:** [https://bhagabatabrahma0106-dotcom.github.io/Data-Governance-Playbook/](https://bhagabatabrahma0106-dotcom.github.io/Data-Governance-Playbook/)  
> **📄 Download the PDF:** [The-Data-Governance-Playbook.pdf](./The-Data-Governance-Playbook.pdf)

A self-contained, interactive handbook for data-governance practitioners. **34 chapters** move from the business problem through definitions, metadata, lineage, quality, master data, privacy, retention, metrics, data mesh and AI governance — each one built with a real company scenario, a step-by-step Collibra/SQL implementation, the business case, and an interview lens.

---

## 📖 What's in this repository

| Section | Chapters | What it covers |
|---------|----------|----------------|
| **Part I — Foundations** | 01–03 | The trust problem, frameworks that fit, operating model & roles |
| **Part II — Build the backbone** | 04–13 | Domains & CDEs, business glossary, metadata, lineage, data quality, master & reference data, catalogue & discovery, privacy & access, lifecycle & retention, policy & issue management |
| **Part III — Scale & prove value** | 14–18 | Metrics/ROI/maturity, data mesh & contracts, AI governance, the tool landscape, 90-day implementation |
| **Part IV — Run it live · Section 2** | 21–28 | Real company (Kestrel & Co.), real UCI Online Retail II dataset (130 invoice lines), pipeline, domains/CDEs/ownership, glossary/metadata/catalogue, lineage & impact, quality engine, master data & golden record, privacy/access/retention, contracts & AI proof |
| **Part V — Interview Mastery** | 29–34 | Data Governance & Data Quality, Metadata/Lineage/MDM, Privacy/DPDP-GDPR, AI Governance/Tools, scenario case studies, behavioral & India-specific — 35 interview questions with answers, real scenarios, implementation steps and animated SVG visualisations |
| Career & toolkit | 19–20 | Interview playbook, templates & checklists |
| Appendices | — | Glossary, references & video library |

---

## 🚀 Key features

- **28 animated SVG models** — one per chapter, triggered on scroll
- **8 tool labs** — hands-on SQL Server, Python, Collibra and Power BI exercises
- **172 interview Q&A** — model answers with signals for senior interviews
- **Real dataset** — UCI Online Retail II (CC BY 4.0), 130 invoice lines, Jan–Mar 2011, with synthetic CRM/payments/shipments/reviews tables
- **No build step** — open `index.html` in any modern browser; all artwork is inline SVG

---

## 🖥️ Read it

Open `index.html` in a modern browser. For the best experience (and to avoid `file://` restrictions in some browsers), serve the folder locally:

```powershell
cd Data-Governance-Playbook
python -m http.server 8080
# then open http://127.0.0.1:8080/
```

### Reading features

- **Search** — press `/` or click the search icon. Results ranked across chapters.
- **Progress** — mark chapters complete; progress stored in `localStorage`.
- **Themes** — light/dark toggle; preference remembered.
- **Print** — every Q&A opens automatically when printing.

---

## 📄 Print or regenerate the PDF

The included PDF (178 pages) was produced from the same HTML. To rebuild:

```powershell
powershell -ExecutionPolicy Bypass -File .\build-pdf.ps1
```

PDF bookmarks are added automatically by `tools/add-pdf-outline.py` (requires Python + PyMuPDF).

---

## 🛠️ Editing guide

- **Chapter content** — `index.html`, one `<section class="chapter" id="chNN">` per chapter.
- **Colours and typography** — CSS custom properties at the top of `assets/styles.css`.
- **New diagrams** — inline SVG following the `figure` / `figure-head` / `figure-body` / `figcaption` structure.

---

## 📚 Sources and scenarios

Public statistics are attributed in **Appendix B** to Gartner, IDC, Forrester, DAMA International, MeitY and named customer stories. Composite teaching organisations (UrbanCart, Meridian Health, FinCore Bank, Northwind Manufacturing, Kestrel & Co.) illustrate real patterns; they are not disclosures about any named company.

Regulatory dates and penalties were checked against primary sources at the time of writing. Verify them before relying on them in a live programme.

---

## 🌐 Live links

- **Live handbook:** [https://bhagabatabrahma0106-dotcom.github.io/Data-Governance-Playbook/](https://bhagabatabrahma0106-dotcom.github.io/Data-Governance-Playbook/)
- **Live PDF:** [https://bhagabatabrahma0106-dotcom.github.io/Data-Governance-Playbook/The-Data-Governance-Playbook.pdf](https://bhagabatabrahma0106-dotcom.github.io/Data-Governance-Playbook/The-Data-Governance-Playbook.pdf)
- **Repository:** [https://github.com/bhagabatabrahma0106-dotcom/Data-Governance-Playbook](https://github.com/bhagabatabrahma0106-dotcom/Data-Governance-Playbook)

---

## 📄 Browser support

Tested in current Chrome and Edge. Requires JavaScript for search, progress and video loading; all reading content is plain HTML and remains accessible without it.

---

## Copyright

© 2026 Bhagabata Brahma. All rights reserved. Vendor names and trademarks belong to their respective owners.
