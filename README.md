# PotPlayer Local LLM Subtitle

An AngelScript extension for [PotPlayer](https://potplayer.daum.net/) that translates subtitles with a **local LLM served by [Ollama](https://ollama.com/)**.

No cloud API, no account, no key. The subtitle text goes from PotPlayer to `127.0.0.1` and comes back translated.

```
PotPlayer built-in Whisper ASR (whisper.cpp)  ──►  source subtitle line
                                                        │
                                                        ▼
                              SubtitleTranslate - Ollama.as  (this repo)
                                                        │  HTTP POST /api/generate
                                                        ▼
                                            Ollama  →  local model  →  translated line
```

PotPlayer already ships a local speech recogniser (whisper.cpp, CPU and Vulkan builds) and a set of cloud-only translation plugins. This plugin fills the gap: **local ASR + local translation**, nothing leaves the machine.

---

## Requirements

| Item | Notes |
|---|---|
| PotPlayer | Any recent build with AngelScript subtitle plugins. Developed and compiled against **26.10.21**. |
| Ollama | Running locally on `http://127.0.0.1:11434`. |
| A model | **Must not be a reasoning/thinking model** — see [Choosing a model](#choosing-a-model). |
| GPU | Optional but strongly recommended. A 7B Q4 model needs ~5 GB of VRAM to stay fully on the GPU. |

---

## Install

### 1. Get a model

```bash
ollama pull qwen2.5:7b
```

### 2. Keep the model warm

A cold load takes ~10 seconds, which is unusable for subtitles. Load it once and let `keep_alive` hold it:

```bash
ollama run qwen2.5:7b        # leave it running, or send any request once
```

The plugin already sends `keep_alive: "30m"` on every request, so one warm-up keeps it resident for the session.

### 3. Copy the plugin

Put `SubtitleTranslate - Ollama.as` into the subtitle translation folder of your PotPlayer installation:

```
<PotPlayer install dir>\Extension\Subtitle\Translate\
```

Typical locations:

- `C:\Program Files\Daum\PotPlayer\Extension\Subtitle\Translate\`
- `C:\Program Files (x86)\DAUM\PotPlayer\Extension\Subtitle\Translate\`

Restart PotPlayer afterwards — extensions are enumerated at startup.

### 4. Turn it on

1. Start playback of something with a subtitle track (or enable PotPlayer's live caption generation first).
2. Right-click → **Subtitles** → **Subtitle translation** → **Ollama Local LLM**
   (Chinese UI: 右键 → 字幕 → 字幕翻译 → Ollama Local LLM)
3. The login dialog has two fields:

   | Field | Meaning | Default if empty |
   |---|---|---|
   | User | Ollama base URL | `http://127.0.0.1:11434` |
   | Password | Model name | `qwen2.5:7b` |

4. Pick a target language in the same menu. The source language can stay on auto-detect.

The translated line replaces the subtitle text. To see both, enable a second subtitle track or use PotPlayer's dual-subtitle options.

---

## Configuration

Everything is edited in the plugin file itself, at the top:

```angelscript
string g_BaseUrl    = "http://127.0.0.1:11434";
string g_Model      = "qwen2.5:7b";
int    g_NumCtx     = 2048;    // context window
int    g_NumPredict = 120;     // max output tokens per line
bool   g_Context    = true;    // feed previous lines back for coherence
const int MAX_RECENT    = 3;   // how many previous lines to keep
const int MAX_CTX_CHARS = 300; // truncation per stored line
```

`g_Context` is what keeps character names and honorifics consistent across lines. It costs a few extra prompt tokens per request. Turn it off if you are chasing the last few milliseconds.

The login dialog overrides `g_BaseUrl` and `g_Model` at runtime; the file values are the fallbacks.

---

## Choosing a model

**Do not use a thinking model.** `qwen3:*` and similar always emit a reasoning block before the answer. With a subtitle-sized token budget the budget is consumed by `Okay, so I need to translate this Japanese subtitle...` and the actual translation never arrives, so the plugin returns an empty string and no subtitle is shown.

Measured on this machine (RTX 4090 Laptop, Q4_K_M, warm model, one short line per request):

| Model | Warm latency per line | Verdict |
|---|---|---|
| `qwen2.5:7b` | 149–464 ms | Works. Recommended baseline. |
| `qwen3:4b` | 566–1240 ms | **Unusable** — reasoning text fills the budget, no translation returned. |

Rules of thumb:

- 7B–8B non-reasoning models are the sweet spot for subtitle latency.
- Below 4B the translation quality drops off fast, especially for Japanese and Korean.
- If the model does not fit in VRAM, layers spill to the CPU and latency jumps from hundreds of milliseconds to tens of seconds. Check `ollama ps` — the `size_vram` value should equal `size`.
- Ollama's default context (often 4096) is fine; lowering `g_NumCtx` to 2048 reduces memory pressure on small cards.

---

## How it works

For each subtitle line the plugin builds one prompt and POSTs it to `/api/generate`:

```json
{
  "model": "qwen2.5:7b",
  "prompt": "You are a professional film/TV subtitle translator. ...",
  "stream": false,
  "think": false,
  "keep_alive": "30m",
  "options": { "temperature": 0.2, "top_p": 0.9, "num_predict": 120, "num_ctx": 2048 }
}
```

It reads the `response` field from the JSON reply, collapses whitespace, and returns it to PotPlayer. `HostIncTimeOut(30000)` extends the host timeout for the call, because PotPlayer's default timeout is shorter than a cold model load.

Things it deliberately does not do: no retries, no queueing, no batching. A slow translation is dropped rather than shown late, which is the right trade-off for subtitles.

---

## Troubleshooting

**Nothing happens at all.**
Check that the plugin appears in the *Subtitle translation* submenu. If it is missing, the file is in the wrong folder or PotPlayer was not restarted.

**A console window appears when PotPlayer starts, full of `ERR :` lines.**
That is PotPlayer's AngelScript compiler console. The plugin does not compile. Copy the first error line — it usually points at the exact row and column. Any edit that introduces a reserved word (`in`, `out`, `inout`, `void`, …) as an identifier will fail this way.

**Subtitles translate to empty strings.**
Usually a thinking model burning the token budget (see above), or Ollama not reachable. Verify by hand:

```bash
curl http://127.0.0.1:11434/api/generate -d '{
  "model": "qwen2.5:7b", "prompt": "Translate to Chinese: I knew it.",
  "stream": false, "options": {"num_predict": 64}
}'
```

**First line takes ~10 seconds, later lines are fast.**
The model was cold. Warm it up first; `keep_alive` keeps it loaded afterwards.

**Translation quality is poor on Japanese/Korean.**
Most small models are English-centric. A larger model, or a model tuned for the language pair, helps more than prompt tweaks. The prompt is deliberately strict (`output only the translation`) because small models happily add pinyin, romaji, quotes and explanations.

**`out of memory` / `size_vram` much smaller than `size` in `ollama ps`.**
The model does not fit in VRAM. Free the GPU, use a smaller quantisation, or accept CPU speed (not viable for realtime subtitles).

---

## Status

Early but working. What has been verified:

- The script compiles cleanly against PotPlayer 26.10.21's AngelScript host (a successful compile produces no console window).
- The exact HTTP request shape was validated against Ollama separately, including latency numbers above.

End-to-end verification with a live subtitle track inside PotPlayer is still being confirmed. If you hit a problem, please open an issue with the console output and your PotPlayer version.

---

## Compatibility notes

- PotPlayer's speech recognition is a bundled **whisper.cpp** build, exposed either in-process (CPU/Vulkan DLLs) or as an external `main64.exe`. This plugin is not involved in ASR at all — it only receives whatever line PotPlayer produces, whether that came from ASR or from a subtitle file.
- The plugin uses only `HostUrlGetString`, `HostIncTimeOut` and the JSON reader from the AngelScript host API. No file, process or network APIs beyond that.

---

## License

MIT — see [LICENSE](LICENSE).

Documents that ship with this project:

- [PRIVACY.md](PRIVACY.md) — exactly what data is processed and where it goes
- [SECURITY.md](SECURITY.md) — threat model and hardening checklist
- [LEGAL.md](LEGAL.md) — intended use, affiliation, model licensing

This project is not affiliated with, endorsed by, or supported by PotPlayer, Daum, Kakao, or Ollama.
