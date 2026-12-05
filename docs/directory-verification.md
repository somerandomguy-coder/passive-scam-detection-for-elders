# Directory verification checklist (owner: nam)

Phone numbers in `assets/data/directory/entities.json` are **candidates**. The app won't show any number to users until it's verified.

**To verify one:** open the source page (the organisation's own site only, not search results or third-party lists). Confirm the number and what it's for. Then set that phone's `verified_at` to today's date (YYYY-MM-DD), fix the number if it differs, and set the entity's `verified_at` too. Also confirm the official domains and app names. Re-run `flutter test`.

Priority for the demo: **commbank, ato, linkt, auspost, mygov, scamwatch, idcare, lifeline**.

| ✓ | Entity | Candidate number | Purpose | Check on |
|---|---|---|---|---|
| ☐ | commbank | 13 2221 | general | https://www.commbank.com.au/support/contact-us.html |
| ☐ | nab | 13 22 65 | general | https://www.nab.com.au/about-us/contact-us |
| ☐ | westpac | 132 032 | general | https://www.westpac.com.au/contact-us/ |
| ☐ | anz | 13 13 14 | general | https://www.anz.com.au/support/contact-us/ |
| ☐ | ato | 13 28 61 | individuals | https://www.ato.gov.au/about-ato/contact-us |
| ☐ | mygov | 13 23 07 | myGov helpdesk | https://my.gov.au/en/about/contact |
| ☐ | services_australia | (none listed) | - | https://www.servicesaustralia.gov.au/contact-us |
| ☐ | medicare | 132 011 | Medicare | https://www.servicesaustralia.gov.au/contact-us |
| ☐ | auspost | 13 76 78 | general | https://auspost.com.au/help-and-support |
| ☐ | linkt | 13 33 31 | general | https://www.linkt.com.au/contact-us |
| ☐ | telstra | 13 22 00 | general | https://www.telstra.com.au/contact-us |
| ☐ | optus | 13 39 37 | general | https://www.optus.com.au/support/contact-us |
| ☐ | vodafone | 1300 650 410 | general | https://www.vodafone.com.au/support/contact-us |
| ☐ | afp | 131 237 | national switchboard | https://www.afp.gov.au/contact-us |
| ☐ | microsoft | (none listed) | - | https://support.microsoft.com/contactus |
| ☐ | apple | (none listed) | - | https://support.apple.com/en-au/contact |
| ☐ | scamwatch | (none listed) | - | https://www.scamwatch.gov.au/report-a-scam |
| ☐ | reportcyber | 1300 292 371 | Australian Cyber Security Hotline | https://www.cyber.gov.au/about-us/contact-us |
| ☐ | idcare | 1800 595 160 | identity and cyber support | https://www.idcare.org/contact |
| ☐ | lifeline | 13 11 14 | 24/7 crisis support | https://www.lifeline.org.au/ |

Also check the `never_does` claims. Each one becomes a STOP rule saying "{Org} never …", so only keep claims the organisation publicly states (usually on its scam or security page).
