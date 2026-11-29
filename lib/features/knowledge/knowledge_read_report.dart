import '../../data/network/web_search/search_models.dart';

/// Application-owned retrieval facts; never model-written citations or prose.
class KnowledgeReadReport {
  final List<SearchResult> sources;
  final List<Map<String, dynamic>> checks;
  const KnowledgeReadReport(this.sources, this.checks);

  Map<String, dynamic> toJson({
    required bool requiredEncyclopedia,
    required bool supplied,
  }) => {
    'version': 1,
    'requiredEncyclopedia': requiredEncyclopedia,
    'supplied': supplied,
    'checks': checks,
  };

  static String stageLabel(String stage) =>
      const {
        'open': 'بازکردن آرشیو و فهرست عنوان',
        'title': 'جست‌وجوی عنوان',
        'content': 'خواندن مقاله',
        'metadata': 'خواندن مشخصات دانشنامه',
        'extract': 'استخراج متن',
        'complete': 'متن مقاله آماده شد',
        'text_unusable': 'متن مقاله قابل استفاده نبود',
        'access': 'دسترسی پوشه',
        'match': 'انتخاب حسگر',
        'request': 'خواندن دادهٔ حسگر',
        'coverage': 'بررسی پوشش آمار',
      }[stage] ??
      'بررسی منبع';

  static String checkLabel(Map<String, dynamic> check) {
    final reason = switch (check['code']) {
      'found' => 'مقاله بازیابی شد: ${check['article']}',
      'not_found' =>
        'عنوان مطابق پیدا نشد؛ این جست‌وجوی عنوان است، نه متن کامل دانشنامه',
      'text_unusable' =>
        'عنوان پیدا شد اما متن کافی و قابل استفاده استخراج نشد',
      'timeout' =>
        'مهلت خواندن در مرحله «${stageLabel('${check['stage']}')}» تمام شد',
      'deferred_timeout' => 'چند خواندن قبلی هنوز آزاد نشده‌اند؛ پس از رفع مشکل دسترسی دوباره جست‌وجو کنید',
      'format' =>
        'ساختار، فشرده‌سازی یا محدودهٔ ایمنی خواننده با این بخش سازگار نیست',
      'changed' => 'فایل جابه‌جا یا تغییر کرده؛ بازخوانی منابع لازم است',
      'limit' => 'در جست‌وجوی قبلی این دانشنامه به دلیل سقف قدیمی بررسی نشد؛ دوباره جست‌وجو کنید',
      'index_partial' =>
        'نمایه متن کامل نیست؛ منابع ناتمام: ${check['incomplete']}، مقاله‌های ردشده: ${check['skipped']}',
      'index_error' =>
        'خواندن نمایه یا تبدیل پرسش انجام نشد؛ نتیجه نمایه قابل تأیید نیست',
      'index_first_hit' =>
        'شاهد واقعی از نمایه بازیابی شد؛ جست‌وجوی مستقیم تکراری انجام نشد '
            '(${check['results']} نتیجه).',
      'index_first_fallback' =>
        'نتایج نمایه برای این درخواست کافی نبودند؛ جست‌وجوی مستقیم محدود '
            'به منابع مجاز نیز انجام شد.',
      'source_scope_exclusive' =>
        'طبق درخواست، جست‌وجو فقط به همین منبع مجاز محدود شد؛ '
            'نتیجه زمانی معتبر است که شاهد آن بازیابی شده باشد.',
      'source_scope_unavailable' =>
        'دانشنامه مشخص‌شده در منابع مجاز و فعال به صورت یکتا یافت نشد؛ '
            'منبع دیگری جایگزین نشد.',
      'pdf_no_text' =>
        'در ${check['pagesScanned']} صفحهٔ PDF متن قابل‌خواندن پیدا نشد؛ '
            'احتمالاً سند تصویری/اسکن‌شده است. OCR در این مسیر فعال نیست.',
      'pdf_page_scan' =>
        'همهٔ ${check['pagesScanned']} صفحهٔ PDF بررسی شدند؛ '
            '${check['pagesMatched']} نتیجهٔ برتر با شماره صفحه پیدا شد.',
      'pdf_index_hit' =>
        'نمایهٔ کامل صفحه‌های PDF جست‌وجو شد؛ '
            '${check['pagesMatched']} نتیجه بدون بازخوانی PDF پیدا شد.',
      'pdf_index_error' => 'نمایه PDF خوانده نشد؛ برای نتیجه تأییدشده از روش قبلی جست‌وجوی صفحات استفاده شد.',
      'pdf_page_scan_failed' => 'جست‌وجوی صفحات PDF کامل نشد؛ مجوز فایل، خرابی یا رمز سند را بررسی کنید.',
      'ha_ambiguous' =>
        'حسگر یا محل پرسش مبهم است؛ دادهٔ حسگر دیگر جایگزین نشد',
      'ha_unavailable' => 'دادهٔ معتبر حسگر دریافت نشد؛ عددی حدس زده نشد',
      'ha_insufficient' =>
        check['reason'] == 'no_data'
            ? 'هیچ آمار ساعتی معتبر برای دوره پیدا نشد؛ میانگین یا حداقل و حداکثر ادعا نشد'
            : check['reason'] == 'non_unique_peak'
            ? 'پوشش کافی است اما ساعت اوج یکتا مشخص نیست؛ ساعت قطعی اعلام نشد'
            : 'پوشش آمار برای نتیجه موردنظر کافی نیست؛ عددی حدس زده نشد',
      'ha_partial_coverage' =>
        'آمار واقعی دوره ناقص است: پوشش میانگین‌های ساعتی '
            '${check['coverage_percent']}٪ '
            '(${check['valid_hours']} از ${check['expected_hours']} ساعت)؛ '
            'بازه‌های فاقد داده در گزارش مشخص‌اند',
      _ =>
        'دسترسی یا خواندن منبع ناموفق بود؛ مجوز و خواندن تصادفی را بررسی کنید',
    };
    return '${check['file'] ?? 'پوشه دانش'}: $reason';
  }

  static String summary(Map<String, dynamic> report) {
    if (report['haExpected'] == true ||
        (report['checks'] as List? ?? []).any(
          (c) => '${c['code']}'.startsWith('ha_'),
        )) {
      return report['haSupplied'] == true
          ? 'وضعیت منبع — دادهٔ واقعی حسگر به مدل داده شد؛ تازگی و پوشش درج‌شده را بررسی کنید.'
          : 'وضعیت منبع — دادهٔ معتبر حسگر به مدل داده نشد؛ پاسخ عددی تولید نشد.';
    }
    if (report['delivery'] == 'context_limit') {
      return 'وضعیت منبع — مقاله بازیابی شد اما متن آن در ظرفیت ورودی جا نشد و به مدل داده نشد؛ پاسخ مستند به این مقاله تأیید نشده است.';
    }
    if (report['supplied'] == true) {
      return 'وضعیت منبع — متن واقعی دانشنامه به مدل داده شد؛ این به‌تنهایی درستی پاسخ مدل را تضمین نمی‌کند.';
    }
    return report['requiredEncyclopedia'] == true
        ? 'وضعیت منبع — مقالهٔ قابل‌استناد به مدل داده نشد؛ پاسخ مستند تولید نشد.'
        : 'وضعیت منبع — شاهد دانشنامه‌ای به مدل داده نشد؛ پاسخ احتمالی مدل از این دانشنامه تأیید نشده است.';
  }
}
