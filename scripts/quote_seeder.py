import os, re, json, time, requests, psycopg2, psycopg2.extras
from openai import OpenAI
from pathlib import Path

COACH_DB = "postgresql://coachuser:coachpass123@localhost/coachdb"
DEEPSEEK_KEY = os.environ.get('DEEPSEEK_API_KEY','')
EL_KEY = os.environ.get('ELEVENLABS_API_KEY','')
VOICE = os.environ.get('ELEVEN_VOICE_CHRIS','')
AUDIO_DIR = Path('/root/apps/coach/mimio_audio')

deepseek = OpenAI(api_key=DEEPSEEK_KEY, base_url='https://api.deepseek.com')

# 12 quotes with pre-split chunks (4 levels each)
QUOTES = [
    {
        "id": "wittgenstein_limits",
        "author": "Ludwig Wittgenstein",
        "tier": "short",
        "en": "The limits of my language mean the limits of my world.",
        "chunks_en": [
            "The limits",
            "The limits of my language",
            "The limits of my language mean",
            "The limits of my language mean the limits of my world."
        ]
    },
    {
        "id": "bacon_knowledge",
        "author": "Roger Bacon",
        "tier": "short",
        "en": "Knowledge of languages is the doorway to wisdom.",
        "chunks_en": [
            "Knowledge of languages",
            "Knowledge of languages is the doorway",
            "Knowledge of languages is the doorway to wisdom.",
            "Knowledge of languages is the doorway to wisdom."
        ]
    },
    {
        "id": "angelou_diversity",
        "author": "Maya Angelou",
        "tier": "short",
        "en": "In diversity there is beauty and there is strength.",
        "chunks_en": [
            "In diversity",
            "In diversity there is beauty",
            "In diversity there is beauty and there is strength.",
            "In diversity there is beauty and there is strength."
        ]
    },
    {
        "id": "keller_tolerance",
        "author": "Helen Keller",
        "tier": "short",
        "en": "The greatest result of education is tolerance.",
        "chunks_en": [
            "The greatest result",
            "The greatest result of education",
            "The greatest result of education is tolerance.",
            "The greatest result of education is tolerance."
        ]
    },
    {
        "id": "einstein_speak",
        "author": "Albert Einstein",
        "tier": "medium",
        "en": "I speak to everyone in the same way, whether he is the garbage man or the president of the university.",
        "chunks_en": [
            "I speak to everyone",
            "I speak to everyone in the same way,",
            "I speak to everyone in the same way, whether he is the garbage man",
            "I speak to everyone in the same way, whether he is the garbage man or the president of the university."
        ]
    },
    {
        "id": "gandhi_culture",
        "author": "Mahatma Gandhi",
        "tier": "medium",
        "en": "No culture can live if it attempts to be exclusive.",
        "chunks_en": [
            "No culture can live",
            "No culture can live if it attempts",
            "No culture can live if it attempts to be exclusive.",
            "No culture can live if it attempts to be exclusive."
        ]
    },
    {
        "id": "twain_kindness",
        "author": "Mark Twain",
        "tier": "medium",
        "en": "Kindness is a language which the deaf can hear and the blind can see.",
        "chunks_en": [
            "Kindness is a language",
            "Kindness is a language which the deaf can hear",
            "Kindness is a language which the deaf can hear and the blind can see.",
            "Kindness is a language which the deaf can hear and the blind can see."
        ]
    },
    {
        "id": "twain_travel",
        "author": "Mark Twain",
        "tier": "medium",
        "en": "Travel is fatal to prejudice, bigotry, and narrow-mindedness.",
        "chunks_en": [
            "Travel is fatal",
            "Travel is fatal to prejudice,",
            "Travel is fatal to prejudice, bigotry, and narrow-mindedness.",
            "Travel is fatal to prejudice, bigotry, and narrow-mindedness."
        ]
    },
    {
        "id": "mandela_heart",
        "author": "Nelson Mandela",
        "tier": "long",
        "en": "If you talk to a man in a language he understands, that goes to his head. If you talk to him in his own language, that goes to his heart.",
        "chunks_en": [
            "If you talk to a man",
            "If you talk to a man in a language he understands,",
            "If you talk to a man in a language he understands, that goes to his head.",
            "If you talk to a man in a language he understands, that goes to his head. If you talk to him in his own language, that goes to his heart."
        ]
    },
    {
        "id": "angelou_tapestry",
        "author": "Maya Angelou",
        "tier": "long",
        "en": "We all should know that diversity makes for a rich tapestry, and we must understand that all the threads of the tapestry are equal in value.",
        "chunks_en": [
            "We all should know that diversity",
            "We all should know that diversity makes for a rich tapestry,",
            "We all should know that diversity makes for a rich tapestry, and we must understand",
            "We all should know that diversity makes for a rich tapestry, and we must understand that all the threads of the tapestry are equal in value."
        ]
    },
    {
        "id": "annan_human",
        "author": "Kofi Annan",
        "tier": "long",
        "en": "We may have different religions, different languages, different colored skin, but we all belong to one human race.",
        "chunks_en": [
            "We may have different religions,",
            "We may have different religions, different languages, different colored skin,",
            "We may have different religions, different languages, different colored skin, but we all belong",
            "We may have different religions, different languages, different colored skin, but we all belong to one human race."
        ]
    },
    {
        "id": "einstein_peace",
        "author": "Albert Einstein",
        "tier": "long",
        "en": "Peace cannot be kept by force; it can only be achieved by understanding.",
        "chunks_en": [
            "Peace cannot be kept",
            "Peace cannot be kept by force;",
            "Peace cannot be kept by force; it can only be achieved",
            "Peace cannot be kept by force; it can only be achieved by understanding."
        ]
    },
]

