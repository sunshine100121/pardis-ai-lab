# Checkpoint PALA-R11 — درصد واقعی نمایه‌سازی برای هر دانشنامه
تاریخ: ۲۹ نوامبر ۲۰۲۶ — اجرای زودهنگام مطابق درخواست مالک.
وضعیت نهایی: **SOURCE=PASS; FLUTTER_ANALYZE=PASS; UNIT_TEST=PASS; WIDGET_TEST=PASS; TABLET_NOT_VERIFIED**.

## مبنا و محدوده
آخرین خط مبنای تأییدشده قبل از این اقدام `docs/PALA_R04_INDEX_FIRST_CHECKPOINT_2026-11-29_FA.md`، HEAD `cb75fa086a1c4f461d850994c2087ebcb28c8cc8`؛ نسخه نصب‌شده تبلت `0.3.4+7` بدون تغییر.

## تغییرات
- `lib/features/zim/zim_index_overview.dart`: پیشرفت ذخیره‌شده `cursor/total` و `skipped` را از SQLite می‌خواند؛ برای هر ZIM با منبع فعال و نسخه قابل اعتبارسنجی، فینگرپرینت با Archive Identity و metadata فایل SAF تطبیق داده می‌شود. فقدان index، ناتمام‌بودن و تغییر نسخه از «کامل» جدا هستند؛ فقط `cursor == total` و تطبیق کامل سبز می‌شود. آرشیوهای فاقد index برای status لازم نیست باز شوند.
- `lib/features/settings/presentation/screens/folder_knowledge_page.dart`: درصد/نوار پیشرفت/برچسب وضعیت/دایره سبز تکمیل/تعداد ردشده در ردیف هر ZIM؛ تفکیک اندازه نمایه سبک پوشه از فایل SQLite متن ZIM. وضعیت پس از بازکردن مجدد صفحه از SQLite استخراج می‌شود، نه صرفاً State محلی.
- `test/zim_index_overview_test.dart` و آزمون R11 در `test/folder_knowledge_page_test.dart`: ادامه، ۱۰۰٪ واقعی، تغییر fingerprint و UI.
- **نمایه ۱۰۰٪ به معنی پردازش همه مدخل‌های موجود در snapshot آن فایل است، نه تضمین نمایه‌شدن تک‌تک مقاله‌ها؛ تعداد ردشده جدا گزارش می‌شود.**
- محتوای ZIM/PDF/GGUF، مجوزهای پروژه و داده چت دست‌نخورده‌اند.

## آزمایش و ایمنی
- GitHub CI عادی R11: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46271216943 — در مرحله طولانی تست‌ها.
- CI محدود R11/R12: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46271987599 — کنترل خط مبنا، تحلیل Flutter و تست‌های واحد status/lifecycle PASS؛ تست widget هنوز pending.
- نتیجه واقعی روی Galaxy Tab S10 Ultra، RAM و مصرف I/O **تأییدنشده**؛ APK جدیدی ساخته/نصب نشده است.
- راه بازگشت: فقط تغییرات مربوط به Overview و UI R11 و تست آن را revert کنید؛ داده index و تغییرات R01–R04 را پاک نکنید.

## نتیجه قطعی آزمون نهایی
- GitHub Actions `46273564406` = **SUCCESS**: خط مبنا، وابستگی‌های ثابت، تحلیل Flutter، ۵ تست status/lifecycle و **یک تست ویجت R11** موفق شدند. https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46273564406
- خطاهای تست‌های پیشین عمدتاً چرخه غیرهم‌زمان I/O و نبود mock افزونه OCR در محیط Flutter بودند. OCR اختیاری دیگر نبود افزونه را به خطای صفحه تبدیل نمی‌کند؛ مسیر آزمون هم mock شده است. کد مستقل از تبلت تأیید شد؛ آزمون دستگاه باقی است.
- وضعیت R11: **۱۰۰٪ کدنویسی و گیت محدود سورس**؛ نمایش واقعی درصد دانشنامه‌های کاربر فقط پس از انتشار برنامه و مشاهده مستقیم تأیید می‌شود.

## نتیجه تأیید نهایی CI سورس — ۲۹ نوامبر ۲۰۲۶
- **R11: SOURCE=PASS، TARGETED_ANALYZE=PASS، TESTS=PASS.** آزمون محدود مشترک R11/R12: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46273564406، نتیجه GitHub Actions **SUCCESS**.
- کنترل `scripts/check_offline_baseline.py`، `flutter pub get --enforce-lockfile`، `flutter analyze`، آماده‌سازی native PDFium، **۵ آزمون unit موفق** (۲ وضعیت نمایه R11 + ۳ توقف/ادامه R12) و **۱ آزمون رابط R11 موفق**؛ جمع **۶ آزمون PASS**؛ هیچ APK ساخته نشد.
- خطاهای میانی آزمون رابط (FakeAsync، پیش‌نیاز PDFium، نبود mock افزونه `path_provider`) با اصلاح harness و fail-safe اختیاری OCR رفع شدند. آزمون نهایی روی Commit `c4d8eeabd9704bc1dbe1ba08ef5a5e5099c54b37` سبز شد. هیچ‌یک شواهدی از خرابی محتوای دانشنامه یا DB مالک نبود.
- **REAL_ANDROID_DEVICE=NOT_VERIFIED**؛ درصد واقعیِ آرشیوهای تبلت خوانده نشده، RAM/باتری و عملکرد پس از قفل صفحه/کشته شدن فرایند هنوز آزمایش نشده‌اند؛ R19 گیت یکپارچگی دستگاه است. استمرار بعد از خروج از widget در *همان فرایند زنده* و توقف دستی در تست واحد تأیید شده؛ پس از Android Force Stop ادامه خودکار تضمین نشده است.
- **ROLLBACK:** فقط فایل‌های اجرایی و آزمون‌های R11 را `git revert` کنید؛ به GGUF، ZIM، PDF، SQLite نمایه مالک یا Checkpointهای قدیمی دست نزنید.
