#!/usr/bin/env bash
# Security checks that work from a cloud session. The eight security skills
# (tools/skill-picks.sh) were written for a normal computer; three things they
# rely on do not work here, found 2026-11-27:
#   - TLS: every outbound connection ends at the session's own gateway, so a
#     scanner run here (sslyze, openssl s_client) reads the gateway's
#     certificate, never the site's.
#   - DNS: the container's resolver answers address (A/AAAA) lookups only. TXT,
#     MX and NS come back empty, so SPF and DMARC records look missing.
#   - The headers skill's script grades a site it could not reach as "A".
# This installs four small commands that give true answers instead (Python
# standard library and curl only, nothing downloaded):
#   doh               DNS over HTTPS: any record type, for any name
#   email-auth-check  SPF, DMARC, MX and DKIM for a domain, read through doh
#   headers-check     the headers skill's script, refusing to grade a site
#                     that did not answer
#   tls-check         TLS grade, protocols, certificate expiry and known
#                     weaknesses, measured from outside by Qualys SSL Labs
# and a `security-scanners` skill that says when to use them and how to add
# the heavier scanners (on-demand/security-scanners.sh, about 2 minutes).
set -euo pipefail
log() { printf '[security-scanners-setup] %s\n' "$*"; }

# 1. doh
cat > /usr/local/bin/doh <<'PY'
#!/usr/bin/env python3
"""doh: look up a DNS record over HTTPS.

  doh TXT _dmarc.example.com
  doh MX example.com
  doh --json CAA example.com

Prints one record per line. Exit codes:
  0  records found
  1  the lookup worked and there is no such record (stderr says NXDOMAIN or NODATA)
  2  the lookup itself failed: say "could not check", never "missing"

Cloud sessions need this because the container's own resolver answers A and
AAAA only; dig, nslookup and Python's dns.resolver return nothing for TXT, MX
and NS there.
"""
import json, re, sys, urllib.parse, urllib.request

RESOLVERS = ("https://cloudflare-dns.com/dns-query", "https://dns.google/resolve")
TYPES = {1: "A", 2: "NS", 5: "CNAME", 6: "SOA", 15: "MX", 16: "TXT", 28: "AAAA",
         33: "SRV", 43: "DS", 48: "DNSKEY", 257: "CAA"}


def query(name, rtype):
    """Return (rcode, answers) or raise the last error if every resolver failed."""
    last = None
    for base in RESOLVERS:
        url = base + "?" + urllib.parse.urlencode({"name": name, "type": rtype})
        req = urllib.request.Request(url, headers={"accept": "application/dns-json"})
        try:
            with urllib.request.urlopen(req, timeout=10) as r:
                d = json.load(r)
            return d.get("Status", -1), d.get("Answer", []) or []
        except Exception as e:  # network, proxy or a malformed reply
            last = e
    raise last


def text(data):
    """TXT data arrives as one or more quoted chunks; join them as DNS does."""
    parts = re.findall(r'"((?:[^"\\]|\\.)*)"', data)
    return "".join(parts) if parts else data