LANGUAGES = ["EN", "FR", "ES", "PT", "IT", "RO", "LA"]
LANG_NAMES = {"EN":"English","FR":"French","ES":"Spanish","PT":"Portuguese","IT":"Italian","RO":"Romanian","LA":"Latin"}
LANG_CODES = {"EN":"en","FR":"fr","ES":"es","PT":"pt","IT":"it","RO":"ro","LA":"la"}

def translate_chunks(chunks, target_lang):
    if target_lang == "EN":
        return chunks
    lang_name = LANG_NAMES[target_lang]
    system = f"Translate these text chunks into {lang_name}. Return ONLY the translations, one per line, in the same order. Preserve the progressive nature — each line builds on the previous. No numbering, no extra text."
    user_msg = "\n".join(chunks)
    r = deepseek.chat.completions.create(
        model='deepseek-chat', max_tokens=400,
        messages=[{'role':'system','content':system},{'role':'user','content':user_msg}]
    )
    lines = [l.strip() for l in r.choices[0].message.content.strip().splitlines() if l.strip()]
    # Ensure we have 4 lines
    while len(lines) < 4:
        lines.append(lines[-1] if lines else chunks[-1])
    return lines[:4]

def generate_audio(text, language):
    lang_code = LANG_CODES.get(language, 'en')
    model_id = 'eleven_turbo_v2_5' if language == 'EN' else 'eleven_multilingual_v2'
    payload = {
        'text': text,
        'model_id': model_id,
        'voice_settings': {'stability':0.75,'similarity_boost':0.85,'style':0.0,'use_speaker_boost':True}
    }
    if language != 'EN':
        payload['language_code'] = lang_code
    r = requests.post(
        f'https://api.elevenlabs.io/v1/text-to-speech/{VOICE}',
        headers={'xi-api-key': EL_KEY, 'Content-Type': 'application/json'},
        json=payload, timeout=60
    )
    if r.status_code == 200:
        fname = f"quote_{int(time.time()*1000)}.mp3"
        fpath = AUDIO_DIR / fname
        fpath.write_bytes(r.content)
        return f"/audio/{fname}", str(fpath)
    return "", None

