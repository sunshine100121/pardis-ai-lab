# PALA-R16 — Checkpoint اصلاح شناسه/ZIP Vosk و آزمون STT آفلاین
تاریخ: ۲۹ نوامبر ۲۰۲۶
مخزن: `sunshine100121/pardis-ai-lab`
شاخه: `pala/integrated-m01-m06-tablet-2026-11-23`
مبنا: `docs/PALA_R15_EMBEDDED_VIDEO_PERSIAN_CAPTIONS_CHECKPOINT_2026-11-29_FA.md`.
شرح مصوب: `docs/PALA_R01_R20_REMEDIATION_MISSIONS_2026-11-29_FA.md`، R16.
**وضعیت R16_SOURCE_IMPLEMENTATION=100%; R16_FOCUSED_CI=PASS; R16_ANDROID_MIC_OFFLINE=NOT_VERIFIED; APK_BUILT=NO.**

## یافته‌های قطعی
- `VoiceEngineSelection.parse` ابتدا کاراکتر اول شناسه مدل را به حرف محدود کرده بود، درحالی‌که شناسه مدل واردشده Vosk شانزده رقم hex حاصل از SHA-256 و **ممکن است با رقم شروع شود**. بنابراین انتخاب ذخیره‌شده نامعتبر و مدل موجود ظاهراً غایب می‌شد. الگو برای بخش مدل فقط با حرف/عدد آغاز می‌شود و همچنان خط تیره، نقطه و زیرخط مجازند؛ slash/traversal/space رد می‌شوند. انتخاب TTS مستقل حفظ می‌شود.
- `ModelStorage.modelFile/validateAndHash` به‌درستی برای GGUF و بسته‌های صوتی فهرست‌شده محافظت شده‌اند، ولی ZIP رسمی `vosk-model-small-fa-0.42.zip` از فهرست خارج بود و گاهی خطای `Choose a single .gguf filename` یا header GGUF به مسیر ZIP سرایت می‌کرد. **تلاش اولیه برای تغییر ModelStorage توسط baseline با `PROTECTED_RUNTIME_DRIFT` رد شد و آن فایل دقیقاً به نسخه محافظت‌شده قبلی بازگردانده شد.** تغییر نهایی با مسیر اختصاصی Vosk صورت گرفت؛ baseline PASS.
- در Flutter `_PersianSttTest` قبلاً دکمه «آزمایش شنیدن»، نتیجه موقت و نهایی، WER و مدت تا نتیجه وجود داشت. مسیر واقعی `VoiceNotifier.listen` انتخاب واردشده Vosk را به `OfflineDictation` و Native Vosk با مدل‌مسیر مشخص می‌فرستد؛ در `OfflineDictation.kt` نیز نتیجه نهایی پس از endpoint مکث و محافظ session وجود داشت. در R16 این چرخه با رویداد شبیه‌سازی‌شده آزموده شد؛ صدای واقعی ضبط نشد.

## تغییرات نهایی
1. `lib/features/voice/voice_engine_selection.dart`: مدل ID با `[a-z0-9]` شروع می‌شود؛ adapter و grammar باقی محافظت شده‌اند.
2. `lib/features/voice/vosk_official_download.dart`: فقط **نام دقیق** `vosk-model-small-fa-0.42.zip` در مسیر models موجود پذیرفته می‌شود. ZIP signature و SHA-256 استریم بررسی می‌شوند و سقف اندازه از manifest رسمی موجود گرفته می‌شود. `.zip.part` برای ادامه دانلود جداگانه پشتیبانی می‌شود. لینک رسمی/اندازه/هش از `VoiceModels.voskPersian` از قبل pinned؛ هیچ ZIP دلخواه وارد ModelStorage نمی‌شود.
3. `lib/data/storage/download_manager.dart`: پارامتر اختیاری `hashAndValidate` با پیش‌فرض دست‌نخورده `ModelStorage.validateAndHash`. مسیر همه GGUFها و دانلودهای دیگر همان است؛ Vosk به resolver/validator اختصاصی می‌رود. `lib/data/storage/model_storage.dart` **بی‌تغییر نسبت به baseline**.
4. `lib/features/voice/voice_models_provider.dart`: DownloadManager جداگانه محدود به Vosk با pause/resume/پیشرفت، حفظ SystemDownloads مسیرهای دیگر؛ بررسی وجود ZIP از resolver اختصاصی. URL/HASH رسمی همچنان pinned و دانلود فقط با انتخاب مالک.
5. `lib/features/voice/vosk_local_models.dart`: نصب نسخه رسمی به پوشه stage، بررسی مجدد SHA-256 و ساختار `am/final.mdl`، `conf/model.conf` و گراف Vosk (`HCLG.fst` یا `Gr.fst`+`HCLr.fst`). ZIP path traversal/symlink/duplicate و حجم بیش‌ازحد رد می‌شوند، marker آخر نوشته و stage سپس به مسیر نهایی منتقل می‌شود. پوشه موجود هرگز حذف یا بازنویسی خودکار نمی‌شود. مدل‌های واردشده قدیمی دست‌نخورده‌اند.
6. `lib/features/voice/voice_models.dart`: فقط برای Vosk از نصب stage اختصاصی استفاده می‌شود؛ ZIP موجود پس از نصب باقی می‌ماند تا دوباره دانلود لازم نشود. انتخاب صریح «حذف مدل» فقط پوشه نصب‌شده استاندارد را پاک می‌کند، نه ZIP اصلی؛ دیگر بسته‌های Whisper/Kokoro و GGUF تغییر عملکرد ندارند.
7. `lib/features/voice/voice_settings.dart`: اگر بسته ZIP رسمی در پوشه برنامه موجود باشد، «فعال‌سازی فایل Vosk موجود» به‌جای «دریافت» نمایش داده می‌شود. FilePicker ورودی ZIP صاحب دستگاه برای مدل‌های سفارشی موجود مستقل باقی است؛ انتخاب‌های STT/TTS و Gyro حفظ‌اند. خطای غیردسترس‌بودن فایل در FutureProvider مدیریت شده و خودکار retry بی‌پایان WidgetTest رخ نمی‌دهد.

