# PALA-R13 — Checkpoint بهینه‌سازی نمایه و اثر مستند بر بازیابی
تاریخ: ۲۹ نوامبر ۲۰۲۶
شاخه ثابت: pala/integrated-m01-m06-tablet-2026-11-23
Baseline: c2dfd2e8e40feb3f61875aa61d873ed933ce4930 (R10)
مرجع معیار: docs/PALA_R01_R20_REMEDIATION_MISSIONS_2026-11-29_FA.md، R13.
وضعیت: SOURCE_IMPLEMENTED=YES / FOCUSED_CI=PASS / QUERY_INDEX_EFFECT=MEASURED_SYNTHETIC / INDEX_BUILD_SPEEDUP=NOT_PROVEN / REAL_TABLET=NOT_VERIFIED / APK_BUILT=NO.

## منشأ هزینه و اصلاح محدود
- پیش از این اقدام، `ZimIndexService.run` در هر batch (پیش‌فرض ۱۶ مدخل، آزمایش با ۱) `ZimIndexStep.run` را فراخوانی می‌کرد. Step یک ZIM Reader جدید باز می‌کرد، header/cluster را می‌خواند و پس از هر batch می‌بست. علاوه بر آن بررسی `sourceUnchanged` درست پیش از commit دوبار متوالی انجام می‌شد که هر بار metadata پوشه SAF و فهرست فایل‌های زنده را دوباره می‌خواند.
- اکنون `ZimIndexService` **یک reader در هر اجرای صریح مالک** باز می‌کند و برای batchها به `ZimIndexStep.run(retainedReader: ...)` می‌دهد. یک reader با cache محدود قبلی (۸ MiB و cluster limit ۱۶ MiB) در طول job باقی می‌ماند. در stop/error/finally بسته می‌شود. Resume در اجرای بعدی reader جدید و تأیید جدید می‌گیرد.
- Step مستقل همان رفتار سابق را حفظ می‌کند؛ تنها یکی از دو بررسی تکراریِ metadata پس از read حذف شده است؛ بررسی قبل از خواندن، بررسی نسخه/SAF بعد از خواندن، headroom و تایید synchronous scope قبل از SQLite COMMIT برقرارند.
- SQLite source fingerprint، atomic cursor، quota و FTS change نشده‌اند. اصل فایل ZIM/PDF، حافظه مدل، SAF و index فعلی مالک دست‌نخورده است.

## شواهد آزمون
- `test/pala_r13_index_speed_quality_test.dart`: بازشدن یک‌باره reader با batches کوچک؛ همه handleها پس از پایان یا stop بسته می‌شوند؛ resume cursor و fingerprint حفظ؛ مسیر بدون-index با **پیمایش مستقیم همان ZIM مجاز** و با همان پرسش ثابت `walnut irrigation` مقایسه می‌شود؛ هر دو شاهد متن واقعی یکسان `Plant care` از fixture انگلیسی ZIM برمی‌گردانند و مصدر/عنوان ساختگی ندارد. هیچ index واقعی مالک حذف نشده است.
- CI نهایی: https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46293034196 — **SUCCESS / ۲۰ PASS / صفر FAIL**؛ Flutter analyze، baseline، lockfile و رگرسیون step/service/FTS/IndexFirst/R11–R12 همگی PASS.
- پروفایل همین اجرای محدود CI:
  * مسیر بهینه خدمت در اجرای سرد: ۷۳ ms، فقط **۱ بار** بازشدن آرشیو.
  * مسیر مستقل قدیمی با ۷ step، در اجرای دیگر: ۱۲ ms، **۷ بار** بازشدن آرشیو.
  * query از نمایه موجود: **۵۳۲ µs**.
  * بدون استفاده از نمایه با scan مستقیم همان آرشیو: **۲۵۶۴ µs**.
  * متن شاهد و عنوان یکسان: TRUE.
- نسبت query روی همین fixture ~۴٫۸ برابر سریع‌تر؛ این **اثبات سرعت بازیابی در fixture** است، نه اثبات افزایش سرعت پاسخ Qwen تبلت. زمان ۷۳ ms (سرویس همراه SAF/SharedPreferences/Storage setup، اجرای سرد) و ۱۲ ms (step مستقل همراه DB درون‌حافظه‌ای، اجرای دیگر) با شرایط برابر نیستند؛ پس شتاب ساخت index **NOT_PROVEN** و نباید ادعای benchmark منصفانه یا RAM/thermal improvement شود.
- FTS query، جست‌وجوی مستقیم، و زمان ساخت reader در benchmark ثبت شدند، ولی تفکیک دقیق CPU/HTML/SAF/SQLite و RAM/حرارت واقعی Android انجام نشد. برای پذیرش کامل R13 ضروری است.

## باقی‌مانده برای پذیرش نهایی
- سنجش ۳–۵ بار تکرار منصفانه روی ZIM واقعی تبلت، cold/warm و همان سؤال، قبل/بعد indexing با حفظ index و فایل‌ها؛ مقایسه جست‌وجو و کل زمان پاسخ شامل first-token.
- ثبت درصد index و fingerprint، تعداد مقالات ردشده، حافظه/RAM و حرارت، تأیید نبود duplicate fallback هنگام index hit، لینک [1] به مقاله واقعی؛ کیفیت پاسخ Qwen به‌جای صرفاً یکسان‌بودن excerpt.
- بخشی از این کار تنها با APK تجمیعی مجاز در R19 و آزمایش مالک امکان دارد. نباید از CI دسکتاپ به دستگاه نتیجه‌گیری کرد.

## پیشرفت
در چهار معیار عملی R13: ۱) حذف باز/بستن تکراری و حفاظت، ۲) query indexed vs no-index و حفظ شاهد، ۳) benchmark منصفانه سرعت ساخت + پروفایل RAM، ۴) آزمون واقعی تبلت؛ موارد ۱ و ۲ انجام شده‌اند، مورد ۳ بخشی انجام شده و ۴ تأیید نشده. **پیشرفت سورس/آزمون R13 را محافظه‌کارانه ۷۵٪** گزارش می‌کنیم (تخمینی مرحله‌ای، نه معیار عددی معتبر سرعت).
R01–R10 و R11–R12 = ۱۲ مأموریت ۱۰۰٪ سورس؛ R13=۷۵٪؛ مجموع شاخص توسعه = (۱۲+۰٫۷۵)/۲۰ = **۶۳٫۷۵٪**؛ بقیه اجرا نشده‌اند. معیار پذیرش نهایی دستگاه همچنان جداست.

## بازگشت
تنها تغییرات `zim_index_service.dart`، `zim_index_step.dart`، تست R13 و CI R13 را revert کنید؛ تغییر در schema یا migration پایگاه داده رخ نداده، index کاربر پاک نشود، rollback نصب Android نیاز نیست چون APK ساخته نشده است.
