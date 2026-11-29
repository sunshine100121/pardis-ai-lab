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
