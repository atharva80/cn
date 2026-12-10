# cn

One-shot prompt wrapper around [Pi](https://pi.dev). No API key to install or
paste: it reuses the Command Code key that omp already stores locally.

```sh
cn "explain what a TTL means in DNS"
```

```
A TTL (time to live) is how long a DNS resolver may cache a record before
asking the authoritative server again.
```

## Install

```sh
git clone https://github.com/atharva80/cn.git
cd cn
sudo bash install.sh
```

No key prompt, no exports, no config edits. The installer reads the Command
Code key omp already stored and proves it with one smoke test.

That is the whole setup. The installer:

- puts `cn` in `/usr/local/bin`,
- checks for `pi`, and installs it with the official pi.dev installer if missing,
- finds your Command Code key, or provisions the embedded fallback on a blank
  machine, then runs one smoke test.

## Key handling

`cn` resolves the key on every run, in this order:

1. `CN_API_KEY` or `COMMANDCODE_API_KEY`, if set.
2. The newest `commandcode` API key in `~/.omp/agent/agent.db` (omp's store).
   This is the normal path: log in or refresh in omp, and `cn` follows.
3. `pi auth print-api-key --provider commandcode`.
4. A short-lived seed embedded in `install.sh`. The installer decodes it and
   writes it to `~/.pi/agent/auth.json`, only when 1–3 are unavailable. That is
   the blank-machine case.

On a machine with omp, the key is never copied. It is read per run and passed
to `pi --api-key` for that one request. On a blank machine, the installer
provisions the embedded seed once; `cn` then uses Pi's auth store.

## Usage

```sh
cn "what is a CSRF token?"
cn "write a one-line sed to strip comments"
echo "summarize this" | cn
cn < prompt.txt
```

Without arguments, `cn` reads the prompt from stdin. Output is streamed to
stdout, one answer per invocation; there is no session or chat history.

## Configuration

| Variable | Default | Meaning |
| --- | --- | --- |
| `CN_MODEL` | `commandcode/deepseek/deepseek-v4.1-flash` | Pi model selector |
| `CN_SYSTEM_PROMPT` | short CLI-assistant prompt | System prompt |
| `CN_API_KEY` | unset | Override the resolved key |
| `OMP_DB` | `~/.omp/agent/agent.db` | omp credential database |

Model list: `pi --list-models`. Any Command Code model works, for example
`CN_MODEL=commandcode/claude-sonnet-4-6 cn "hi"`.

## Uninstall

```sh
sudo rm /usr/local/bin/cn
```

## Requirements

Linux with `sh`, `curl`, and either a working `pi` install or Node.js 22+ so
the installer can add one. `sqlite3` is used when present to read omp's
key; otherwise `cn` falls back to Pi's own credentials.

## License

MIT
