# PALA-R19 — Checkpoint انتشار تجمیعی و آزمون نهایی
تاریخ: ۳۰ نوامبر ۲۰۲۶
مخزن: `sunshine100121/pardis-ai-lab`
شاخه: `pala/integrated-m01-m06-tablet-2026-11-23`
درخواست مالک: «R19 آزمون جامع، کنترل حفظ اطلاعات، ساخت یک APK امضاشده و آزمایش نهایی ارتقا روی تبلت».

## تغییرات ثبت‌شده
- مالک ترتیب R20 سپس R19 را تأیید کرد؛ R20 در `efc8a268` تثبیت شده است.
- نسخه در `pubspec.yaml` از `0.3.4+7` به `0.3.5+8` افزایش یافت؛ `applicationId=ir.pardis.ai.pala.f1diag2` دست‌نخورده است.
- یک Workflow کنترل‌شده `.github/workflows/pala-r19-one-signed-upgrade.yml` به **همان** `scripts/build_android.sh` و **همان** `scripts/CheckUpgradeSigner.java` متصل شد. نصاب، کلید یا مسیر انتشار موازی ساخته نشده است.
- Trigger یکتا `docs/PALA_R19_ONE_SHOT_2026-11-30.trigger` ایجاد شد؛ هیچ push معمولی دیگری همین اجرا را تکرار نمی‌کند.
- GitHub Actions run: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46312825160
- شناسه HEAD اجرا: `fec69611baf9518443ee13febc263ecfe5d71559`.
- این Checkpoint از نتیجه CI پیش‌دستی نمی‌کند: `GATE_STARTED=YES`، `GATE_RESULT=PENDING`، `SIGNED_APK=NOT_YET_VERIFIED`، `TABLET_INSTALLED=NO`.

## ترتیب حفاظتی Workflow
1. چک ثابت نسخه، مالکیت applicationId، نگهداشت R20 و `scripts/check_offline_baseline.py`.
2. `flutter pub get --enforce-lockfile`، codegen موجود، تحلیل سراسری، PDFium و `flutter test --concurrency=1 test`.
3. بررسی Android Host و سازگاری داده به‌صورت آزمون سورس، نه ادعای تضمین حفظ داده واقعی.
4. بررسی گواهی امضای مالک با fingerprint پین‌شده `c8e89c07b45ed7789cf2e5484180a7d423d2a5e2040e1ac2a4192f0f14d1eb52`؛ هیچ تولید کلید جدیدی وجود ندارد.
5. فقط پس از موفقیت همه مراحل، ساخت **یک APK** با `ODLLM_REQUIRE_RELEASE_SIGNING=true` و سازوکار قبلی؛ آزمون `apksigner`، `aapt`، کتابخانه بومی ARM64، عدم وجود GGUF/کلید در APK، SHA256 و artifact.
6. هیچ نصب/ADB/تغییر تبلت از این workflow انجام نمی‌شود.

## دستگاه — هنوز لازم است
- نسخه نصب‌شده قبلی طبق شاهد مالک `0.3.4+7` است؛ گواهی **زنده**، فضای آزاد، بکاپ قابل بازیابی و مرجع فایل‌ها مجدداً بررسی نشده‌اند: `NOT_VERIFIED`.
- قبل از نصب درجا (بدون Uninstall/Clear Data/Cache) وجود گفتگوهای قدیمی و جدید، پروژه‌ها/حافظه، مدل Qwen3.5 9B، مجوز SAF و فایل‌های GGUF/ZIM/PDF، پیشرفت نمایه، موتور/صدای Gyro و Vosk ثبت شود.
- بعد از نصب با اینترنت خاموش: گفتگو و تاریخچه، تاریخ/ساعت واقعی، درخواست دانش داخلی، PDF دقیق با صفحه، ZIM فارسی و انگلیسی، کتابخوان، نمایه، تصویر، چرخه PTT یک‌لمسی Vosk→Qwen→Gyro، خوانایی متن و رابط R20، توقف صوت و پایداری/گرما آزموده شوند. غیرقابل آزمون را `NOT_VERIFIED` نگه دارید.
- R18 Pocket Farsi Android از نظر اجرای واقعی `BLOCKED` است؛ در R19 آن را آماده اعلام نکنید و Gyro را تغییر ندهید.
- **نصب جداگانه و فقط پس از کنترل بکاپ و گواهی زنده**. در هر درخواست حذف برنامه یا از دست رفتن داده: توقف کامل.

