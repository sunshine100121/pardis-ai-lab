# PALA-R19 one-shot release trigger — 2026-11-30

Owner request: R19 comprehensive suite, data-safety safeguards, one signed APK and device acceptance.

Source baseline: R20 checkpoint efc8a2681fd6d485aeb49535319723f3d3048cfd.
Intended release: 0.3.5+8, same applicationId and owner signer.
Device backup, installed certificate comparison, real offline audio, SAF access, live migration and restore: NOT_VERIFIED until inspected on tablet.
This file triggers the unique R19 guarded build pipeline; not installation.

## 2026-11-30 — Owner-requested consolidated signed-upgrade gate
- Verify ALL Flutter tests including R19 after direct localization, strict source isolation, backup safety; stop on any failure.
- If and only if all gates pass, make one existing-key signed 0.3.5+8 candidate as a GitHub Actions artifact. Preserve `ir.pardis.ai.pala.f1diag2`, skip install and any tablet data mutation. No signing bypass, no manual reset. Owner's installed data remains outside CI.

## Full-suite grouped follow-up, 2026-11-30
- Prior one-shot full run 46383126369: 2431 PASS, 8 FAIL, 15 SKIP; release correctly stopped before signing.
- Owner-protected corrections consolidated: metadata/UI audit, separately translated sponsored count, explicit-memory fixture and late-model revocation, deterministic Windows helper toggle. Test policy unchanged. Re-run all tests and only then sign with existing owner certificate, without tablet installation.
