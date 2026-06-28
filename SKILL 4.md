---
name: hunt-xss
description: Methodology for finding XSS (Cross-Site Scripting) bugs — reflected, stored, and DOM-based — where user input is rendered as executable script in another user's browser. Use whenever testing an authorized target with any input that gets displayed back (search boxes, profile fields, comments, URL parameters, error messages) or whenever the user asks how to test if they can inject JavaScript. Trigger for any input-reflection or client-side injection testing.
---

# Hunting XSS

XSS is the canonical web bug and the best one for learning the testing *mindset*: send input, watch where it lands, see if you can break out of its context into executable script. It's also still paid well when the impact is real (account takeover via stored XSS especially).

> **The bug**: your input gets rendered in someone's browser as code instead of data.

## Before you touch anything

- Confirm in scope. Self-XSS (you can only fire it in your own browser, no path to a victim) is usually **not** rewarded — programs reject it. Aim for input that reaches *other* users.
- Use a **harmless proof payload**. The industry standard PoC is `alert(document.domain)` or a DNS/HTTP callback to a server you control. Never use XSS to actually steal real users' sessions or data — proving execution in the right context is the finding. Demonstrating impact ≠ exploiting real victims.

## The three types

- **Reflected**: input in the request is echoed straight back in the response. Needs the victim to click a crafted link. Lower severity, but real.
- **Stored**: input is saved (comment, profile, filename) and rendered to *other* users later. Highest severity — fires automatically on victims, can chain to account takeover.
- **DOM-based**: the injection happens entirely client-side in JavaScript; the payload may never touch the server. Found by reading the JS, not just the responses.

## The core method

1. **Inject a unique marker** into every input — something easy to grep for, like `xss7391`. Don't lead with a payload; lead with a tracer.
2. **Find where it lands** in the response or the DOM. Search for your marker.
3. **Identify the context** it landed in. This is the whole game:
   - Inside HTML body: `<div>xss7391</div>`
   - Inside an HTML attribute: `<input value="xss7391">`
   - Inside a `<script>` block: `var x = "xss7391"`
   - Inside a URL/href: `<a href="xss7391">`
   - Inside a JS event handler or framework binding
4. **Craft the breakout for that specific context.** Different context, different escape:
   - HTML body → try a tag: `<script>alert(document.domain)</script>` or, more reliably past filters, an event-handler tag like `<img src=x onerror=alert(document.domain)>`.
   - Double-quoted attribute → close it first: `"><img src=x onerror=alert(document.domain)>`.
   - Inside a script string → break the string/statement: `";alert(document.domain)//`.
5. **Check what's reflected back** — did your special characters (`<`, `>`, `"`, `'`) survive, or were they encoded/stripped? That tells you what filtering is in play.

## DOM XSS specifics

Read the JavaScript. Look for **sources** (where attacker input enters: `location.hash`, `location.search`, `document.referrer`, `postMessage`, `localStorage`) flowing into **sinks** (where it becomes code: `innerHTML`, `document.write`, `eval`, `setTimeout`, jQuery `.html()`, framework `dangerouslySetInnerHTML`). A source reaching a sink without sanitization is DOM XSS. Browser devtools and source-mapping help here, and this is where your dev skills shine.

## Filter bypass directions (when basic payloads get blocked)

- **Case/encoding**: mixed case tags, HTML entities, URL encoding, double encoding.
- **Event handlers** when `<script>` is blocked: `onerror`, `onload`, `onfocus`, `onmouseover`, `onanimationstart`.
- **Tag variety**: `<svg>`, `<img>`, `<details>`, `<iframe>` when others are filtered.
- **Broken syntax the parser still accepts**: missing quotes, extra brackets, null bytes.
- **mXSS / mutation**: input that's safe until the browser's parser "fixes" it into something executable (DOMPurify bypasses live here).
- **Framework-specific**: template injection in client-side frameworks, or sinks the framework trusts.

Match the bypass to the filter you actually observed in step 5 — don't spray a payload list blindly.

## Things that look like XSS but aren't (or won't pay)

- **Self-XSS only**: you can fire it but there's no way to deliver it to another user. Programs reject these unless you can chain a delivery (e.g. via CSRF or a stored vector).
- **Reflected but no execution**: your marker appears but special characters are encoded — it's reflected text, not XSS.
- **Already-mitigated**: a strong Content-Security-Policy may block execution even when injection works. Note CSP presence; sometimes there's a CSP bypass, sometimes the bug is dead.

## Validate before you report

1. **Does it execute in a victim's context?** Confirm the `alert`/callback actually fires, in the target's origin, in a scenario a real attacker could trigger against someone else.
2. **Stored vs reflected vs self** — be honest about which. It sets severity and whether it's even in-scope.
3. **Delivery path exists?** For reflected, you need a clickable victim-facing URL. For stored, confirm it renders for *other* users, not just you.

## Writing it up

- **Summary**: "Stored/Reflected/DOM XSS in `<field/endpoint>` — user input is rendered without sanitization in `<context>`, executing arbitrary JavaScript in the victim's session."
- **Steps**: the exact input, where it lands, and the firing payload. For stored, show that it executes when a *different* user views the page.
- **Impact**: state the realistic worst case for this app — session/account takeover, action-on-behalf-of-victim, credential theft. For an admin-viewed stored XSS, that's often full admin compromise.
- **PoC**: a screenshot/recording of `alert(document.domain)` firing in the target origin, plus the request. Keep the payload benign.