## روش بازگشت
- بازگشت ساده با نسخه APK دارای versionCode پایین‌تر عموماً روی Android ممکن نیست.
- در صورت نیاز با مجوز مالک، بازگشت رو به جلو با نسخه سازگار، همان applicationId/امضا و versionCode بالاتر؛ بدون تغییر خودسرانه دیتابیس.
- شکست CI به‌معنی عدم اجازه ساخت است و نباید با دورزدن گیت، تغییر گواهی یا APK دیگری پنهان شود.

## وضعیت فعلی
`R19_CI=IN_PROGRESS`، `R19_APK=NOT_YET_VERIFIED`، `R19_DEVICE_DATA_PRESERVATION=NOT_VERIFIED`، `R19_TABLET_ACCEPTANCE=NOT_VERIFIED`.

## گزارش توقف گیت جامع — ۳۰ نوامبر ۲۰۲۶، پس از بازبینی screenshot و Log واقعی
- اجرای `46312825160` با `FAILURE` تمام شد: **۲۳۹۷ PASS، ۴۱ FAIL، ۱۵ SKIPPED**؛ شکست‌ها در ۱۹ فایل آزمون پراکنده‌اند. `flutter analyze`، کار تولید کد و `PDFium` و بررسی اولیه هویت موفق بودند، ولی `flutter test --concurrency=1 test` شکست خورد. مراحل امضا، Build، Artifact و نصب اجرا نشده‌اند؛ `R19_APK_BUILT=NO`.
- شکست‌های مهم شامل ابزار و چت/خبر و Remote (`tool_loop_test` ۶، `news_pipeline_test` ۴، `helper_chat_test` ۶، `remote_brain_test` ۵)، حافظه و پروژه، برخی UIها، یک timeout، یک تفاوت پیش‌فرض زبان (`settings_test`: `localeCode ''` در برابر `fa`)، آزمون English literals و سه شکست میکروفون/SharedPreferences است. تا ریشه‌یابی مجزا، منشأ همه را نباید R20 یا مشکل Runner نامید.
- **نقص واقعی حفظ داده:** `test/data_safety_test.dart` نشان داد `pala_memory_preferences_v1` در فهرست backup نیست. تصمیم: ذخیره ترجیحات یادگیری/ماندگاری/لحن در نسخه پشتیبان رمزگذاری‌شده؛ **حقایق حافظه در دیتابیس اصلی باقی هستند**. Commit کد `9b9da927` و آزمون Restore `649aef25`. بخش `scripts/check_offline_baseline.py` فقط همان افزودن متنی را با مقایسه دقیق مجاز می‌شمارد، نه تغییر عمومی الگوریتم Backup؛ Commit `d77fd125`.
- **نقص محیط آزمون STT:** سه آزمایش `offline_dictation_test.dart` با `MissingPluginException getAll shared_preferences` شکست خوردند. شبیه‌ساز SharedPreferences در setUp آزمون افزوده شد؛ Commit `be2ece60`. موفقیت آزمایش مجدد هنوز جداگانه بررسی شود.
- یک اجرای محدود بدون APK برای حفاظت داده و تشخیص گفتار با CI `46314492420` آغاز شد: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46314492420 . نتیجه هنگام ثبت این متن `PENDING` است؛ این اجرای محدود جایگزین ۴۱ شکست گیت جامع نیست.
- **قانون توقف:** نه `Re-run jobs` گیت جامع، نه عبور از شکست‌ها، نه ساخت APK بدون حل علل واقعی و آزمون مناسب. هدف پس از دسته‌بندی شکست‌های مشترک، فقط یک اجرای جامع نهایی و در صورت PASS ساخت یک APK با امضای مالک است. در این فاصله نسخه فعلی `0.3.4+7` روی تبلت دست‌نخورده است؛ صحت بکاپ/بازگشت دستگاه هنوز `NOT_VERIFIED`.

