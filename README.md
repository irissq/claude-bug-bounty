# Bug Bounty Skills for Claude Code

Four hand-written skill files for learning to hunt real vuln classes within **authorized** bug bounty programs. These teach methodology — how to recognize, test, validate, and report a bug class. They are not autonomous scanners and there is no "autopilot." You drive; the skills give Claude the playbook to guide you.

## What's here

| Skill | Class | Why it's a good starter |
|-------|-------|-------------------------|
| `hunt-idor` | IDOR / BOLA | Highest-volume newcomer bug. Pure logic, no payloads. |
| `hunt-access-control` | Broken access control / auth bypass | #1 OWASP category. Your dev brain is the edge. |
| `hunt-ssrf` | Server-Side Request Forgery | High value, conceptually clean. |
| `hunt-xss` | Cross-Site Scripting | The canonical class for learning the testing mindset. |

## Install

Copy the skill folders into your Claude Code skills directory:

```bash
# Project-level (this project only)
cp -r skills/* .claude/skills/

# Or global (all projects)
cp -r skills/* ~/.claude/skills/
```

Each loads automatically when its description matches what you're working on. Or invoke explicitly: "use the hunt-idor skill to help me test this endpoint."

## Read them before you run them

You're a developer. Read every line first — both to learn the methodology and because blindly trusting security tooling you didn't audit is exactly the mistake these skills teach you to find in other people's code. They're plain markdown. Nothing hidden.

## Non-negotiable rules (these are in every skill, repeated here so you can't miss them)

1. **Authorized scope only.** Test only targets and assets a bug bounty program explicitly puts in scope, in writing. Touching anything else is illegal regardless of intent.
2. **Use your own test accounts.** Prove bugs with two accounts you control. Never pull a real stranger's data to "demonstrate" a finding.
3. **Demonstrate reach, not damage.** Proving a bug exists (a benign `alert`, a collaborator ping, your own two accounts) is the finding. Actually stealing real credentials, exfiltrating real user data, or pivoting to out-of-scope systems is not "proof" — it's crossing into attack.
4. **Validate before reporting.** Run the validation gate in each skill. A 30-second sanity check saves you from burning reputation on false positives and AI-slop reports that get accounts banned.
5. **No mass-automated submission.** These skills guide *your manual testing*. Don't wire them into a loop that auto-submits. That's the fast path to a platform ban.

## What these don't cover

No credential spraying, no autonomous hunt loops, no weaponized exploit chains. If you want more classes later (SQLi, SSTI, XXE, request smuggling, OAuth), the same structure extends — ask and we'll build them the same way.
