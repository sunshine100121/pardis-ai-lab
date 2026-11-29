# PALA-R15 — Checkpoint نهایی سورس رسانه داخلی، ASR و زیرنویس فارسی
تاریخ: ۲۹ نوامبر ۲۰۲۶
شاخه: `pala/integrated-m01-m06-tablet-2026-11-23`
پیش‌نیاز تأییدشده: `docs/PALA_R14_R15_PRO_READER_EMBEDDED_VIDEO_CHECKPOINT_2026-11-29_FA.md` (R14/R15 media prototype؛ ۳۱ PASS).
معیار مأموریت: `docs/PALA_R01_R20_REMEDIATION_MISSIONS_2026-11-29_FA.md`، بند R15.
**وضعیت: R15_SOURCE_IMPLEMENTATION=100% / FOCUSED_CI=PASS / R15_REAL_TABLET=NOT_VERIFIED / R16_LOCAL_ASR_READINESS=DEPENDENCY / APK_BUILT=NO.**
این سند از گزارش ۷۵٪ اولیه R15 جدیدتر است و جای آن را برای مرحله سورس می‌گیرد.

## چهار قابلیت اصلی
1. **ویدئوی داخل ZIM**: فقط فیلم با ورودی واقعی داخل آرشیو، MIME سازگار و مسیر داخلی تأییدشده دکمه پخش می‌گیرد. `ZimArchive.hasLocalVideo` فقط metadata می‌خواند، نه فیلم. `ZimLibraryReader.openVideo` تنها با لمس مالک، فیلم انتخابی را حداکثر تا ۲۵۶ MiB در فضای موقت خصوصی استخراج می‌کند و `ZimMovieScreen` از `VideoPlayerController.file` استفاده می‌کند. پخش/مکث، seek، سرعت و کنترل نمایش زیرنویس، متن کامل و کپی متن موجود هستند. فایل موقت پس از dispose و خطا حذف می‌شود. **استریم مستقیم بدون فایل موقت نیست**؛ ذخیره همیشگی و کپی خودکار کل آرشیو ندارد.
2. **تشخیص لینک آنلاین**: `ZimVideoSelection.onlineVideoReferenceCount` فایل/پخش‌کننده بیرونی HTTP(S) و iframeهای ویدئویی شناخته‌شده را صرفاً از HTML می‌شمارد، بدون بازکردن آدرس. `ZimReaderArticle.onlineVideoCount` پیام صریح «فیلم اینترنتی» را جدا از «فایل داخلی معتبر» نمایش می‌دهد. URL از نوع `javascript:`، `file:`، `content:`، داده، traversal و مسیر چند پله‌ای بیرون آرشیو برای پخش محلی مجاز نیست؛ الگوی `../I/` Kiwix فقط با محدوده مجاز پذیرفته می‌شود.
3. **تبدیل گفتار فیلم**: در `ZimVideoRuntime.transcribeVideo` همان بسته STT آفلاینِ آماده موجود (Sherpa/Whisper/Parakeet) در صورت آمادگی تشخیص واقعی گفتار اجرا می‌شود. cueهای ۲۰ثانیه‌ای تقریبی‌اند؛ زمان‌بندی دقیق واژه‌ها ادعا نشده. `isPersianTranscript` و `captionFromRecognition` گفتار فارسی قابل‌تشخیص را بدون نیاز به بارگذاری Qwen مستقیماً به cue تبدیل می‌کنند. در گفتار غیرفارسی، مسیر ترجمه فقط با Qwen محلی فعال انجام می‌شود؛ اگر آماده نباشد خطا به‌جای برچسب ساختگی «زیرنویس فارسی» گزارش می‌شود. هیچ سرویس/API پولی یا درخواست شبکه لازم نیست.
4. **زیرنویس فارسی**: `ZimSubtitles` فایل‌های SRT/VTT موجود در ZIM را می‌خواند و براساس cue زمان‌دار نمایش می‌دهد. `translateCueBatch` خروجی‌های ناقص/لغو‌شده را به‌صورت کامل برنمی‌گرداند و callbackهای آن در تست واحد بررسی شده‌اند. `ZimCaptionCache` جایگزین ذخیره مستقیم شد: کلید SHA-256 بر اساس هویت فیلم و بازنگری ZIM، ذخیره سقف‌دار SRT با فایل موقت `.pending` و جابه‌جایی اتمی، cleanup در خطا/لغو، عدم خرابی cache سالم قبلی. نمایش «زیرنویس فارسی آماده» فقط وقتی cue واقعی موجود است. خروجی Latin-only ترجمه ASRِ غیرفارسی، فارسی تلقی نمی‌شود.