## ادامه رفع چهار خطای گیت محدود — ۳۰ نوامبر ۲۰۲۶
- گیت محدود اولیه `46314492420` پایان یافت: `24 PASS / 4 FAIL`. این‌ها شامل کلید ذخیره‌شده STT خارج از بکاپ و سه سناریوی گفتار آفلاین/لغو بود؛ مراحل ساخت APK در کار نبودند.
- `lib/features/backup/local_backup_service.dart`: افزودن کلیدهای ترجیح STT/TTS، موتور Android و نام صدای Gyro به metadata رمزگذاری‌شده، بدون دست‌کاری مدل، فایل GGUF، دیتابیس یا صدای فعلی مالک. `test/data_safety_test.dart`: آزمون حفظ آن‌ها بعد از Restore. `scripts/check_offline_baseline.py`: مجازبودن فقط همین چهار رشته دقیق در همان نقطه (fail-closed).
- `test/offline_dictation_test.dart`: mock آمادگی آفلاین برای عبور از preflight و رسیدن به خطای واقعی، تطبیق assertion با پیام فارسی موجود، و هماهنگ‌کردن آزمون لغو با signal واقعی شروع ضبط. رفتار native یا موتور تشخیص گفتار تغییر نکرد.
- اجرای متمرکز بعدی **بدون APK و بدون نصب**: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46321395189 ؛ بر مبنای Commit `9aa6ac0e9f5383ed753df131088d119f25dfb0c6`. هنگام ثبت: `IN_PROGRESS`، نتیجه قبولی هنوز `NOT_VERIFIED`.
- از ۴۱ شکست اولیه، سایر مسائل ابزار/حافظه/UX هنوز گیت جامع را مسدود کرده‌اند؛ صرف موفقیت اجرای متمرکز مجوز Build و Install نیست.

## ادامه آزمون R19 — ۳۰ نوامبر، حفاظت پیشرفت مطالعه ZIM
- اجرای محدود دوم `46321395189` نتیجه واقعی **۲۷ PASS، ۱ FAIL** داد. هر سه آزمون گفتار فارسی و لغو میکروفون موفق شدند؛ تنها مانع فهرست بکاپ `pala_zim_reader_r14_v1` بود.
- محل مصرف: `lib/features/zim/zim_library_reader.dart`، وضعیت نشانک‌های ZIM و آخرین مقاله بازشده؛ بنابراین تصمیم به **پشتیبان‌گیری** (نه حذف/استثنا) گرفته شد.
- در `lib/features/backup/local_backup_service.dart` این کلید به لیست داده مالک اضافه شد؛ آزمون `test/data_safety_test.dart` حفظ آن در Restore را می‌سنجد. `scripts/check_offline_baseline.py` فقط افزودن دقیقا همین قطعه را مجاز می‌داند؛ هیچ تغییر به GGUF، مدل، schema پایگاه داده، Android یا کلید امضا اعمال نشد.
- آزمون inventory همه کلیدهای جاافتاده را **یک‌جا** گزارش می‌کند تا رفت‌وبرگشت‌های تست CI کاهش یابد، بدون حذف یا تضعیف assertion.
- اجرای تازه فقط سورس/بکاپ/STT، بدون APK: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46367188347 ؛ هنگام ثبت `IN_PROGRESS`. نتیجه قطعی آن باید از GitHub خوانده شود.
- گیت جامع قبلی ۴۱ FAIL همچنان مسدودکننده است. موارد Tool/Memory/News/Remote و UI نیازمند اصلاح مستقل هستند؛ **هیچ ساخت APK، امضا، نصب یا ادعای Rollback انجام نشده است**.

