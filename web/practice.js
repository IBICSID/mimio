function selectQuote(id) {
  const q = allQuotes.find(x => x.id === id);
  if (!q) return;
  currentQuote = q; currentLevel = 1; attempts = 0;
  document.getElementById('teachCard').style.display = 'none';
  document.getElementById('teachTxt').textContent = '';
  document.getElementById('scoreNum').textContent = '—';
  closeSheet();
  playLevel();
}

function playLevel() {
  if (!currentQuote) return;
  const chunk = currentQuote.chunks[currentLevel - 1];
  if (!chunk) return;

  showSec('quote');
  document.getElementById('tierTag').textContent = (currentQuote.tier || '').toUpperCase();
  document.getElementById('authorTag').textContent = '— ' + (currentQuote.author || '');
  document.getElementById('lvlNum').textContent = currentLevel;

  // Level dots
  const dotsEl = document.getElementById('lvlDots');
  dotsEl.innerHTML = '';
  currentQuote.chunks.forEach((_, i) => {
    const d = document.createElement('div');
    d.className = 'ldot' + (i < currentLevel-1 ? ' done' : i === currentLevel-1 ? ' active' : '');
    dotsEl.appendChild(d);
  });

  // Chunk text
  document.getElementById('qText').textContent = chunk.text || '';

  // Translation (native language)
  const nativeLang = localStorage.getItem('mimio_native') || 'EN';
  const trans = (currentQuote.translations && currentQuote.translations[nativeLang]) || '';
  const transEl = document.getElementById('qTrans');
  const transBar = document.getElementById('transBar');
  if (trans) {
    transEl.textContent = "“" + trans + "”";
    transEl.style.display = 'block';
    document.getElementById("transBarTxt").textContent = "“" + trans + "”";
    transBar.style.display = 'block';
  } else {
    transEl.style.display = 'none';
    transBar.style.display = 'none';
  }

  // Audio
  const levelKey = `audio_url_l${currentLevel}`;
  const url = currentQuote[levelKey] || currentQuote.audio_url || '';
  if (!url) { setPhase('ready'); return; }

  setPhase('playing');
  const fullUrl = url.startsWith('http') ? url : `${API}${url}`;
  if (audioEl) { audioEl.pause(); audioEl.src = ''; }
  audioEl = new Audio(fullUrl);
  audioEl.playbackRate = speed;
  // Clip to end_time_ms if using the full audio URL
  if (!currentQuote[levelKey] && chunk.end_time_ms > 0) {
    audioEl.ontimeupdate = () => {
      if (audioEl.currentTime >= chunk.end_time_ms / 1000) {
        audioEl.pause(); setPhase('ready');
      }
    };
  }
  audioEl.onended = () => setPhase('ready');
  audioEl.play().catch(() => setPhase('ready'));
}

function replayAudio() {
  if (!currentQuote) return;
  const levelKey = `audio_url_l${currentLevel}`;
  const url = currentQuote[levelKey] || currentQuote.audio_url || '';
  if (!url) return;
  if (audioEl) { audioEl.pause(); audioEl.currentTime = 0; audioEl.play().catch(() => {}); }
}

function onSpd() {
  speed = parseFloat(document.getElementById('spdSlider').value);
  document.getElementById('spdLbl').textContent = speed.toFixed(1) + 'x';
  if (audioEl) audioEl.playbackRate = speed;
}

// Recording
async function startRec() {
  try {
    const stream = await navigator.mediaDevices.getUserMedia({audio: true});
    recChunks = [];
    mediaRec = new MediaRecorder(stream);
    mediaRec.ondataavailable = e => { if (e.data.size > 0) recChunks.push(e.data); };
    mediaRec.start();
    setPhase('recording');
  } catch (e) {
    alert('Microphone access required');
  }
}

function restartRec() {
  if (mediaRec) {
    try { mediaRec.stream.getTracks().forEach(t => t.stop()); } catch(e){}
    mediaRec = null;
  }
  recChunks = [];
  startRec();
}

function toggleMute() {
  isMuted = !isMuted;
  if (audioEl) audioEl.volume = isMuted ? 0 : 1;
  document.getElementById('muteIco').textContent = isMuted ? '🔇' : '🔊';
  document.getElementById('muteLbl').textContent = isMuted ? 'MUTED' : 'SOUND';
}