def main():
    args = [a for a in sys.argv[1:] if a != "--json"]
    as_json = "--json" in sys.argv[1:]
    if len(args) != 2:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    rtype, name = args[0].upper(), args[1].rstrip(".")
    try:
        rcode, answers = query(name, rtype)
    except Exception as e:
        print(f"doh: lookup failed, could not check {rtype} {name}: {e}", file=sys.stderr)
        return 2
    if rcode not in (0, 3):
        print(f"doh: resolver error (rcode {rcode}) for {rtype} {name}", file=sys.stderr)
        return 2
    wanted = [a for a in answers if TYPES.get(a.get("type")) == rtype]
    if as_json:
        print(json.dumps({"name": name, "type": rtype, "rcode": rcode, "answers": answers}, indent=2))
    else:
        for a in wanted:
            print(text(a["data"]) if rtype == "TXT" else a["data"])
    if not wanted:
        print(f"doh: no {rtype} record for {name} ({'NXDOMAIN' if rcode == 3 else 'NODATA'})", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
PY
chmod 0755 /usr/local/bin/doh

# 2. email-auth-check
cat > /usr/local/bin/email-auth-check <<'PY'
#!/usr/bin/env python3
"""email-auth-check: read a domain's SPF, DMARC, MX and DKIM records.

  email-auth-check example.com
  email-auth-check mail.example.com resend          # also try DKIM selector "resend"
  email-auth-check --json example.com

Passive: it only reads public DNS (over HTTPS, through `doh`). It changes
nothing. Exit 0 when every lookup worked, 2 when any lookup failed, in which
case the affected line says "could not check" and must not be read as missing.

DKIM selectors cannot be listed from outside. This tries the ones given plus a
few common ones; finding none proves nothing. The real selector is in the
DKIM-Signature header (s=) of an email the domain sent.
"""
import json, subprocess, sys

COMMON_SELECTORS = ["resend", "google", "default", "selector1", "selector2", "k1", "k2",
                    "s1", "s2", "mail", "brevo1", "brevo2", "mandrill", "zoho", "titan1"]
FAILED = object()


def lookup(rtype, name):
    """A list of records, [] when there is none, FAILED when the lookup failed."""
    p = subprocess.run(["doh", rtype, name], capture_output=True, text=True)
    if p.returncode == 2:
        return FAILED
    return [l for l in p.stdout.splitlines() if l.strip()]


def spf_lookups(record, seen, depth=0):
    """Count the DNS lookups an SPF record costs (the limit is 10)."""
    count = 0
    for term in record.split()[1:]:
        t = term.lstrip("+-~?").lower()
        target = None
        if t.startswith("include:"):
            target = t[8:]
        elif t.startswith("redirect="):
            target = t[9:]
        elif t in ("a", "mx", "ptr") or t.startswith(("a:", "a/", "mx:", "mx/", "exists:", "ptr:")):
            count += 1
        if target:
            count += 1
            if target not in seen and depth < 8:
                seen.add(target)
                sub = lookup("TXT", target)
                if sub is not FAILED:
                    for s in sub:
                        if s.lower().startswith("v=spf1"):
                            count += spf_lookups(s, seen, depth + 1)
    return count


def main():
    args = [a for a in sys.argv[1:] if a != "--json"]
    if not args:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    domain, extra = args[0].lower().rstrip("."), args[1:]
    out = {"domain": domain, "failed_lookups": [], "findings": []}
    note = out["findings"].append

    mx = lookup("MX", domain)
    out["mx"] = None if mx is FAILED else mx
    if mx is FAILED:
        out["failed_lookups"].append("MX")

    txt = lookup("TXT", domain)
    if txt is FAILED:
        out["failed_lookups"].append("SPF")
        out["spf"] = None
    else:
        spf = [t for t in txt if t.lower().startswith("v=spf1")]
        out["spf"] = spf
        if not spf:
            note("SPF: no record. Anyone can send mail claiming to be this domain and pass no check."
                 if out["mx"] else "SPF: no record. If this domain never sends mail, publish \"v=spf1 -all\".")
        elif len(spf) > 1:
            note(f"SPF: {len(spf)} records. More than one is an error (permerror) and SPF fails for all mail; merge them into one.")
        else:
            rec = spf[0]
            last = rec.split()[-1].lower()
            if "redirect=" not in rec.lower():
                if last == "+all":
                    note("SPF: ends in +all, which authorises every sender on the internet.")
                elif last == "?all":
                    note("SPF: ends in ?all (neutral), which protects nothing.")
                elif last == "~all":
                    note("SPF: ends in ~all (soft fail). Fine while DMARC is enforced; otherwise move to -all once every sender is listed.")
                elif last != "-all":
                    note("SPF: has no \"all\" at the end, so unlisted senders are treated as neutral.")
            n = spf_lookups(rec, {domain})
            out["spf_dns_lookups"] = n
            if n > 10:
                note(f"SPF: needs {n} DNS lookups; the limit is 10, so receivers treat it as an error.")

    dm = lookup("TXT", f"_dmarc.{domain}")
    if dm is FAILED:
        out["failed_lookups"].append("DMARC")
        out["dmarc"] = None
    else:
        dmarc = [t for t in dm if t.lower().startswith("v=dmarc1")]
        out["dmarc"] = dmarc
        if not dmarc:
            parent = ".".join(domain.split(".")[-2:])
            inherited = [] if parent == domain else lookup("TXT", f"_dmarc.{parent}")
            if inherited is FAILED:
                out["failed_lookups"].append("DMARC (parent)")
            elif inherited and any(t.lower().startswith("v=dmarc1") for t in inherited):
                out["dmarc_inherited_from"] = parent
                out["dmarc"] = dmarc = [t for t in inherited if t.lower().startswith("v=dmarc1")]
            else:
                note("DMARC: no record. Receivers are given no policy, and nobody is told about spoofed mail.")
        if len(dmarc) > 1:
            note(f"DMARC: {len(dmarc)} records; receivers ignore DMARC entirely when there is more than one.")
        elif dmarc:
            tags = dict(p.strip().split("=", 1) for p in dmarc[0].split(";") if "=" in p)
            tags = {k.strip().lower(): v.strip() for k, v in tags.items()}
            policy = tags.get("sp" if "dmarc_inherited_from" in out and "sp" in tags else "p", "").lower()
            out["dmarc_policy"] = policy
            if policy == "none":
                note("DMARC: p=none. Monitoring only: spoofed mail is still delivered. Move to quarantine, then reject, once reports show every real sender passes.")
            elif policy == "quarantine":
                note("DMARC: p=quarantine. Spoofed mail goes to spam. p=reject is the finished state.")
            if tags.get("pct") not in (None, "100"):
                note(f"DMARC: pct={tags['pct']}, so the policy covers only part of the mail.")
            if "rua" not in tags:
                note("DMARC: no rua address, so no reports arrive and a broken sender goes unnoticed.")

    out["dkim"] = {}
    for sel in list(dict.fromkeys(extra + COMMON_SELECTORS)):
        name = f"{sel}._domainkey.{domain}"
        r = lookup("TXT", name)
        if r is FAILED:
            out["failed_lookups"].append(f"DKIM {sel}")
            continue
        if not r:
            r = lookup("CNAME", name)
            if r is FAILED or not r:
                continue
            r = [f"CNAME {c}" for c in r]
        out["dkim"][sel] = r
        if any("p=;" in x.replace(" ", "") or x.replace(" ", "").endswith("p=") for x in r):
            note(f"DKIM: selector {sel} has an empty key (p=), which means revoked.")

    if "--json" in sys.argv[1:]:
        print(json.dumps(out, indent=2))
    else:
        show = lambda v: "could not check" if v is None else ("none" if not v else "\n      ".join(v))
        print(f"Email authentication for {domain}")
        print(f"  MX:    {show(out['mx'])}")
        print(f"  SPF:   {show(out['spf'])}")
        if "spf_dns_lookups" in out:
            print(f"         ({out['spf_dns_lookups']} of 10 allowed DNS lookups)")
        print(f"  DMARC: {show(out['dmarc'])}" + (f"   (inherited from {out['dmarc_inherited_from']})" if "dmarc_inherited_from" in out else ""))
        if out["dkim"]:
            for sel, recs in out["dkim"].items():
                print(f"  DKIM:  {sel}: {recs[0][:90]}{'...' if len(recs[0]) > 90 else ''}")
        elif any(f.startswith("DKIM") for f in out["failed_lookups"]):
            print("  DKIM:  could not check")
        else:
            print("  DKIM:  none of the tried selectors exist (this proves nothing; pass the real selector)")
        print("  Findings:" if out["findings"] else "  Findings: none")
        for f in out["findings"]:
            print(f"    - {f}")
        if out["failed_lookups"]:
            print(f"  COULD NOT CHECK: {', '.join(out['failed_lookups'])}. These are not findings; run it again.")
    return 2 if out["failed_lookups"] else 0


if __name__ == "__main__":
    sys.exit(main())
PY
chmod 0755 /usr/local/bin/email-auth-check

# 3. headers-check
cat > /usr/local/bin/headers-check <<'SH'
#!/usr/bin/env bash
# headers-check <url> [path1,path2,...]
# Runs the security-headers skill's audit script, but only after confirming
# every page answered. On its own that script skips a page it could not fetch
# and grades the empty result "A", so a typo or an outage reads as a pass.
# Exit 2, and no grade, when any page did not answer. Passive: plain GETs.
# Note: the grade comes from the FIRST path only; the others are listed as
# findings but do not move it.
set -uo pipefail
[ $# -ge 1 ] || { sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
url=$1; paths=${2:-/}
case "$url" in http://*|https://*) ;; *) url="https://$url" ;; esac
script="$HOME/.claude/skills/performing-security-headers-audit/scripts/agent.py"
[ -f "$script" ] || { echo "headers-check: $script is missing (tools/skill-picks.sh did not install)" >&2; exit 2; }
python3 -c "import requests" 2>/dev/null || { echo "headers-check: Python's requests library is missing" >&2; exit 2; }
bad=0
IFS=',' read -ra list <<< "$paths"
for p in "${list[@]}"; do
  code=$(curl -sS -L -o /dev/null --max-time 20 -w '%{http_code} %{url_effective}' "${url%/}$p" 2>/tmp/headers-check.err) || code="000"
  if [ "${code%% *}" = "000" ]; then
    echo "headers-check: NO ANSWER from ${url%/}$p: $(head -c 200 /tmp/headers-check.err)" >&2; bad=1
  else
    echo "headers-check: ${url%/}$p -> HTTP $code" >&2
  fi
done
[ "$bad" = 0 ] || { echo "headers-check: not graded, because a page did not answer." >&2; exit 2; }
exec python3 -W ignore::DeprecationWarning "$script" "$url" "$paths"
SH
chmod 0755 /usr/local/bin/headers-check

# 4. tls-check
cat > /usr/local/bin/tls-check <<'PY'
#!/usr/bin/env python3
"""tls-check: measure a site's TLS from outside, with Qualys SSL Labs.

  tls-check www.example.com            use a result up to 24 hours old, else scan
  tls-check --new www.example.com      force a fresh scan
  tls-check --json www.example.com     the full SSL Labs report

A TLS scanner run inside a cloud session (sslyze, openssl s_client, testssl)
reads the session gateway's certificate, never the site's, so its results are
wrong. SSL Labs connects from its own servers and sees what visitors see.

This is an ACTIVE test: SSL Labs makes a few hundred TLS handshakes to the
site over about two minutes. Use it only on the user's own sites, after they
say yes. Results are not published on SSL Labs' public board (publish=off).
The service is free, under https://www.ssllabs.com/about/terms.html.
Exit 0 with a report, 2 when the scan could not be completed.
"""
import datetime, json, sys, time, urllib.parse, urllib.request

API = "https://api.ssllabs.com/api/v3/analyze"
PROTOCOL_OK = {"TLS 1.2", "TLS 1.3"}
WEAKNESSES = [  # (field, value that means vulnerable, plain name)
    ("heartbleed", True, "Heartbleed"), ("poodle", True, "POODLE (SSL 3)"),
    ("freak", True, "FREAK"), ("logjam", True, "Logjam"),
    ("drownVulnerable", True, "DROWN"), ("vulnBeast", True, "BEAST"),
    ("supportsRc4", True, "RC4 ciphers accepted"),
]
NUMERIC_WEAKNESSES = [  # field: values that mean vulnerable
    ("poodleTls", {2}, "POODLE (TLS)"), ("openSslCcs", {2, 3}, "OpenSSL CCS injection"),
    ("openSSLLuckyMinus20", {2}, "OpenSSL padding oracle (CVE-2016-2107)"),
    ("ticketbleed", {2}, "Ticketbleed"), ("bleichenbacher", {2, 3}, "ROBOT"),
    ("zombiePoodle", {2, 3}, "Zombie POODLE"), ("goldenDoodle", {4, 5}, "GOLDENDOODLE"),
]


def call(params):
    url = API + "?" + urllib.parse.urlencode(params)
    for attempt in range(4):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "tls-check"}), timeout=30) as r:
                return json.load(r)
        except urllib.error.HTTPError as e:
            if e.code in (429, 503, 529) and attempt < 3:  # busy: SSL Labs asks callers to wait
                time.sleep(20)
                continue
            raise
    raise RuntimeError("SSL Labs stayed busy")