## R19 — شکست چهارم گیت محدود و اصلاح کامل inventory (۳۰ نوامبر)
- آخرین گیت محدود ناموفق: `46367188347`، **27 passed / 1 failed**. آزمون داده نشان داد چهار کلید در لیست backup/exclusion ثبت نشده‌اند: `pala_folder_library_v1`، `pala_zim_read_status_v1`، `pala_ha_read_config_v1` و `pala_ha_read_token_v1`.
- بررسی کد واقعی: `pala_folder_library_v1` فهرست منابع، انتخاب مالک و ایندکس محلی محدودشده است؛ `pala_zim_read_status_v1` صرفاً diagnostic موقت است. `pala_ha_read_config_v1` تنظیمات اتصال **خواندنی** و mapping حسگرها را نگه می‌دارد؛ `pala_ha_read_token_v1` کلید credential در `FlutterSecureStorage` است.
- اصلاح `LocalBackupService`: فهرست منابع و تنظیمات بدون رمز HA به `backedUpPreferenceKeys` اضافه شد؛ تشخیص وضعیت موقت و **توکن محرمانه** به `excludedPreferenceKeys` اضافه شدند. توکن هیچ‌گاه از SecureStorage وارد Backup نمی‌شود؛ امکان اتصال پس از بازیابی روی دستگاه جدید نیازمند تأیید دسترسی فایل SAF و احراز هویت Home Assistant است. فایل‌های اصلی ZIM/GGUF/PDF کپی نشده‌اند.
- `test/data_safety_test.dart`: حفاظت تنظیمات ZIM و HA در بازیابی، و تضمین عدم بازگشت توکن/diagnostic از بکاپ با مقدار canary بی‌ضرر سنجیده می‌شود. `scripts/check_offline_baseline.py` فقط دو افزودن دقیق را به baseline مجاز می‌شمارد؛ مقایسه bytes با baseline از GitHub انجام شد و تفاوت مجاز دقیقاً منطبق است.
- Commits: `1d24e9c9`، `60e1de7f`، `a81065df`. آزمون جدید **بدون APK**: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46368066333؛ نتیجه هنگام ثبت `IN_PROGRESS` و نه PASS قطعی.
- R19 full-suite با ۴۱ خطای قدیمی همچنان جداگانه مسدود است. `SIGNED_APK=NO`، `TABLET_INSTALL=NO`، `LIVE_DATA_VERIFIED=NO`. هیچ تستی برای سبز کردن ظاهری حذف/Skip نشده است.

## نتیجه قطعی اجرای حفاظت داده و STT — ۳۰ نوامبر ۲۰۲۶
- **تأیید نهایی** workflow `46368066333`: `SUCCESS`، **۲۸ PASS / ۰ FAIL**. تمام گام‌های `Verify protected baseline and frozen dependencies`، `Prepare generated database code`، `Analyze changed files`، `Verify encrypted backup and offline speech failures` موفق شدند.
- تایید بکاپ و Restore شامل حافظه شخصی، موتورهای STT/TTS و Gyro، ZIM bookmarks/reader، وضعیت کتابخانه، تنظیمات خواندنی HA؛ توکن Home Assistant از backup عمداً حذف شده و diagnostics موقت ZIM به بکاپ نمی‌رود.
- **محدوده نتیجه:** فقط گیت متمرکز، نه full-suite قبلی با ۴۱ FAIL. `R19_FOCUSED_TESTS=PASS`، `R19_FULL_GATE=BLOCKED`، `SIGNED_APK=NO`، `TABLET=UNCHANGED`، `LIVE_DEVICE_TEST=NOT_VERIFIED`. حذف برنامه یا Clear Data ممنوع.
- لینک شاهد: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46368066333

