# Builder A: Detection Engine (Codex prompts), assigned to **viet** (Windows)

You own: `lib/engine/{normalise,redact,extract,rules,score,recommend,call_tree,engine}.dart`, `assets/data/{rules/,lexicons/,call_questions.yaml}`, `eval/`, `tool/eval.dart`, and `test/engine/` (except facts tests).
You don't own: `lib/engine/facts/**`, `lib/chat/**`, `lib/ui/**`, `assets/data/{directory,brands,feeds,templates}`.

Paste the preamble from `docs/codex/README.md` first, then one task.

---

## Task A1: Normalise, redact, extract
```
Implement Tier-1 preprocessing in pure Dart, following docs/02-engine-deep-dive.md §1 steps 1–3.

1. lib/engine/normalise.dart: `String normalise(String raw)` doing Unicode NFKC-style
   cleanup (map fullwidth/compat chars you can handle without heavy deps), strip zero-width
   chars (U+200B–U+200D, U+FEFF, U+2060), collapse whitespace; and
   `String matchForm(String s)`: lowercase + de-leet (0→o, 1→i/l context-free is fine,
   3→e, 4→a, 5→s, @→a, $→s) + remove dots between single letters ("A.T.O" → "ato").
   Keep the original-cased normalised text for display.
2. lib/engine/redact.dart: `RedactionResult redact(String text)` returning redacted text
   plus counts per type. Patterns: BSB (\d{3}-?\d{3}) next to "bsb"/"account", account
   numbers (6–10 digits near "acc"/"account"), card numbers (13–19 digits, Luhn-valid),
   Medicare (10–11 digits near "medicare"), AU phone numbers in the body EXCEPT keep the
   sender field, names after greetings/sign-offs ("Hi Margaret", "Dear Mr Smith",
   "Regards, John"), simple AU street addresses ("12 Rose St"). Replace with [ACCT], [BSB],
   [CARD], [MEDICARE], [PHONE], [NAME], [ADDRESS]. Never redact URLs or brand names.
3. lib/engine/extract.dart: `Indicators extract(String text, {String? sender, Channel channel})`
   filling models.dart Indicators: URLs (with registeredDomain/tld via a small bundled
   public-suffix subset covering com.au, net.au, org.au, gov.au, edu.au, id.au, asn.au and
   common gTLDs/ccTLDs), punycode flag (xn--), phones in body, sender country (use a simple
   +CC prefix table for now; Builder B may later swap in a parser), claimedBrand (load
   brand aliases from assets/data/brands/brand_tokens.json if present, else a small
   built-in list: commbank, nab, westpac, anz, ato, mygov, centrelink, medicare,
   australia post/auspost, linkt, telstra, optus), asks (credential_login, otp,
   safe_account, remote_access, gift_card, crypto, payment, personal_info), hasDeadline.
4. Tests in test/engine/: at least 15 cases covering obfuscation ("acc0unt", "P@yID",
   zero-width chars), each redaction type (positive + negative), and the CommBank SMS
   example from docs/02 §1 producing the indicators shown there.
No new dependencies unless essential; justify any in the PR description.
```

## Task A2: Rule engine, lexicons, and the first 35 rules
```
Implement the YAML rule engine described in docs/02-engine-deep-dive.md §2.

1. Add dependency `yaml`. Create assets/data/rules/au-2026-12.yaml and
   assets/data/lexicons/*.txt (one phrase or regex per line; lines starting with # are comments;
   a line wrapped in /.../ is a regex). Register these asset folders in pubspec.yaml.
2. lib/engine/rules.dart:
   - `RuleSet.fromYaml(String yaml, Map<String, List<String>> lexicons)`, loaded from strings
     so tests and tool/eval.dart can read files with dart:io and the app with rootBundle.
   - Match operators: any_phrase (lexicon refs), all / any (nesting), indicator conditions
     (claimed_brand present, urls.count > 0, sender_is_au == false, asks contains X,
     has_deadline, url.is_punycode, url.brand_token_in_domain), channel, modality,
     call_answer (question id == yes; notSure counts as yes).
   - Output List<RuleHit> with type, points, floor, consequence, tactic, plain (support {brand}
     interpolation), action, offsetBy.
   - Phrase matching must run against matchForm(text). A precompiled alternation regex
     per lexicon is fine (no Aho-Corasick needed at this size).
3. Write about 25 text rules and 10 call rules from docs/02 §2.4 and docs/01 §4.2,
   including invariants: INV_SAFE_ACCOUNT, INV_REMOTE_ACCESS, INV_OTP_READOUT,
   INV_IRREVERSIBLE_RAIL; heuristics with points; and context rules setting consequence.
   Each rule gets a grade-6 `plain:` sentence that would make sense on its own on a card.
4. Tests: every rule has at least one positive and one negative test (table-driven test file is fine).
```

