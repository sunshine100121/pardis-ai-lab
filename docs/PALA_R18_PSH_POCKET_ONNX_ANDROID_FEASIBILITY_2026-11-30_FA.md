# PALA-R18 — امکان‌سنجی بازیابی Pocket ONNX فارسی از PSH برای Android
تاریخ: ۳۰ نوامبر ۲۰۲۶
شاخه: `pala/integrated-m01-m06-tablet-2026-11-23`
مبنای تأییدشده: `docs/PALA_R17_OFFLINE_VOSK_QWEN_GYRO_PTT_CHECKPOINT_2026-11-29_FA.md`.
هدف مالک: «بررسی و استفاده مجدد از Pocket ONNX پروژه PSH؛ در صورت سازگاری افزودن موتور صوتی طبیعی اختیاری به PALA».
**نتیجه صادقانه: `R18_FEASIBILITY=COMPLETE`، `POCKET_FARSI_ANDROID_ADAPTER=BLOCKED`، `POCKET_ANDROID_REAL_AUDIO=NOT_VERIFIED`، `GYRO_PRESERVED=YES`.**
این سند نباید به «Pocket نصب‌شده/قابل‌پخش» یا «R18 کامل با صدای طبیعی» تبدیل شود.

## شواهد تاریخی PSH / PVM
- آزمون Pocket Farsi v2 روی Surface Pro 3 با صدای طبیعی انجام شده بود و مالک کیفیت آن را بالاتر از Piper دانست. حدود تاریخی `load~2.18s`، `generate~4.44s`، `RTF~0.78`، `RAM~1.19GiB` روی Windows بودند، **نه Android**.
- منبع موجود PSH در این نشست شامل گزارش‌های PVM/PSH است، **نه پوشه وزن‌های شخصی، کد اجرای کامل native Android یا فایل‌های صدای مرجع قابل‌نصب**. این دارایی‌ها باید خارج از Git شخصی و با مجوز مالک باقی بمانند.
- گزارش مرجع PALA 0.3.4: `docs/PALA_034_Persian_STT_TTS_Engine_Research_2026-11-20_FA.md` بسته `Nimaone/pocket-tts-farsi-v2-onnx` را شناسایی کرده است (حدود ۴۶۹MB). مدل چندگرافی شامل `flow_lm_step.onnx` (ممکن است tensor خارجی `.data` داشته باشد)، `mimi_encoder.onnx`، `mimi_decoder_step_kv.onnx`، `g2p_encoder.onnx`، `g2p_decoder.onnx`، `weights.npz`، `decode_state_init.npz`، `manifest.json`. اجرای درست نیازمند G2P فارسی، مدیریت context/کش/flow و پخش PCM است؛ صرف فهرست فایل‌ها **آداپتور اجرایی نیست**.
- لینک سازنده/پکیج: https://huggingface.co/Nimaone/pocket-tts-farsi-v2-onnx ، https://github.com/nimaone/persian_tts . وزن‌ها CC-BY-NC-4.0؛ انتشار عمومی بسته/صدا بدون بررسی حقوقی مجاز فرض نشود.

## سازگاری Android
- `onnxruntime-android` برای `arm64-v8a` توسط Microsoft پشتیبانی می‌شود: https://onnxruntime.ai/docs/build/android.html . پشتیبانی پلتفرم ≠ تأیید اجرای مدل فارسی. به‌ویژه لایبرری `libonnxruntime.so` باید در APK ARM64 قابل بارگذاری و ABI/API آن با چند گراف هم‌خوان باشد.
- `android/app/build.gradle.kts` برنامه PALA اکنون ABI `arm64-v8a` و حداقل API=28 دارد؛ **هیچ وابستگی جدید ONNX Runtime Android به آن اضافه نشده**. خروجی و اجرای واقعی `libonnxruntime.so` برای Pocket فارسی روی تبلت بررسی نشده است.
- یک Android TextToSpeechService آزمایشی برای Pocket عمومی موجود است: https://github.com/The-unknown-Shadowman/PocketTTS-Android-Engine . زبان‌های فهرست‌شدهٔ آن فعلاً انگلیسی، آلمانی، ایتالیایی، پرتغالی و اسپانیایی هستند؛ سازگاری بسته خاص فارسی PSH و کیفیت آن با این سرویس **تأیید نشده**. نباید نصب آن را به کاربر به‌عنوان راه Pocket فارسی توصیه کرد.
- PALA از قبل امکان انتخاب موتور TTS نصب‌شده Android با صدای فارسی آفلاین واقعی را دارد؛ بنابراین اگر در آینده یک نسخه سازگار Pocket فارسی در قالب موتور Android نصب و توسط سیستم شناخته شود، می‌توان از **همان انتخابگر فعلی** بدون تغییر Qwen/Gyro استفاده کرد. صرف نام Pocket در یک موتور نصب‌شده، شواهد سازگاری PSH Farsi v2 نیست.

