# Checkpoint PALA-R12 — نمایه‌سازی ZIM مستقل از صفحه و ادامه ایمن
تاریخ: ۲۹ نوامبر ۲۰۲۶ — بعد از پیاده‌سازی R11، پیش از نوبت معمول.
وضعیت نهایی: **SOURCE=PASS; FLUTTER_ANALYZE=PASS; UNIT_TEST=PASS; WIDGET_GATE=PASS; REAL_DEVICE_NOT_VERIFIED**.

## علت و تغییر
- پیش از R12، `FolderKnowledgePage.dispose()` مستقیماً `_indexService.stop()` را صدا می‌زد. پس از خروج از صفحه، job قطع می‌شد.
- `lib/features/zim/zim_index_job_coordinator.dart`: مدیر نمایه‌سازی در ProviderScope برنامه، نه عمر صفحه. فقط یک job هم‌زمان؛ آغاز فقط با دستور صریح مالک؛ گزارش progress و Error؛ stop مستقل با دکمه. هنگام Dispose کل ProviderScope درخواست توقف صادر می‌شود. تغییر scope فایل یا کمبود حافظه همچنان fail-closed و بدون تغییر اصل فایل است.
- `folder_knowledge_page.dart`: صفحه فقط شنونده وضعیت است؛ خروج از آن stop نمی‌دهد و بازگشت دوباره progress را نشان می‌دهد؛ پس از اتمام، Overview ذخیره‌شده بازخوانی می‌شود؛ دکمه توقف صریح باقی است. نمایه PDF فعلاً همان رفتار قبلی را دارد؛ محدوده R12 طبق اولویت فعلی **ZIM** است.
- `test/zim_index_job_coordinator_test.dart`: شبیه‌سازی حذف شنونده صفحه در میانه عملیات، توقف صریح و ادامه از cursor، جلوگیری از اجرای بی‌فضا.

## محدودیت حیاتی
ادامه در **برنامه زنده/فرایند اندروید فعال** پشتیبانی می‌شود. اگر Android فرایند را ببندد، کار **خودبه‌خود تضمین‌شده ادامه نمی‌یابد**؛ مالک با بازکردن برنامه و زدن ادامه از آخرین دسته کاملاً commitشده ادامه می‌دهد. این تغییر Foreground Service یا راه‌اندازی خودکار پس از Force Stop نمی‌افزاید؛ نباید چنین موفقیتی ادعا شود.

## CI و امنیت
- آزمون محدود: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46271987599؛ تا لحظه ثبت، analyze و تست‌های status/lifecycle PASS، تست UI در جریان است.
- هیچ داده، مدل، مجوز، SQLite index مالک یا فایل اصلی تبلت تغییر نکرد؛ هیچ APK ساخته یا نصب نشده است. نتیجه کار واقعی تبلت همچنان NOT_VERIFIED است.
- Rollback: فقط سرویس هماهنگ‌کننده R12 و تغییر listener/صفحه و تست‌های مربوطه را revert کنید. SQLite مشتق‌شده باقی بماند. به R01–R11 دست نزنید.

## نتیجه قطعی آزمون نهایی
- اجرای مشترک R11/R12 در GitHub Actions: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46273564406 — **SUCCESS**. ۵ آزمون واحد status و coordinator (از جمله خروج صفحه، توقف دستی، ادامه از cursor و کمبود فضا) و یک آزمون نمایش ویجت R11 پاس شدند؛ Flutter analyze و خط مبنا PASS.
- وضعیت R12: **۱۰۰٪ کدنویسی و گیت محدود سورس**. آزمون واقعی روی دستگاه، ادامه در پس‌زمینه Android هنگام فعال‌بودن فرایند و محدودیت‌های اجرای سیستمی در R19 باقی است.

## نتیجه تأیید نهایی CI سورس — ۲۹ نوامبر ۲۰۲۶
- **R12: SOURCE=PASS، TARGETED_ANALYZE=PASS، TESTS=PASS.** آزمون محدود مشترک R11/R12: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46273564406، نتیجه GitHub Actions **SUCCESS**.
- کنترل `scripts/check_offline_baseline.py`، `flutter pub get --enforce-lockfile`، `flutter analyze`، آماده‌سازی native PDFium، **۵ آزمون unit موفق** (۲ وضعیت نمایه R11 + ۳ توقف/ادامه R12) و **۱ آزمون رابط R11 موفق**؛ جمع **۶ آزمون PASS**؛ هیچ APK ساخته نشد.
- خطاهای میانی آزمون رابط (FakeAsync، پیش‌نیاز PDFium، نبود mock افزونه `path_provider`) با اصلاح harness و fail-safe اختیاری OCR رفع شدند. آزمون نهایی روی Commit `c4d8eeabd9704bc1dbe1ba08ef5a5e5099c54b37` سبز شد. هیچ‌یک شواهدی از خرابی محتوای دانشنامه یا DB مالک نبود.
- **REAL_ANDROID_DEVICE=NOT_VERIFIED**؛ درصد واقعیِ آرشیوهای تبلت خوانده نشده، RAM/باتری و عملکرد پس از قفل صفحه/کشته شدن فرایند هنوز آزمایش نشده‌اند؛ R19 گیت یکپارچگی دستگاه است. استمرار بعد از خروج از widget در *همان فرایند زنده* و توقف دستی در تست واحد تأیید شده؛ پس از Android Force Stop ادامه خودکار تضمین نشده است.
- **ROLLBACK:** فقط فایل‌های اجرایی و آزمون‌های R12 را `git revert` کنید؛ به GGUF، ZIM، PDF، SQLite نمایه مالک یا Checkpointهای قدیمی دست نزنید.