## اصلاحات دوره اجرای نهایی R15
- `lib/features/zim/zim_video_runtime.dart`: `translateCueBatch` با توقف fail-closed؛ `captionFromRecognition` و `isPersianTranscript`؛ جداسازی STT فارسی از Qwen؛ عدم بازگرداندن partial cue پس از لغو.
- `lib/features/zim/zim_caption_cache.dart`: ذخیره محلی اتمی و فقط در صورت تکمیل، حفظ نسخه قبلی در توقف پیش/پس از فایل موقت.
- `lib/features/zim/zim_video_page.dart`: استفاده از cache امن، حفظ راه ترجمه با مدل آماده، اجازه STT فارسی بدون Qwen، رفع اعلام فارسی وقتی track واقعی خالی است.
- `lib/features/zim/zim_video_selection.dart`: شناسایی metadata لینک آنلاین بدون دریافت شبکه.
- `lib/features/zim/zim_library_reader.dart` و `zim_library_reader_page.dart`: تفاوت روشن فایل داخل ZIM و فیلم اینترنتی در رابط.
- `test/pala_r15_caption_integrity_test.dart`: حفظ timecode و متن اصلی، ترجمه/عدم ترجمه فارسی، رد خروجی غیرفارسی، توقف قبل/حین تبدیل، حفاظت از فایل قبلی حتی بعد از نوشتن `.pending`.
- `test/zim_video_subtitles_test.dart`: تشخیص لینک آنلاین در برابر رسانه محلی.
- `.github/workflows/pala-r15-media-and-captions.yml`: گیت CI مستقل با baseline، lockfile، تحلیل Flutter، تست‌های R15/R14، بدون ساخت APK.

## آخرین شواهد
GitHub Actions نهایی: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46305146301 — **SUCCESS / ۳۱ PASS / ۰ FAIL**؛ Flutter Analyze، locked dependencies، خط مبنا، regression R14، رسانه واقعی درون fixture، زیرنویس و cache همه موفق.
آزمایش کامل قبلی کتابخوان/رسانه: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46301433284 — ۳۱ PASS.
آزمون فایل MP4 شامل ورودی MIME و payload نمونه داخل ZIM آزمایشی است، **نه فیلم واقعی رمزگشایی‌شده با Android**؛ بنابراین decode واقعی و صدا/تصویر native روی تبلت تأیید نشده. آزمون ترجمه و ASR مسیرهای منطقی با fixture و stub است و ثابت نمی‌کند موتور نصب‌شده واقعی فارسی را تشخیص می‌دهد؛ R16 هنوز برای آمادگی مدل STT ضروری است.

## پذیرش و پیشرفت
- **R15_SOURCE=100%**: مسیرهای کد/امنیت/نمایش، ترجمه و cache با آزمون‌های سورس بسته‌اند.
- **R15_LOCAL_VIDEO_DEVICE_PLAYBACK=NOT_VERIFIED**، **R15_LOCAL_ASR_DEVICE=NOT_VERIFIED**، **R15_PERSIAN_SUBTITLE_ACCURACY=NOT_VERIFIED**، **R15_RAM_THERMAL=NOT_VERIFIED**؛ به‌معنای موفقیت واقعیِ کل امکانات Kiwix روی Android نیست.
- محدودیت‌ها: پشتیبانی Codec توسط Android/پلیر، سقف ویدئو ۲۵۶ MiB، RAM آزاد و فضای موقت کافی، ۲۰ ثانیه cue تخمینی، اعتبارسنجی ترجمه مدل در دستگاه. ویدئوی iFixit در نسخه‌ای که ورودی داخلی تأییدشده ندارد باید «ناموجود/نامشخص» گزارش شود، نه خرابی پلیر.
- R19: یک APK تجمیعی با همان package ID و امضای مالک، بدون Clear Data/Uninstall؛ آزمون فایل‌های ZIM واقعیِ دارای ویدئو (MP4 و WebM اگر موجود)، offline mode، صدا، زیرنویس، حذف scratch، RAM، حرارت، کیفیت متن فارسی، اتصال مجدد SAF و UX. اجرای R16 برای آمادگی STT آفلاین قبل از آزمون گفتار.
- پیشرفت مدیریتی سورس اصلاحات: **R01–R15 = ۱۵/۲۰ = ۷۵٪**؛ R16–R20 این سری هنوز کامل نشده‌اند.
- **APK_BUILT=NO؛ TABLET_CHANGED=NO**؛ داده‌های کاربر، Chat، پروژه‌ها، GGUF، ZIM/PDF، Gyro و پیکربندی Home Assistant دست‌نخورده ماندند.

## Rollback
تنها commitهای مربوط به R15 از Checkpoint قبلی R14/R15 پس از `b03896a565ad4da229e3a139db3fb97eb0fa882a` به بعد revert شوند. تغییر در schema، فایل‌های دانشنامه، مدل‌ها یا اپ نصب‌شده رخ نداده؛ rollback پایگاه داده/نصب لازم نیست.
