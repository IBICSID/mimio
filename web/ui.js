function showSec(name) {
  document.getElementById('secEmpty').style.display = 'none';
  document.getElementById('secQuote').style.display = 'none';
  document.getElementById('secResult').style.display = 'none';
  if (name === 'empty') {
    document.getElementById('secEmpty').style.display = 'flex';
    setPhase('idle');
  } else if (name === 'quote') {
    document.getElementById('secQuote').style.display = 'flex';
  } else if (name === 'result') {
    document.getElementById('secResult').style.display = 'flex';
    setPhase('analyzing'); // hides bot
  }
}

function setPhase(p) {
  document.getElementById('phIdle').style.display = 'none';
  document.getElementById('phPlay').style.display = 'none';
  document.getElementById('phReady').style.display = 'none';
  document.getElementById('phRec').style.display = 'none';
  const bot = document.getElementById('bot');
  if (p === 'analyzing') { bot.style.display = 'none'; return; }
  bot.style.display = 'flex';
  if (p === 'idle')      document.getElementById('phIdle').style.display = 'block';
  else if (p === 'playing')   document.getElementById('phPlay').style.display = 'flex';
  else if (p === 'ready')     document.getElementById('phReady').style.display = 'flex';
  else if (p === 'recording') document.getElementById('phRec').style.display = 'block';
}

// ── WATER ────────────────────────────────────────────────────────
function showWater() {
  const q = LOAD_QUOTES[Math.floor(Math.random() * LOAD_QUOTES.length)];
  document.getElementById('wqText').textContent = q.t;
  document.getElementById('wqAuth').textContent = '— ' + q.a;
  const el = document.getElementById('waterEl');
  el.style.display = 'block';
  const wb = document.getElementById('waterBody');
  wb.style.transition = 'none';
  wb.style.height = '100%';
  document.getElementById('wqBox').classList.remove('show');
  setTimeout(() => {
    document.getElementById('wqBox').classList.add('show');
    wb.style.transition = 'height 8s linear';
    wb.style.height = '0%';
  }, 100);
}

function hideWater() {
  document.getElementById('wqBox').classList.remove('show');
  document.getElementById('waterEl').style.display = 'none';
}

function shareResult() {
  const score = document.getElementById('scoreNum').textContent;
  const lang = document.getElementById('langSel').value;
  const langNames = {EN:'English',FR:'French',ES:'Spanish',PT:'Portuguese',IT:'Italian',RO:'Romanian',LA:'Latin'};
  const text = `I just scored ${score} practicing ${langNames[lang]||lang} on Mimio! 🎤`;
  if (navigator.share) {
    navigator.share({title:'MIMIO', text, url:'https://mymimio.app'});
  } else {
    navigator.clipboard.writeText(text + ' https://mymimio.app');
    alert('Copied to clipboard!');
  }
}
