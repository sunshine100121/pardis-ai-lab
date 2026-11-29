# Checkpoint مأموریت PALA-R02 — مسیریابی سریع گفت‌وگوی معمولی و دانش داخلی
تاریخ: ۲۹ نوامبر ۲۰۲۶ | نتیجه: **SOURCE=PASS / TARGETED_CI=PASS / DEVICE=NOT_VERIFIED**
پیشرفت R02 در سطح سورس: **۱۰۰٪**؛ پیشرفت مأموریت‌های سری دوم: **۲/۱۹ = حدود ۱۱٪**.

## ۱. محدوده، مرجع و حفاظت
- مرجع پیش از شروع: `docs/PALA_R01_LATENCY_BASELINE_CHECKPOINT_2026-11-29_FA.md` و سند `docs/PALA_R01_R19_REMEDIATION_MISSIONS_2026-11-29_FA.md`، پایه شاخه پس از R01: `8925b137dccd24c3ffb7bb17b8c0e638b8159fdf`.
- شاخه: `pala/integrated-m01-m06-tablet-2026-11-23`؛ نسخه تبلت `0.3.4+7`، بسته `ir.pardis.ai.pala.f1diag2`.
- فقط **R02** اجرا شد؛ R03 (ساعت/سنسور)، R04 (index-first)، R05 (عنوان مقاله)، R08/R09 (حافظه/پروژه)، R16 (STT)، R18 (Pocket) اجرا نشده‌اند.
- APK جدید ساخته نشد؛ هیچ نصب، Uninstall، Clear Data، بازنمایه‌سازی، دانلود مدل، تغییر GGUF/ZIM/PDF/SAF، حذف چت/پروژه، تغییر Gyro، Home Assistant، PSH یا PVM انجام نشده است.

## ۲. علت مشاهده‌شده و اصلاح
- قبل از R02 حتی برای سلام و معرفی خود PALA، `_assemblePrompt` ممکن بود `OfflineKnowledge.searchDetailed`، ZIM title lookup، index، PDF و کتابخانه دانش را فراخوانی کند؛ گزارش میدانی مالک منابع و عکس‌های نامرتبط و تأخیر نشان داده بود.
- مسیر جدید `lib/features/chat/domain/local_chat_routing.dart` با **طبقه‌بندی محدود و محافظه‌کارانه**: تنها سلام/احوال‌پرسی فارسی یا انگلیسی، معرفی صریح خود دستیار، و تقاضای واضح «فقط از دانش داخلی Qwen / از دانشنامه و فایل استفاده نکن» را `modelOnly` تشخیص می‌دهد. اگر درخواست مبهم باشد یا نام فایل `.zim/.pdf`، URL، سند/مقاله، پروژه، حسگر، فرمان دستگاه، زمان یا داده زنده داشته باشد مسیر اصلی `sourceAware` حفظ می‌شود.
- `chat_turn.dart` تصمیم یک نوبت را نگه می‌دارد؛ `chat_provider.dart` این تصمیم را **پیش از اجرای مسیرهای بازیابی** تعیین می‌کند. برای `modelOnly`: بدون planning اینترنت/recall منابع، Wikipedia fallback، ابزار جست‌وجو/recall، `KnowledgeStore`، جست‌وجوی مستقیم فایل‌ها و `ZimIndexedProjectSearch`؛ تاریخچه همان چت برای مکالمه طبیعی حفظ می‌شود و مدل به ساخت citation جعلی دعوت نمی‌شود.
- در پروژه‌ها، معرفی عادی دستیار به‌علت «نبود منبع پروژه» قطع نمی‌شود؛ **محدودیت اصلی منابع پروژه برای درخواست‌های مستند تغییر نکرده است**.
- حالت پاسخ از دانش داخلی از برچسب موجود **منبع [۰]** استفاده می‌کند؛ تصویر و [۱] به بعد از منابع خارجیِ جدید ندارد.
- **این تغییر کیفیت و سرعت مدل Qwen را تغییر نمی‌دهد** و تضمینی برای پاسخ‌های همه پرسش‌های عمومی فاقد دستور صریح دانش داخلی نیست. درخواست‌های مبهم عمداً در مسیر قبلی باقی مانده‌اند تا منبع معتبر به‌اشتباه حذف نشود.

