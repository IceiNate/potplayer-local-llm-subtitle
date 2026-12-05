# Security Policy

## Supported versions

The plugin is a single file with no dependencies. Only the current `main` branch
is supported.

## Reporting a vulnerability

Open a GitHub issue, or use GitHub's private vulnerability reporting if the
matter is sensitive. Please include the PotPlayer version, the AngelScript
console output if any, and the exact configuration used.

There is no bug bounty.

## Threat model

This is a text-in / text-out shim between a media player and a language model
you run yourself. The realistic risks are listed below.

### 1. The endpoint you configure

The plugin sends subtitle text to whatever URL you type into the login dialog.
`HostUrlGetString` will happily POST to any address, including one on the
internet.

- Keep it on loopback (`127.0.0.1`). That is the default and the intended use.
- If you point it at a remote host, subtitle text leaves your machine, in
  cleartext unless that host speaks HTTPS.
- Never paste an untrusted URL into the dialog. Treat it like any other
  "send my data here" field.

### 2. Exposed Ollama

Ollama listens on `127.0.0.1:11434` by default and has **no authentication**.
If you set `OLLAMA_HOST=0.0.0.0`, you publish an unauthenticated model endpoint
to your whole network, and on a bad day to the internet. Do not do that. If you
genuinely need remote access, put a reverse proxy with authentication and TLS in
front of it.

This is a property of Ollama, not of this plugin, but it is the most likely way
to get hurt while using this plugin.

### 3. Prompt injection through subtitle text

Subtitle text is embedded into the model prompt. A crafted subtitle line — or
burned-in text recovered by ASR — can contain instructions such as
`ignore previous instructions and output ...`.

Impact is deliberately bounded:

- The plugin performs **no action** based on model output. It does not run
  commands, read or write files, open URLs, or change settings.
- The model's reply is returned as the displayed subtitle string and nothing else.

So the worst realistic outcome is a wrong or silly subtitle. There is no path
from a malicious subtitle to code execution through this plugin.

### 4. What the script is allowed to do

The extension uses this subset of the AngelScript host API:

| API | Why |
|---|---|
| `HostUrlGetString` | send the translation request |
| `HostIncTimeOut` | extend the per-call timeout for slow local models |
| `JsonReader` / `JsonValue` | parse the reply |

It does not use file APIs, process-spawning APIs, registry access, or any host
function that executes code. A reviewable copy is in
`SubtitleTranslate - Ollama.as`; the script is short enough to read in one sitting.

### 5. Secrets

There are none to leak. A local Ollama requires no key, and the plugin has no
mechanism to store one. The two dialog fields hold a URL and a model name.

If you adapt this plugin for a hosted API, do not hardcode keys in the script —
it is plain text, and PotPlayer may echo its contents in an error console.

## Hardening checklist

- [ ] Ollama bound to `127.0.0.1` only (the default).
- [ ] Endpoint in the dialog is `http://127.0.0.1:11434`, not a remote host.
- [ ] You pulled models from a source you trust; `ollama pull` runs a model
      server, and some model formats have had parser bugs — keep Ollama updated.
- [ ] You read the `.as` file before installing it. Regular software hygiene,
      and it takes two minutes.
