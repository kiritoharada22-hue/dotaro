# MVP build order
Do one step at a time; test on the iPhone before the next.
1. Spike: empty app plus a tiny widget showing shared text, built as .ipa and installed. This is the riskiest part.
2. Database and Item model, with tests for repeat rules.
3. Add/Edit and All items screens.
4. Today screen.
5. Notifications: escalation at 7 days, 3 days, 1 day, 3 hours; snooze and done.
6. Routines and streaks.
7. Today widget.
8. Backup/restore and dark mode.

Done when: all MVP rows in the PRD work after a phone restart.

## Prompt for Antigravity
Read 1-PRD.md, 2-MVP.md and 3-FLOW-UIUX.md. Build only MVP step 1 in Flutter. Explain your plan first, check current package docs, and stop after step 1 so I can test it.
