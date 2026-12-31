# Claude Tools

Adam Bossin's shared toolbox for Claude Code cloud sessions. Every tool in
`tools/` is installed at the start of **every** session in his cloud
environment, whatever project that session opens: one of his sites, the
Orion repo, or something new. Add a tool here once and every project has it.

This repo is the record of what is installed and why. Adam finds a tool, and
the Claude Tools session works out how to install it, tests it, writes it up
here, and pushes. **If you are that session, this file is your brief. Read it
before changing anything.**

---

## How it works

A cloud container starts empty and is wiped when its session ends, so anything
installed by hand is lost. The fix is the environment's **setup script**, which
runs when each new session starts, before Claude Code launches.

The setup script of Adam's **Default** environment holds exactly this, set by
Adam on 2026-10-06:

```bash
#!/bin/bash
curl -fsSL https://raw.githubusercontent.com/CyberPro-Marketing/claude-tools/main/setup.sh | bash
```

`setup.sh` then:

1. clones this repo (shallow, from `main` or `CLAUDE_TOOLS_REF`);
2. runs every `tools/*.sh` in name order, skipping any named in
   `CLAUDE_TOOLS_SKIP`;
3. logs each one as `[claude-tools] <name>: ready in Ns` or `FAILED`;
4. **always exits 0.** One broken tool must never stop a session on every
   project from starting. Do not change this.

### Where Adam changes the setup script

claude.ai → any session → the environment menu in the session's title bar →
**Edit** → **Setup script** (the last box, above *Save changes*). The grey
`#!/bin/bash` / `npm install` shown in an empty box is placeholder text, not a
value. Changes apply to **new** sessions only. Each environment has its own
setup script, so a second environment needs the same line pasted into it.

A Claude session cannot edit the environment itself. Say exactly what to paste
and where, and let Adam do it.

### Options

Set these in the environment's **Environment variables** box, or inline in the
setup line (`... | CLAUDE_TOOLS_SKIP=musicgen bash`):

| Variable | Effect |
|---|---|
| `CLAUDE_TOOLS_SKIP` | Space-separated names to skip: a whole tool (`hyperframes`) or a named part (`musicgen`) |
| `CLAUDE_TOOLS_REF` | Install from a branch instead of `main`, to try a change in one environment first |

---

## Starting a session

- **A normal working session (any project):** start it in the Default
  environment as usual. The tools install on their own while it starts. There
  is nothing to type.
- **The Claude Tools session (this repo):** start it with
  `CyberPro-Marketing/claude-tools` selected as the repository. Use it for
  adding, changing, fixing or removing tools.
- **To check the tools arrived:** in any new session, ask Claude to run
  `npx hyperframes doctor`. Transcription (whisper-cpp), voice (Kokoro), music
  (MusicGen) and Chrome should all show ✓. If one doesn't, ask it to look for
  `[claude-tools]` lines from the setup run, which name what failed.

---

## Tools installed

