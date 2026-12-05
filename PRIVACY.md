# Privacy Policy

This project is a single AngelScript file that runs inside PotPlayer. It has no
installer, no background process, no account system, and no server component.

## What this project collects

**Nothing.**

- No analytics, no telemetry, no crash reporting.
- No update checks — the plugin never contacts GitHub or any address other than
  the one you configure.
- No account, no key, no registration.
- No usage statistics of any kind.

There is no author-operated server to receive data, so there is nothing to send.

## What is processed at runtime

For every subtitle line PotPlayer shows, the plugin:

1. reads that line of text, the source language code, and the target language code;
2. builds a JSON request containing them plus a translation prompt;
3. POSTs that request to the URL you configured;
4. reads the translated text back and returns it to PotPlayer.

That is the entire data flow.

### Where that data goes

The default endpoint is `http://127.0.0.1:11434`, which is a loopback address.
Traffic to it **never leaves your machine** — it is delivered to the Ollama
process running on the same computer.

If you change the URL to a remote host, then the subtitle text, the language
codes and the model name are transmitted to that host. Nobody in this project
operates such a host, so that would be a server you chose yourself. The plugin
uses plain HTTP by default; if you point it at a non-loopback address without
TLS, the text crosses the network unencrypted.

**You control the endpoint. Whatever privacy properties your endpoint has are
the privacy properties of this plugin.**

## Data kept in memory

The optional context feature keeps the **last three** translated line pairs in
memory, so that character names and honorifics stay consistent. This buffer:

- lives only in process memory, never written to disk;
- is truncated to 300 characters per line;
- is cleared when you log out of the plugin (`ServerLogout`) and when PotPlayer exits.

## Data on disk

The plugin writes **no files at all**. It has no configuration file, no cache,
no log. Every setting lives in the script itself or in the AngelScript globals
for the session.

Note that PotPlayer itself may remember the values typed into an extension's
login dialog — that behaviour belongs to PotPlayer and its own registry entries
under `HKCU\Software\Daum\PotPlayer*`, not to this project. Those fields contain
only a URL and a model name, never a secret, because a local Ollama needs no
credentials.

## Third parties

None. This project contacts no third-party service, ships no SDK, includes no
trackers, and bundles no model weights.

## Children / sensitive data

The plugin processes whatever subtitle text is on screen. It does not classify,
retain or transmit that text anywhere except the endpoint you configured.

## Changes

Any change to this policy will be committed to this repository, so its full
history is public.

## Contact

Open an issue on this repository.
