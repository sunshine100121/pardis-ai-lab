# PALA-R20 — Checkpoint بازطراحی ساده صفحه صدا و گفتار
تاریخ: ۳۰ نوامبر ۲۰۲۶
مخزن: `sunshine100121/pardis-ai-lab`
شاخه: `pala/integrated-m01-m06-tablet-2026-11-23`
مبنای توسعه: `docs/PALA_R17_OFFLINE_VOSK_QWEN_GYRO_PTT_CHECKPOINT_2026-11-29_FA.md` و `docs/PALA_R18_PSH_POCKET_ONNX_ANDROID_FEASIBILITY_2026-11-30_FA.md`.
**دستور مالک: اجرای R20 پیش از R19؛ شماره مأموریت‌ها عوض نمی‌شود. R19 آخرین گیت ساخت یک APK با حفظ داده است.**

## وضعیت
- `R20_SOURCE_IMPLEMENTATION=100%`
- `R20_FOCUSED_CI=PASS`، `R20_DEVICE_UX=NOT_VERIFIED`
- `R19=NOT_STARTED`؛ `APK_BUILT=NO`؛ `TABLET_CHANGED=NO`.
- Pocket Farsi ONNX از R18 هنوز `BLOCKED` است؛ به همین دلیل هیچ گزینه «Pocket آماده» یا دانلود اجباری در صفحه جدید نمایش داده نشده است.

## تغییرات دقیق
- `lib/features/voice/voice_settings.dart`: `NaturalVoiceSettings` از ستون بلند فنی به هاب چهار ورودی ساده فارسی و RTL تبدیل شد. در صفحه اصلی سه راه روزمره «شنیدن صدای من»، «صدای پاسخ» و «مکالمه صوتی» و راه اختیاری «پیشرفته» وجود دارد. برگشت به هاب با یک دکمه و بدون navigation stack/ساختن Wizard است.
- STT: زیرصفحه با انتخابگر موتورهای واقعیِ قابل استفاده، دکمه موجود «آزمایش شنیدن» و نتیجه متن، پیام ساده برای موتور ناآماده. WER، جمله مرجع و مدیریت فایل/آزمون فنی فقط در پیشرفته؛ `_PersianSttTest(advanced:false/true)` و `_PersianEngines(showDiagnosticTest:false)`.
- TTS: زیرصفحه با انتخاب موتور و صدای فارسی آفلاین نصب‌شده، دکمه «آزمایش صدا»، سرعت خواندن. نام موتور و صدای انتخاب‌شده از SharedPreferences قبلی فقط خوانده می‌شود و پس از تغییر صریح مالک بازخوانی می‌شود. Gyro/HayaiTTS هرگز هنگام بازکردن صفحه انتخاب دیگری نمی‌شوند. صدای نصب‌نشده «آماده» فرض نمی‌شود.
- مکالمه: مدل مکالمه، طول پاسخ، قابلیت‌های موجود طبیعی و `talkOver` و توضیح فارسی یک لمس/پایان خودکار/توقف از صفحه مکالمه. چرخه Vosk → Qwen → Gyro از R17 تغییر نکرد.
- پیشرفته: مدیریت بسته Android فارسی، دانلود Vosk/Whisper، واردکردن مدل‌های Vosk و Sherpa STT/Piper TTS، مدیریت فایل، خطای تخصصی و WER. هیچ import/download خودکار یا تغییر مدل در بازکردن هاب رخ نمی‌دهد.
- برای زبان‌های غیر فارسی، انتخاب موتور Kokoro/Supertonic و بسته‌ها حفظ شد؛ اگر موتور غیرآماده باشد، VoicePicker نمایش داده نمی‌شود تا رابط از حالت نادرست جلوگیری کند.
- بدون تغییر `voice_service.dart`, `voice_pipeline.dart`, `voice_choice_storage.dart`, `lib/data/storage/model_storage.dart`, Native Android, GGUF, Qwen, ZIM, پروژه‌ها و داده‌های کاربر. هیچ schema یا migration جدیدی انجام نشده است.

## آزمون
- CI اختصاصی https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46310864011 — **SUCCESS / ۲۹ PASS / صفر FAIL**، Flutter Analyze PASS، protected offline baseline PASS، lockfile و بدون APK.
- CI رگرسیون R16 با همین UI جدید https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46310863943 — **SUCCESS / ۶۸ PASS / صفر FAIL**؛ انتخاب و download Vosk، STT/TTS مستقل و تنظیمات قدیمی سالم.
- یک اجرای اولیه R20 با ۲۸ PASS و یک شکست انتظاری متن «نیازمند» در آزمون شروع شد؛ متن assertion به پیام واقعی «آماده نیست» اصلاح شد و اجرای نهایی PASS گردید. راه‌اندازی موتور یا مدل در این اصلاح درگیر نبود.
- آزمون‌های اضافه: چهار انتخاب هاب، مخفی ماندن نصب مدل در حالت معمول، یک لمس برای هر صفحه، برگشت، حفظ تنظیمات قبلی، وضعیت STT، نمایش Gyro موجود از preferences، صفحه TTS، راست‌به‌چپ فارسی، عدم نمایش Pocket بلااستفاده، عدم دانلود.
- آزمون Flutter در شبیه‌ساز/CI شاهد UX واقعی Galaxy Tab S10 Ultra نیست؛ عدم overflow و سهولت انتخاب در تبلت و موبایل در R19 باید جداگانه با مالک آزمایش شود.

## گیت پذیرش کاربری R19
1. روی تبلت فعلی، مسیر «تنظیمات ← صدا و گفتار» و یک لمس به STT/انتخاب TTS/مکالمه؛ مشاهده واضح موتور و صدای فعلی. دو لمس یا کمتر به آزمایش شنیدن و تست صدا.
2. بررسی اینکه Gyro واقعی و صدای قبلی انتخاب‌ شده و پخش خودکار پاسخ Qwen دست‌نخورده‌اند. اگر موتور صوتی در Android فعال نیست، رابط باید علت ساده نشان دهد.
3. RTL، اسکرول و فاصله‌ها در Galaxy Tab S10 Ultra و Samsung Galaxy S25 Ultra؛ برگشت صفحه و پایداری در تغییر orientation یا خروج از برنامه.
4. بدون هرگونه حذف، reset، پاک‌کردن حافظه، دانلود خودکار، مهاجرت یا تغییر پیش‌فرض STT/TTS. با Backup و rollback رو به جلو و همان امضا/شناسه نسخه.
5. اگر به‌رغم قبولی CI رابط برای استفاده روزمره پیچیده‌تر باشد، `R20_DEVICE_UX=FAIL` و رفع UX مقدم بر انتشار.

## ترتیب نهایی و بازگشت
- **ترتیب تصویب‌شده: R20 سپس R19**؛ R19 تنها مأموریت ایجاد و نصب نسخه تجمیعی با مجوز مجزای مالک است.
- `R01-R17` و `R20` در سطح پیاده‌سازی سورس تکمیل‌اند (۱۸ از ۲۰ = ۹۰٪). R18 به‌دلیل فقدان adapter Android هنوز `BLOCKED` است؛ R19 هنوز انجام نشده. این عدد به معنی ۹۰٪ تأیید عملی روی تبلت نیست.
- بازگشت محدود: revert تغییر `lib/features/voice/voice_settings.dart` و `test/voice_settings_test.dart` از مجموعه Commitهای R20 پس از `30dbe17ee3d4516105162da4245171a7942a97b5`؛ بدون rollback فایل دیتابیس یا نصب، زیرا APK/داده دستگاه تغییر نکرده است.