## ادامه عملیاتی R19 — بازسازی گروهی خطاها و آزمون یکپارچه (۳۰ نوامبر)
- مجوز مالک: اصلاح و آزمایش یکپارچه گروه‌های گفت‌وگو، ابزارها، حافظه، تحقیق و UI بدون تغییر اطلاعات تبلت. نتیجه متمرکز محافظت داده و STT قبلاً `28 PASS / 0 FAIL` بود (Run `46368066333`).
- اصلاحات سورس: در `chat_provider.dart` مدل‌محور/بدون منبع اکنون یادداشت‌های واقعاً سنجاق‌شده را حفظ می‌کند، ولی یادداشت غیرسنجاق‌شده و ابزارهای جست‌وجو را باز نمی‌کند؛ نوع داده `_Found` در `chat_turn.dart` نیز به‌طور کامل منطبق شد. در `memory_statements.dart` فقط اظهار صریح صاحب حساب با الگوی `My hobby is …` قابل تشخیص و ذخیره شده؛ جملات فرضی و داستانی همچنان رد می‌شوند، آزمون مستقلی افزوده شد.
- آزمون‌های قدیمی فاقد `SharedPreferences` روی Runner مانند tool loop/helper/news با mock مستقل و خوانای داده تنظیم شدند، نه با تضعیف قفل منابع. تست‌های واقعاً مجاز به اینترنت در fixture صراحتاً `WebMode.always` یا تأیید همان نوبت دارند؛ سیاست واقعی `Auto` و ممنوعیت جست‌وجوی خودکار تغییر نکرد.
- آزمون‌های رابط با R20 هماهنگ شدند (مدل مکالمه پشت «مکالمه صوتی»، عنوان برند PALA و مرور مدل)، و fixtures زبان انگلیسی از زبان فارسی پیش‌فرض جدا شدند. آزمون پروفایل Remote، شناسه امن پروژه و نمای تاشدهٔ کمک‌یار بازنگری شدند.
- اولین اجرای آزمون یکپارچه: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46376292024 صرفاً در Analyzer به خاطر نوع داده جدید متوقف شد؛ خطای Record اصلاح شد.
- دومین اجرای آزمون: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46376776177 در CI محافظت/کد/تحلیل/PDFium موفق بود و از ۲۰ فایل آزمون **۱۷۹ موفق / ۱۷ ناموفق** گزارش کرد (این مجموعه با کل Full Suite اولیه یکسان نیست). شکست‌های جدید مشخص و دسته‌بندی شدند؛ تغییرات مربوط به permissions/fixtures پس از آن ثبت شدند.
- سومین اجرای یکپارچه با اصلاحات جدید: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46377659399 . هنگام این ثبت نتیجه `NOT_VERIFIED`؛ موفقیت کامل اعلام نشود.
- هنوز مانع‌هایی نیازمند تأیید مستقل هستند: رساندن شاهد ZIM انتخابی به مدل بدون نقض scope، follow-up خبر در مجوز واقعی، UI helper و آزمون پوشش literalهای انگلیسی؛ R19 full release و امضا هنوز انجام نشده‌اند.
- `R19_SIGNED_APK=NO`، `TABLET_0.3.4+7_UNCHANGED=YES`، `LIVE_TABLET_BACKUP_RESTORE=NOT_VERIFIED`. هیچ بکاپی پاک نشده، مدل GGUF/ZIM دست‌کاری نشده، هیچ کلید/توکن محرمانه‌ای ثبت نشده است.

