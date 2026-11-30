# R19 integrated regression, 2026-11-30

Owner requested repair of grouped chat, tools, memory and UI regressions without touching tablet. Review combined source changes and test 20 original failure/source safety suites once; all secrets, app identity and installed tablet remain unchanged. This is not an APK build.

## Reviewed corrections before integrated rerun
- Chat _Found carries pinnedNotes typed field; old execution stopped at analyzer before any test.
- Legacy settings locale is preserved without overwriting user data; R20 UI tests use its new conversation path; PALA branding is checked; Goal test grants explicit per-turn web permission.
- All changes source/test only; no APK, install, data reset or signing change.
