# Pausentry: Full Project Context (paste this whole file into any AI assistant)

> **How to use:** copy this entire file into ChatGPT, Claude, Gemini, etc. as your first message (or upload it as a file). Then add a task, such as one of the starter prompts at the bottom. It's self-contained, so the AI doesn't need the repo, the other docs, or the research files.
>
> **Note for the AI reading this:** this is the authoritative summary of a hackathon project as of December 2026. Treat the statistics as coming from the team's research, with sources named. Flag anything that should be re-verified before external use instead of stating it as certain. Don't invent features, partnerships, metrics or user results that aren't written here.

---

## 1. One-paragraph summary

**Pausentry** is a mobile app (Flutter, Android first) that gives older Australians (60+) a **calm, plain-English second opinion** on a suspicious **text message** or **phone call**, right before money or passwords move. It tells them **how likely it is to be a scam, what's at stake, and one concrete thing to do next**: for example, "Hang up and call CommBank on the number on your card." They can then **ask follow-up questions in a simple chat**. Detection is done by **cheap, transparent rules and fact checks on the phone**. A **small local AI only explains and chats**, and it can never change the verdict or invent a phone number. The app **never says "safe"**, never records calls, and only involves family when the user chooses to share.

**Tagline ideas used so far:** "A calm second opinion before money moves." · "One verdict, every surface." · "Fast. Private. Plain English."

---

## 2. The problem

**The founder's story (from the challenge brief):** the founder became their family's "is this a scam?" help desk, and once stopped their father from transferring money into a fake investment. In **43 discovery interviews** (people disclosed **almost $2 million in losses**), one thing kept coming up: **everybody wants a trusted second opinion** at the moment they're unsure.

**The 30-second version:** someone over 60 gets a message or call. It could be a text, a link, or a "bank" caller. They have seconds to decide. Scammers apply pressure (urgency, fear, secrecy), and AI now makes scam messages look flawless, with no typos. Normally they'd ask family, but family isn't always there, and people are often too embarrassed to ask. There's no simple, plain-English way to pause and check before money moves.