## تست‌های گذرانده
- `test/voice_engine_selection_test.dart`: انتخاب SHA hash با رقم آغازین و نگهداری مستقل STT/TTS.
- `test/vosk_local_models_test.dart`: import split/static graph، جلوگیری از traversal، نصب stage رسمی، digest غلط و مسیر خراب، no overwrite و حفظ ZIP.
- `test/pala_r16_vosk_download_test.dart`: resolver اختصاصی اسم دقیق، ZIP و `.part` با SHA-256 نه GGUF magic، رد arbitrary ZIP توسط ModelStorage و رد ZIP جعلی در GGUF.
- `test/pala_r16_offline_stt_session_test.dart`: رویداد موقت و یک نتیجه نهایی فارسی، رد رویداد نهایی دیرهنگام بعد از لغو؛ فقط mock channel، نه میکروفون فیزیکی.
- `test/voice_settings_test.dart`، `test/persian_voice_routing_test.dart`، `test/voice_pipeline_test.dart`: بررسی رگرسیون انتخاب آفلاین، دکمه تست و محافظت گفتار/تنظیمات.
- CI نهایی: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46307234896 — **SUCCESS / ۶۵ PASS / ۰ FAIL**؛ Flutter Analyze، offline baseline، lockfile و source-only gate PASS.

## محدودیت و گیت پذیرش
- `R16_SOURCE=100%` و `R16_RELEVANT_CI=PASS`؛ این نه به معنی نصب خودکار، نه شناسایی قطعی صدای فارسی روی تبلت است.
- `R16_REAL_DEVICE=NOT_VERIFIED`: Galaxy Tab S10 Ultra، وضعیت فایل ZIP/مسیر app-private و وجود میکروفون از این محیط قابل‌مشاهده نیست. مدل واردشده و ذخیره‌شده **در سورس قابل‌تشخیص و انتخاب** است، اما وضعیت واقعی «فعال» در تبلت تأیید نشده؛ آزمایش شنیدن واقعی با اینترنت خاموش، مکث، متن نهایی، WER و زمان لازم باید در R19 بعد از یک APK ارتقایی مالک‌تأییدشده اجرا شود.
- اگر فایل ZIP در **پوشه خود برنامه** باشد، دکمه فعال‌سازی آن را از همان نسخه SHA-pinned استخراج می‌کند. اگر ZIP فقط در پوشه Downloads باشد، باید از مسیر «واردکردن مدل ZIP» FilePicker انتخاب شود؛ فایل اصلی پاک نمی‌شود.
- R17 مکالمه میکروفون→Qwen→Gyro و R20 ساده‌سازی UI مستقل و بعدی‌اند.
- **پیشرفت سورس سری R01–R20: ۱۶ مأموریت از ۲۰ = ۸۰٪**؛ APK_BUILT=NO؛ TABLET_CHANGED=NO؛ هیچ فایل ZIM/PDF، گفتگو، GGUF، TTS Gyro یا Home Assistant دست‌کاری نشده است.

## Rollback
Revert فقط Commitهای R16 پس از مبنای R15 `57983997b30cf8a47f7aaa025553bb6115402d5e`: voice selection، scoped downloader/validator، Vosk staging، UI و تست‌های محدود. هیچ schema یا داده کاربر تغییر نکرده؛ ModelStorage محافظت‌شده در پایان همان blob قبلی است. نصب/حذف APK انجام نشده و rollback روی دستگاه لازم نیست.