def get_whisper_timestamps(audio_path, chunks):
    try:
        import whisper as _whisper
        model = _whisper.load_model("base")
        result = model.transcribe(audio_path, word_timestamps=True)
        all_words = []
        for seg in result.get("segments", []):
            for w in seg.get("words", []):
                all_words.append({"word": w["word"].strip(), "end": w["end"]})
        
        end_times = []
        w_idx = 0
        for chunk in chunks:
            word_count = len(chunk.split())
            if w_idx + word_count <= len(all_words):
                end_ms = int(all_words[w_idx + word_count - 1]["end"] * 1000)
            elif all_words:
                end_ms = int(all_words[-1]["end"] * 1000)
            else:
                end_ms = 0
            end_times.append(end_ms)
            w_idx += word_count
        return end_times
    except Exception as e:
        print(f"Whisper error: {e}")
        # Estimate based on word count
        total_words = len(chunks[-1].split())
        end_times = []
        w_idx = 0
        for chunk in chunks:
            w_idx += len(chunk.split())
            end_times.append(int((w_idx / total_words) * 8000))
        return end_times

def ensure_quote_table(conn):
    cur = conn.cursor()
    cur.execute("""
        CREATE TABLE IF NOT EXISTS quote_scripts (
            id SERIAL PRIMARY KEY,
            quote_id TEXT,
            author TEXT,
            tier TEXT,
            language TEXT,
            chunks JSONB,
            audio_url TEXT,
            teaching_notes JSONB DEFAULT '{}'::jsonb,
            created_at TIMESTAMPTZ DEFAULT NOW(),
            UNIQUE(quote_id, language)
        )
    """)
    conn.commit()

conn = psycopg2.connect(COACH_DB)
ensure_quote_table(conn)

for quote in QUOTES:
    for lang in LANGUAGES:
        cur = conn.cursor()
        cur.execute("SELECT id FROM quote_scripts WHERE quote_id = %s AND language = %s", (quote['id'], lang))
        if cur.fetchone():
            print(f"Skip {quote['id']} {lang} — already seeded")
            continue

        print(f"\nProcessing {quote['id']} in {lang}...")
        
        # Translate chunks
        translated = translate_chunks(quote['chunks_en'], lang)
        print(f"  Translated: {translated[0][:40]}...")
        
        # Generate audio for full quote (last chunk)
        audio_url, audio_path = generate_audio(translated[-1], lang)
        print(f"  Audio: {audio_url or 'FAILED'}")
        
        # Get timestamps
        end_times = []
        if audio_path:
            end_times = get_whisper_timestamps(audio_path, translated)
            print(f"  Timestamps: {end_times}")
        else:
            end_times = [2000, 4000, 6000, 8000]
        
        # Build chunks array with timestamps
        chunks_data = []
        for i, (chunk, end_ms) in enumerate(zip(translated, end_times)):
            chunks_data.append({
                "text": chunk,
                "level": i + 1,
                "end_time_ms": end_ms,
                "is_final": i == len(translated) - 1
            })
        
        # Store in DB
        cur2 = conn.cursor()
        cur2.execute("""
            INSERT INTO quote_scripts (quote_id, author, tier, language, chunks, audio_url)
            VALUES (%s, %s, %s, %s, %s::jsonb, %s)
            ON CONFLICT (quote_id, language) DO UPDATE
            SET chunks = EXCLUDED.chunks, audio_url = EXCLUDED.audio_url
        """, (quote['id'], quote['author'], quote['tier'], lang, json.dumps(chunks_data), audio_url))
        conn.commit()
        print(f"  ✓ Saved {quote['id']} {lang}")
        
        time.sleep(1)  # Rate limiting

conn.close()
print("\n\nAll quotes seeded!")