## R19 — ادامه آزمون یکپارچه پس از اصلاح Syntax (۳۰ نوامبر)
- اجرای `46377659399` به دلیل مشکل syntax در `memory_statements.dart` هنگام تحلیل کد متوقف شد. ریشه: استفاده از replacement متنی دارای توالی `$'` که در پیوندکردن محتوا، پسوند فایل را ناخواسته وارد متن کرد. هیچ مدل، دیتابیس یا دستگاهی تغییر نکرد.
- فایل دقیقاً از parent سالم `68e32442403f1c6ab20cb2308a95db8d701ea527` دوباره ساخته شد؛ تنها ۷ خط محافظت‌شده برای عبارت صریح `My hobby is ...` اضافه شد و تکرار تعریف کلاس/متد به‌طور جداگانه کنترل شد. Commit اصلاح `b31fc54b`.
- اجرای تجمیعی بعدی: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46378007097 ؛ در زمان ثبت نتیجه `PENDING`.
- گیت انتشار کامل R19 هنوز `BLOCKED`. `SIGNED_APK=NO`، `TABLET_CHANGED=NO`، `GITHUB_FOCUSED_DATA_VOICE=28/28_PASS`. اجرای یکپارچه باید از analyze و همه آزمون‌های مناسب عبور کند؛ هیچ skip/soft-fail اضافه نشده است.

## مرحله گروه‌بندی و اصلاح R19 — نتیجه جدید و آزمون جاری (۳۰ نوامبر)
- اجرای `46378007097`: مراحل baseline، dependency lock، generation، analyzer و PDFium پاس شدند؛ **394 PASS / 7 FAIL** در مجموعه ۲۱ فایل آزمون. این نتیجه به‌معنای قبولی full suite یا آماده‌بودن APK نیست.
- خطاهای باقی‌مانده در آن اجرا: راهنمای tool-choice بی‌خطر در small-talk، اعتبار منبع انتخاب‌شده ZIM، دو fixture priming/project/remote، عنوان ۲۱pt در صفحه باریک، رشد متن لاتین در آزمون سخت‌گیرانه محلی‌سازی، یک assertion قدیمی درباره نیاز به استخراج Hobby با مدل.
- اصلاح منبع ZIM: `ZimWikipedia.lookup` شناسه `verifiedSourceId` را فقط از `FolderLibrary.searchDetailed` پس از بررسی فایل دریافت می‌کند؛ استناد شامل `entry` و هش source می‌شود، ولی نام انسانی آرشیو حفظ می‌شود. `ProjectEvidenceScope.verify` دست‌نخورده است و فقط فایل مجاز را می‌پذیرد. آزمون اضافه شد که source هش‌شده باید دقیقاً برابر SHA256 شناسه `garden.zim` منتخب باشد و entry داشته باشد؛ مسیر SAF خام افشا نمی‌شود.
- برند ChatTitle فقط `PALA` با اندازه کامل ۲۱pt است تا از بریدگی عنوان قدیمی در موبایل جلوگیری شود؛ نوار زیرعنوان مدل حفظ است.
- برای حباب گفتگو، برچسب Sponsored/Source از کلیدهای موجود ترجمه استفاده می‌کند؛ متن fallback تصویر اکنون در `en/fa/fr/es` ترجمه دارد. سخت‌گیری آزمون حسابرسی رشد متن لاتین و baseline آن تغییر نکرده است.
- fixtureها با قواعد واقعی حریم خصوصی هماهنگ شدند: greeting هیچ ابزار واقعی ندارد حتی با toolChoice generic؛ پروژه بدون منبع فقط مکالمه بدون منبع را می‌سنجد؛ Remote بدون اجازه اینترنت مدل محلی را prime می‌کند، با Always صریح از آن اجتناب می‌کند؛ اظهار صریح Hobby دیگر به استخراج مجدد مدل نیاز ندارد.
- اجرای بعدی (فقط کد/تست، **بدون APK**) https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46379335096 ؛ هنگام ثبت نتیجه `PENDING` و نه success قطعی.
- `SIGNED_APK=NO`، `TABLET_INSTALL=NO`، `LIVE_TABLET_BACKUP_RESTORE=NOT_VERIFIED`. داده‌های واقعی، مدل Qwen، فایل‌های GGUF/ZIM، گواهی امضا و تنظیمات نصب‌شده تبلت دست‌نخورده‌اند.

