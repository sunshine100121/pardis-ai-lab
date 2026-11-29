# PALA-R10 — Checkpoint جداسازی منابع، حافظه و مقایسه سرعت پروژه
تاریخ: ۲۹ نوامبر ۲۰۲۶
مأموریت: R10 از docs/PALA_R01_R20_REMEDIATION_MISSIONS_2026-11-29_FA.md
شاخه ثابت: pala/integrated-m01-m06-tablet-2026-11-23
Baseline پیشین: a4c280537d1b4c4f0c7e0ef84a6d915625068274 (R09)
وضعیت نهایی: SOURCE=PASS / FOCUSED_CI=PASS / DEVICE=NOT_VERIFIED / APK_BUILT=NO.

## ممیزی و اصلاحات
- `FolderLibrary.searchDetailed(sourceIds)` پیش از R10 نیز برای پروژه فقط منابع مجاز را اسکن می‌کرد، و `ZimIndexedProjectSearch` هم منبع مجاز و نسخه فایل را می‌سنجید.
- خلأ دفاع چندلایه: خروجی نهایی از مسیرهای مستقیم، index، مجموعه دانش و web می‌توانست با هم ادغام شود و یک guard واحد بر تمام استنادها وجود نداشت.
- `lib/features/chat/domain/project_evidence_scope.dart` جدید: guard نهایی *پیش از ارسال شواهد به Qwen*. PDF با شناسه SHA256 منبع؛ ZIM نمایه‌شده با `source` واقعی؛ ZIM قدیمی بدون source با نام یکتای فعال و مجاز؛ مجموعه دانش با نام collection اختصاصی یا sharedCollections انتخاب‌شده؛ وب در دسته جدا، فقط در مسیر فعالِ جست‌وجوی عمومی. منابع نامجاز، disabled و ناشناخته حذف می‌شوند.
- `lib/features/chat/presentation/providers/chat_provider.dart`: بعد از بازیابی و پیش از رتبه‌بندی/تزریق شواهد، عضویت پروژه، وضعیت readable و `sameKnowledgeScope` دوباره تأیید و گارد اعمال می‌شود. اگر عضویت عوض شود، مسیر fail-closed است. گزارش `projectScope` فقط شامل تعداد منابع انتخاب‌شده، مجاز/ردشده، تعداد استناد محلی/عمومی و تعداد خروجی رتبه‌بندی‌شده است؛ بدون پیام خصوصی، مسیر فایل، token یا نام پروژه. گزارش فقط به خروجی واقعی `offlineRead` اضافه می‌شود؛ مسیر modelOnly R09 بدون ساخت گزارش ناقص دست‌نخورده است.
- `memoryEnabled=false` برای گفتگوهای پروژه‌ای و مسیر حافظه اختصاصی در نسخه پایه برقرار بود؛ با این اصلاح تغییر داده یا ادغام حافظه انجام نشد. تست‌های `m12_project_scope_test` و `pala_r09_first_project_message_test` جداسازی پیام/یادداشت پروژه و انتقال را دوباره تأیید کردند.

## آزمون‌ها و خطا
- `test/pala_r10_project_scopes_and_speed_test.dart`: پروژه «باغبانی آزمایشی» با Gardening.zim فقط استناد Gardening را نگه می‌دارد، Wikipedia.zim و PDF نامجاز و collection شخصی کنار می‌روند. HTTPS در حالت پیش‌فرض حذف و تنها با مسیر فعال عمومی جداگانه مجاز می‌شود؛ ZIM فاقد sourceId فقط در صورت نام یکتای فعال و مجاز پذیرفته است.
- سنجش محدود و واقعی روی CI با همان سؤال انگلیسی `Walnut irrigation in winter` و دو PDF مصنوعی با متن واقعی استخراج‌شده: پروژه فقط `Gardening.pdf` را خواند: **۱ خواندن / ۶ ms**؛ گفتگوی عمومی هر دو `Gardening.pdf` و `Wikipedia.pdf` را خواند: **۲ خواندن / ۲ ms**.
- نتیجه: محدودشدن خواندن فایل‌ها به ۱ در برابر ۲ اثبات شد، ولی **کاهش زمان در این نمونه اثبات نشد**؛ زیرا زمان CI و cache/نویز قابل تعمیم به تبلت نیست. این مقایسه فقط زمان جست‌وجوی مصنوعی PDF است و زمان کامل پاسخ یا سرعت Qwen3.5 9B نیست.
- CI اول `46291810756`: ۱۸ PASS / ۲ FAIL؛ خطا ناشی از ساخت `offlineRead` ناقص برای پرسش modelOnly بدون جست‌وجوی فایل بود. در commit بعدی ساخت آن محدود به پاسخ دارای گزارش واقعی شد.
- CI نهایی `46291993646`: **SUCCESS، ۲۰ PASS، صفر FAIL**، Flutter Analyze، baseline، dependency lock و PDFium PASS.
  https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46291993646

## وضعیت دستگاه و معیار پذیرش
- APK ساخته/نصب نشد، هیچ داده‌ای روی Samsung Galaxy Tab S10 Ultra، ZIM/PDFهای واقعی، GGUF، SAF، SQLite گفتگو، صدا، PVM یا HA تغییر نکرد.
- جست‌وجوی ZIM واقعی Gardening روی تبلت، بررسی بصری استناد و زمان end-to-end با همان پرسش در پروژه و گفتگوی عمومی **NOT_VERIFIED**؛ در گیت تجمیعی R19 باید آزمایش شود.
- شاخص توسعه و آزمون محدود مأموریت‌های سری دوم: R01–R10 و R11–R12 موفق = ۱۲ از ۲۰ = **۶۰٪**؛ R13–R20 از نظر این سری ۰٪ هستند. این ۶۰٪ به معنای پذیرفته‌شدن نسخه Android نیست.

## بازگشت
در صورت پسرفت، Commitهای R10 که فایل `project_evidence_scope.dart`، ادغام محدود در `chat_provider.dart` و تست/CI را اضافه کردند revert شود. R01–R09 و R11–R12 و داده/مجوزهای قبلی حفظ شوند.
