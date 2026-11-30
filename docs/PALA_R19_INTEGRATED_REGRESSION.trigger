# R19 integrated regression, 2026-11-30

Owner requested repair of grouped chat, tools, memory and UI regressions without touching tablet. Review combined source changes and test 20 original failure/source safety suites once; all secrets, app identity and installed tablet remain unchanged. This is not an APK build.

## Reviewed corrections before integrated rerun
- Chat _Found carries pinnedNotes typed field; old execution stopped at analyzer before any test.
- Legacy settings locale is preserved without overwriting user data; R20 UI tests use its new conversation path; PALA branding is checked; Goal test grants explicit per-turn web permission.
- All changes source/test only; no APK, install, data reset or signing change.

## Follow-up after 179 PASS / 17 FAIL original-family run
- Code analyzer and runtime-protection gates passed; remaining output showed historical fixture assumptions about consent, locale, project creation and R20 navigation.
- Updated test permissions to explicit Always only where owner opt-in is the scenario, preserved Auto fail-closed in production; updated folded Windows helper and source-free chat tests.
- Added direct hobby statement learning with safety tests; protected main model/DB/secret material unchanged. Indexed ZIM regression now emits refusal details.
- Re-run same 21-suite integration before any release build. APK and tablet remain untouched.