## R19 — دومین نتیجه یکپارچه، اصلاح ایمنی cache پروژه (۳۰ نوامبر)
- اجرا `46379335096` با **۳۹۸ PASS / ۳ FAIL** تمام شد. مراحل static protection، codegen، تحلیل همه کدها و PDFium موفق بودند. آزمون ZIM scoped source ID/entry و header موبایل PALA پاس شد.
- سه شکست: FakeEngine آزمون tools با اینکه هیچ tool ارائه نشده بود بر اساس `auto` کارت تایمر می‌نوشت؛ در تست اصلاح شد که ابزار خالی به جواب عادی بینجامد. آزمون project prime نشان داد یادداشت global pinned به cache priming پروژه وارد می‌شود اما در real turn نمی‌آید: **نقص واقعی ایزولاسیون**. اکنون `primeLoadedModel` قبل از warmup برای پروژه، `memoryEnabled/toolsEnabled/toolWeb/researchLoop/searchQueryPlanning/remoteWebResearch/remoteEnabled` را مثل مسیر اجرای ایمن خاموش می‌کند؛ تست prime و real هر دو نبودن خاطره شخصی سراسری را تأیید می‌خواهند. آن خاطره واقعاً پاک نشده است.
- ممیزی `audit_followup_english_literals_test.dart` همچنان رشد literalهای لاتین در ۴ فایل presentation را گزارش کرد؛ نیازمند محلی‌سازی واقعی است. سخت‌گیری یا baseline تست پایین نیامد.
- Run تجمیعی بعد از این دو اصلاح: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46380053657 ؛ نتیجه هنگام ثبت: `IN_PROGRESS`. **نه Success نهایی، نه APK** تا پایان همه گیت‌ها.
- `SIGNED_APK=NO`, `TABLET_INSTALL=NO`, `USER_DATA_CHANGED=NO`; شاخه code در GitHub تغییر کرده، نه داده Galaxy Tab، کلیدهای امضا، فایل‌های GGUF/ZIM یا تنظیمات مالک.

## R19 — ممیزی نهایی کامل ۲۴۳۱/۸ (۳۰ نوامبر)
- اجرای انتشار جامع: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46383126369 با نتیجه **2431 PASS / 8 FAIL / 15 SKIPPED**. تحلیل کامل کد و حفاظت نسخه/وابستگی موفق؛ ساخت و امضای APK به دلیل رد شدن گیت تست درست متوقف شد، هیچ APK یا نصب جدید انجام نشده است.
- علت چهار گروه شکست و اصلاح آنها: (۱) دو literal لاتین باقی‌مانده از access به `f['name']` و `f['uri']` در آرگومان Text بیرون آورده شد؛ baseline ممیزی کاهش/افزایش داده نشد. (۲) آزمون UI «Sponsored» باید متن ترجمه‌شده فعلی را بررسی کند و نه عبارت hardcoded قدیمی. (۳) پنج شکست تست حافظه Remote ناشی از تغییر مجاز و صریح `My hobby is …` بود که اکنون محلی استخراج می‌شود؛ انتظار دو حقیقت محلی به‌روزرسانی شد و آزمون «لغو Memory در استخراج Remote» اکنون جمله مبهم `I enjoy restoring motorcycles` را به‌کار می‌برد تا واقعاً عملیات استخراج دیرهنگام را بیازماید. (۴) تست پنل Helper ویندوز قبل از render به‌صورت صریح به حالت بسته تنظیم شد تا toggleها قطعی شوند؛ رفتار واقعی برنامه تغییر نکرد.
- تست‌های محافظت داده و حافظه پروژه، ZIM hash/entry، گفت‌وگو، صدا و رابط در این اجرا عموماً قبول شدند؛ ۸ مانع دقیقاً نام برده شده‌اند؛ هیچ Test skip جدید یا bypass امضا اضافه نشد.
- `TABLET_CHANGED=NO`، `SIGNED_APK=NO`، `FULL_RELEASE=BLOCKED` تا اجرای جدید pass شود؛ پس از آن همان workflow به‌صورت خودکار certificate را اعتبارسنجی و تنها یک APK 0.3.5+8 می‌سازد.
