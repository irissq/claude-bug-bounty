---
name: hunt-access-control
description: Methodology for finding broken access control and authentication/authorization bypass bugs — privilege escalation, missing function-level authorization, forced browsing to admin functions, and auth flow weaknesses. Use whenever testing an authorized target with multiple roles (user vs admin), protected endpoints, or login/session flows, or whenever the user asks how to test if a low-privilege account can reach high-privilege functionality. Trigger for any role-based, privilege, or authentication testing.
---

# Hunting Broken Access Control

Access control is the #1 category on the OWASP Top 10 for a reason: it's everywhere and it's logic-based, which means scanners are bad at it and humans who think like developers are good at it. That's you.

The class splits into two questions:

> **Authentication**: are you who you say you are?
> **Authorization**: are you allowed to do this specific thing?

Most paid bugs are authorization failures — the app knows who you are but doesn't properly check what you can do.

## Before you touch anything

- Read the **full program scope and rules first**. Many programs forbid certain auth attacks (e.g. anything resembling credential brute-force or testing real users' accounts). Stay inside the lines.
- Use **multiple accounts at different privilege levels** that you control: a low-priv user, and if the app offers it, an admin/manager. You prove escalation by reaching high-priv functions from the low-priv account.

## Function-level authorization (the big one)

The app hides an admin feature from the UI but the endpoint still works for anyone who calls it.

1. Map admin/privileged functions (log in as the high-priv account, or read the JS bundle — admin routes are often defined client-side: `/admin`, `/api/admin/users`, `/internal/*`).
2. Log in as the **low-priv** account.
3. Call those privileged endpoints directly with your low-priv session.
4. If they execute, that's broken function-level access control.

Test the actions, not just the pages: can a normal user hit `POST /api/users/{id}/promote`, `DELETE /api/posts/{any}`, `GET /api/admin/export`?

## Forced browsing

Guess or enumerate protected paths even when nothing links to them. Admin panels, debug endpoints, internal tools, old API versions (`/api/v1/` after they "moved to" `/api/v2/`). The app forgot to remove or protect them.

## Privilege escalation patterns

- **Role in the request**: the app sends `"role": "user"` in a profile update or registration body. Change it to `"admin"`. Surprisingly common.
- **Mass assignment**: add fields the form doesn't send (`"is_admin": true`, `"verified": true`, `"account_type": "premium"`).
- **Horizontal → vertical**: combine IDOR (reach another object) with a role change (become that object's admin).
- **Tenant isolation**: in multi-tenant SaaS, can org A reach org B's data or admin functions? High-value and your dev background helps you reason about how tenancy is (mis)implemented.

## Authentication flow weaknesses

- **Broken session handling**: does logout actually invalidate the token? Does the old session still work after a password change?
- **JWT issues**: `alg: none`, weak signing keys, unverified signatures, swapping the `sub`/`role` claim. Decode the token (it's just base64) and look at what it trusts.
- **Password reset flaws**: reset tokens that are guessable, don't expire, leak in the response, or let you set the `email`/`user` parameter to reset *someone else's* account.
- **MFA/2FA bypass**: can you skip the second factor by going straight to the post-login endpoint? Does the "remember me" flow weaken it?
- **OAuth/SSO**: `redirect_uri` manipulation, `state` parameter missing (CSRF on the OAuth flow), authorization code reuse.

## Things that look protected but aren't

- **Client-side gating**: the React app checks `if (user.isAdmin)` before showing a button. That check is cosmetic. The server is the only thing that matters — test it directly.
- **HTTP method confusion**: `GET /admin` is blocked but `POST /admin` or `HEAD /admin` slips through.
- **Path tricks**: `/admin` blocked, `/admin/`, `/Admin`, `/admin/.`, `/%61dmin` not.
- **Header trust**: app trusts `X-Forwarded-For`, `X-Original-URL`, or `X-Forwarded-Host` to make access decisions. Forge them.

## Validate before you report

1. **Did the privileged action actually execute** with the low-priv session, or did it just return a page that *looks* admin but does nothing?
2. **Is it the role, not a leftover session?** Confirm you're authenticated as the low-priv account when it works.
3. **Real consequence?** Reaching an admin page that shows no sensitive data and lets you do nothing is low/no impact. Reaching one that lets you read all users or change permissions is real.

## Writing it up

- **Summary**: "A low-privilege authenticated user can `<privileged action>` via `<endpoint>`, which should require `<admin/owner>` role."
- **Steps**: show the privileged request succeeding with the low-priv session's token, redacted to your test accounts.
- **Impact**: spell out the worst case — full admin takeover, read/modify all tenants, delete any user's content.
- Lead with the blast radius. Access control bugs are graded on how much an attacker can reach, so make that explicit.
