# MIMIO CLASSIC — PROJECT CONTEXT

## Stack
- iOS SwiftUI at ~/Documents/MimioClassic/Mimio/
- Flask backend at /root/apps/coach/coach.py on root@187.124.152.134
- Postgres via $COACH_DB
- ElevenLabs TTS, Whisper transcription, DeepSeek LLM
- Device: 00008120-001E3DE02232201E

## The ONE audio architecture (critical)
- /scripts/generate makes ONE ElevenLabs call for full 10-sentence script
- Returns one audio_url + sentences array with end_time_ms per sentence
- Level N plays audio_url from 0 to allSentences[N-1].end_time_ms
- NEXT LEVEL never makes API calls — just extends playback stop time
- No per-sentence audio files ever

## Core flow
Landing → Scripts sheet (tap pre-seeded card) → Practice loop
Practice: LISTEN (plays to end_time_ms) → YOUR TURN → RECORD → ANALYZE → FEEDBACK → NEXT LEVEL
Level N shows sentences 1 through N stacked, plays audio 0 to end_time_ms[N-1]

## Scoring
- Attempt 1: real score
- Attempt 2: score +5 display only
- Attempt 3: score +10 display only, skip button appears
- 75%+ to advance

## Feedback tone
- Attempt 1: honest, specific to problem words
- Attempt 2: encouraging, one small note
- Attempt 3: very positive regardless

## No spinners ever
- Water drain quote card (8 sec fixed) for any loading state
- Quotes hardcoded in 7 languages

## Current bug being fixed
Level 2 has no audio because old code made per-sentence ElevenLabs calls.
Fix in progress: one audio file, Whisper timestamps, slice by end_time_ms.
