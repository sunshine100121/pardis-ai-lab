/// Offline, deterministic answers for device time and sensor timestamps.
/// No encyclopedia, network search or language-model generation is needed.
/// Device time and its UTC offset come from the Android operating system.
enum LiveTimeKind { clock, date, dateTime, zone, sensorUpdate }

class LiveTimeAnswer {
  const LiveTimeAnswer._();

  static String normalize(String input) => input
      .toLowerCase()
      .replaceAll('ي', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll(RegExp(r'[\u200c\u200f]'), ' ')
      .replaceAll(RegExp(r'[؟?!.,،؛:]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  // R03: no direct device clock for documents, historical facts, clock
  // setting instructions or another city's time.
  static bool _notDeviceClock(String q) => RegExp(
    r'\.(?:zim|pdf)\b|https?://|'
    r'دانشنامه|آرشیو|مقاله|در سند|در فایل|'
    r'چطور|چگونه|روش|راهنما|تنظیم|تغییر|عوض|'
    r'سال\s*[0-9۰-۹]{4}|'
    r'دیروز|فردا|پارسال|تاریخچه|گذشته|'
    r'توکیو|لندن|نیویورک|پاریس|'
    r'tokyo|london|new york|paris|historical|yesterday|tomorrow',
    caseSensitive: false,
  ).hasMatch(q);

  /// Recognize colloquial combined clock+date questions before any search.
  /// The user must actually request current device/Iran time; a mention of
  /// a clock or calendar alone is never enough.
  static LiveTimeKind? _conversationalDeviceIntent(String raw) {
    final q = raw
        .replaceFirst(
          RegExp(
            r'^(?:(?:سلام|درود|hi|hello)\s+)?پالا[\s,،:]*',
            caseSensitive: false,
          ),
          '',
        )
        .replaceFirst(RegExp(r'^(?:سلام|درود)[\s,،:]+'), '')
        .trim();
    if (q.isEmpty || q.length > 210 || _notDeviceClock(q)) return null;
    final clock = RegExp(r'ساعت|چه ساعتی|\b(?:clock|time)\b').hasMatch(q);
    final date = RegExp(
      r'تاریخ|روز هفته|چه روز|چندمه|چندمِ|\b(?:date|day of the week)\b',
    ).hasMatch(q);
    final current = RegExp(
      r'الان|امروز|اکنون|هم اکنون|همین حالا|فعلی|'
      r'دستگاه|گوشی|تبلت|به وقت ایران|به وقت تهران|'
      r'\b(?:now|current|today|device)\b',
    ).hasMatch(q);
    final asks = RegExp(
      r'چند|چیست|چیه|بگو|اعلام|نمایش|نشون|نشان|'
      r'چه روز|چه ساعتی|\b(?:what|tell|show)\b',
    ).hasMatch(q);
    if (!current || !asks) return null;
    if (clock && date) return LiveTimeKind.dateTime;
    if (clock) return LiveTimeKind.clock;
    if (date) return LiveTimeKind.date;
    return null;
  }

  static bool _requestedIran(String question) => RegExp(
    r'به وقت ایران|به وقت تهران|ساعت ایران|ساعت تهران|'
    r'iran time|tehran time',
    caseSensitive: false,
  ).hasMatch(normalize(question));

  /// Read the device instant. An explicit Iran-time request is formatted at
  /// the current Asia/Tehran fixed standard offset, not at the device's
  /// potentially different local offset.
  static String deviceForQuestion(
    LiveTimeKind kind,
    String question, {
    DateTime Function()? clock,
  }) => device(kind, clock: clock, iranTime: _requestedIran(question));

  /// Conservative matching: other countries' times, historical dates,
  /// sensor values and timing advice remain on their existing routes.
  static LiveTimeKind? intent(String question) {
    final q = normalize(question).replaceFirst(
      RegExp(r'^(?:لطفا|لطفاً|خواهش می کنم|میشه|میشه بگی)\s+'),
      '',
    );
    final sensor = RegExp(
      r'(حسگر|سنسور|sensor|home assistant|هوم اسیستنت)',
      caseSensitive: false,
    ).hasMatch(q);
    if (sensor &&
        RegExp(r'(آخرین|last|recent|latest)').hasMatch(q) &&
        RegExp(
          r'(بروز|به روز|به روزرسان|اپدیت|آپدیت|گزارش|ثبت|تغییر|'
          r'updated|update|reported|report|changed|change)',
          caseSensitive: false,
        ).hasMatch(q)) {
      return LiveTimeKind.sensorUpdate;
    }
    if (sensor) return null;
    final spoken = _conversationalDeviceIntent(q);
    if (spoken != null) return spoken;
    if (RegExp(
      r'^(?:منطقه زمانی|تایم زون|timezone|time zone)'
      r'(?: (?:من|دستگاه|گوشی|تبلت|الان|چیست|چیه|چنده|فعلی|current))*$',
    ).hasMatch(q)) {
      return LiveTimeKind.zone;
    }
    if (RegExp(
      r'^(?:الان|هم اکنون|اکنون|امروز) (?:ساعت و تاریخ|تاریخ و ساعت)'
      r'(?: (?:چنده|چیه|چند است|چیست))?$',
    ).hasMatch(q)) {
      return LiveTimeKind.dateTime;
    }
    if (RegExp(
      r'^(?:(?:الان|اکنون|هم اکنون) )?'
      r'(?:ساعت(?: الان)? (?:چنده|چند است|چند شده|چیه|چیست)|'
      r'چه ساعتی(?:ه| هست| است)?|'
      r'ساعت چند(?:ه| است)?|'
      r'what time is it(?: now)?|'
      r'what is the (?:current )?time|current time|time now)$',
    ).hasMatch(q)) {
      return LiveTimeKind.clock;
    }
    if (RegExp(
      r'^(?:(?:امروز|الان) (?:چندمه|چه روزیه|چه روزی است|'
      r'چه تاریخیه|چه تاریخی است|چه روز هفته ایه)|'
      r'تاریخ امروز(?: چیه| چیست| چندمه)?|'
      r'امروز چه روزی از هفته است|'
      r'what is today.s date|'
      r'what date is it today|today.s date|current date)$',
    ).hasMatch(q)) {
      return LiveTimeKind.date;
    }
    return null;
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String zoneOffset(Duration offset) {
    final minutes = offset.inMinutes;
    final sign = minutes < 0 ? '-' : '+';
    final absolute = minutes.abs();
    return 'UTC$sign${_two(absolute ~/ 60)}:${_two(absolute % 60)}';
  }

  static const weekdays = [
    'دوشنبه',
    'سه‌شنبه',
    'چهارشنبه',
    'پنجشنبه',
    'جمعه',
    'شنبه',
    'یکشنبه',
  ];

  static String device(
    LiveTimeKind kind, {
    DateTime Function()? clock,
    bool iranTime = false,
  }) {
    final instant = (clock ?? DateTime.now)();
    final local = iranTime
        ? instant.toUtc().add(const Duration(hours: 3, minutes: 30))
        : instant.toLocal();
    final date = '${local.year}/${_two(local.month)}/${_two(local.day)}';
    final time =
        '${_two(local.hour)}:${_two(local.minute)}:${_two(local.second)}';
    final zone = iranTime
        ? 'منطقه زمانی ایران: Asia/Tehran (UTC+03:30)'
        : 'منطقه زمانی دستگاه: ${local.timeZoneName} '
              '(${zoneOffset(local.timeZoneOffset)})';
    final owner = iranTime ? 'ایران' : 'دستگاه';
    return switch (kind) {
      LiveTimeKind.clock => 'ساعت $owner: $time\n$zone',
      LiveTimeKind.date =>
        'تاریخ $owner (میلادی): $date، '
            '${weekdays[local.weekday - 1]}\n$zone',
      LiveTimeKind.dateTime =>
        'ساعت $owner: $time\n'
            'تاریخ $owner (میلادی): $date، '
            '${weekdays[local.weekday - 1]}\n$zone',
      LiveTimeKind.zone => zone,
      LiveTimeKind.sensorUpdate => throw ArgumentError(
        'Sensor time needs a verified Home Assistant response',
      ),
    };
  }

  static String sensor(String label, Map<String, dynamic> state) {
    String display(Object? value) => value is String && value.isNotEmpty
        ? value
        : 'در Home Assistant ثبت نشده';
    final age = state['report_age_seconds'];
    final freshness = state['freshness'];
    final ageText = age is int && age >= 0
        ? age < 60
              ? '$age ثانیه'
              : age < 3600
              ? '${age ~/ 60} دقیقه'
              : '${age ~/ 3600} ساعت و ${(age % 3600) ~/ 60} دقیقه'
        : 'نامشخص';
    final freshnessText = switch (freshness) {
      'reported' => 'آخرین گزارش $ageText پیش ثبت شده است.',
      'check_age' =>
        'آخرین گزارش $ageText پیش ثبت شده؛ '
            'تازه‌بودن لحظه‌ای حسگر تأیید نیست.',
      'clock_mismatch' =>
        'زمان گزارش حسگر از زمان دریافت جلوتر است؛ '
            'اختلاف ساعت را بررسی کنید.',
      _ =>
        'زمان آخرین گزارش در دسترس نیست؛ '
            'دریافت پاسخ جدید به معنی تازگی اندازه‌گیری نیست.',
    };
    return 'منبع: Home Assistant · حسگر «$label»\n'
        'آخرین تغییر مقدار حسگر: ${display(state['last_changed_local'])}\n'
        'آخرین به‌روزرسانی وضعیت/ویژگی‌ها: '
        '${display(state['last_updated_local'])}\n'
        'آخرین گزارش ثبت‌شده حسگر: '
        '${display(state['last_reported_local'])}\n'
        'زمان دریافت اطلاعات توسط پالا: ${display(state['received_at_local'])}\n'
        'تازگی اطلاعات: $freshnessText\n'
        'همه زمان‌ها به منطقه زمانی دستگاه تبدیل شده‌اند؛ '
        'هر زمان با اختلاف UTC خودش نمایش داده شده است.';
  }
}
