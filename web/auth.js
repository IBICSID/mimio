function showScreen(id) {
  ['sAuth','sIntro','sPractice'].forEach(s => {
    document.getElementById(s).style.display = s === id ? 'flex' : 'none';
  });
}

// ── AUTH ─────────────────────────────────────────────────────────
function setTab(m) {
  authMode = m;
  document.querySelectorAll('.tab').forEach((t,i) => {
    t.classList.toggle('on', (i===0&&m==='login')||(i===1&&m==='register'));
  });
  document.getElementById('aRegF').style.display = m === 'register' ? 'block' : 'none';
  document.getElementById('aBtn').textContent = m === 'login' ? 'LOGIN' : 'CREATE ACCOUNT';
}

async function doAuth() {
  const email = document.getElementById('aEmail').value.trim();
  const pw = document.getElementById('aPw').value;
  const errEl = document.getElementById('aErr');
  errEl.textContent = '';
  if (!email || !pw) { errEl.textContent = 'Email and password required'; return; }
  const btn = document.getElementById('aBtn');
  btn.textContent = '...'; btn.disabled = true;
  try {
    const body = {email, password: pw};
    if (authMode === 'register') {
      body.display_name = document.getElementById('aDname').value;
      body.native_language = document.getElementById('aNative').value;
    }
    const res = await fetch(`${API}/${authMode}`, {
      method: 'POST', headers: {'Content-Type':'application/json'}, body: JSON.stringify(body)
    });
    const data = await res.json();
    if (data.token) {
      token = data.token;
      localStorage.setItem('mimio_token', token);
      if (data.native_language) localStorage.setItem('mimio_native', data.native_language);
      fetch(`${API}/me`, {headers: {'Authorization': `Bearer ${token}`}})
        .then(r => r.json())
        .then(u => { if (u.native_language) localStorage.setItem('mimio_native', u.native_language); })
        .catch(() => {});
      const lc = parseInt(localStorage.getItem('mimio_login_count') || '0');
      localStorage.setItem('mimio_login_count', String(lc + 1));
      showIntro();
    } else {
      errEl.textContent = data.error || 'Authentication failed';
      btn.textContent = authMode === 'login' ? 'LOGIN' : 'CREATE ACCOUNT';
      btn.disabled = false;
    }
  } catch (e) {
    errEl.textContent = 'Connection error';
    btn.textContent = authMode === 'login' ? 'LOGIN' : 'CREATE ACCOUNT';
    btn.disabled = false;
  }
}

function doLogout() {
  token = '';
  localStorage.removeItem('mimio_token');
  window.location.reload();
}

// ── INTRO SEQUENCE ───────────────────────────────────────────────