## Task A3: Scoring, band, recommendation; wire up the engine
```
Implement docs/02-engine-deep-dive.md §4 and §1 step 7, and replace the stub in engine.dart.

1. lib/engine/score.dart: apply FactHit.offsets to remove offset heuristic points; sum points
   → likelihood 1–5 (0→1, 1–3→2, 4–6→3, 7–9→4, ≥10→5); consequence = max over rule/context
   consequence and asks (none 1, personal_info 2, payment 3, credential_login/otp 4,
   safe_account/gift_card/crypto/remote_access 5); band = maxBand(all floors, matrix) where
   the matrix is: likelihood ≥4 → stop; likelihood ≥3 && consequence ≥4 → stop;
   consequence ≥3 → check; else noStrongSigns. userAlreadyActed → protect.
   Invariant floors can never be lowered (use maxBand).
2. lib/engine/recommend.dart: build ordered RecommendedAction list from rule actions + band.
   Official phone/app/website comes ONLY from an injected directory lookup
   (`OfficialChannel? Function(String entityId)`); if none, use generic
   "Use the number on your card or the official app".
   Always ≥1 action. PROTECT → CALL_BANK_NOW, REPORT (Scamwatch/ReportCyber), IDCARE, and
   a support line.
3. Headline per band from templates if Builder B's assets/data/templates/en-AU.yaml exists,
   else built-in defaults ("STOP. This looks like a scam." / "CHECK before you do anything." /
   "No strong scam signs found, but still check before paying." / "Let's protect you now.").
   Reasons = top 3 plain sentences by severity (invariants first, then points).
4. engine.dart: PausentryEngine.check runs normalise → redact → extract → rules →
   factChecker.check → score → recommend. Keep the public signature. Add an async
   `PausentryEngine.load(...)` factory that loads rules/lexicons/templates. Fallback: any
   exception inside → band at least CHECK with template text (never crash, never lower).
5. Tests: the CommBank SMS → STOP; a genuine-looking CommBank text with a commbank.com.au
   link plus a fake FactHit offsetting H_BRAND_LINK_SMS → CHECK (not STOP, not noStrongSigns);
   "hi, lunch tomorrow?" → noStrongSigns; any text asking for a code → ≥ CHECK.
```

## Task A4: Call question tree
```
Implement the call flow logic from docs/02-engine-deep-dive.md §5 and docs/01-architecture.md §4.

1. assets/data/call_questions.yaml: questions ordered by risk: money moved/asked
   (safe_account), remote access app/screen share, read out a code, gift card/crypto/
   Bitcoin ATM, secrecy, threats (arrest/warrant/tax debt), family emergency from new number,
   who they claimed to be (bank/government/telco/tech support/family/other), already acted.
   Each question: id, plain text (≤12 words, grade 4), answers Yes/No/Not sure, optional
   follow-up ids, and which rule it feeds.
2. lib/engine/call_tree.dart: `CallTree.next(Map<String, Answer> answers, Set<String> preFilledFromTranscript)`
   → next question or null when done. Stop early once an invariant is confirmed.
   Questions already answered by transcript lexicon hits are shown as a confirmation
   ("It sounds like they asked you to move money. Is that right?") rather than skipped.
3. Call rules in the YAML consume `call_answer` conditions so the engine produces the verdict
   from answers and/or transcript text through the same pipeline.
4. Tests: "safe account + AnyDesk" scenario by answers → STOP after ≤3 questions; same by
   transcript text → STOP; "bank called about a real card transaction, no asks" → CHECK
   (impersonation context, never noStrongSigns for an unsolicited bank call).
```

## Task A5: Eval harness
```
1. eval/texts_scam.jsonl (100), eval/texts_legit.jsonl (50), eval/calls_scenarios.jsonl (30).
   Format: {"id","modality","channel","sender","text"|"answers","expected_band","expected_tactics"}.
   Write scams in the style of public Scamwatch alerts (toll, parcel, ATO, myGov, bank,
   Hi Mum, investment, romance, job tasks, remote access). Legit: realistic bank OTP-free
   notifications, AusPost delivery with official domain, appointment reminders, family chat.
   Rewrite everything; don't paste real people's data.
2. tool/eval.dart (dart run tool/eval.dart): runs the engine with a fixed offline
   FactChecker, prints a confusion table by band, the false-low-risk rate (scam predicted
   noStrongSigns), the false-alarm rate (legit predicted stop), and lists every miss with
   the rule ids that fired. Exit code 1 if the false-low-risk rate > 0.
```