async function stopRec() {
  if (!mediaRec) return;
  showWater();
  setPhase('analyzing');
  await new Promise(resolve => {
    mediaRec.onstop = resolve;
    mediaRec.stop();
    try { mediaRec.stream.getTracks().forEach(t => t.stop()); } catch(e){}
  });

  const userBlob = new Blob(recChunks, {type: 'audio/webm'});
  attempts++;

  const levelKey = `audio_url_l${currentLevel}`;
  const srcUrl = (currentQuote && (currentQuote[levelKey] || currentQuote.audio_url)) || '';
  const fd = new FormData();
  fd.append('user', userBlob, 'user.webm');
  if (srcUrl) {
    try {
      const full = srcUrl.startsWith('http') ? srcUrl : `${API}${srcUrl}`;
      const r = await fetch(full);
      fd.append('mimio', await r.blob(), 'mimio.mp3');
    } catch (e) {}
  }

  let score = 50;
  try {
    const r = await fetch(`${API}/harmony`, {
      method: 'POST', headers: {'Authorization': `Bearer ${token}`}, body: fd
    });
    const d = await r.json();
    score = typeof d.score === 'number' ? d.score : 50;
  } catch (e) {}

  // Score boost
  let disp = score;
  if (attempts === 2) disp = Math.min(99, score + 5);
  if (attempts >= 3) disp = Math.min(99, score + 10);

  hideWater();
  showResult(disp);

  const isFinal = currentLevel >= (currentQuote?.chunks?.length || 1);
  if (isFinal) {
    fetchFeedback(score);
    const done = JSON.parse(localStorage.getItem('mimio_done') || '[]');
    if (currentQuote && !done.includes(currentQuote.id)) {
      done.push(currentQuote.id);
      localStorage.setItem('mimio_done', JSON.stringify(done));
    }
  }
}

function showResult(disp) {
  showSec('result');
  document.getElementById('transBar').style.display = 'none';
  const color = disp >= 75 ? 'var(--green)' : disp >= 50 ? 'var(--orange)' : 'var(--red)';
  const el = document.getElementById('scoreNum');
  el.textContent = disp + '%'; el.style.color = color;
  const isFinal = currentLevel >= (currentQuote?.chunks?.length || 1);
  const passed = disp >= 75;
  const nb = document.getElementById('nextBtn');
  nb.style.display = (passed || isFinal) ? 'block' : 'none';
  nb.textContent = isFinal ? (passed ? '✓ COMPLETE!' : 'FINISH') : 'NEXT LEVEL →';
}

async function fetchFeedback(score) {
  const nat = localStorage.getItem('mimio_native') || 'EN';
  const chunk = currentQuote?.chunks[currentLevel - 1];
  try {
    const r = await fetch(`${API}/feedback`, {
      method: 'POST',
      headers: {'Content-Type':'application/json', 'Authorization': `Bearer ${token}`},
      body: JSON.stringify({
        language: lang, native_language: nat, score,
        attempt_count: attempts, target_text: chunk?.text || '', problem_words: []
      })
    });
    const d = await r.json();
    if (d.feedback) {
      document.getElementById('teachTxt').textContent = d.feedback;
      document.getElementById('teachCard').style.display = 'block';
    }
  } catch (e) {}
}

function tryAgain() {
  document.getElementById('teachCard').style.display = 'none';
  document.getElementById('teachTxt').textContent = '';
  playLevel();
}

function nextLevel() {
  attempts = 0;
  document.getElementById('teachCard').style.display = 'none';
  document.getElementById('teachTxt').textContent = '';
  if (currentLevel >= (currentQuote?.chunks?.length || 1)) {
    document.getElementById('nextBtn').textContent = 'CHOOSE NEXT QUOTE →';
    document.getElementById('nextBtn').onclick = () => {
      currentQuote = null;
      showSec('empty');
      document.getElementById('transBar').style.display = 'none';
      openSheet();
    };
    return;
  }
  currentLevel++;
  playLevel();
}

// ── SECTIONS & PHASES ────────────────────────────────────────────