## اقدام انجام‌شده در GitHub
1. `tool/pala_r18_pocket_preflight.py`: ابزار مستقل Python و **فقط خواندنی**؛ مدل را دانلود نمی‌کند، وزن و صدای شخصی را تغییر نمی‌دهد، هیچ APK نمی‌سازد. با ورودی مسیرهای محلی، وجود فایل‌های اصلی، JSON manifest، ABI، وجود کتابخانه native نام‌گذاری‌شده، پذیرش مجوز غیرتجاری، شواهد اجرای کامل G2P/چندگراف روی Android، benchmark PCM/RTF/RAM، و حفظ Gyro را جدا می‌سنجد. با هر مانع `BLOCKED` و کد خروج ۲ برمی‌گرداند. **نام فایل و پرچم مدرک به تنهایی اثبات صحت محتوای مدل یا اجرای صوت نیستند**.
2. `test/pala_r18_pocket_preflight_test.py`: پنج تست fail-closed برای نبود مدل، گراف تهی، manifest ناکافی، ABI نادرست، فایل غیرواقعی runtime و عدم بازگشت امن به Gyro. Fixtureها واقعی Pocket نیستند؛ آزمون عملکرد صوت محسوب نمی‌شوند.
3. `.github/workflows/pala-r18-pocket-onnx-feasibility.yml`: baseline و تست منابع، بدون Gradle/Flutter build/APK. اجرای اول به‌علت fetch-depth ناقص fail شد و اصلاح شد.
4. گیت نهایی https://github.com/sunshine100121/pardis-ai-lab/actions/runs/46309697390 — **SUCCESS؛ ۵ تست PASS؛ `R18_POCKET_ANDROID=BLOCKED` به‌درستی گزارش شد**. این یعنی منطق جلوگیری از فعال‌سازی نادرست PASS، نه موتور فارسی PASS.

## شرایط آزادسازی گزینه اختیاری Pocket
الف) تأیید حقوق/منشأ و integrity فایل‌های واقعی مدل فارسی و صدای مرجع؛ کلید/صدای شخصی داخل Git و APK عمومی منتشر نشود.
ب) ساخت prototype Android ARM64 **واقعی** با ONNX Runtime/JNI مناسب، G2P فارسی، اجرای پنج گراف، خارج کردن load inference از UI thread، حذف کامل منابع پس از Stop/Dispose و سنجش co-residence با Qwen روی تبلت.
ج) اجرای صوت واقعی آفلاین سه جمله محاوره‌ای، متن طولانی و اعداد/تاریخ؛ مقایسه A/B با Gyro فعلی (طبیعی‌بودن، سرعت نخستین صدا، RTF، پایداری، RSS/thermal، حافظه آزاد، توقف میان گفتار).
د) فقط پس از قبولی دستگاه و اجازه مالک، گزینه Pocket به فهرست انتخاب TTS عادی افزوده شود؛ **Gyro پیش‌فرض و گزینه بازگشت یک‌لمسی** باقی بماند. انتشار نصب/دانلود/تغییر امضا و package ID تا gate مجاز R19 ممنوع است.

## نتیجه و برنامه
- گیت ایمنی امکان‌سنجی ۱۰۰٪ و محافظه‌کارانه تمام شد؛ افزودن Pocket فارسی به‌عنوان موتور قابل‌استفاده اکنون **BLOCKED** است، زیرا مدل/ORT/پایپ‌لاین native و benchmark واقعی در دسترس/تأیید نیست.
- در شمارش مأموریت‌های تکمیل‌شده، R18 به‌عنوان **پذیرش عملی قابلیت** نباید ۱۰۰٪ محسوب شود. R01–R17 همچنان `17/20 = 85%` تکمیل سورس داشته‌اند؛ R18 feasibility completed but optional adapter pending. R19 و R20 نیز باز هستند.
- هیچ دانلود خودکار، APK، نصب/تغییر تنظیمات صوتی، دست‌کاری Qwen GGUF/ZIM/PSH/HA، انتقال صدای شخصی یا هزینه پرداختی انجام نشده است.
- Rollback: حذف سه فایل جدید R18؛ مسیر اجرایی قبلی R17، انتخاب‌های Gyro، Android TTS و داده‌های کاربر تغییر نکردند.
