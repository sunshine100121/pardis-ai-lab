# PALA-R05 — Checkpoint اصلاح بازیابی عنوان دقیق ZIM
تاریخ: ۲۹ نوامبر ۲۰۲۶
مأموریت: R05 از سند docs/PALA_R01_R20_REMEDIATION_MISSIONS_2026-11-29_FA.md
شاخه: pala/integrated-m01-m06-tablet-2026-11-23
محدوده: فقط بهبود رتبه‌بندی عنوان دقیق در متن نمایه‌شده و رگرسیون‌های مربوط؛ APK و تبلت بدون تغییر.

## مبنا و تصمیم
- R04 index-first، R11 نمایش پیشرفت و R12 هماهنگ‌کننده نمایه موجود حفظ شدند.
- نسخه نصب‌شده تبلت طبق گزارش مالک 0.3.4+7؛ GGUF/ZIM/PDF/SAF/چت/پروژه/Gyro دست‌نخورده.
- تأیید واقعی روی تبلت موجود نیست؛ هیچ فایل دانشنامه واقعی مالک از این محیط خوانده نشده.

## تغییر
- lib/features/zim/zim_content_index.dart: جست‌وجوی equality عنوان دقیق در همان جدول FTS و فقط در منبع authorized پیش از FTS عمومی؛ اولویت exact title برای جلوگیری از غلبه صفحات body/tag؛ استفاده از همان entry_id و متن ذخیره‌شده، بدون جعل شاهد.
- test/zim_content_index_test.dart: رگرسیون عنوان «مریخ»، Protecting geranium outside in winter، نبود iFixit و حفاظت scope.
- .github/workflows/pala-r05-zim-exact.yml: تست هدفمند Flutter، بدون ساخت APK.

## شواهد و وضعیت
- Commit کد: d3524296a339f664a16643f6474a68a9cf19385d
- Commit تست: 7a58561802b9c02376ba97bb592133c89a35ecf6
- Commit گردش‌کار: ea119c5a7398683f17ecd913dce1c8a56818dd8c
- اصلاح گردش‌کار برای fetch-depth:0: 07f60450ccb538b06221f771ddf2e5f9f1d458b3
- اجرای CI اولیه 46277588676: FAIL قبل از آزمون به دلیل تاریخچه Git ناقص (fatal: bad object baseline).
- اجرای اصلاح‌شده CI 46277655306: SUCCESS روی Commit 07f60450؛ ۶ آزمون PASS، صفر FAIL؛ بررسی خط مبنا، وابستگی‌ها، Dart format روی Runner، Flutter analyze و تست‌های ZIM همگی PASS. https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46277655306
- SOURCE=PASS / TARGETED_TESTS=PASS / APK_BUILT=NO / REAL_TABLET=NOT_VERIFIED.

## محدودیت پذیرش
این اصلاح روی indexed retrieval است؛ اگر عنوان در SQLite index وجود نداشته باشد یا هنوز نمایه نشده باشد، وجود مقاله در ZIM واقعی با این آزمون اثبات نمی‌شود. گشودن مقاله و صحت همان آرشیو روی تبلت و مسیر fallback عنوان غیرنمایه‌شده NOT_VERIFIED است. این Checkpoint پذیرش نهایی کل R05 نیست.

## Rollback
فقط Commit تغییر موتور R05 و تست مربوط را revert کنید؛ R04/R11/R12، ZIM و SQLite نمایه مالک حفظ شوند. هیچ پاک‌کردن داده یا downgrade اندروید لازم نیست چون هیچ APK ساخته/نصب نشده است.
