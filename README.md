# The Data Governance Playbook

**Concepts, implementations and the interview edge — 2026 edition**
by Bhagabata Brahma

A self-contained, interactive handbook for data-governance practitioners. Twenty chapters move from the business problem through definitions, metadata, lineage, quality, master data, privacy, retention, metrics, data mesh and AI governance — each one built with a real company scenario, a step-by-step Collibra/SQL implementation, the business case, and an interview lens.

**Read online:** https://bhagabatabrahma0106-dotcom.github.io/Data-Governance-Playbook/

---

## What is included

| File | Purpose |
| --- | --- |
| `index.html` | The complete ebook: cover, 20 chapters, glossary, references and video library. |
| `assets/styles.css` | Design system, light/dark themes, print styles and animations. |
| `assets/app.js` | Theme, search, progress, chapter completion, video facades, print handling. |
| `The-Data-Governance-Playbook.pdf` | Print-ready A4 edition (119 pages), with a designed cover and PDF bookmarks. |
| `build-pdf.ps1` | One-command regeneration of the PDF with headless Chrome. |
| `tools/add-pdf-outline.py` | Adds PDF bookmarks and metadata after a rebuild (needs Python + PyMuPDF). |

No build step, no framework and no external assets are required. All artwork is inline SVG; the only network requests are the YouTube embeds you choose to play.

## Read it

Open `index.html` in a modern browser. That is enough.

For the best experience — and to avoid `file://` restrictions in some browsers — serve the folder locally:

```powershell
cd Data-Governance-Playbook
python -m http.server 8080
# then open http://127.0.0.1:8080/
```

### Reading features

- **Search** — press `/` or click the search icon. Results are ranked across chapters, with section-level hits included.
- **Progress** — mark a chapter complete with the button above the chapter navigation; progress is stored in `localStorage`.
- **Themes** — light/dark toggle in the top bar; preference is remembered.
- **Motion** — reduce or restore animation from the top bar.
- **Videos** — click a video card to load the YouTube player. Nothing loads until you click.
- **Print** — every Q&A opens automatically when printing, so answers are not lost.

## Print or regenerate the PDF

The included PDF was produced from the same HTML. To rebuild it after editing:

```powershell
powershell -ExecutionPolicy Bypass -File .\build-pdf.ps1
```

The script adds PDF bookmarks and document metadata when Python and PyMuPDF are installed. Without them the PDF is complete, just without the sidebar outline.

Or use Chrome manually:

```powershell
& "C:\Program Files\Google\Chrome\Application\chrome.exe" `
  --headless=new --disable-gpu --no-pdf-header-footer `
  --print-to-pdf="The-Data-Governance-Playbook.pdf" `
  "file:///C:/path/to/Data-Governance-Handbook/index.html"
```

For a normal browser print, use **Ctrl+P** → A4 → margins **Default** → **Background graphics on**. The print stylesheet switches to a light palette, hides navigation and video players, and keeps figures, tables and Q&A blocks together.

## Editing guide

- **Chapter content** lives in `index.html`, one `<section class="chapter" id="chNN">` per chapter.
- **Colours and typography** are CSS custom properties at the top of `assets/styles.css`. Change `--paper`, `--ink`, `--teal`, `--amber` and `--violet` to rebrand.
- **New videos** use the facade pattern:
  ```html
  <div class="video-frame" data-video="YOUTUBE_ID" data-title="Video title"></div>
  ```
- **New diagrams** should be inline SVG and follow the existing `figure` / `figure-head` / `figure-body` / `figcaption` structure. Animation classes (`fadeup`, `draw`, `grow`, `flow`) are triggered when the figure scrolls into view.

## Sources and scenarios

Public statistics are attributed in **Appendix B** to Gartner, IDC, Forrester, DAMA International, MeitY and named customer stories. Vendor-sponsored ROI studies are labelled as such.

UrbanCart, Meridian Health, FinCore Bank and Northwind Manufacturing are **composite teaching organisations**. Their scenarios illustrate real patterns; they are not disclosures about any named company. Where real organisations are named (Nationwide, JPMorgan Chase, T-Mobile), the facts come from public sources and the interpretation is the author's.

Regulatory dates and penalties were checked against primary sources at the time of writing. Verify them before relying on them in a live programme.

## Browser support

Tested in current Chrome and Edge. Requires JavaScript for search, progress and video loading; all reading content is plain HTML and remains accessible without it.

## Copyright

© 2026 Bhagabata Brahma. All rights reserved. Vendor names and trademarks belong to their respective owners.
