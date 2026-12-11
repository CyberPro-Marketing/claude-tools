# claude-tools

> Working on this repo? Read [`CLAUDE.md`](CLAUDE.md) first: the setup, the
> process for adding a tool, and what the cloud container allows.

Tools every Claude Code cloud session installs when it starts, whatever
project it opens. A cloud container is wiped when its session ends, so
anything installed by hand is gone next time. This repo is the one place that
says what every session should have.

## How it is wired

Each cloud environment has a **setup script** (the environment menu in the
session's title bar → Edit → Setup script). It runs at the start of every
session in that environment, before Claude does anything. Put this one line
there:

```bash
curl -fsSL https://raw.githubusercontent.com/CyberPro-Marketing/claude-tools/main/setup.sh | bash
```

`setup.sh` downloads this repo and runs every script in `tools/`. Change a
tool here and the next session on every project picks it up; there is nothing
to copy into each project.

This repo is **public on purpose**: that is what lets the line above download
it with no token. Keep it that way, and never put a key, password or business
data in it. Secrets belong in each environment's own settings.

### Options

Set these in the environment's variables, or put them before `bash` in the
line above (`... | CLAUDE_TOOLS_SKIP=musicgen bash`).

| Variable | Effect |
|---|---|
| `CLAUDE_TOOLS_SKIP` | Space-separated names to skip: a whole tool (`hyperframes`) or a named part (`musicgen`) |
| `CLAUDE_TOOLS_REF` | Install from a branch instead of `main`, for trying a change before it reaches every session |

A tool that fails is logged as `[claude-tools] <name>: FAILED` and skipped. It
never fails the setup script, so one broken tool cannot stop every session
from starting.

## Tools

### hyperframes

[HyperFrames](https://github.com/heygen-com/hyperframes) from HeyGen: write
HTML, render MP4 video. Installs:

- the Claude Code plugin (`/hyperframes` and its skills), at user scope so
  every repo sees it
- `whisper-cli` (whisper.cpp), for transcription and captions
- Kokoro, local text-to-speech
- MusicGen, local background music (CPU-only torch; skip with
  `CLAUDE_TOOLS_SKIP=musicgen`)

It also points HyperFrames at the container's own headless Chromium, so
rendering needs no second browser download.

**Cost at session start:** about 3 minutes and 1.5 GB on a fresh container,
measured 2026-10-06. Most of that is MusicGen; without it, under a minute.
The first voice line downloads 27 MB of voice data, the first transcription
downloads the `small.en` model, and the first music clip downloads 2.3 GB of
weights, each once per session.

### remotion

[Remotion](https://www.remotion.dev)'s official Claude Code plugin: skills for
building videos and stills in React and rendering them. Remotion itself is
added per project by `npx create-video`. About 4 seconds at session start.
**Licence:** free for individuals and companies of up to 3 employees; larger
for-profit companies need a Remotion company licence.

### web-design

Tools for building websites. From Anthropic's official plugin directory:
**frontend-design**, **modern-web-guidance**, **Playwright**, **Chrome
DevTools** and **Context7**; plus the **shadcn/ui** component MCP. Claude can design with
intent, check its pages in a real browser, screenshot them, run Lighthouse
audits and pull in polished components. About 12 seconds at session start.
Context7 needs its API key saved as a network secret for `mcp.context7.com`
in the environment's settings; see CLAUDE.md.

### web-premium

The high-end layer on top of web-design, for client sites with motion and
video. **GSAP**'s official skills (ScrollTrigger, SplitText, timelines, React;
GSAP is free for commercial use), 21st.dev's `21st-ui` skill (the 21st.dev MCP
itself is a claude.ai connector, so it needs nothing here), the **Magic UI** MCP
(animated backgrounds, marquees, text effects), and the hosted **Mux** (video
streaming) and **fal.ai** (image, video and 3D models) MCPs. About 4 seconds
at session start. Mux needs a token saved in the environment's settings; fal signs in through `/mcp` when first used. See
CLAUDE.md.

### instagram-grab

Paste a partner's Instagram post or reel link and Claude saves it: every
image full size, reels with their sound, the caption, account and date, plus a
ready-to-post caption crediting the partner. Files go into a folder per
partner and, once Dropbox is connected, to `Dropbox/…/Partner Content/<partner>/`.
It can also pull a partner's latest posts. Scraping runs on Apify (the
claude.ai connector, about $0.0023 a post). Dropbox needs three values in the
environment's variables; the `instagram-grab` skill walks through getting
them. Under a second at session start.

