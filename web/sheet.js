function onLangChange() {
  lang = document.getElementById('langSel').value;
  currentQuote = null; currentLevel = 1;
  showSec('empty');
  document.getElementById('transBar').style.display = 'none';
  openSheet();
}

// ── SHEET ────────────────────────────────────────────
function openSheet() {
  document.getElementById('sheetEl').classList.add('open');
  loadQuotes();
}
function closeSheet() {
  document.getElementById('sheetEl').classList.remove('open');
}

async function loadQuotes() {
  await ensureProgress();
  const body = document.getElementById('sheetBody');
  body.innerHTML = '';
  closeSheet();
  showWater();
  const waterStart = Date.now();
  try {
    const res = await fetch(`${API}/quotes/list?language=${lang}`, {
      headers: {'Authorization': `Bearer ${token}`}
    });
    const data = await res.json();
    if (!data.quotes?.length) {
      hideWater();
      document.getElementById('sheetEl').classList.add('open');
      body.innerHTML = '<div style="padding:20px;color:var(--muted);text-align:center;font-family:\'SF Mono\',monospace;font-size:11px">No quotes for this language yet.</div>';
      return;
    }
    allQuotes = data.quotes;
    const tiers = {short:[], medium:[], long:[]};
    data.quotes.forEach(q => { if (tiers[q.tier]) tiers[q.tier].push(q); });
    const tierLabels = {short:'⚡ SHORT', medium:'◆ MEDIUM', long:'▲ LONG'};
    let html = '';
    for (const [tier, qs] of Object.entries(tiers)) {
      if (!qs.length) continue;
      html += `<div class="tier-sec"><div class="tier-hdr">${tierLabels[tier]}</div>`;
      qs.forEach(q => {
        const author = (q.author || '').replace(/</g,'&lt;').replace(/>/g,'&gt;');
        const preview = (q.preview || '').replace(/</g,'&lt;').replace(/>/g,'&gt;');
        const done = getDoneLang(lang);
        const check = done.includes(q.id)
          ? '<span style="display:inline-flex;align-items:center;justify-content:center;width:24px;height:24px;background:var(--green);border-radius:50%;color:#000;font-size:13px;font-weight:900;float:right;margin-top:2px">✓</span>'
          : '';
        html += `<div class="qpick" onclick="selectQuote(${q.id})">${check}
          <div class="qpick-author">${author.toUpperCase()}</div>
          <div class="qpick-text">${preview}</div>
          <div class="qpick-meta">${q.chunk_count} levels · ${tier}</div>
        </div>`;
      });
      html += '</div>';
    }
    body.innerHTML = html;
    await appendScripts(body);
    const elapsed = Date.now() - waterStart;
    if (elapsed < 3000) await new Promise(r => setTimeout(r, 3000 - elapsed));
    hideWater();
    document.getElementById('sheetEl').classList.add('open');
  } catch (e) {
    hideWater();
    document.getElementById('sheetEl').classList.add('open');
    body.innerHTML = '<div style="padding:20px;color:var(--red);text-align:center;font-size:13px">Failed to load quotes</div>';
  }
}

async function appendScripts(body) {
  const done = getDoneLang(lang);
  const unlocked = done.length >= 12;
  try {
    const r = await fetch(`${API}/scripts/list?language=${lang}`, {
      headers: {'Authorization': `Bearer ${token}`}
    });
    const d = await r.json();
    if (!d.scripts?.length) return;
    let html = '<div class="tier-sec">';

    d.scripts.forEach(s => {
      const trans = s.translation ? `<div class="qpick-text" style="color:var(--blue-light);font-style:italic;font-size:13px;margin-top:6px">${s.translation}</div>` : '';
      if (unlocked) {
        html += `<div class="qpick"><div class="qpick-text">${s.preview}</div>${trans}<div class="qpick-meta">${s.sentence_count} sentences</div></div>`;
      } else {
        html += `<div class="qpick" style="opacity:.45;pointer-events:none"><div class="qpick-text">${s.preview}</div>${trans}<div class="qpick-meta">${s.sentence_count} sentences</div></div>`;
      }
    });
    html += '</div>';
    body.innerHTML += html;
  } catch(e) {}
}

function selectLang(selectedLang) {
  lang = selectedLang;
  document.getElementById('langSel').value = lang;
  document.getElementById('sLangSelect').style.display = 'none';
  document.getElementById('sPractice').style.display = 'flex';
  openSheet();
}
