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

## Rebuilt single-source syntax from parent commit
- R19 narrow hobby recognizer source was rebuilt from pre-change 68e32442 with 7 added lines rather than accidental string-replacement duplication; checked 1 class, 1 fact method, exact owner regex. Fix commit b31fc54. CI has to pass full analysis before testing. No APK.

## Owner-protected integrated retest 2026-11-30
- Prior run 46378007097 passed 394 of 401 targeted tests; 7 blocked: source-free tool hint, selected ZIM citation provenance, two prime-fixture scenarios, PALA title width, English literal audit, owner hobby test.
- Source fix: owner-verified ZIM file SHA-256 + article entry in citation (no SAF path exposed, no cross-project grant). Checked in selected-source project test. Concise PALA header fits 21pt in mobile app bar.
- Source-free greeting test checks zero offered tools; source-preserving project prime test uses a greeting; remote prime requires explicit Always. Safe declared hobby extraction test updated.
- Reused existing translations for source/sponsor counters; new image-fallback text is translated in en/fa/fr/es. No release, no APK, no device change.
- One integrated test run follows this trigger. Audit policy not disabled or baselines raised.

## Project memory-leak guard and 398/3 follow-up
- Run 46379335096: 398 PASS / 3 FAIL. Verified scoped ZIM citation, mobile title width, and all other included tests pass; only tool fake's choice handling, project prompt priming and Latin-string audit remain.
- Fixed mock to answer smalltalk when offered tools=[]; R19 did NOT alter user tools or production tool authorization.
- Hardened real project priming: no global pinned memory or remote/tool cache prefix can be warmed in a separate project; test asserts absence in both prime and real prompt. No user data/database is changed, and private note remains intact outside project.
- Strict English-visible-literals audit is still included, unchanged, and must not be waived. This trigger runs same consolidated gate to verify changes; no APK.

## 2026-12-02: Flint F01 offline intent regression
- Actual tablet failure: mention of internet outage inside selected Flint project was falsely classified as internet search, so private-project fail-closed refusal suppressed locally selected document evidence.
- Narrow source fix: use OnlinePermissionPolicy.projectExternalRequest (explicit web-search request or pasted URL) instead of matching the bare Persian word اینترنت. Project secret/privacy and source scope guards remain intact.
- Regression: outage wording must NOT request web; explicit public online search and URL still count as online intent. No APK, no device data change. Run 21+ internet suites in existing R19 integrated CI; final result not yet verified.
