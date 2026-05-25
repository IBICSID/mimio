// ── ONBOARDING ─────────────────────────────────────────
// First-time users only. Glove points at real UI elements.
// Sets mimio_onboarded flag when done. ~150 lines.

(function(){
  const s = document.createElement('style');
  s.textContent = `
    #sOnboard{position:fixed;inset:0;z-index:300;background:rgba(0,0,0,.82);
      display:none;flex-direction:column;align-items:center;justify-content:flex-end;}
    .ob-card{width:100%;background:#070B18;border-radius:24px 24px 0 0;
      border-top:1px solid rgba(201,164,76,.4);padding:28px 24px 48px;text-align:center;}
    .ob-dots{display:flex;gap:8px;justify-content:center;margin-bottom:20px;}
    .ob-dot{width:7px;height:7px;border-radius:50%;background:rgba(201,164,76,.2);transition:all .3s;}
    .ob-dot.on{background:#C9A44C;transform:scale(1.35);}
    .ob-icon{font-size:54px;display:block;margin-bottom:14px;}
    .ob-title{font-size:20px;font-weight:800;color:#C9A44C;letter-spacing:3px;
      margin-bottom:10px;font-family:'SF Mono',monospace;}
    .ob-desc{font-size:15px;color:rgba(255,255,255,.8);line-height:1.75;
      max-width:300px;margin:0 auto 24px;}
    .ob-next{width:100%;padding:16px;background:linear-gradient(135deg,#C9A44C,#A8833A);
      border:none;border-radius:14px;color:#070B18;font-size:15px;font-weight:800;
      cursor:pointer;letter-spacing:1px;margin-bottom:12px;font-family:'SF Mono',monospace;}
    .ob-skip{background:none;border:none;color:#475569;font-size:12px;
      cursor:pointer;font-family:'SF Mono',monospace;letter-spacing:1px;}
    #obGlove{position:fixed;font-size:40px;z-index:302;pointer-events:none;display:none;
      filter:drop-shadow(0 0 14px rgba(201,164,76,.7));
      animation:obFloat 1.1s ease-in-out infinite;}
    #obRing{position:fixed;z-index:301;pointer-events:none;display:none;
      width:66px;height:66px;border-radius:50%;
      border:2.5px solid rgba(201,164,76,.7);
      animation:obPulse 1.1s ease-out infinite;}
    @keyframes obFloat{0%,100%{transform:translateY(0) rotate(-20deg);}
      50%{transform:translateY(-12px) rotate(-20deg);}}
    @keyframes obPulse{0%{transform:scale(.5);opacity:1;}100%{transform:scale(2);opacity:0;}}
  `;
  document.head.appendChild(s);
})();

const OB_STEPS = [
  { icon:'🎭', title:'WELCOME TO MIMIO',
    desc:'Your AI language coach — cloned in your own voice. Here\'s how it works in 4 steps.',
    target:null },
  { icon:'❝',  title:'CHOOSE A QUOTE',
    desc:'Tap the Quotes button to pick a phrase. Short, medium, or long — your call.',
    target:'.q-btn' },
  { icon:'♪',  title:'LISTEN TO YOUR COACH',
    desc:'Your AI voice plays the quote aloud. Focus on the rhythm and the sound — you\'ll repeat it back.',
    target:null },
  { icon:'🎤', title:'RECORD YOURSELF',
    desc:'When the green mic pulses — that\'s your turn. Say the quote out loud.',
    target:'.mic-btn' },
  { icon:'📈', title:'LEVEL UP',
    desc:'Score 75%+ to unlock the next sentence. Build the whole quote one level at a time.',
    target:null }
];

let obStep = 0;

function showOnboarding() {
  document.getElementById('sAuth').style.display    = 'none';
  document.getElementById('sIntro').style.display   = 'none';
  document.getElementById('sPractice').style.display = 'flex';
  document.getElementById('sOnboard').style.display  = 'flex';
  obStep = 0;
  _obRender();
}

function _obRender() {
  const step   = OB_STEPS[obStep];
  const isLast = obStep === OB_STEPS.length - 1;
  document.getElementById('obIcon').textContent  = step.icon;
  document.getElementById('obTitle').textContent = step.title;
  document.getElementById('obDesc').textContent  = step.desc;
  document.getElementById('obNext').textContent  = isLast ? 'START PRACTICING 🎤' : 'NEXT →';
  document.querySelectorAll('.ob-dot').forEach((d, i) => {
    d.classList.toggle('on', i === obStep);
  });
  const glove = document.getElementById('obGlove');
  const ring  = document.getElementById('obRing');
  if (step.target) {
    const el = document.querySelector(step.target);
    if (el) {
      const r  = el.getBoundingClientRect();
      const cx = r.left + r.width  / 2;
      const cy = r.top  + r.height / 2;
      glove.style.left = (cx - 14) + 'px';
      glove.style.top  = (cy - 46) + 'px';
      ring.style.left  = (cx - 33) + 'px';
      ring.style.top   = (cy - 33) + 'px';
      glove.style.display = 'block';
      ring.style.display  = 'block';
      return;
    }
  }
  glove.style.display = 'none';
  ring.style.display  = 'none';
}

function obNextStep() {
  obStep++;
  if (obStep >= OB_STEPS.length) { _obFinish(); return; }
  _obRender();
}

function _obFinish() {
  localStorage.setItem('mimio_onboarded', '1');
  document.getElementById('sOnboard').style.display  = 'none';
  document.getElementById('obGlove').style.display   = 'none';
  document.getElementById('obRing').style.display    = 'none';
  openSheet();
}
