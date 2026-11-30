/* ============================================================
   The Data Governance Playbook — behaviour
   No dependencies. Works from file://
   ============================================================ */
(function () {
  'use strict';
  const $ = (s, c = document) => c.querySelector(s);
  const $$ = (s, c = document) => Array.from(c.querySelectorAll(s));
  const store = {
    get(k, d) { try { const v = localStorage.getItem('dgp:' + k); return v === null ? d : JSON.parse(v); } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem('dgp:' + k, JSON.stringify(v)); } catch (e) { /* private mode */ } }
  };
  const slug = s => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '').slice(0, 60);

  /* ---------- theme ---------- */
  const root = document.documentElement;
  const themeBtn = $('#themeBtn');
  function applyTheme(t) {
    root.dataset.theme = t;
    if (themeBtn) {
      themeBtn.setAttribute('aria-label', t === 'dark' ? 'Switch to light theme' : 'Switch to dark theme');
      themeBtn.title = t === 'dark' ? 'Light theme' : 'Dark theme';
    }
  }
  const savedTheme = store.get('theme', null);
  applyTheme(savedTheme || (window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'));
  themeBtn && themeBtn.addEventListener('click', () => {
    const next = root.dataset.theme === 'dark' ? 'light' : 'dark';
    applyTheme(next); store.set('theme', next);
  });

  /* ---------- motion ---------- */
  const motionBtn = $('#motionBtn');
  function applyMotion(off) {
    root.classList.toggle('no-motion', off);
    if (motionBtn) {
      motionBtn.setAttribute('aria-pressed', String(off));
      motionBtn.setAttribute('aria-label', off ? 'Play animations' : 'Pause animations');
      motionBtn.title = off ? 'Play animations' : 'Pause animations';
      motionBtn.innerHTML = off
        ? '<svg viewBox="0 0 24 24" width="19" height="19" aria-hidden="true"><path d="M8 5.5v13l11-6.5-11-6.5Z" fill="currentColor"/></svg>'
        : '<svg viewBox="0 0 24 24" width="19" height="19" aria-hidden="true"><path d="M9 6v12M15 6v12" stroke="currentColor" stroke-width="2" stroke-linecap="round"/></svg>';
    }
  }
  applyMotion(store.get('motionOff', false));
  motionBtn && motionBtn.addEventListener('click', () => {
    const off = !root.classList.contains('no-motion');
    applyMotion(off); store.set('motionOff', off);
  });

  /* ---------- mobile menu ---------- */
  const sidebar = $('#sidebar'), scrim = $('#scrim'), menuBtn = $('#menuBtn');
  function closeMenu() {
    sidebar && sidebar.classList.remove('open');
    scrim && (scrim.hidden = true);
    menuBtn && menuBtn.setAttribute('aria-expanded', 'false');
    document.body.style.overflow = '';
  }
  function openMenu() {
    sidebar && sidebar.classList.add('open');
    scrim && (scrim.hidden = false);
    menuBtn && menuBtn.setAttribute('aria-expanded', 'true');
    document.body.style.overflow = 'hidden';
  }
  menuBtn && menuBtn.addEventListener('click', () => {
    sidebar.classList.contains('open') ? closeMenu() : openMenu();
  });
  scrim && scrim.addEventListener('click', closeMenu);
  $$('#toc a').forEach(a => a.addEventListener('click', () => { if (window.innerWidth < 1040) closeMenu(); }));

  /* ---------- reveal on scroll ---------- */
  const revealEls = $$('.reveal');
  if ('IntersectionObserver' in window) {
    const ro = new IntersectionObserver((entries) => {
      entries.forEach(e => {
        if (e.isIntersecting) { e.target.classList.add('in'); ro.unobserve(e.target); }
      });
    }, { rootMargin: '0px 0px -8% 0px', threshold: 0.08 });
    revealEls.forEach(el => ro.observe(el));
  } else {
    revealEls.forEach(el => el.classList.add('in'));
  }

  /* ---------- figures: trigger svg animations ---------- */
  const figs = $$('.figure');
  if ('IntersectionObserver' in window) {
    const fo = new IntersectionObserver((entries) => {
      entries.forEach(e => { if (e.isIntersecting) { e.target.classList.add('inview'); fo.unobserve(e.target); } });
    }, { threshold: 0.2 });
    figs.forEach(f => fo.observe(f));
  } else { figs.forEach(f => f.classList.add('inview')); }

  /* ---------- stats count-up ---------- */
  const counters = $$('[data-count]');
  function animateCount(el) {
    const target = parseFloat(el.dataset.count);
    const decimals = (el.dataset.count.split('.')[1] || '').length;
    const prefix = el.dataset.prefix || '', suffix = el.dataset.suffix || '';
    const dur = 1200, start = performance.now();
    function tick(now) {
      const p = Math.min(1, (now - start) / dur);
      const eased = 1 - Math.pow(1 - p, 3);
      el.textContent = prefix + (target * eased).toFixed(decimals) + suffix;
      if (p < 1) requestAnimationFrame(tick);
    }
    requestAnimationFrame(tick);
  }
  if ('IntersectionObserver' in window && counters.length) {
    const co = new IntersectionObserver((entries) => {
      entries.forEach(e => { if (e.isIntersecting) { animateCount(e.target); co.unobserve(e.target); } });
    }, { threshold: 0.5 });
    counters.forEach(c => co.observe(c));
  } else { counters.forEach(c => { c.textContent = (c.dataset.prefix || '') + c.dataset.count + (c.dataset.suffix || ''); }); }

  /* ---------- code copy ---------- */
  $$('.codeblock').forEach(block => {
    const head = $('.code-head', block);
    if (!head) return;
    const btn = document.createElement('button');
    btn.className = 'copy-btn'; btn.type = 'button'; btn.textContent = 'Copy';
    btn.addEventListener('click', async () => {
      const code = $('code', block);
      try {
        await navigator.clipboard.writeText(code.innerText);
        btn.textContent = 'Copied'; setTimeout(() => btn.textContent = 'Copy', 1600);
      } catch (e) {
        const r = document.createRange(); r.selectNodeContents(code);
        const sel = window.getSelection(); sel.removeAllRanges(); sel.addRange(r);
        btn.textContent = 'Select + Ctrl C';
      }
    });
    head.appendChild(btn);
  });

  /* ---------- video facade ---------- */
  $$('.video-frame[data-video]').forEach(frame => {
    const id = frame.dataset.video;
    const title = frame.dataset.title || 'Video';
    const thumb = `https://i.ytimg.com/vi/${id}/hqdefault.jpg`;
    const img = document.createElement('img');
    img.src = thumb; img.alt = ''; img.loading = 'lazy';
    img.onerror = () => { frame.style.background = 'linear-gradient(140deg,#0B1220,#123)'; img.remove(); };
    frame.appendChild(img);
    const play = document.createElement('button');
    play.className = 'play'; play.type = 'button';
    play.setAttribute('aria-label', 'Play video: ' + title);
    play.innerHTML = '<span><svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M8 5.5v13l11-6.5-11-6.5Z" fill="#0B1220"/></svg></span>';
    frame.appendChild(play);
    const meta = frame.closest('.video')?.querySelector('.video-meta');
    if (meta) {
      const h4 = meta.querySelector('h4'), desc = meta.querySelector('p');
      if (h4 && desc) h4.dataset.channel = (desc.textContent.split('·')[0] || '').trim();
      const link = document.createElement('a');
      link.className = 'video-url';
      link.href = `https://youtu.be/${id}`;
      link.target = '_blank';
      link.rel = 'noopener';
      link.textContent = `youtu.be/${id}`;
      meta.appendChild(link);
    }
    play.addEventListener('click', loadVideo);
    frame.addEventListener('click', loadVideo);
    function loadVideo() {
      if (frame.dataset.loaded) return;
      frame.dataset.loaded = '1';
      const iframe = document.createElement('iframe');
      iframe.src = `https://www.youtube-nocookie.com/embed/${id}?autoplay=1&rel=0`;
      iframe.title = title;
      iframe.allow = 'accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share';
      iframe.allowFullscreen = true;
      iframe.referrerPolicy = 'strict-origin-when-cross-origin';
      frame.innerHTML = ''; frame.appendChild(iframe);
    }
  });

  /* ---------- print: open every Q&A so the PDF keeps the answers ---------- */
  const allDetails = $$('details');
  let printTheme = null;
  window.addEventListener('beforeprint', () => {
    printTheme = document.documentElement.dataset.theme || 'light';
    document.documentElement.dataset.theme = 'light';
    allDetails.forEach(d => { if (!d.open) { d.dataset.printOpen = '1'; d.open = true; } });
  });
  window.addEventListener('afterprint', () => {
    if (printTheme) { document.documentElement.dataset.theme = printTheme; printTheme = null; }
    allDetails.forEach(d => { if (d.dataset.printOpen) { d.open = false; delete d.dataset.printOpen; } });
  });

  /* ---------- reading time + chapter nav + mark done ---------- */
  const chapters = $$('section.chapter');
  const numbered = chapters.filter(c => /^ch\d\d$/.test(c.id));
  numbered.forEach((ch, i) => {
    const meta = $('.chapter-meta', ch);
    const words = (ch.textContent || '').trim().split(/\s+/).length;
    const mins = Math.max(3, Math.round(words / 210));
    if (meta && !meta.querySelector('[data-readtime]')) {
      const s = document.createElement('span');
      s.dataset.readtime = '1'; s.textContent = mins + ' min read';
      meta.insertBefore(s, meta.firstChild);
    }
    // nav
    const prev = numbered[i - 1], next = numbered[i + 1];
    const nav = document.createElement('nav');
    nav.className = 'chapter-nav'; nav.setAttribute('aria-label', 'Chapter navigation');
    const mk = (target, dir, cls) => {
      const a = document.createElement('a');
      a.href = '#' + target.id; a.className = cls;
      const title = $('.chapter-title', target).textContent.replace(/\s+/g, ' ').trim();
      a.innerHTML = `<span class="dir">${dir}</span><span class="ttl">${title}</span>`;
      return a;
    };
    if (prev) nav.appendChild(mk(prev, '← Previous', 'prev'));
    if (next) nav.appendChild(mk(next, 'Next →', 'next'));
    if (nav.children.length) ch.appendChild(nav);
    // done
    const done = document.createElement('div');
    done.className = 'mark-done';
    done.innerHTML = '<button class="done-btn" type="button"><span aria-hidden="true">✓</span> Mark chapter complete</button>';
    ch.appendChild(done);
  });

  /* ---------- progress ---------- */
  const total = numbered.length;
  const doneSet = new Set(store.get('done', []));
  const pctEl = $('#progressPct'), countEl = $('#progressCount'), ring = $('#progressRing');
  function refreshProgress() {
    const n = doneSet.size;
    const pct = total ? Math.round(n / total * 100) : 0;
    if (pctEl) pctEl.textContent = pct + '%';
    if (countEl) countEl.textContent = n + ' of ' + total;
    if (ring) ring.style.setProperty('--p', pct);
    $$('.toc-link[data-ch]').forEach(a => a.classList.toggle('done', doneSet.has(a.dataset.ch)));
    $$('.done-btn').forEach(btn => {
      const id = btn.closest('section.chapter').id;
      const isDone = doneSet.has(id);
      btn.classList.toggle('is-done', isDone);
      btn.innerHTML = isDone ? '<span aria-hidden="true">✓</span> Completed' : '<span aria-hidden="true">✓</span> Mark chapter complete';
      btn.setAttribute('aria-pressed', String(isDone));
    });
  }
  $$('.done-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      const id = btn.closest('section.chapter').id;
      doneSet.has(id) ? doneSet.delete(id) : doneSet.add(id);
      store.set('done', Array.from(doneSet));
      refreshProgress();
    });
  });
  refreshProgress();

  /* ---------- reading + toc spy ---------- */
  const bar = $('#readingBar');
  const tocLinks = $$('.toc-link[data-ch]');
  let ticking = false;
  function onScroll() {
    if (ticking) return; ticking = true;
    requestAnimationFrame(() => {
      const h = document.documentElement.scrollHeight - window.innerHeight;
      const p = h > 0 ? Math.min(1, window.scrollY / h) : 0;
      if (bar) bar.style.width = (p * 100).toFixed(2) + '%';
      // active chapter
      let active = null;
      const probe = window.scrollY + 130;
      numbered.forEach(ch => { if (ch.offsetTop <= probe) active = ch.id; });
      tocLinks.forEach(a => a.classList.toggle('active', a.dataset.ch === active));
      ticking = false;
    });
  }
  window.addEventListener('scroll', onScroll, { passive: true });
  onScroll();

  /* ---------- search ---------- */
  const modal = $('#searchModal'), input = $('#searchInput'), results = $('#searchResults');
  const searchOpenBtn = $('#searchOpen'), searchCloseBtn = $('#searchClose');
  let index = [], sel = 0;
  function buildIndex() {
    index = [];
    $$('section').forEach(sec => {
      if (sec.id === 'cover' || !sec.querySelector('h1,h2')) return;
      const titleEl = sec.querySelector('.chapter-title, .part h2, h1');
      const title = titleEl ? titleEl.textContent.replace(/\s+/g, ' ').trim() : sec.id;
      index.push({ id: sec.id, title, crumb: sec.classList.contains('part') ? 'Part' : 'Chapter', text: (sec.innerText || '').replace(/\s+/g, ' ').toLowerCase() });
      $$('.section', sec).forEach(sub => {
        const h3 = sub.querySelector('h3'); if (!h3) return;
        if (!sub.id) sub.id = sec.id + '-' + slug(h3.textContent);
        index.push({ id: sub.id, title: h3.textContent.replace(/\s+/g, ' ').trim(), crumb: title, text: (sub.innerText || '').replace(/\s+/g, ' ').toLowerCase(), sub: true });
      });
    });
  }
  function openSearch() {
    if (!modal) return;
    modal.hidden = false; document.body.style.overflow = 'hidden';
    setTimeout(() => input && input.focus(), 20);
    if (!index.length) buildIndex();
    render('');
  }
  function closeSearch() {
    if (!modal) return;
    modal.hidden = true; document.body.style.overflow = '';
    if (input) input.value = '';
  }
  function render(q) {
    if (!results) return;
    const term = q.trim().toLowerCase();
    let hits;
    if (!term) {
      hits = index.filter(i => !i.sub).slice(0, 12);
    } else {
      const terms = term.split(/\s+/).filter(Boolean);
      const stop = new Set(['data', 'governance', 'the', 'and', 'of', 'in', 'to', 'a', 'an']);
      const keyTerms = terms.filter(t => !stop.has(t) && t.length > 2);
      const weighted = keyTerms.length ? keyTerms : terms;
      hits = index.map(item => {
        const title = item.title.toLowerCase();
        let score = 0;
        if (title === term) score += 120;
        if (title.includes(term)) score += 60;
        if (item.text.includes(term)) score += 18;
        weighted.forEach(word => {
          if (title.includes(word)) score += 28;
          if (item.text.includes(word)) score += 3;
        });
        score += weighted.filter(word => title.includes(word)).length * 12;
        if (!item.sub) score += 8;
        if (item.id === 'author' || item.id === 'how-to') score -= 40;
        return { item, score };
      }).filter(x => terms.every(word => x.item.title.toLowerCase().includes(word) || x.item.text.includes(word)))
        .sort((a, b) => b.score - a.score || a.item.title.length - b.item.title.length)
        .slice(0, 24)
        .map(x => x.item);
    }
    sel = 0;
    if (!hits.length) { results.innerHTML = '<p class="search-hint">No matches. Try a broader term such as <b>quality</b>, <b>owner</b> or <b>Collibra</b>.</p>'; return; }
    results.innerHTML = hits.map((h, i) =>
      `<button class="sr-item${i === 0 ? ' sel' : ''}" data-id="${h.id}"><span class="n">${h.sub ? '§' : '•'}</span><span class="t">${h.title}</span><span class="c">${h.crumb}</span></button>`
    ).join('');
    $$('.sr-item', results).forEach(btn => btn.addEventListener('click', () => go(btn.dataset.id)));
  }
  function go(id) {
    const el = document.getElementById(id);
    if (!el) return;
    closeSearch();
    // Let the modal release the page before jumping. Long smooth scrolls across
    // a 100k-pixel book look broken, so search results jump instantly.
    setTimeout(() => {
      const y = el.getBoundingClientRect().top + window.scrollY - 80;
      const docRoot = document.documentElement;
      const previous = docRoot.style.scrollBehavior;
      docRoot.style.scrollBehavior = 'auto';
      window.scrollTo({ top: y });
      docRoot.style.scrollBehavior = previous;
      if (el.classList.contains('chapter')) el.classList.add('in');
    }, 60);
  }
  searchOpenBtn && searchOpenBtn.addEventListener('click', openSearch);
  searchCloseBtn && searchCloseBtn.addEventListener('click', closeSearch);
  modal && modal.addEventListener('click', e => { if (e.target === modal) closeSearch(); });
  input && input.addEventListener('input', () => render(input.value));
  document.addEventListener('keydown', e => {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); modal.hidden ? openSearch() : closeSearch(); return; }
    if (e.key === 'Escape') { closeSearch(); closeMenu(); return; }
    if (!modal || modal.hidden) return;
    const items = $$('.sr-item', results);
    if (e.key === 'ArrowDown') { e.preventDefault(); sel = Math.min(items.length - 1, sel + 1); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); sel = Math.max(0, sel - 1); }
    else if (e.key === 'Enter' && items[sel]) { e.preventDefault(); go(items[sel].dataset.id); return; }
    else return;
    items.forEach((b, i) => b.classList.toggle('sel', i === sel));
    items[sel] && items[sel].scrollIntoView({ block: 'nearest' });
  });

  /* ---------- hash landing ---------- */
  if (location.hash) {
    const el = document.getElementById(location.hash.slice(1));
    if (el) setTimeout(() => { el.classList.add('in'); }, 60);
  }
})();
