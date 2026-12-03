# Junior Secondary Mathematics · Interactive Hub 初中數學互動學習

A **zero-build static site** for GitHub Pages. Every chapter is one self-contained HTML file with interactive explorations, verified GeoGebra samples and tiered quick checks. Chapters built in different sessions plug into the same hub.

```text
<repo-root>/
├── index.html                    # Unified hub / portal (edit the CHAPTERS manifest only)
├── README.md                     # This file: architecture + authoring conventions
├── tools/validate.ps1            # Rule checker (pure-HTML maths, no CDN, shared blocks, anchors)
└── chapters/
    ├── _template/index.html      # Copy this to start a new chapter
    ├── s2-ch01-errors-in-measurement/index.html
    ├── ...
    └── s2-ch12-trigonometric-ratios/index.html
```

## Deploying

1. Push the repo to GitHub, then go to **Settings → Pages → Deploy from branch → `main` / root**.
2. To embed in Google Sites, use **Insert → Embed → By URL** with the Pages URL of the hub or of one chapter.
3. The pages also work when opened straight from disk (`file://`). Only the optional GeoGebra applets need internet.

## Adding a chapter (any form, any session)

1. Copy `chapters/_template/` to `chapters/<tier>-ch<NN>-<topic-slug>/`, e.g. `s1-ch01-directed-numbers`, `s3-ch04-more-about-polynomials`.
2. Set `<body data-chapter="<folder-name>" style="--ch:<colour1>;--ch2:<colour2>">`.
3. Write the sections (see the conventions below), then add one entry to `CHAPTERS` in the root `index.html`:
   ```js
   { tier: 's1', book: '1A', no: 1, slug: 's1-ch01-directed-numbers', title: 'Directed Numbers', zh: '有向數', colors: ['#0ea5e9', '#2563eb'], status: 'ready',
     sections: ['1.1 ...', '1.2 ...'] }
   ```
4. Run `powershell -ExecutionPolicy Bypass -File tools/validate.ps1`. It must report `ALL PASS`.

## Authoring conventions (binding for every chapter)

### File rules
- One `index.html` per chapter with all CSS and JS inline. No `<script src>`, no external CSS, fonts or images, and no CDN of any kind. Draw figures with inline SVG or `<canvas>`.
- Copy the **shared design-system `<style>` block** and the **shared `MX` toolkit `<script>` block** from the template exactly as they are. Put chapter-specific CSS and JS in the second `<style>` and `<script>` blocks. The validator compares the shared blocks byte for byte.
- JavaScript is ES5-style. **No template literals** (no backticks). Wrap each activity in its own function and run it through the guarded runner at the bottom of the template.
- Built-in web platform enhancements (in both hub and template): `light-dark()` automatic/toggleable dark mode (`f2math:theme`), skip link & `aria-live` quiz announcements, percentage-based text scaling respecting OS font size, IME-safe `Enter` handling, native CSS `scroll-target-group` scrollspy with `IntersectionObserver` fallback, `content-visibility: auto` on below-the-fold sections, container queries on `.explore`, and `prefers-reduced-motion` guards.

### Pure HTML maths typography (zero LaTeX / zero CDN)
- **The `$` character must not appear anywhere in the file**: not in HTML, not in JS, not in comments. Write money as `HK&#36;25`.
- Never load KaTeX or MathJax.
- Exponents and subscripts: `<i>x</i><sup>2</sup>`, `<i>a</i><sub>1</sub>`
- Stacked fractions: `<span class="frac"><span>numerator</span><span>denominator</span></span>`, or `MX.frac(n, d)` in JS
- Square roots: `<span class="sqrt">&radic;<span>2</span></span>`, or `MX.sqrt(x)`
- Symbols: `&times; &divide; &ang; &deg; &minus; &plusmn; &le; &ge; &ne; &radic; &pi; &theta; △ ∥ ⊥ ≅ ~`
- Variables and geometric labels in italics: `<i>x</i>`, `<i>AB</i>`, `△<i>ABC</i>`, `&ang;<i>ABC</i>`
- Wrap inline expressions in `<span class="math">…</span>` and display equations in `<p class="eq">…</p>`.
- Negative numbers use `&minus;` (`MX.num()` does this for you).
- Hong Kong geometric reasons in brackets, e.g. `(&ang; sum of △)`, `(ext. &ang; of △)`, `(base &ang;s, isos. △)`, `(SAS)`, `(corr. sides, ≅△s)`.

### Page structure
| Element | Convention |
|---|---|
| Section | `<section class="sec" id="s<ch>-<sec>" data-nav="<ch>.<sec> Short title">` e.g. `id="s4-3"`. The hub deep-links to these anchors. |
| Sub-section | `<div class="sub" id="s4-3a"><h3><span class="tag">A</span> Title</h3>` |
| Concept / property | `<div class="concept"><h4>…</h4>…</div>` |
| Exploration | `<div class="explore"><h4>Exploration 4.3 …</h4>` + a `.stage` (SVG/canvas + `.side` readout) + `<p class="think">` |
| GeoGebra sample | `<div class="ggb-card" data-ggb="<materialId>" data-title="…" data-author="…" data-h="520"><p>Task for students…</p></div>`. **Only use IDs verified against `api.geogebra.org`.** Applets load on click, so the page still works offline. |
| Quick check | `<div data-quiz="q4-3a"></div>` + `MX.quiz('q4-3a', [...])` with Level 1 and Level 2 items. Use multiple choice, numeric (accepts fractions like `3/4`) or short text. |

### Toolkit API (`window.MX`)
`MX.svg(tag, attrs, parent)`, `MX.draggable(svg, el, {onMove, constrain})`, `MX.slider(parent, {label, min, max, step, value, format, onInput})`, `MX.angle(A,B,C)`, `MX.arcPath(A,B,C,r)`, `MX.bisectorPoint(A,B,C,r)`, `MX.dist`, `MX.mid`, `MX.num(x, dp)`, `MX.fixed(x, dp)`, `MX.frac(n,d)`, `MX.sqrt(x)`, `MX.gcd`, `MX.lcm`, `MX.quiz(id, items)`, `MX.reportError(msg)`.

Quick-check progress is saved in `localStorage` under the key `f2math:<slug>` as `{count, total}`. The hub reads it to draw progress bars.