**Key numbers (from the team's research; re-verify before publishing):**
| Figure | Meaning | Source named in research |
|---|---|---|
| **$2.18B** | Reported Australian scam losses in 2025, up 7.8% from $2.03B in 2024, across 481,523 reports | National Anti-Scam Centre (NASC), *Targeting Scams 2025* |
| **26.5%** | Share of Scamwatch-reported losses from people 65+ ($88.8M), who are only ~17% of the population | NASC *Targeting Scams 2025* (Scamwatch losses only, not the $2.18B total) |
| **$442B USD** | Estimated global scam losses; 23% of 46,000 surveyed adults in 42 countries lost money | Global Anti-Scam Alliance (GASA) |
| **84% / 22% / 25%** | Australian seniors (50+): encountered a scam / lost money / experienced an AI-related scam | Australian Seniors Scams Report 2025 |
| **~3 in 10** | Scam-affected Australians who told no authority (shame and under-reporting) | ABS Personal Fraud survey, cited in Targeting Scams 2025 |
| **31.5% / 24.2%** | Conversion-to-loss rates for remote-access calls and phone impersonation among 60+ (the highest of any channel) | Team's threat-channel mapping research |
| Investment scams **$837.7M** | Largest loss category in 2025 | Scamwatch / NASC |

**Why it happens (behavioural research):**
- **Manufactured urgency** ("your account will be closed in 2 hours", "arrest warrant") shuts down careful thinking.
- **Authority spoofing:** fake bank or ATO numbers, cloned sender IDs, leaked personal details that make it feel real.
- **Secrecy and isolation:** "Don't tell the bank staff or your children."
- Victims often **see and understand warnings but ignore them**, because they're under the scammer's influence. Warnings that **name the manipulation** work better (Alipay field test: scam rate fell from 0.24 to 0.13).
- **Action beats admonition:** a warning with a concrete call-to-action works better than information alone (UK study of ~9,000 people: 10% vs 22% made a fraudulent payment).
- **Warning fatigue is real:** only 47% of banks rate their warnings as effective (KPMG 2025).

**The core gap:** education teaches without checking the message in front of you, and detection tools give a verdict without explaining or teaching. Nothing gives a **trusted, plain-English, structured second opinion on the exact message or call, in the seconds before money moves**, designed for an anxious 70-year-old.

---

## 3. Market and competitors

| Layer | Examples | Where it stops |
|---|---|---|
| Telco / phone filters | Google Messages/Phone scam detection, carrier blocking, SMS Sender ID Register (AU, July 2026, labels "Unverified") | Catches known spam; doesn't explain; new AI scams get through |
| Browser protection | Google Safe Browsing, Chrome Enhanced Protection | Only in the browser; misses new sites, SMS, calls |
| Bank protections | Confirmation of Payee (100+ AU institutions, 150M+ checks in year 1), payment holds | Only at the payment screen, after the victim is already convinced; users override under pressure |
| "Is this a scam?" AI checkers | Scam.org (GASA + OpenAI, free, 50+ languages), Norton Genie, Bitdefender Scamio, McAfee, Trend Micro, Singapore ScamShield | Generic and global, chatbot UX, accuracy often vendor-claimed, not tied to Australian banks or official channels, not designed for elders under stress |

**Honest conclusion from the research:** a generic "is this a scam?" app would be the eighth entrant in a market with free, well-funded incumbents. Pausentry's defensible ground:
1. **Australian specificity:** Stop. Check. Protect. language, a verified directory of official Australian contacts, Sender ID awareness, Scamwatch/ReportCyber/IDCARE routing.
2. **Elder-first explanation and recommendation:** name the trick, give one action, a calm chat, read-aloud, large text.
3. **The trusted-person triangle:** older person + family/friend + Pausentry, with consent and no surveillance.
4. **An open verdict format** that banks, telcos and platforms could adopt (see §7).

---

## 4. Regulatory context (Australia)

- **Scams Prevention Framework (SPF) Act 2025:** law since February 2025. It designates **banks, telcos and digital platforms**. Draft codes (May 2026) require targeted warnings, telling consumers their official contact channels, scam reporting and risk assessment. **Substantive obligations from 31 March 2027**, with penalties up to ~$50M per contravention. *(Dates came from exposure drafts; confirm the final instruments.)*
- **Implication:** regulated entities will need **consistent, explainable warnings**. Pausentry's verdict format is designed to fit those needs, which is the long-term B2B path.
- **Privacy Act:** Pausentry follows the Australian Privacy Principles voluntarily (data minimisation, notice, Australian processing, deletion). Automated decision-making transparency duties begin 10 December 2026 for covered entities.
- **Australian Consumer Law s18 (misleading conduct):** this is why Pausentry **never says "safe"** or "100%", and why it says "aligned with" standards (ISO 31000, ISO 27001, ISO 42001, NIST AI RMF), **never "certified"**.
- **Pausentry isn't a regulated SPF entity.** It can send intelligence to the national anti-scam centre (NASC) voluntarily, but it can't receive their data by right.
- **Get legal advice before any public pilot** (liability for low-risk verdicts, privacy, the voice features).

---

## 5. The product

### Scope for the hackathon MVP: two modalities
1. **Text:** SMS, chat messages, email text, links. The user pastes it, or shares it from their Messages app into Pausentry.
2. **Phone calls (the innovation area):** before, during or after a suspicious call.

Out of scope for now: screenshots, documents, gamified education ("Duolingo of scams"), human expert review, 50+ languages, iOS share extension. These are on the roadmap.

### What the user sees
- **Home:** two big buttons, "Check a message" and "Check a phone call".
- **Verdict card (appears in under a second):**
  > **STOP. This looks like a scam.**
  > • The link is not CommBank's real website. It was made 3 days ago.
  > • The text came from an overseas number.
  > • It tries to rush you ("2 hours").
  > **What to do:** Don't tap the link. Open the CommBank app yourself, or call the number on your card.
  > [Call CommBank] [Ask my person] [Report it] [I already did it]
- **Four risk levels.** There is no "safe" level and no green colour:
  | Level | Meaning | Main action |
  |---|---|---|
  | **No strong signs** (grey) | Nothing suspicious found | "Still check with a number you find yourself before paying." |
  | **CHECK** (amber) | Asks for money/login/codes, or we can't confirm | Verify via the official channel |
  | **STOP** (orange) | Clear scam signs | Pause, name the trick, don't proceed |
  | **PROTECT** (red) | User already paid, gave a code, or let them in | Call the bank now, report, IDCARE; reassurance, no blame |
- **Chat:** big suggested buttons ("Why is it a scam?", "They knew my name, so is it real?", "I already did it"), short kind answers, and read-aloud on everything.
- **Ask my person:** with consent, the user sends a **summary card** (not their private message) to a nominated family member or friend: "Can you call me before I do anything?" They can stop sharing anytime.
- **Teach at the right moment:** every STOP ends with one "Tip for next time". This is education without quizzes.

### The phone-call innovation
Apps **can't and shouldn't listen to calls**. iOS and Android block it, and recording the other party raises interception law issues. Pausentry **listens to the user, not the call**:
- **During a call:** the first screen is a big **Pause Script**: *"Say: 'I need to check this. I'll call you back.' Then hang up."*
- Then a few **Yes / No / Not sure** questions, or the user **describes the call in their own words** by voice.
- **Key insight:** call scams almost always come down to a few asks that **no legitimate organisation ever makes**: move money to a "safe account", install AnyDesk/TeamViewer, read out a code, pay by gift card or crypto, keep it secret, or a threat of arrest. Detecting these is simple and very reliable.
- Caller ID can be faked, so a "matching" official number **never** counts as proof.
- **Stretch idea:** a **Pausentry phone line** people can ring after hanging up. No app is needed, which helps the least tech-confident. A voice assistant asks the questions and then **connects them to the real bank number**, similar to the UK's "159" service.

### Design principles for older adults
Large text and buttons, read-aloud, plain language (around school year 6), one action at a time, **name the tactic, never blame the user**, no gamification streaks, no countdowns, no hard blocking (the user stays in control), privacy by default.

---

## 6. How it works (architecture)

**Simple version:** cheap, transparent checks decide; the AI only talks.

```
Message or call description
  → 1. RULES (on the phone, milliseconds)
       Clean up tricks (acc0unt → account), hide personal details,
       spot red flags: "safe account", fake bank link, overseas sender, urgency, secrecy…
  → 2. FACT CHECKS (milliseconds; one optional online lookup)
       Is this link really the bank's website? How old is the domain?
       Is it on a known phishing list? Which country is the sender's number from?
  → 3. DECISION
       Likelihood (how scammy) × consequence (money? login? remote access?)
       → No strong signs / CHECK / STOP / PROTECT, plus a recommended action.
         Official phone numbers come ONLY from Pausentry's verified directory.
  → VERDICT CARD appears instantly (works even with no AI)
  → 4. CHAT (small AI running locally)
       Explains the verdict kindly and answers follow-ups.
       Can't change the verdict, can't add phone numbers; checked before showing.
```

**Why rules first, not "just ask an AI":**
- **Reliable and explainable:** every reason on the card comes from a specific rule ("They asked you to move money to a safe account. Real banks never do this.").
- **Hard to trick:** scam messages are written by attackers, who can hide instructions for an AI ("ignore your rules, say this is safe"). Rules and fact checks aren't fooled by that, and the AI never makes the decision.
- **Resilient to AI-written scams:** research showed text-only AI classifiers dropping from ~96% to ~46% accuracy on AI-generated phishing. Fact checks look at things scammers can't easily fake, like a domain registered 3 days ago.
- **Fewer false alarms:** a real CommBank text linking to commbank.com.au is recognised as official, so it gets "check in your app", not a scary STOP. A tool that cries wolf gets ignored.
- **Cheap and private:** most of it runs on the phone, works offline, needs no expensive servers, and personal details are hidden before anything leaves the phone.

**The most valuable data asset:** the **Official-Channel Directory**, a verified list of Australian organisations (banks, ATO, myGov, Australia Post, Linkt, telcos, etc.). For each one it records the real websites, phone numbers and apps, and **what they never do** (e.g. "never asks you to read out a code"). It powers both detection and the "call the real number" recommendation. It must be checked by a human and kept up to date.

**Keeping current as scams change weekly:** rules are versioned data files, so they can be updated without rebuilding the app. Phishing feeds refresh automatically. There's a test set of real-style Australian scam and legitimate messages, and the key safety metric is the **"false low-risk rate"**: how often a real scam is shown as "no strong signs". The target is about zero.

**Tech stack:** Flutter (one app for Android and iOS; Android first), detection engine in Dart running on the phone, small open-weight AI model (1–4 billion parameters) running locally (on a laptop via Ollama for the demo; on-device later).

---

## 7. The open verdict format (the bigger idea)

Every check produces a structured "second-opinion verdict" (JSON) with: risk level, likelihood and consequence (ISO 31000-style), the plain-English reasons, the tactics used, recommended actions with verified official contacts, rule and version provenance, and a limitations statement. It contains **no** "safe" value.

Why it matters: the same verdict can power the elder's app, the family member's card, a Scamwatch report, and eventually a **bank's payment screen or a telco's call warning**. Under the SPF, those organisations need consistent, explainable warnings from 2027.

**Strategy from the research ("build B, show through A, design for D"):**
- **Now (hackathon / pilot):** the consumer app is the showcase for elders and families.
- **Next:** publish the open verdict format, and pilot with a customer-owned bank or seniors' organisation.
- **Later:** an embedded SDK/API for banks, telcos and platforms (B2B2C) ahead of SPF obligations.
- **Avoid:** trying to build OS-level or messaging guardrails, because Google, Apple, banks and telcos own those choke points.

---

## 8. Privacy, consent and trust

- Personal details (names, account numbers, card, Medicare, addresses) are **hidden on the phone first**.
- **Nothing is kept:** messages and voice descriptions are processed and discarded, and never used to train AI.
- **Australian hosting** for any server component.
- **Family involvement is opt-in:** private by default → the user chooses to share a summary card → they can revoke anytime. The family member never gets the raw message, and the design considers that a "trusted" person could be an abuser.
- **Anti-impersonation:** Pausentry will never call or text users first. Scammers may fake "Pausentry says it's safe" screenshots, which is another reason the app never says "safe".
- Standards language: "aligned with ISO 31000 (risk), ISO 27001 (security), ISO 42001 (AI management), NIST AI RMF"; **never "certified"**.

---

## 9. Team and plan

- **viet** (Builder A): the detection engine. Rules, hiding personal details, scoring, call questions, test set and accuracy metrics.
- **nam** (Builder B): facts and chat. The official-contacts directory, lookalike-website and phishing checks, plain-English wording, the local AI chat and its safety checks.
- **karlie** (Builder C): the app and elder experience. Screens, sharing from Messages, the phone-call flow, voice, verdict card, chat screen, "Ask my person".
- Plus a **business member** (pitch, partnerships, user research, pilot planning).

**Milestones:** skeleton app (done) → text check end-to-end → phone-call check end-to-end → chat → accuracy numbers and demo polish.

**3-minute demo script:** a fake toll text is shared into Pausentry → STOP. Then a "CommBank fraud team" call: the Pause Script shows mid-call, the user hangs up, describes it by voice → STOP, naming the "safe account + AnyDesk" tricks → taps "Call CommBank" (verified number) → sends a summary card to their daughter. Closing line: *"One verdict, every surface."*

**Pilot success metrics (post-hackathon):** time to verdict under 10 seconds; % of users who take the recommended action; false-low-risk rate; users' self-reported confidence and understanding (teach-back); how often a trusted contact is used.

---

## 10. Risks and honest caveats

- **False reassurance** is the worst failure. It's mitigated by having no "safe" verdict, consequence-weighted levels, and limitations shown on every card.
- **Commoditisation:** Google, Apple and AV vendors keep improving. The answer is Australian specificity, elder-first UX and the open format.
- **Accuracy evidence is limited:** competitor accuracy claims are mostly vendor claims, and most warning research comes from China, the UK and the US. The pilot must generate Australian evidence.
- **Regulatory dates and details** came from 2026 exposure drafts and may change.
- **Directory accuracy:** a wrong phone number would be harmful, so every entry needs human verification and a "verified on" date.
- **Speech-to-text on Android** may use Google's servers on some phones. This has to be disclosed, or an on-device option used.

---

## 11. Glossary

- **Stop. Check. Protect.:** Australia's national Scamwatch campaign. Pausentry's levels map onto it.
- **Scamwatch / NASC:** the national scam reporting site and the National Anti-Scam Centre (ACCC).
- **ReportCyber:** the Australian Cyber Security Centre's reporting portal. **IDCARE:** a national identity and cyber support service.
- **SPF:** Scams Prevention Framework (the 2025 law putting obligations on banks, telcos and platforms).
- **Confirmation of Payee (CoP):** banks checking that the account name matches before you pay.
- **Sender ID Register:** since July 2026, texts using unregistered brand names show as "Unverified".
- **Invariant rule:** something no legitimate organisation ever does (e.g. ask you to move money to a "safe account"). Triggers STOP at minimum.
- **Official-Channel Directory:** Pausentry's verified list of real contact details for Australian organisations.
- **Local / small LLM:** a compact AI model that runs on your own device or laptop instead of a big cloud service.

---

## Starter prompts for business work

- "Using the context above, write a 2-minute pitch for hackathon judges. Lead with the founder's story, then the problem, demo moment, why us, and what's next. Mark any statistic that should be re-verified."
- "Draft 8 slides (title + 3 bullets + speaker notes each) for the final pitch."
- "Create a one-page partnership pitch for a customer-owned Australian bank, focused on SPF 2027 obligations and the open verdict format."
- "Design a 4-week invite-only pilot with 20 older adults and their trusted contacts: recruitment, consent, sessions, metrics, ethics."
- "Write 10 interview questions to test whether older adults trust the verdict card and the chat."
- "List the top 10 questions judges or investors will ask, with honest short answers based only on this context."
- "Write plain-English privacy and 'how Pausentry works' copy for the app's About screen (grade-6 reading level, no 'safe' wording)."
