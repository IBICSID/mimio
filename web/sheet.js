function onLangChange() {
  lang = document.getElementById('langSel').value;
  currentQuote = null; currentLevel = 1;
  showSec('empty');
  document.getElementById('transBar').style.display = 'none';
  openSheet();
}

// ── SHEET ─────────────────────────────────────────────────────────
function openSheet() {
  document.getElementById('sheetEl').classList.add('open');
  loadQuotes();
}
function closeSheet() {
  document.getElementById('sheetEl').classList.remove('open');
}

async function loadQuotes() {
  const body = document.getElementById('sheetBody');
  body.innerHTML = '<div style="padding:20px;color:var(--muted);text-align:center;font-family:\'SF Mono\',monospace;font-size:11px">Loading...</div>';
  try {
    const res = await fetch(`${API}/quotes/list?language=${lang}`, {
      headers: {'Authorization': `Bearer ${token}`}
    });
    const data = await res.json();
    if (!data.quotes?.length) {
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
        const done = JSON.parse(localStorage.getItem('mimio_done') || '[]');
        const check = done.includes(q.id) ? '<span style="color:var(--green);float:right;font-size:16px">✓</span>' : '';
        html += `<div class="qpick" onclick="selectQuote(${q.id})">${check}
          <div class="qpick-author">${author.toUpperCase()}</div>
          <div class="qpick-text">${preview}</div>
          <div class="qpick-meta">${q.chunk_count} levels · ${tier}</div>
        </div>`;
      });
      html += '</div>';
    }
    body.innerHTML = html;
  } catch (e) {
    body.innerHTML = '<div style="padding:20px;color:var(--red);text-align:center;font-size:13px">Failed to load quotes</div>';
  }
}

// ── PRACTICE LOGIC ────────────────────────────────────────────────

function selectLang(selectedLang) {
  lang = selectedLang;
  document.getElementById('langSel').value = lang;
  document.getElementById('sLangSelect').style.display = 'none';
  document.getElementById('sPractice').style.display = 'flex';
  openSheet();
}
