---
name: hunt-idor
description: Methodology for finding IDOR (Insecure Direct Object Reference) and BOLA (Broken Object Level Authorization) bugs in web apps and APIs. Use whenever testing an authorized target that exposes object identifiers (user IDs, order IDs, document IDs, account numbers) in URLs, request bodies, or headers, or whenever the user asks how to test whether one account can access another account's data. Trigger this for any access-control testing on numeric or guessable identifiers, even if the user just says "can I see other users' data."
---

# Hunting IDOR / BOLA

IDOR is the highest-volume paid bug for newcomers, and it's a logic flaw, not a payload game. The whole class boils down to one question:

> **Can I reference an object that belongs to someone else, and does the server hand it over without checking I'm allowed?**

If yes, that's the bug. No injection, no encoding tricks. Just authorization the developer forgot to enforce.

## Before you touch anything

- Confirm the target and its identifiers are **in scope** for the program. Accessing another real user's data outside an authorized program is illegal, full stop.
- Use **two accounts you control** (account A and account B). You demonstrate the bug by accessing A's data *while authenticated as B*. Never pull a stranger's data to "prove" it — your own two accounts are sufficient proof and keep you clean.

## Where IDOR lives

Look anywhere the app references a specific object by an identifier you can see or guess:

- URLs: `/api/users/1043/profile`, `/invoice?id=8842`, `/documents/view/551`
- Request bodies: `{"account_id": 1043, "action": "view"}`
- Headers / cookies: `X-User-Id: 1043`
- GraphQL node IDs and query arguments
- Filenames and export paths: `/exports/report_1043.pdf`

As a developer, your edge: think about which endpoints *should* be scoped to the current user but take an ID as input anyway. Those are the candidates.

## The core test

1. As **account B**, capture a request that fetches or modifies B's own object (note B's object ID).
2. Swap B's ID for **account A's ID** (or an adjacent value).
3. Replay the request *with B's session*.
4. Read the response. If you get A's data back, that's IDOR.

Test all four verbs, not just GET — read, update, delete, and create-on-behalf-of are separate bugs:
- **GET** another user's object → information disclosure
- **PUT/PATCH** another user's object → unauthorized modification (usually higher severity)
- **DELETE** another user's object → unauthorized destruction
- **POST** creating something under another user's account

## ID patterns to try

- **Sequential integers**: increment/decrement (`1043` → `1042`, `1044`).
- **UUIDs/GUIDs**: harder, but check if they leak elsewhere (in other responses, JS bundles, error messages). A "random" ID isn't protection if the app hands it to you somewhere.
- **Encoded IDs**: base64, hex, or hashed values — decode them, change them, re-encode. `MTA0Mw==` is just `1043`.
- **Predictable formats**: timestamps, usernames, email-derived IDs.
- **Indirect references**: sometimes the ID is two hops away (an order ID that maps to a user). Chain them.

## Things that look fixed but aren't

- **Client-side hiding**: the UI doesn't show the button, but the API still answers. Always test the API directly.
- **Mass assignment cousin**: an endpoint scopes reads correctly but lets you set `"user_id"` or `"role"` in a write body. Try adding fields the form doesn't send.
- **Second-order**: the ID isn't accepted directly but gets stored and used later in a different request.
- **Wrapper bypass**: app blocks `id=1042` but allows `id[]=1042`, `id=1042,1043`, or the ID in a different content type (JSON vs form).

## Validate before you report

Run it through these gates so you don't waste a submission:

1. **Real impact now?** Can an attacker actually do this today against a real victim, with only their own account? If the "victim" object is one you also own, re-test with the IDs reversed to be sure it's authorization, not coincidence.
2. **Cross-account, not cross-session-of-same-account?** Make sure you're authenticated as B when you pull A's data. A common false positive: you're still holding A's session.
3. **Sensitive object?** Disclosing another user's PII, messages, or financial data is real. Disclosing a public object that's meant to be shared is not a bug.

## Writing it up

Triagers pay for clear, reproducible impact. Structure:

- **Summary**: one sentence — "Authenticated user B can read/modify user A's `<object>` via `<endpoint>` by changing the `<param>` value."
- **Steps**: exact requests for both accounts, IDs redacted to your own test accounts.
- **Impact**: what an attacker gains (read all users' invoices, take over arbitrary accounts, etc.) and at what scale (every sequential ID = entire user base).
- **PoC**: two requests side by side — B's legitimate request, then B's request with A's ID returning A's data.

Lead with impact. "Any user can read every other user's private messages by incrementing a single ID" gets paid. "IDOR found" gets closed as needs-more-info.
