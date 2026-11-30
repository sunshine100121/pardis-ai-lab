# PALA R19 focused CI trigger — 2026-11-30

Run the exact protected backup/restore and Android offline STT test regression after reviewing 41 full-suite failures. This triggers no APK, no install, no new signing key. Full-release workflow remains blocked and must not be rerun until the broader failures have been classified and repaired.

# Focused verification after reviewing 4 actual failures: protect saved STT/TTS/Gyro, preflight Android capability, Persian permission and cancel race. No APK. Commit b5d731e.

# 2026-11-30 follow-up: 27/28 focused passed; back up ZIM bookmarks and make preference inventory report all missing keys in one run, no APK (c75e159).