def day(ms):
    return datetime.datetime.fromtimestamp(ms / 1000, datetime.timezone.utc) if ms else None


def main():
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    hosts = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(hosts) != 1 or flags - {"--new", "--json"}:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    host = hosts[0].split("://")[-1].split("/")[0]
    base = {"host": host, "publish": "off", "all": "done"}
    first = dict(base, startNew="on") if "--new" in flags else dict(base, fromCache="on", maxAge="24")
    try:
        d = call(first)
        deadline, last = time.time() + 600, None
        while d.get("status") not in ("READY", "ERROR"):
            if time.time() > deadline:
                print("tls-check: SSL Labs did not finish in 10 minutes; run it again later.", file=sys.stderr)
                return 2
            msg = "; ".join(f"{e.get('ipAddress')}: {e.get('statusDetailsMessage') or e.get('statusMessage')}" for e in d.get("endpoints", [])) or d.get("status")
            if msg != last:
                print(f"tls-check: {msg}", file=sys.stderr)
                last = msg
            time.sleep(15)
            d = call(base)
    except Exception as e:
        print(f"tls-check: could not reach SSL Labs or finish the scan: {e}", file=sys.stderr)
        return 2
    if d.get("status") == "ERROR":
        print(f"tls-check: SSL Labs could not scan {host}: {d.get('statusMessage')}", file=sys.stderr)
        return 2
    if "--json" in flags:
        print(json.dumps(d, indent=2))
        return 0

    tested = day(d.get("testTime"))
    print(f"TLS report for {host} (SSL Labs, tested {tested:%Y-%m-%d %H:%M} UTC)" if tested else f"TLS report for {host}")
    findings = []
    now = datetime.datetime.now(datetime.timezone.utc)
    for c in d.get("certs", [])[:1]:  # the leaf certificate
        end = day(c.get("notAfter"))
        if end:
            left = (end - now).days
            print(f"  Certificate: {c.get('subject', '?')}, expires {end:%Y-%m-%d} ({left} days), issued by {c.get('issuerSubject', '?')}")
            if left < 0:
                findings.append("The certificate has expired.")
            elif left < 15:
                findings.append(f"The certificate expires in {left} days.")
    for e in d.get("endpoints", []):
        det = e.get("details") or {}
        protos = [f"{p.get('name')} {p.get('version')}" for p in det.get("protocols", [])]
        print(f"  {e.get('ipAddress')}: grade {e.get('grade') or e.get('statusMessage')}"
              + (" (with warnings)" if e.get("hasWarnings") else "")
              + (f", protocols {', '.join(protos)}" if protos else ""))
        if e.get("grade") and e["grade"][0] not in "A":
            findings.append(f"{e.get('ipAddress')} is graded {e['grade']}.")
        old = [p for p in protos if p not in PROTOCOL_OK]
        if old:
            findings.append(f"{e.get('ipAddress')} still accepts {', '.join(old)}.")
        if protos and "TLS 1.3" not in protos:
            findings.append(f"{e.get('ipAddress')} does not offer TLS 1.3.")
        for field, bad, name in WEAKNESSES:
            if det.get(field) is bad:
                findings.append(f"{e.get('ipAddress')}: vulnerable to {name}.")
        for field, bad, name in NUMERIC_WEAKNESSES:
            if det.get(field) in bad:
                findings.append(f"{e.get('ipAddress')}: vulnerable to {name}.")
        hsts = (det.get("hstsPolicy") or {}).get("status")
        if hsts and hsts != "present":
            findings.append(f"{e.get('ipAddress')}: HSTS is {hsts}.")
    print("  Findings:" if findings else "  Findings: none")
    for f in dict.fromkeys(findings):
        print(f"    - {f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
PY
chmod 0755 /usr/local/bin/tls-check
log "doh, email-auth-check, headers-check, tls-check ready"

# 5. The skill
mkdir -p "$HOME/.claude/skills/security-scanners"
cat > "$HOME/.claude/skills/security-scanners/SKILL.md" <<'MD'
---
name: security-scanners
description: Read before running any security check from this session - a TLS/SSL scan, an SPF/DKIM/DMARC or other DNS lookup, a security-headers grade, a secret scan (Gitleaks), an npm package or lockfile check (GuardDog, OSV-Scanner) or a lookalike-domain search (dnstwist). Says which checks give wrong answers in a cloud session and the commands that give right ones, and installs the scanners that are not here yet.
---

# Security checks from a cloud session

The eight security skills assume a normal computer. Three of their checks give
**wrong answers** here, in the direction that hides or invents a problem. Use
the commands below instead; all four are installed at session start.

| Check | What goes wrong here | Use |
|---|---|---|
| TLS / certificates | Every outbound connection ends at this session's gateway. `sslyze`, `openssl s_client` and `testssl` read the **gateway's** certificate (issuer "Anthropic ... Egress Gateway"), never the site's | `tls-check <host>` |
| DNS: TXT, MX, NS, CAA | The container's resolver answers A/AAAA only. `dig` is absent, and Python's `dns.resolver` (which the DMARC skill's script uses) returns nothing, so real SPF and DMARC records look **missing** | `doh <TYPE> <name>`, `email-auth-check <domain>` |
| Security-headers grade | The skill's `agent.py` skips a page it could not fetch and grades the empty result **A** | `headers-check <url> [paths]` |

```bash
doh TXT _dmarc.example.com          # exit 1 = no record, exit 2 = lookup failed
email-auth-check example.com resend # SPF, DMARC, MX, DKIM (extra selectors after the domain)
headers-check https://www.example.com /,/login
tls-check www.example.com           # ACTIVE: ask first (see below)
```

- **A failed lookup is never a finding.** `doh` and `email-auth-check` exit 2
  and say "could not check"; report that, not "missing".
- **`tls-check` is an active test**: Qualys SSL Labs makes a few hundred TLS
  handshakes to the site over about two minutes, from its own servers. Ask the
  user before the first run on each site. Reading headers and DNS is passive.
- HTTP response headers and page content do come through the gateway unchanged,
  so `curl -I`, `headers-check`, Playwright and Chrome DevTools are reliable.
- Sites on Vercel, Cloudflare or Railway get their protocols and ciphers from
  the host. What the owner can get wrong is the certificate (expiry, a domain
  left off it), HSTS, redirects between apex and www, and Cloudflare's SSL mode
  and minimum TLS version. Check those before anything exotic.

## The heavier scanners (on demand, about 2 minutes)

Not installed at session start. Install them when a task needs one:

```bash
command -v gitleaks >/dev/null || curl -fsSL https://raw.githubusercontent.com/CyberPro-Marketing/claude-tools/main/on-demand/security-scanners.sh | bash
```

| Command | For | Skill |
|---|---|---|
| `gitleaks` | Secrets in a repository and its whole history | implementing-secret-scanning-with-gitleaks |
| `guarddog` | Malware signs in an npm package or a `package.json` | detecting-malicious-npm-packages |
| `osv-scanner` | Known-vulnerable and known-malicious versions in a lockfile | detecting-malicious-npm-packages |
| `dnstwist` | Registered lookalikes of a domain | analyzing-typosquatting-domains-with-dnstwist |

```bash
gitleaks detect --source . --redact --no-banner          # always --redact
osv-scanner scan source --lockfile package-lock.json
guarddog npm verify package.json
dnstwist --registered --format json example.com
```

- **Always pass `--redact` to Gitleaks**, and never paste a found secret into
  chat, a commit or a report: name the file, line, commit and kind of secret.
  A secret that reached a public repository is burned; the fix is rotating it,
  and removing it from history comes second.
- `dnstwist` finds registered lookalikes through A records, which work here.
  Its MX and NS columns come back empty for the DNS reason above; check a
  suspicious result with `doh MX <domain>`.
- `guarddog` reports that two metadata rules failed to run
  (`unclaimed_maintainer_email_domain`, `potentially_compromised_email_domain`:
  they need WHOIS, which is refused here) and may print "Failed to download new
  cache data". Its source-code rules, the ones that find malware, still run.
- `sslyze` is deliberately not installed: it cannot give a true answer here.

## Rules

- Only the user's own sites, domains, repositories and services.
- Passive first (headers, DNS, certificates already issued, code). Ask before
  any active test against a live site.
- Never ask for, print or store a secret. Verify a fix by its effect.
MD
log "skill ready"