## ۳. آزمون‌ها و نتایج
- CI فقط سورس و بدون APK: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46265078242
- **۴۲ PASS** در تست‌های R01 + طبقه‌بندی R02 + آزمون رگرسیون جست‌وجوی نمایه؛ **۲ PASS** در مسیر واقعی چت R02 (مدل در چت عمومی، و احوال‌پرسی/معرفی در پروژه)؛ **جمع ۴۴ PASS**.
- Flutter analyze (محدوده تغییریافته) PASS، `scripts/check_offline_baseline.py` PASS، `flutter pub get --enforce-lockfile` PASS، PDFium fixture آماده، `pubspec.yaml`/lockfile بدون drift، قالب‌بندی Dart PASS.
- تست واقعی چت نشان داد در دو درخواست `modelOnly`، `sourcesJson=[]`، `offlineKnowledge=null`، `search.calls=0`، `engine.judgeCalls=0`، `engine.receivedTools=[]`، و فیلدهای زمان `sourceRoutingMs`، `directSourceSearchMs`، `indexedSearchMs` غایب بودند (بدین معنی که این فراخوانی‌ها در مسیر آزموده‌شده اجرا نشدند). `modelKnowledge=true` ثبت شد.
- سناریوهای محافظت‌شده در classifier: PDF نام‌برده، ZIM مریخ، مقاله Gardening، سؤال دمای زنده باغ، سؤال ساعت فعلی، قیمت دلار، فرمان چراغ، درخواست منابع پروژه، URL، درخواست مبهم علمی. **دقت پاسخ واقعی Qwen روی تبلت و RAM/زمان نهایی هنوز آزمایش نشده است.**
- اجرای اول `46264689628`: توقف در Commit قالب‌بندی به‌علت push هم‌زمان؛ دوم `46264817617`: توقف Rebase به‌علت فایل‌های تولیدشده Flutter؛ سوم `46264907682`: ۴۰ PASS و **دو FAIL** فاصله‌های اضافی پس از نشانه‌گذاری فارسی. پس از اصلاح `91aed2e87abcef67e3015db077ff9b6b7060b92c` اجرای چهارم `46265078242` **PASS ۴۴/۴۴** شد. خطاهای میانی محفوظ‌اند؛ حذف یا پنهان نشده‌اند.

## ۴. فایل‌ها، Commitها و راه بازگشت
- فایل تازه: `lib/features/chat/domain/local_chat_routing.dart`.
- تغییر محدود: `lib/features/chat/presentation/providers/chat_provider.dart`، `chat_turn.dart`.
- تست تازه: `test/local_chat_routing_test.dart`، ۲ تست رگرسیون در `test/chat_test.dart`.
- آزمون سبک موجود `.github/workflows/pala-r-source-check.yml` برای R01 و R02 به‌روز شد؛ هیچ workflow انتشار فعال نشد.
- Commitهای مهم: `308197e2` classifier؛ `9477e4e7` turn state؛ `c09c48a5` routing integration؛ `df2ab010` unit fixtures؛ `9841f461` chat integration؛ `73178650` format؛ `91aed2e8` فارسی whitespace؛ `8bd7a314` CI gate trigger. کد واقعی پس از R02 در GitHub موجود و تست‌شده است.
- در صورت Rollback سورس، تنها **تغییرات R02** را از فایل‌های یادشده به پایه `8925b137...` برگردانید (یا Git revert معکوسِ Commitهای R02)؛ **R01، داده‌ها و Checkpointها باقی بمانند**. هیچ تغییر APK یا پایگاه داده روی دستگاه رخ نداده که نیازمند Restore باشد.

## ۵. معیار پذیرش دستگاه و مرحله بعد
- `SOURCE_TEST=PASS` و `DEVICE_REAL_TEST=NOT_VERIFIED`، `SPEED_SAVING_DEVICE=NOT_MEASURED`.
- بعد از انتشار نهایی فقط در R19: روی Galaxy Tab S10 Ultra آفلاین «سلام پالا، خودت را معرفی کن» و «چرا برگ بیشتر گیاهان سبز است؟ فقط از دانش داخلی خودت...» را اجرا کنید؛ از گزارش اختیاری هر پاسخ absence جست‌وجوی مستقیم/index و منبع [۰]، کیفیت فارسی، زمان کل و باز نشدن تصویر نامربوط را بررسی کنید. سپس با پاسخ‌های مبنا مقایسه کنید.
- مأموریت بعدی صرفاً با فرمان مالک: **PALA-R03** (پرسش‌های ساعت/تاریخ و تشخیص اشتباه HA). **R04** به‌صورت مستقل بعداً جست‌وجوی index-first را اصلاح می‌کند.