| Tool | What it gives every session | Startup cost (fresh container) |
|---|---|---|
| **crawl-site** (`tools/crawl-site.sh`) | A `crawl-site` skill for reading a whole website as clean Markdown with [Crawl4AI](https://github.com/unclecode/crawl4ai) (Apache-2.0). Crawl4AI itself is **on demand** (`on-demand/crawl4ai.sh`, ~40 s), installed the first time a session needs it | 0 s, measured 2026-11-04 |
| **find-skills** (`tools/find-skills.sh`) | Vercel's [find-skills](https://github.com/vercel-labs/skills) skill (MIT, 4.1M installs on skills.sh), pinned to commit `533c7df`: when Adam asks "is there a skill for X", Claude searches skills.sh with `npx skills find`, checks installs, source and stars, and recommends. One local rule is appended to it: recommend freely, **ask before installing**, and send lasting additions through this repo | ~1 s fresh, 0 s repeat, measured 2026-10-27 |
| **hyperframes** (`tools/hyperframes.sh`) | HeyGen's [HyperFrames](https://github.com/heygen-com/hyperframes): write HTML, render MP4 video. The Claude Code plugin (`/hyperframes` and its skills), `whisper-cli` for transcription and captions, Kokoro for local voice, MusicGen for local background music, all pointed at the container's own headless Chromium | ~2 min 46 s and ~1.5 GB, measured 2026-10-06; a repeat run is ~5 s. Most of it is MusicGen; `CLAUDE_TOOLS_SKIP=musicgen` brings it under a minute |
| **instagram-grab** (`tools/instagram-grab.sh`) | Saves a partner's Instagram post or reel for reposting and their content library. `/usr/local/bin/ig-grab <Apify dataset id> --partner "Name"` downloads every carousel slide full size, reels with video and sound merged (Instagram serves them separately; ffmpeg joins them), and writes `caption.txt`, `repost.txt` (caption + `📸 @handle`) and `info.json` into `<partner>/<date>_<handle>_<code>/`; uploads to Dropbox `/Partner Content/…` when the Dropbox keys are set. Scraping is the Apify connector's `apify/instagram-scraper` (~$0.0023 a post), steered by the `instagram-grab` skill. Python standard library only | ~0 s fresh and repeat, measured 2026-10-28 |
| **rea** (`tools/rea.sh`) | [REA](https://github.com/morluto/rea) ("Reverse Engineer Anything", MIT): an MCP server (`rea`, pinned `rea-agents@6.7.0` via npx) and its `reverse-engineer-anything` skill, for taking apart software without its source: websites (attaches to a Chromium over CDP), JavaScript/Electron apps, Go/Rust/WASM/SQLite and many other formats, and compiled programs once Ghidra is added. Also a `ghidra-setup` skill that tells any session how to add Ghidra on demand, and `MCP_TIMEOUT=90000` | ~1 s, measured 2026-10-22. REA itself (~250 MB with dependencies) downloads through npx when Claude starts the server: ~27 s on a fresh container |
| **remotion** (`tools/remotion.sh`) | Remotion's official Claude Code plugin: 12 skills (`remotion-create`, `remotion-best-practices`, `remotion-render`, `remotion-captions`, `remotion-maps`, …) for building videos and stills in React and rendering them to MP4 or PNG. Remotion itself is a per-project npm dependency that `npx create-video` adds, so it costs nothing until a session makes a Remotion project | ~4 s fresh, ~0 s repeat, measured 2026-10-08. A project's first render downloads Remotion's own headless Chrome (~236 MB, a few seconds) |
| **sedona-trail-videos** (`tools/sedona-trail-videos.sh`) | The two templates for Adam's SedonaPassport trail videos from his Antigravity A1 360 drone footage, so every trail's videos look the same: **widescreen** (1920x1080) and **Instagram Reel** (1080x1920, tiny-planet opening, Instagram safe area). A `sedona-trail-videos` skill (where the files are in Dropbox, the steps in order, the fixed house look, the limits), reference pictures of the approved look beside it, and `/usr/local/bin/trail-video`: `example` / `example reel` print a filled-in config, `shots` renders camera moves from the 360 file one at a time (and the planet) and joins them, `music` makes a draft bed, `project` records the voice lines and writes the HyperFrames project in the layout that `size` picks. Needs hyperframes and video-editor. Python standard library only | 0 s, measured 2026-12-31 |
| **security-scanners** (`tools/security-scanners.sh`) | Security checks that give true answers from a cloud session, where three of the security skills' own checks do not (see below). Four commands, Python standard library and curl only: `doh <TYPE> <name>` (DNS over HTTPS), `email-auth-check <domain>` (SPF, DMARC, MX, DKIM, with findings in plain words), `headers-check <url>` (the headers skill's script, refusing to grade a site that did not answer) and `tls-check <host>` (TLS measured from outside by Qualys SSL Labs; an active test, so Claude asks first). A `security-scanners` skill says when to use them and each security skill points to it. The scanners themselves are **on demand** (`on-demand/security-scanners.sh`): Gitleaks 8.30.1, OSV-Scanner 2.7.1, GuardDog 3.2.0, dnstwist 20250130 | 0 s, measured 2026-11-27. On demand: 115 s and 238 MB fresh, 0 s repeat |
| **skill-picks** (`tools/skill-picks.sh`) | Hand-picked skills, each collection pinned to a commit and fetched sparsely (only the chosen folders). From [K-Dense-AI/scientific-agent-skills](https://github.com/K-Dense-AI/scientific-agent-skills) (MIT, `a25cf9e`): `market-research-reports`, `timesfm-forecasting` (with a rule to use the Apache-licensed TimesFM 2.5 weights), `markitdown`. From [mukul975/Anthropic-Cybersecurity-Skills](https://github.com/mukul975/Anthropic-Cybersecurity-Skills) (Apache-2.0, `54a7988`; independent, not made by Anthropic): security-headers audit, SSL/TLS assessment, DMARC/DKIM/SPF, Gitleaks secret scanning, malicious npm packages, OWASP API Top 10, web vulnerability triage, typosquatting domains, each with a rule appended: **Adam's own systems only, passive checks first, ask before any active test** | ~2 s fresh, 0 s repeat, measured 2026-11-04 |
| **video-editor** (`tools/video-editor.sh`) | Makes Claude a video editor for Adam's own clips and photos. [Kinocut](https://github.com/KyaniteLabs/kinocut) (Apache-2.0, formerly mcp-video), pinned `2.0.1` in `/opt/kinocut-venv`: CLI `kino` and MCP server `kinocut` for trimming, merging, silence removal, stabilising, scene detection, loudness and quality gates. `/usr/local/bin/footage-intake <folder> --conform` (inventory, contact sheets, word-timed transcripts; converts HEVC/HDR/10-bit video and HEIC photos to files every tool reads). `/usr/local/bin/video-finish in.mp4 out.mp4` (two-pass loudness to -14 LUFS, web-ready H.264, measured QC report and contact sheet). `/usr/local/bin/reframe-360` (point a camera inside 360 drone footage) and `/usr/local/bin/dropbox-files` (pull a job folder, push finished files; needs the Dropbox keys). A `video-editor` skill with the house workflow; the edit itself is built in HyperFrames | ~3 s fresh and 93 MB, ~1 s repeat, measured 2026-11-19 |
| **video-watch** (`tools/video-watch.sh`) | Lets Claude watch a video. [yt-dlp](https://github.com/yt-dlp/yt-dlp) (public domain) in `/opt/yt-dlp-venv`, linked at `/usr/local/bin/yt-dlp`, set to `--js-runtimes node`, upgraded when its release is over 14 days old (not pinned: sites change and old releases stop working). `/usr/local/bin/watch-video <link or file> [folder]` downloads (720p max), transcribes with whisper-cli and takes 12 frames plus a contact sheet. A `watch-video` skill says when to use it and its limits | ~13 s fresh, ~1 s repeat, measured 2026-10-27 |
| **web-design** (`tools/web-design.sh`) | For building websites. From Anthropic's official plugin directory: **frontend-design** (Anthropic's skill for distinctive, non-generic design), **modern-web-guidance** (Google Chrome's current web practices), **playwright** (Microsoft's browser MCP: open, click, screenshot) **chrome-devtools-mcp** (Google's: Lighthouse audits, performance traces, network and console) and **context7** (current library docs; needs the Context7 network secret). Plus the **shadcn/ui MCP** (search and add components) at user scope, and a Chrome launcher at `/opt/google/chrome/chrome` that both browser MCPs need | ~12 s fresh, ~2 s repeat, measured 2026-10-10. Each MCP's npm package downloads on first use |
| **web-premium** (`tools/web-premium.sh`) | The high-end layer for client sites. **gsap-skills** plugin (GreenSock's 8 official skills: core, timeline, ScrollTrigger, plugins, utils, React, performance, frameworks; GSAP and every plugin are free for commercial use). 21st.dev's `21st-ui` skill pinned to commit `6b5299e` (the 21st MCP itself is Adam's claude.ai connector, "21st Dev"). **magicui** MCP (Magic UI's animated components). Hosted **mux** MCP (video upload and streaming) and **fal** MCP (image, video and 3D models, pay per run) | ~4 s fresh, ~2 s repeat, measured 2026-10-24 |

Downloads that happen on **first use** in a session, not at startup: 27 MB of
Kokoro voice data, whisper's `small.en` model, and 2.3 GB of MusicGen weights.

Measured end to end on 2026-10-06:
- A 10-second 1080p render took 14 s.
- A Kokoro voice line transcribed back by whisper came out word for word.
- MusicGen produced a 5-second clip in 45 s.
- Remotion (2026-10-08): `npx create-video --yes --hello-world` scaffolded a
  project; it rendered a 5-second 1080p H.264 MP4 in 14 s and a PNG still.
  Passing `--browser-executable=` with the container's headless shell (now
  `/opt/pw-browsers/chromium_headless_shell-*/chrome-headless-shell-linux64/chrome-headless-shell`)
  to `npx remotion render` reuses the preinstalled browser instead of the
  236 MB download; it worked, and is optional.

- Web design tools (2026-10-10), each called over MCP with real requests:
  Playwright opened adambossin.com and returned a correct screenshot; Chrome
  DevTools ran a mobile Lighthouse audit of it (Accessibility 96, Best
  Practices 96, SEO 100); shadcn searched its registry ("dialog": 9 items) and
  returned the button component's details. `claude mcp list` shows all three
  connected after a from-scratch install.

**Context7** (added 2026-10-10) gives Claude current docs for Next.js, React,
Tailwind and thousands of libraries. Its hosted server needs an API key, and
the key lives in the Default environment's **Network secrets** (Edit → Network
secrets → Add secret): name `Context7`, type Bearer, allowed website
`mcp.context7.com`, header `Authorization` with prefix `Bearer`. The proxy
injects it on every request to that host, so the key never touches this repo
or the chat. Verified: the endpoint answered 200 instead of 401, a real
`resolve-library-id` lookup for Next.js returned `/vercel/next.js` with its
versions, and `claude mcp list` shows the plugin connected. Without the secret
(another environment, say) the plugin shows "Needs authentication" and nothing
else breaks.

**Known startup glitch (seen 2026-10-13 and 2026-10-21):** when a session
starts, Claude Code sometimes marks Context7 "requires authentication", and its
tools are then missing from that session. Minutes later the endpoint answers
200 and `claude mcp list` shows it connected, so the key is fine; the check at
launch seems to run before the secret is applied. Fix in the session: `/mcp` →
Context7 → reconnect. The website warm-up prompt asks Claude to flag this.

**web-premium keys and sign-ins** (added 2026-10-24):

- **21st.dev** is Adam's **claude.ai connector** "21st Dev" (Settings →
  Connectors → custom connector, URL `https://21st.dev/api/mcp`, signed in with
  his 21st account; added 2026-10-24). Connectors follow his Claude account, so
  it appears in claude.ai chats and in every Claude Code cloud session by
  itself, as `mcp__21st_Dev__*` tools, with no key in any environment.
  `claude mcp list` does not show claude.ai connectors; check for the tools
  instead (the prompts say so).
  Verified 2026-10-24: it appeared in a running cloud session within a minute,
  and a live `search` for "video background hero" returned real components.
  His account has AI generation (`generate`, `iterate_generation`) and 21st's
  video tools. This repo only adds the `21st-ui` skill. An earlier version of
  this script also registered a key-based `21st` server; it now removes that
  entry, so there is one 21st server, not two. (Background: 21st replaced its
  old Magic MCP and reset every old Magic key.)
- **Mux** needs an access token (a token ID and secret, made in the Mux dashboard).
  Save a Network secret for `mcp.mux.com`, header `Authorization`, value
  `Basic <base64 of TOKEN_ID:TOKEN_SECRET>` (Mux's documented non-OAuth form).
  Not yet tested with a real token.
- **fal.ai** has only browser sign-in: `/mcp` → fal → Authenticate, in the
  session that needs it. The container is wiped after, so each session that
  uses fal signs in again.
- Without their auth, Mux and fal show "Needs authentication" and nothing else
  breaks.

Tested 2026-10-24: from-scratch setup run twice (4 s, then 2 s); the
gsap-skills plugin installs all 8 skills; Magic UI connects and a real
`searchRegistryItems` for "marquee" returned 5 components; Mux and fal show
"Needs authentication".

**Tried and left out:** `mcp-server-lottiefiles` (community) connects, but
every search returns 404 from LottieFiles' API, so it is broken upstream.
**Figma** and **Webflow** are better added as claude.ai connectors (Settings →
Connectors) than here: those keep their sign-in across sessions, and this
container forgets an OAuth login when it is wiped.

- REA (2026-10-22): inspected adambossin.com through a live Chromium (32
  scripts, 19 resources, DOM and storage, with cookies and values withheld by
  design); analysed the site's Next.js page bundle as a JavaScript app (4
  modules, 14 findings); with Ghidra, mapped `/usr/bin/true` (133 functions,
  122 strings, 26 s) and decompiled its entry point to C-like code. `claude mcp
  list` connects REA even from a cold npm cache (27 s).

**Ghidra is on demand, not in every session** (Adam's choice, 2026-10-22). It
is ~840 MB unpacked, and most sessions never decompile anything.
`on-demand/ghidra.sh` installs it in one session in ~35 s; the `ghidra-setup`
skill tells Claude to run it with
`curl -fsSL https://raw.githubusercontent.com/CyberPro-Marketing/claude-tools/main/on-demand/ghidra.sh | bash`.
It installs to `/opt/ghidra` and links `/usr/local/bin/ghidraRun`, where REA
finds it without `GHIDRA_INSTALL_DIR`. The source is **Kali Linux's package
archive**, because GitHub release downloads are blocked here (see below); the
`.deb` is checked against the SHA-256 in Kali's index and only its files are
used. REA supports Ghidra **12.1.x only**: when Kali moves past 12.1, the
script refuses with a clear message, and the fix is to check REA's docs and
update `WANT` in the script together with `REA_VERSION` in `tools/rea.sh`.

**REA's version is pinned on purpose.** It publishes several releases a day.
To update: bump `REA_VERSION` in `tools/rea.sh`, rerun the tests above, push.

- find-skills and video-watch (2026-10-27): `watch-video` on a public Facebook
  reel (54 s) gave a correct transcript, 12 frames and a contact sheet in
  40 s. yt-dlp from a cloud session: **Facebook and Archive.org work; YouTube**
  ("Sign in to confirm you're not a bot", HTTP 429), **Vimeo** (login
  required), **Instagram and TikTok refuse**. Logged-in cookies would get past
  that and are **not used, by policy**: they put Adam's accounts at risk and
  break those sites' terms. For his own YouTube or Instagram videos, he
  downloads the file (YouTube Studio, Instagram's data download) and uploads
  it; `watch-video` accepts a file. The first `npx skills find` was blocked by
  this session's auto-mode safety check (code from the internet); a later one,
  run when Adam asked for a search, went through and returned results (a
  search for remote-job skills found `firecrawl/skills@firecrawl-job-postings`,
  611 installs, which needs a paid Firecrawl key; Adam chose to hold, not
  installed). Expect the check to ask for approval now and then.

**instagram-grab** (added 2026-10-28), for partners who have agreed to be
reposted (Adam's paying advertisers). Instagram refuses these sessions
directly, so scraping runs on Apify; nothing logs in to Instagram.

- Tested: `apify/instagram-scraper` with `directUrls` of a post and a reel
  (`resultsType: "posts"`, `resultsLimit: 1`) returned both in 5.5 s. Then
  `ig-grab <dataset id> --partner "El Portal Sedona"` saved a 4-slide carousel
  (1080×1350 JPEGs) and a 10 s reel (720×900 H.264 with its AAC audio merged
  in, plus a 1080×1350 cover) in 9 s.
- Apify run datasets are readable by id without a token (verified), which is
  how `ig-grab` fetches the media links without Claude copying them; it uses
  `APIFY_TOKEN` if one is set.
- Instagram's media links carry an expiry (`oe=` parameter, a few days), so
  grab right after scraping.
- **Dropbox** uses the official API with an app's key, secret and a refresh
  token in the environment's **Environment variables** (`DROPBOX_APP_KEY`,
  `DROPBOX_APP_SECRET`, `DROPBOX_REFRESH_TOKEN`); Dropbox no longer issues
  long-lived access tokens, so a fixed Network secret would expire after
  4 hours. `ig-grab dropbox-auth` prints the sign-in link and trades the code
  for the refresh token; `ig-grab dropbox-check` confirms it. The three Dropbox
  hosts answer from these sessions (400 without credentials, 2026-10-28).
  **Not yet tested with real Dropbox keys.** The claude.ai Dropbox connector
  cannot do this: it only creates text files.
- A version for Orion (so the marketing agent Conner can use it) is built in
  the Orion repo by its own session, from a prompt Adam was given; this repo's
  tool is for Claude Code sessions on any project.

- crawl-site and skill-picks (2026-11-04): Crawl4AI 0.9.5 read adambossin.com
  (one page ~13 s on first run; an 8-page `--deep-crawl bfs` in ~8 s).
  `performing-security-headers-audit`'s script graded adambossin.com **C**
  (CSP present only as report-only; HSTS without includeSubDomains). Why only
  picks: every installed skill adds its description to every session, and the
  two collections hold 177 and 818. Left out on purpose: Browser Use (Playwright
  and Claude in Chrome cover it; its pitch is stealth browsing past bot checks)
  and the offensive skills in the security collection.

**security-scanners** (added 2026-11-27). Adam asked a session to act as his
security consultant; loading the eight security skills showed that none of the
programs they call was installed, and that three of their checks are wrong
from a cloud session, each in the direction that hides or invents a problem:

- **TLS.** Every outbound connection ends at the session's own gateway.
  `openssl s_client -connect adambossin.com:443` returned a certificate issued
  by "Anthropic, Egress Gateway SDS Issuing CA", and `sslyze` reported
  "could not build verified chain". A TLS scanner run here measures the
  gateway. `tls-check` asks Qualys SSL Labs (`api.ssllabs.com/api/v3`, free,
  no key, reachable from here) to scan from outside, with `publish=off`.
- **DNS.** `/etc/resolv.conf` names 8.8.8.8, but only A/AAAA lookups are
  answered: MX, TXT and NS for adambossin.com all came back `NoAnswer` from
  Python's `dns.resolver`, while the same records exist. The DMARC skill's
  `agent.py` uses that resolver, so it would report every domain as having no
  SPF and no DMARC. `dig` is not installed. DNS over HTTPS works through both
  `cloudflare-dns.com` and `dns.google`; `doh` tries them in that order.
  dnspython's own DNS-over-HTTPS mode does not work here (it tries HTTP/3 and
  times out), so the helpers call the JSON API with `urllib` instead.
- **Headers grade.** The headers skill's `agent.py` skips a page it could not
  fetch and grades the empty list: `agent.py --help` printed grade **A** for
  the target `https://--help`. `headers-check` fetches each page with curl
  first and exits 2 with no grade when one does not answer.

Tested 2026-11-27, from scratch after uninstalling everything installed by
hand:

- `email-auth-check adambossin.com`: MX `receive.forge.rmta.net`, **no SPF
  record**, DMARC `p=none` with no `rua`, DKIM selector `resend` found. With
  the proxy pointed at a dead port it printed "could not check" for every line
  and exited 2, with no findings.
- `headers-check https://www.adambossin.com`: HTTP 200, grade **C** (CSP and
  Permissions-Policy missing as enforced headers), the same grade as
  2026-11-04. A made-up subdomain: "NO ANSWER ... not graded", exit 2.
- `doh`: a record (exit 0), NXDOMAIN and NODATA (exit 1), a dead proxy (exit 2).
- Gitleaks found a planted fake `sk_live_` key in a scratch repository and
  found nothing in this repo's 21 commits. OSV-Scanner listed known-vulnerable
  versions in `tequila-fest-columbus/package-lock.json` (postcss, sharp, zod
  and others). GuardDog scanned `clsx` in 3 s: no risks; two metadata rules
  that need WHOIS fail with "Connection refused", the source rules run.
  `dnstwist --registered` on adambossin.com found `adambossi.com` registered.
- `tls-check --new adambossin.com` (run on Adam's yes): 125 s. It read the
  site's real certificate (Let's Encrypt, expiring 2027-01-18), not the
  gateway's: grade **A+** on one Vercel address and **A** on the other, TLS 1.2
  and 1.3 only, no known weaknesses. SSL Labs saw no HSTS header on the second
  address; four direct requests straight afterwards all carried
  `strict-transport-security: max-age=63072000`, so that reads as one missed
  response during the scan, and it is why that address scored A, not A+.

Gitleaks and OSV-Scanner are built with `go install` from the Go module proxy
(GitHub release downloads are refused). Go fetches a newer toolchain for each
by itself (1.26.11 and 1.27.4 against the container's 1.24.7), which is most
of the 115 s. `sslyze` is left out on purpose. **Versions are pinned**; to
update, bump one in `on-demand/security-scanners.sh` and rerun the tests above.

**video-editor** (added 2026-11-19): Adam sends clips and photos, Claude
returns a finished video. Tested end to end in this session on public test
footage (three 1080p clips at 24, 29.97 and 60 fps, a photo, a Kokoro voice
line, a music track):

- HyperFrames built the edit: title card, lower third, crossfades, a photo
  with a slow push-in, word-timed captions, music ducked under the voice, end
  card. 20 s at 1080p rendered in 70 s. HyperFrames is the timeline; nothing
  else found does titles and motion as well from a headless container.
- `kino merge` joined the mixed-frame-rate clips with transitions (49 s) and
  warned about the mismatch; `kino video-ai-remove-silence` cut a 2.5 s pause
  (9.0 s to 6.2 s); `kino stabilize` ran in 14 s; `kino normalize-audio`
  moved -22.2 to -16.1 LUFS; `claude mcp list` shows `kinocut` connected.
- `footage-intake` on 7 files (20 s): flagged a HEVC HLG 10-bit clip and a
  HEIC photo and converted both, and its transcript put a 2.5 s pause where
  one had been inserted. **The HDR-to-standard conversion was tested on a
  synthetic HLG clip only, not a real iPhone file**; the result was correct in
  colour but darker. Check the first real one and adjust the `tonemap` line.
- `video-finish`: -21.8 LUFS in, -14.3 LUFS out, peak -1.3 dBFS, 44 MB to
  24 MB, no black, silent or frozen sections, in 29 s.
- Getting footage in: the Dropbox connector's `download_link` plus `curl`
  fetched a 20 MB MP4 in under a second. Getting files out: SendUserFile in
  the session. The Dropbox connector cannot upload a video; uploading needs
  the three `DROPBOX_*` variables described under instagram-grab (still unset).

Things learned:

- **`kino resize -a 9:16` pads with black bars**; it does not reframe. A
  vertical version is rebuilt at 1080x1920 in HyperFrames.
- **`kino release-checkpoint` is a guide, not a judge**: it scored the finished
  test edit 69/100 for being "desaturated" because of a snow scene and a misty
  photo.
- **Music licensing.** HyperFrames' free music catalog needs a HeyGen sign-in
  (`npx hyperframes auth login`, per session) and its `heygen` CLI, which is
  not installed. Local MusicGen's weights are published under a non-commercial
  licence (CC-BY-NC), so it is for drafts, not client or advertising work. The
  skill tells Claude to ask for a licensed track or use a paid generation.
- Kinocut's optional extras (openai-whisper, Demucs stem separation,
  Real-ESRGAN upscaling) are **not installed**: they pull in PyTorch and
  whisper-cli already covers transcription. Add on demand if a job needs them.

**360 video and Dropbox upload** (added 2026-12-01, merged to `main`
2026-12-08; neither has been tested with Adam's real files yet):

- **Antigravity Studio cannot be installed**: it and Insta360 Studio are
  Windows/Mac desktop apps. Adam exports "360 video" (2:1 equirectangular MP4,
  7680x3840 for the A1) from Studio; `reframe-360` then points a camera inside
  it. Tested on an 8K HEVC clip made from a real 8192x4096 panorama: `look`
  gave six correctly oriented views; `render` with three keyframes gave a
  smooth, level 1080p move, 6 s of video in 47 s. **Not yet tested on a real
  A1 export.**
- ffmpeg's own `v360` filter is fine for a fixed view, but animating it with
  `sendcmd` rolls the horizon (its rotation commands add up, they do not set
  an angle). That is why `reframe-360` does its own maths with OpenCV.
- [a1-stitcher](https://github.com/Oceanswave/a1-stitcher) (MIT, alpha, 0.9.0)
  stitches raw A1 `.insv` files without Studio. Not installed and not tested:
  no raw A1 file was available, it is alpha, and its released version exports
  no sound. Worth trying if Adam wants to skip the Studio export.
- `dropbox-files` (pull a job folder, push finished files, PKCE sign-in, so
  only `DROPBOX_APP_KEY` and `DROPBOX_REFRESH_TOKEN` are needed; `ig-grab`
  now works without `DROPBOX_APP_SECRET` too). Tested only as far as the
  sign-in link and error messages; **waiting on Adam's Dropbox app**.

**sedona-trail-videos** (added 2026-12-31). The first real A1 file went
through `reframe-360` without changes: `chimneyrock01.mp4`, 7680x3840 H.265,
bt709, 1 min 47 s, 2.26 GB, pulled from Dropbox in 27 s. That closes the "not
yet tested on a real A1 export" note above. The Chimney Rock video (1920x1080,
49 s, seven camera moves, stats from the site's trail page, badge watermark,
Adam's end card) was made by hand, then the steps were moved into
`trail-video` and re-run: `shots` kept the seven rendered shots and rejoined
them (44.0 s), `project` rebuilt the overlay project, HyperFrames' check
passed and its frames matched the delivered video.

- **Render 8K shots one at a time.** Seven `reframe-360 render` jobs at once
  were killed for lack of memory (each decode holds ~2.5 GB; the container
  has 15 GB). `trail-video shots` runs them in sequence, ~1 minute a shot.
- **A 44-byte MP4 in Dropbox is an export still running**, not a broken file.
- **The Dropbox connector's `put_file` cannot upload from a cloud session**
  ("request must declare file upload capability"). Finished videos go out
  through SendUserFile until `dropbox-files` has its keys.
- **Both templates are in the tool** (2026-12-31, later the same day).
  Adam: "We build a template for both wide and IG reels ... We want all our
  videos to look the same in style." `"size"` in trail.json picks the layout
  in `trail-video project`; `"planet"` adds the spinning tiny-planet opening
  in `trail-video shots` (plain ffmpeg: `v360=e:sg:pitch=-90:d_fov=324` into
  a 2420 px square, `rotate`, then crop; the big square keeps the turning
  corners out of frame). `trail-video example reel` prints the Chimney Rock
  Reel. Tested by rebuilding that Reel from the tool alone: HyperFrames'
  check passed and the frames matched the hand-built v2 Adam approved.
- **The style is fixed in the tool on purpose.** A session chooses shots and
  words only. `reference/sedona-trail-videos/` holds frames of the approved
  videos (`look-widescreen.jpg`, `look-reel.jpg`) and `reel-safe-area.jpg`;
  the installer copies them beside the skill. When Adam approves a change of
  style, change the tool, rebuild Chimney Rock, and replace those pictures.
- **Instagram safe area for the Reel** (Adam: the logo and text must never
  be cut off). The feed and profile grid crop a Reel to its middle, losing
  about the top and bottom 285 px; the caption and buttons cover the bottom
  420 px and the lower right edge. Published figures, not measured in the
  app. The template keeps the logo and all words between 300 px and 1330 px
  from the top; the 9:16 end card is shown inset over a blurred copy of
  itself. Reel v1 had the logo at 186 px, which the feed crop cut in half.
- `prompts/sedona-trail-video.md` is the first message for a new trail video
  session.
- **A claude.ai Project has its own "Cloud environment" setting** (seen
  2026-12-31 with Adam's "Adventure Passports" project). Its first thread ran
  in another environment: no `trail-video`, no skill, and the Dropbox
  download was blocked. Setting the Project to **Default** in Project
  settings fixed the environment. The prompt now starts with a setup check
  that stops if a tool is missing.

**Looked at and left out:** Browser Use's
[video-use](https://github.com/browser-use/video-use) (MIT; a good
conversation-driven editing skill, but its transcription needs a paid
ElevenLabs key; its cut rules informed the `video-editor` skill),
[claude-code-video-toolkit](https://github.com/digitalsamba/claude-code-video-toolkit)
(MIT; built around Remotion and rented cloud GPUs, 135 MB),
[pycaps](https://github.com/francozanardi/pycaps) (animated captions;
HyperFrames' caption styles cover it), and the claude.ai directory's hosted
editors (Eddie AI, Riverside, Tella, OpusClip, Picsart): each edits inside its
own paid product, worth adding as a connector only if Adam uses that product.
Descript, already connected, is the one to use for long talking-head edits.

**Kinocut's version is pinned on purpose** (it released 2.0.1 on 2026-11-10
and changes fast). To update: bump `KINOCUT_VERSION`, rerun the tests above.

**Remotion's licence is Adam's call, not a technical one.** It is free for
individuals, non-profits and for-profit companies of **up to 3 employees**;
a larger for-profit company using it commercially needs a paid company
licence (remotion.pro/license). HyperFrames (Apache 2.0) has no such limit and
covers most of the same ground. If the business a video is for has more than
three employees, check before rendering client work with Remotion.

**Not yet observed:** a real setup-script run in a brand-new session. The
script was tested from scratch inside a session, and the exact `curl` line was
run against the live repo, but the first new session after Adam saved the
setup script is the first true run. Note here when one has been confirmed.

---

## claude.ai connectors

These are not installed by this repo. Adam adds them in claude.ai (Settings →
Connectors) and they follow his Claude account into every session, cloud ones
included, as `mcp__<Name>__*` tools. `claude mcp list` does not show them;
check for their tools instead. Nothing here needs to change when one is added,
except this table and, if it matters for websites, the prompts.

Checked 2026-10-25 with one read-only call each:

| Connector | What it is for | Account state when checked |
|---|---|---|
| **21st Dev** | Premium and animated components; AI component generation; video blocks | Paid tier, AI generation on, 100 credits a month (reset 2026-11-01). Details under web-premium above |
| **Figma** | Read designs into code; push pages into Figma | Signed in as Adam Bossin, Starter plan, **View seat**: reading designs works, creating or editing in Figma likely needs a paid editor seat |
| **Higgsfield** (Katana) | AI image, video, 3D, ads, AI influencers, a website builder | **Free plan, 3 credits**: about one generation |
| **Descript** | Edit video and audio by editing the transcript; captions; exports | Connected to "Adam Bossin's Drive" |
| **TinyFish** | Web automation, deep research, site monitoring | Wallet $8.20, pay per use (deep research $2–3 a run; search and fetch free) |
| **HyperFrames by HeyGen** (hosted) | HeyGen's cloud HyperFrames projects and renders | Connected, no projects. Its `compose` and `render_video` refuse Claude Code by design; in Claude Code use the local `hyperframes` plugin from `tools/hyperframes.sh` |
| **Webflow** | Build and manage Webflow sites | Connected, not exercised: Adam's sites are Next.js |
| **Apify** | Run any Apify Store Actor: Google Maps places and photos, plus Instagram, Facebook, Yelp, TikTok and other scrapers. Tools appear as `mcp__apify__*` (`search-actors`, `fetch-actor-details`, `call-actor`, `get-dataset-items`, `apify--web-fetch`, `apify--rag-web-browser`) | Added 2026-10-28 (custom connector, URL `https://mcp.apify.com`, OAuth with Adam's Apify account). **Bronze tier**, pay per use. Details below |

Spending connectors (Higgsfield, TinyFish, 21st AI credits, Apify) cost money or
credits per use; say what a run will cost before starting one.

**Apify notes** (verified 2026-10-28):

- **Google Maps** is the Actor `compass/crawler-google-places` (Google Maps
  Scraper, 4.7 stars, ~670k users). Bronze-tier prices: $0.003 per place,
  $0.0005 per image, $0.002 per place for contact enrichment (emails/socials
  from the business's site), $0.0005 per review. A place with 10 photos is
  about $0.01.
- Tested: `call-actor` with
  `{"searchStringsArray": ["El Portal Sedona Hotel"], "locationQuery": "Sedona, Arizona", "maxCrawledPlacesPerSearch": 1, "maxImages": 8, "language": "en"}`
  succeeded in 28 s and returned address, phone, website, rating, `placeId`,
  `imageCategories` (Exterior, Rooms, By owner, From visitors…) and 8
  `imageUrls` at 1920×1080 (`=w1920-h1080` suffix). Read results with
  `get-dataset-items` and a `fields` list to keep the output small.
- `callOptions.maxTotalChargeUsd` must be **at least $0.50** (Apify refuses
  lower); it is a cap, not a charge.
- Check an Actor's input schema with `fetch-actor-details` before the first
  call; field names change between versions.
- Up to ~20 names can go in one `searchStringsArray` run; match results back
  by name and address.
- Use for: filling SedonaPassport (and other directory) listings with photos
  when the business's own site has too few; food-truck and business lead
  lists. Instagram/TikTok scraping Actors also exist in the Store.

---

## On-demand tools

`on-demand/` holds installers that are too big for every session start.
`setup.sh` never runs them; a skill installed by a `tools/` script tells
Claude when and how. Currently: `ghidra.sh` (via the `ghidra-setup` skill),
`crawl4ai.sh` (via the `crawl-site` skill) and `security-scanners.sh` (via the
`security-scanners` skill).

---

## Prompts

`prompts/` holds the prompts Adam pastes into sessions: `website-premium.md`
(first message of a premium client-site session: warm-up plus the high-end
standard), `website-warmup.md` (first message of a plain website session) and
`website-template.md` (the design brief), `video-edit.md` (first message of a
video-editing session) and `sedona-trail-video.md` (first message of a trail
video session). `setup.sh` never runs anything there. **When a tool is added or removed,
update the tool lists in `website-premium.md` and `website-warmup.md` and the
HOW TO WORK line in `website-template.md`**, or the warm-up will report a missing tool that was
removed on purpose, or never ask for a new one.

---

## Adding a tool: the process

1. **Read the tool's own install docs from its source**, not its marketing.
   Find what it needs: binaries, Python or Node packages, models, environment
   variables, a browser.
2. **Install it by hand in this session first** and use it for real. A
   successful install proves nothing until the tool produces output. Render
   the video, transcribe the file, call the API.
3. **Write `tools/<name>.sh`** following the rules below.
4. **Test from scratch.** Uninstall what step 2 installed, then run the
   installer against a local clone:

   ```bash
   sed "s#https://github.com/\$REPO.git#/home/user/claude-tools#" setup.sh > /tmp/t.sh && bash /tmp/t.sh
   ```

   Run it twice: the second run must take seconds.
5. **Push to a branch** if the change is risky, and have Adam set
   `CLAUDE_TOOLS_REF=<branch>` in one environment and start a session.
   Otherwise push to `main`.
6. **Update the *Tools installed* table** with the measured startup cost and
   date, and the README's Tools section.
7. **Tell Adam in plain words** what every session now has, what it costs at
   startup, and how to check it.

### Rules every installer follows

- **Safe to run twice.** Check before installing (`command -v`, an import
  probe, a version check), because it runs at the start of every session.
- **Exit non-zero only on a real failure.** `setup.sh` logs it and moves on.
- **Environment variables go in `~/.claude/settings.json` under `env`**,
  merged, never overwritten (see the Python block in `tools/hyperframes.sh`).
  Claude's commands always get that `env`; they do not read `.bashrc` or
  `/etc/profile.d`. That was tried first and does not reach them.
- **Claude Code plugins are installed two ways**: `claude plugin install`
  when the CLI is on PATH, and `extraKnownMarketplaces` + `enabledPlugins` in
  user settings as the fallback. The setup script runs before Claude Code
  launches, and the CLI may not be available then.
- **Python packages go in their own venv** under `/opt/<tool>-venv`, pointed
  to by whatever variable the tool reads. The system Python refuses
  `pip install` (PEP 668), and a venv keeps tools from breaking each other.
- **No secrets, ever.** This repo is public. That is what lets the setup line
  download it with no token. An API key belongs in the environment's **Network
  secrets** (formerly "API credentials") or **Environment variables** box, never in a script here. A
  tool that needs a key should check for it and say plainly that it is
  missing, rather than fail.
- **Mind startup time.** Every second here is paid at the start of every
  session on every project. Prefer first-use downloads for large models, and
  give anything slow its own `CLAUDE_TOOLS_SKIP` name.

---

## What the cloud container allows, measured 2026-10-06

Things learned by being refused, so the next tool does not rediscover them:

- **GitHub archive downloads are blocked** (`codeload.github.com`, `/archive/`
  tarballs both answer 403 through the proxy). `git clone` of a public repo
  works, and so does `raw.githubusercontent.com`. That is why `setup.sh`
  clones.
- **Git LFS files do not come through** for repos outside the session's
  sources. The HyperFrames plugin warns about 84 LFS files; none are in its
  skills, so it is harmless there. Check before relying on LFS content.
- **Chromium is preinstalled** at `/opt/pw-browsers/`, including a headless
  shell. Point tools at it rather than letting them download their own. Never
  run `playwright install`. **Its folder layout changes with the image's
  Playwright version** (seen 2026-10-27): `chromium-1194/chrome-linux/chrome`
  became `chromium-1243/chrome-linux64/chrome`, and the headless shell moved to
  `chrome-headless-shell-linux64/chrome-headless-shell`. Glob for both layouts,
  never one path; a stale path broke Chrome DevTools MCP and HyperFrames'
  browser in every session until it was fixed.
- **There is no Google Chrome**, and tools that use the "chrome" channel
  (Playwright MCP, Chrome DevTools MCP, Puppeteer's default) look for it at
  `/opt/google/chrome/chrome`. `tools/web-design.sh` puts a launcher there that
  runs the preinstalled Chromium.
- **Sessions run as root, where Chromium refuses its sandbox** ("To avoid the
  sandboxing issue…", or "Target closed" from Puppeteer). The launcher adds
  `--no-sandbox`, and `--headless=new` when there is no display.
- **GitHub release downloads and web pages are blocked** for repos not attached
  to the session (403 from the proxy; `add_repo` grants git reads only). Find
  another published source for prebuilt binaries, as `on-demand/ghidra.sh` does.
- **Python Playwright must match the preinstalled Chromium.** The container
  has Chromium build 1194, which is Playwright 1.56.0; a newer Playwright looks
  for a newer build and fails ("Executable doesn't exist ... chromium_headless_shell-1248").
  Pin Playwright to the matching release instead of downloading browsers. Each
  release's `driver/package/browsers.json` names its build.
- **TLS is terminated by the session's gateway** (found 2026-11-27). Any TLS
  connection made from the container, through the proxy or directly, gets a
  certificate issued by "Anthropic, Egress Gateway SDS Issuing CA". HTTP
  headers and page content pass through unchanged, but anything that inspects
  the TLS layer itself (certificate, protocols, ciphers) sees the gateway. Use
  a service that scans from outside; `tls-check` does.
- **The container's DNS answers A and AAAA only** (found 2026-11-27). TXT, MX,
  NS and CAA lookups return nothing, which reads as "no record". Use DNS over
  HTTPS (`doh`, or `curl -H 'accept: application/dns-json'
  'https://cloudflare-dns.com/dns-query?name=...&type=TXT'`). `dig` and
  `nslookup` are not installed.
- **WHOIS (port 43) is refused**, and GuardDog could not download its package-name list from `packages.ecosyste.ms`.
- **Go is installed** (1.24.7) and `go install module@version` works through
  the Go module proxy, including fetching a newer Go toolchain when a module
  asks for one. This is a way to get a Go program whose GitHub release cannot
  be downloaded.
- **`uv` is installed** (`~/.local/bin/uv`) and installs Python packages about
  twice as fast as pip (Crawl4AI: 39 s against 71 s).
- **Java 21 (OpenJDK) is already installed.**
- **Already present:** Node 22, Python 3.13, ffmpeg/ffprobe, git, cmake, gcc,
  Docker (installed, not running), the `claude` CLI.
- **The Claude GitHub app cannot create repositories** (403 "Resource not
  accessible by integration"). Adam creates a new repo on github.com himself;
  then the session attaches it.
- Disk is a fixed allowance per session (~29 GB free at the start). Large
  models count against it.

---

## Related

- `kingadam333/adam-bossin-nextjs` also carries a project-level
  `.claude/settings.json` enabling the HyperFrames plugin for that one repo,
  on branch `ccr-3eaa5708-849xzm` (not merged to `main` as of 2026-10-06).
  It was added before this repo existed and is redundant with the setup
  script. Merging it or dropping it are both fine, since both set the same
  values.
- HyperFrames' own docs: https://hyperframes.heygen.com/introduction
