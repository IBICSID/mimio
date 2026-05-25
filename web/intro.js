function showIntro() {
  const loginCount = parseInt(localStorage.getItem('mimio_login_count') || '1');
  const qIdx = Math.floor(loginCount / 3) % 12;
  const iq = INTRO_QUOTES[qIdx];
  const displayTime = Math.max(4000, iq.text.split(' ').length * 400);

  document.getElementById('iqText').textContent = iq.text;
  document.getElementById('iqAttr').textContent = '— ' + iq.author;

  const intro = document.getElementById('sIntro');
  const card1 = document.getElementById('card1');
  const card2 = document.getElementById('card2');
  const dl = document.getElementById('doorL');
  const dr = document.getElementById('doorR');

  intro.style.display = 'flex';
  document.getElementById('sAuth').style.display = 'none';
  document.getElementById('sPractice').style.display = 'none';

  // Doors start open, card1 hidden (will fade in)
  dl.style.transition = 'none'; dr.style.transition = 'none';
  dl.style.transform = 'translateX(-100%)'; dr.style.transform = 'translateX(100%)';
  card1.style.opacity = '0';
  card1.style.display = 'block';
  card2.style.display = 'none';
  card2.style.opacity = '0';

  // Fade card1 in
  requestAnimationFrame(() => requestAnimationFrame(() => { card1.style.opacity = '1'; }));

  // t=1800: slam doors shut
  setTimeout(() => {
    dl.style.transition = 'transform .5s cubic-bezier(.4,0,.2,1)';
    dr.style.transition = 'transform .5s cubic-bezier(.4,0,.2,1)';
    dl.style.transform = 'translateX(0)';
    dr.style.transform = 'translateX(0)';
    setTimeout(() => spawnPetals(), 200);
  }, 1800);

  // t=2400: swap to card2, open doors slowly
  setTimeout(() => {
    card1.style.opacity = '0';
    setTimeout(() => { card1.style.display = 'none'; }, 400);
    card2.style.display = 'block';
    setTimeout(() => { card2.style.opacity = '1'; }, 50);
    // Open doors slowly (1.8s)
    dl.style.transition = 'transform 1.8s cubic-bezier(.4,0,.2,1)';
    dr.style.transition = 'transform 1.8s cubic-bezier(.4,0,.2,1)';
    dl.style.transform = 'translateX(-100%)';
    dr.style.transform = 'translateX(100%)';
  }, 2400);

  // Slide after doors fully open (t=4200) AND displayTime (from t=2400)
  const slideAt = Math.max(4200, 2400 + displayTime);
  setTimeout(() => {
    doSlideIn(() => { setTimeout(() => openSheet(), 400); });
  }, slideAt);
}

function doSlideIn(onDone) {
  const intro = document.getElementById('sIntro');
  const practice = document.getElementById('sPractice');
  practice.style.display = 'flex';
  practice.style.transform = 'translateX(100%)';
  practice.style.transition = 'none';
  requestAnimationFrame(() => requestAnimationFrame(() => {
    practice.style.transition = 'transform .5s ease';
    intro.style.transition = 'transform .5s ease';
    practice.style.transform = 'translateX(0)';
    intro.style.transform = 'translateX(-100%)';
    setTimeout(() => {
      intro.style.display = 'none';
      intro.style.transform = '';
      intro.style.transition = '';
      practice.style.transform = '';
      practice.style.transition = '';
      if (onDone) onDone();
    }, 500);
  }));
}

function spawnPetals() {
  const wrap = document.getElementById('petalsWrap');
  const petals = ['❄️','🌸','✦','❋','✿','❝'];
  for (let i = 0; i < 20; i++) {
    setTimeout(() => {
      const p = document.createElement('div');
      p.className = 'petal';
      p.textContent = petals[Math.floor(Math.random() * petals.length)];
      p.style.left = Math.random() * 100 + '%';
      p.style.fontSize = (12 + Math.random() * 20) + 'px';
      p.style.animationDuration = (1 + Math.random() * 2) + 's';
      wrap.appendChild(p);
      setTimeout(() => p.remove(), 3000);
    }, i * 80);
  }
}

// ── LANGUAGE ─────────────────────────────────────────────────────
