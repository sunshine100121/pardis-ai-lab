# PALA F01 — one guarded source-only verification, 2026-12-02

Owner authorized a direct fix by ChatGPT, not Astra/Sol. Scope is only:
- exact F01..F23 retrieval from owner-selected Markdown after the legacy 24×1500-character index boundary
- exact section-scoped source URL and fail-closed prompt delivery check
- project troubleshooting questions kept local; true explicit web requests still retain permission checks
- non-regression for project boundaries, ZIM selection, original folder data, and existing tests

Baseline: 984b9d6ec5e3871b2a9aebacec64aa87eca10080; prior hosted code-only CI 46885659349 PASS.
NO installed APK update, no device changes, no new model, no deleted documents, no changed key/credential.
One targeted GitHub workflow run; code-only acceptance is NOT a live Galaxy Tab acceptance.

## Final consolidated acceptance including actual model input
The first source-only gate (run 46902665829) PASSed code analysis and all six relevant focused regression families. One additional end-to-end fixture now checks that the actual mocked on-device model receives the correct selected F01 passage, that F14/F15 do not reach it, and that no web search occurs. The final guarded code-only gate includes this new integration fixture, never builds or installs an APK.