### rea

[REA](https://github.com/morluto/rea) ("Reverse Engineer Anything"): lets
Claude take apart software it has no source for, such as websites,
JavaScript/Electron apps and many file formats, with evidence for each finding.
About 1 second at session start; REA downloads when first used.

**Compiled programs need Ghidra**, which is too big for every session. Ask
Claude to "set up Ghidra" in the session that needs it (about 35 seconds).

### crawl-site

Claude can read a whole website, not just one page, with Crawl4AI: for
studying a competitor, auditing your own site's content and SEO, or collecting
a business's details. It installs itself the first time a session needs it
(about 40 seconds).

### skill-picks

A few hand-picked skills from two large collections: market research reports,
sales forecasting from past numbers, turning PDFs and Office files into text,
and eight security checks for your own sites, domains and code (headers,
SSL, email authentication, leaked secrets, risky npm packages, API security,
scanner triage, lookalike domains). The security skills are for your own
systems only.

### security-scanners

Security checks that give true answers from a cloud session. A cloud session
cannot scan a site's SSL certificate itself (it only ever sees its own
gateway's), cannot look up email records the normal way, and the headers skill
grades a site it could not reach as "A". This adds four commands that get it
right: `tls-check` (SSL measured from outside by Qualys SSL Labs),
`email-auth-check` (SPF, DKIM, DMARC), `doh` (any DNS record) and
`headers-check`. Nothing at session start. The scanners for leaked secrets
(Gitleaks), risky npm packages (GuardDog, OSV-Scanner) and lookalike domains
(dnstwist) install themselves the first time a session needs one (about
2 minutes).

### security-check

A security scorecard for any project, the same fourteen rows every time: the
ten areas Lovable's security panel checks (database security, public access,
vulnerable packages, sign-in, access permissions, private data, keys and
passwords, user input, app actions, payments) plus security headers, SSL,
email spoofing and lookalike domains. `security-check <repo>` runs the
automatic half in about a minute; Claude does the rest by reading the code
against a fixed checklist. Each project keeps its scorecard in its own repo,
so a later run, or a weekly scheduled scan, shows what changed. Nothing at
session start.

### find-skills

Vercel's skill finder: ask "is there a skill for X" and Claude searches the
skills.sh directory, checks quality, and recommends. It asks before installing
anything; tools you want in every session still come through this repo.

### video-editor

Claude as the company video editor: send clips and photos (a Dropbox folder is
easiest), get back a finished video with cuts, titles, transitions, captions,
music and a balanced sound mix, in the shape each platform wants. Adds
[Kinocut](https://github.com/KyaniteLabs/kinocut) (a local editing engine for
AI agents: trim, merge, remove silences, stabilise, loudness, quality checks),
`footage-intake` (looks at everything sent and converts iPhone HEVC/HDR video
and HEIC photos), `video-finish` (masters the sound and checks the result) and
a `video-editor` skill with the workflow. The edit itself is built with
HyperFrames. About 3 seconds at session start. Start a session with
[`prompts/video-edit.md`](prompts/video-edit.md).

### video-watch

Claude can watch a video: `watch-video <link or file>` downloads it,
transcribes it and pulls frames to look at. Facebook and Archive.org links work
from cloud sessions; YouTube, Instagram, TikTok and Vimeo refuse them, so
upload those files instead.

## claude.ai connectors

Some tools come from Claude account connectors instead of this repo: 21st Dev,
Figma, Higgsfield, Descript, TinyFish, HyperFrames by HeyGen, Webflow and
Apify (Google Maps places and photos, and other scrapers). They
reach every session on their own. CLAUDE.md lists each with its plan limits.

## Prompts

`prompts/` holds ready-to-paste prompts for using these tools. For a website:
paste [`prompts/website-premium.md`](prompts/website-premium.md) (a high-end
client site) or [`prompts/website-warmup.md`](prompts/website-warmup.md) first,
then the filled-in [`prompts/website-template.md`](prompts/website-template.md).

## Adding a tool

1. Add `tools/<name>.sh`. Make it safe to run twice: check before you
   install, so a container that already has the tool spends seconds on it.
2. Set any environment variables the tool needs in `~/.claude/settings.json`
   under `env`, not in a shell profile. Claude's commands always get that
   file's `env`; they do not read `.bashrc`.
3. Try it from a branch first: set `CLAUDE_TOOLS_REF=<branch>` in one
   environment, start a session, and read the `[claude-tools]` lines.
4. Add it to the Tools section above with what it costs at startup.
