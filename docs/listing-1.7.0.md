# SpellBee 1.7.0 store text

Built from 1.6.0 (main 989489b) plus Mock Bee (87137aa). It does NOT contain the 1.6.1 usage counts:
EVENTS_URL is not set in this branch's codemagic.yaml, so the counters stay off and no store form changes.
Build number 29. 28 stays with the unreleased 1.6.1 branch, which must become 1.7.1 or later (+30 or more).

### What's New in 1.7.0 (iOS What's New and Play release notes, en-US)
Max 500 characters per store. No price and no "free" wording (Apple 2.3.7). Written for parents.
```
• New: Mock Bee for grades 3, 4 and 5. Hear a word and type it; one miss ends the bee and the words get harder, like a real spelling bee. Spell 25 in a row to win, and beat your best run
• Bee Season now sits at the top of Play
• Small fixes
```

### Description (both stores), after 1.7.0 is live
- Add to the Bee Season paragraph: "Try a Mock Bee: one miss ends it, and the words get harder as you go."
- PREMIUM paragraph: add "unlimited mock bees".

### Release order
1. Play 1.6.0 to 100% first (owner go, planned around 5 December). A new production release replaces a staged one.
2. Tag v1.7.0-build29: Codemagic sends iOS to TestFlight and Play as a production DRAFT. Nothing reaches users.
3. Send iOS for review and start Play at 20% only with the owner's go.
