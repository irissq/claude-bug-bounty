---
name: hunt-ssrf
description: Methodology for finding SSRF (Server-Side Request Forgery) bugs — making a target server send requests to destinations the attacker controls, including internal services and cloud metadata endpoints. Use whenever testing an authorized target that fetches URLs, imports remote content, generates previews/thumbnails, processes webhooks, or accepts any user-supplied URL or hostname. Trigger whenever a feature takes a URL as input or the user asks how to test whether they can make the server make requests on their behalf.
---

# Hunting SSRF

SSRF is high-value ($1K–$15K range typically) and conceptually clean: you trick the **server** into making a request *for* you. Because the request comes from inside the target's network, it can reach things you can't — internal admin panels, cloud metadata, databases, neighboring services.

> **The bug**: user-controlled input ends up as the destination of a request the server makes.

## Before you touch anything

- Confirm in scope. SSRF can reach internal infrastructure — only test where the program explicitly authorizes it, and **never** pivot to systems outside scope even if SSRF makes them reachable.
- Use a **collaborator/interaction server** you control (Burp Collaborator, interactsh, or your own logging endpoint) to detect blind SSRF. This is the safe way to prove the server reached out without touching anything internal.

## Where SSRF lives

Anywhere the server takes a URL, hostname, or fetches remote content:

- URL preview / link unfurling ("paste a link, we show a preview")
- Image/avatar fetch-by-URL, PDF/HTML-to-image renderers
- Webhooks and callback URLs
- File import / "import from URL"
- XML parsers (XXE can become SSRF)
- PDF generators, document converters
- Any `url=`, `uri=`, `callback=`, `webhook=`, `src=`, `dest=`, `redirect=`, `feed=`, `host=` parameter
- Server-side integrations that take an endpoint config

As a developer: look for any feature where the backend, not your browser, goes and fetches something.

## The core test

1. Find an input that becomes a server-side request destination.
2. Point it at **your collaborator URL**.
3. If your collaborator logs a hit from the target's server IP, the server is making attacker-controlled requests. That's at minimum blind SSRF.
4. Now test what it can reach internally — carefully, within scope.

## Escalation targets (the part that makes it pay)

- **Cloud metadata endpoints**: the classic high-impact target. On many cloud setups an internal metadata service holds credentials/config. Reaching it can expose keys. Demonstrate *reachability* for your report; don't exfiltrate and use real credentials — proving you can hit the endpoint and that it returns data is the finding.
- **Internal services**: `localhost`, `127.0.0.1`, `169.254.x.x`, internal RFC1918 ranges (`10.x`, `192.168.x`, `172.16–31.x`), internal hostnames.
- **Port scanning**: different response times/errors for open vs closed internal ports let you map the internal network.
- **Protocol smuggling**: `file://` (read local files), `gopher://` (craft raw requests to internal services), `dict://`. Test which schemes the fetcher accepts.

## Filter bypasses (when they tried to block it)

Apps often blocklist `127.0.0.1` and `localhost`. Ways around naive filters:

- Alternate localhost: `127.1`, `127.0.0.1.nip.io`, `0.0.0.0`, `[::1]`, `0`, decimal/octal/hex IP encodings of `127.0.0.1`.
- DNS rebinding: a hostname you control that resolves to an external IP on first lookup and an internal IP on the second.
- Redirect chaining: your server returns a 302 to the internal target (the filter checks your URL, the fetcher follows the redirect).
- Embedded credentials / confusion: `http://expected-host@attacker.com`, `http://attacker.com#expected-host`.
- Open redirect on the target's own domain → SSRF (the allowlist passes, the redirect lands internally).

## Things that look like SSRF but aren't

- The "request" is actually made by *your* browser (client-side), not the server — that's not SSRF, check the source IP in your collaborator logs.
- The server fetches but only ever its own fixed URL with your input in a non-destination field.

## Validate before you report

1. **Confirm the request originates server-side** — the collaborator hit comes from the target's IP range, not yours.
2. **Demonstrate reach, not damage**: show you can hit an internal/metadata endpoint and that it responds. You do not need to (and shouldn't) extract and abuse real secrets to prove the bug.
3. **Severity depends on reach**: blind SSRF to your own collaborator is real but lower; SSRF that returns internal responses or reaches cloud metadata is high/critical. Be honest about which you've shown.

## Writing it up

- **Summary**: "The `<feature>` endpoint fetches a user-supplied URL server-side, allowing requests to internal resources including `<what you reached>`."
- **Steps**: the request with your collaborator URL, plus the collaborator log showing the target's server hitting it. Then the request reaching an internal endpoint and its response (redact any real secrets).
- **Impact**: tie it to concrete reach — internal service access, cloud metadata/credential exposure, internal network mapping. State the realistic worst case for *this* target's environment.
- For blind SSRF, the collaborator interaction log *is* your proof. Include it.
