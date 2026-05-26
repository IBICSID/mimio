const API = 'https://coach.cubecast.app';

const LOAD_QUOTES = [
  {t:"If you talk to a man in his language, that goes to his heart.",a:"Nelson Mandela"},
  {t:"The limits of my language mean the limits of my world.",a:"Wittgenstein"},
  {t:"A different language is a different vision of life.",a:"Federico Fellini"},
  {t:"You live a new life for every new language you speak.",a:"Czech Proverb"},
  {t:"Knowledge of languages is the doorway to wisdom.",a:"Roger Bacon"},
  {t:"One language sets you in a corridor for life. Two languages open every door along the way.",a:"Frank Smith"},
];

const INTRO_QUOTES = [
  {text:"The limits of my language mean the limits of my world.",author:"Ludwig Wittgenstein"},
  {text:"Knowledge of languages is the doorway to wisdom.",author:"Roger Bacon"},
  {text:"In diversity there is beauty and there is strength.",author:"Maya Angelou"},
  {text:"The highest result of education is tolerance.",author:"Helen Keller"},
  {text:"The most important thing in communication is hearing what isn't said.",author:"Albert Einstein"},
  {text:"A nation's culture resides in the hearts and soul of its people.",author:"Mahatma Gandhi"},
  {text:"Kindness is the language which the deaf can hear and the blind can see.",author:"Mark Twain"},
  {text:"Travel is fatal to prejudice, bigotry, and narrow-mindedness.",author:"Mark Twain"},
  {text:"If you talk to a man in a language he understands, that goes to his head. If you talk to him in his language, that goes to his heart.",author:"Nelson Mandela"},
  {text:"We all should know that diversity makes for a rich tapestry, and all threads of the tapestry are equal in value.",author:"Maya Angelou"},
  {text:"Language is the road map of a culture. It tells you where its people come from and where they are going.",author:"Kofi Annan"},
  {text:"Peace cannot be kept by force; it can only be achieved by understanding.",author:"Albert Einstein"},
];

let token = localStorage.getItem('mimio_token') || '';
let authMode = 'login';
let lang = 'EN';
let speed = 1.0;
let isMuted = false;
let attempts = 0;
let currentQuote = null;
let currentLevel = 1;
let audioEl = null;
let mediaRec = null;
let recChunks = [];
let allQuotes = [];

// ── INIT ─────────────────────────────────────────────────────────
window.addEventListener('load', () => {
  if (token) {
    const lc = parseInt(localStorage.getItem('mimio_login_count') || '0');
    localStorage.setItem('mimio_login_count', String(lc + 1));
    document.getElementById('sLangSelect').style.display = 'flex';
    loadProgress();
    document.getElementById('sAuth').style.display = 'none';
  } else {
    showScreen('sAuth');
  }
});

// ── PROGRESS ──────────────────────────────────────────
async function loadProgress() {
  try {
    const r = await fetch(`${API}/progress`, {
      headers: {'Authorization': `Bearer ${token}`}
    });
    const d = await r.json();
    if (d.completed) {
      localStorage.setItem('mimio_done_server', JSON.stringify(d.completed));
    }
  } catch(e) {}
}

function getDoneLang(language) {
  try {
    const all = JSON.parse(localStorage.getItem('mimio_done_server') || '{}');
    return all[language] || [];
  } catch(e) { return []; }
}

async function markQuoteDone(quoteId) {
  try {
    const r = await fetch(`${API}/progress/complete`, {
      method: 'POST',
      headers: {'Content-Type':'application/json', 'Authorization': `Bearer ${token}`},
      body: JSON.stringify({language: lang, quote_id: quoteId})
    });
    const d = await r.json();
    if (d.completed) localStorage.setItem('mimio_done_server', JSON.stringify(d.completed));
  } catch(e) {}
}

let _progressLoaded = false;
async function ensureProgress() {
  if (_progressLoaded) return;
  await loadProgress();
  _progressLoaded = true;
}
