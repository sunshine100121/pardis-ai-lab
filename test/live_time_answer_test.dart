import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/features/chat/domain/live_time_answer.dart';

void main() {
  test('live device-clock routing in Persian and English', () {
    expect(LiveTimeAnswer.intent('الان ساعت چنده؟'), LiveTimeKind.clock);
    expect(LiveTimeAnswer.intent('ساعت الان چنده؟'), LiveTimeKind.clock);
    expect(LiveTimeAnswer.intent('الان چه ساعتیه؟'), LiveTimeKind.clock);
    expect(LiveTimeAnswer.intent('امروز چه تاریخیه؟'), LiveTimeKind.date);
    expect(LiveTimeAnswer.intent('امروز چندمه؟'), LiveTimeKind.date);
    expect(
      LiveTimeAnswer.intent('الان ساعت و تاریخ چنده؟'),
      LiveTimeKind.dateTime,
    );
    expect(LiveTimeAnswer.intent('منطقه زمانی دستگاه چیه؟'), LiveTimeKind.zone);
    expect(LiveTimeAnswer.intent('what time is it now?'), LiveTimeKind.clock);
  });


  test('R03: Persian compound device time and date stays on direct path', () {
    final phrases = <String>[
      'الان ساعت چنده و امروز چندمه؟',
      'سلام پالا، الان ساعت و تاریخ را به وقت ایران همراه روز هفته بگو.',
      'پالا الان ساعت فعلی دستگاه رو با تاریخ و روز هفته بگو',
      'سلام پالا، تاریخ و ساعت امروز رو با روز هفته اعلام کن',
    ];
    for (final q in phrases) {
      expect(LiveTimeAnswer.intent(q), LiveTimeKind.dateTime, reason: q);
    }
    expect(
      LiveTimeAnswer.intent('پالا، الان ساعت چنده؟'),
      LiveTimeKind.clock,
    );
    expect(
      LiveTimeAnswer.intent('سلام پالا امروز چه روزیه؟'),
      LiveTimeKind.date,
    );
  });

  test('R03: explicit Iran timezone is derived from same device instant', () {
    final answer = LiveTimeAnswer.deviceForQuestion(
      LiveTimeKind.dateTime,
      'الان ساعت و تاریخ رو به وقت ایران و روز هفته بگو',
      clock: () => DateTime.utc(2026, 11, 28, 21, 45, 9),
    );
    expect(answer, contains('ساعت ایران: 01:15:09'));
    expect(answer, contains('تاریخ ایران (میلادی): 2026/11/29، یکشنبه'));
    expect(answer, contains('Asia/Tehran (UTC+03:30)'));
    expect(answer, isNot(contains('ساعت دستگاه')));
  });

  test('R03: no historical, foreign, document or configuration intercept', () {
    for (final q in [
      'چطور ساعت و تاریخ دستگاه را تنظیم کنم؟',
      'ساعت توکیو الان چنده؟',
      'در سال ۲۰۲۰ چه روزی بوده؟',
      'در فایل guide.pdf تاریخ امروز را پیدا کن',
      'در دانشنامه درباره تاریخ و ساعت خورشیدی توضیح بده',
      'سلام پالا، ساعت و تاریخ در تاریخچه باغ چه معنایی دارند؟',
      'چرا ساعت و تاریخ روی تلفن من اشتباه شده است؟',
      'امروز چه روزیه در تقویم سال ۲۰۲۰؟',
    ]) {
      expect(LiveTimeAnswer.intent(q), isNull, reason: q);
    }
  });

  test('historical, foreign and sensor-value requests are not intercepted', () {
    for (final question in [
      'ساعت اوج آلودگی باغ کی است؟',
      'دمای حسگر باغ الان چنده؟',
      'در سال ۲۰۲۰ امروز چه اتفاقی افتاد؟',
      'ساعت توکیو چنده؟',
      'چه ساعتی به درختان آب بدهم؟',
    ]) {
      expect(LiveTimeAnswer.intent(question), isNull, reason: question);
    }
  });

  test('sensor timestamp is separate from device clock and encyclopedia', () {
    expect(
      LiveTimeAnswer.intent('آخرین به‌روزرسانی حسگر چه زمانی بوده؟'),
      LiveTimeKind.sensorUpdate,
    );
    expect(
      LiveTimeAnswer.intent('آخرین گزارش سنسور PM2.5 باغ کی بوده؟'),
      LiveTimeKind.sensorUpdate,
    );
  });

  test('device clock uses real local zone, not hard-coded Tehran', () {
    final instant = DateTime.utc(2026, 11, 19, 12, 34, 56);
    final local = instant.toLocal();
    final answer = LiveTimeAnswer.device(
      LiveTimeKind.clock,
      clock: () => instant,
    );
    expect(
      answer,
      contains(
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}:'
        '${local.second.toString().padLeft(2, '0')}',
      ),
    );
    expect(answer, contains(LiveTimeAnswer.zoneOffset(local.timeZoneOffset)));
    expect(answer, contains('ساعت دستگاه'));
    expect(answer, isNot(contains('دانشنامه')));
    expect(
      LiveTimeAnswer.device(LiveTimeKind.date, clock: () => instant),
      contains('2026/11/19'),
    );
  });

  test('zone offset handles Iranian and negative half-hour offsets', () {
    expect(
      LiveTimeAnswer.zoneOffset(const Duration(minutes: 210)),
      'UTC+03:30',
    );
    expect(
      LiveTimeAnswer.zoneOffset(const Duration(minutes: -330)),
      'UTC-05:30',
    );
    expect(LiveTimeAnswer.zoneOffset(Duration.zero), 'UTC+00:00');
  });

  test(
    'sensor changed, updated, reported and received times stay distinct',
    () {
      final state = <String, dynamic>{
        'last_changed_local': '2026-11-19T14:00:00.000+03:30',
        'last_updated_local': '2026-11-19T14:30:00.000+03:30',
        'last_reported_local': '2026-11-19T15:25:00.000+03:30',
        'received_at_local': '2026-11-19T15:30:00.000+03:30',
        'report_age_seconds': 300,
        'freshness': 'reported',
      };
      final result = LiveTimeAnswer.sensor('PM2.5 باغ', state);
      expect(result, contains('آخرین تغییر مقدار حسگر: 2026-11-19T14:00'));
      expect(result, contains('آخرین به‌روزرسانی وضعیت/ویژگی‌ها:'));
      expect(result, contains('آخرین گزارش ثبت‌شده حسگر:'));
      expect(result, contains('زمان دریافت اطلاعات توسط پالا:'));
      expect(result, contains('5 دقیقه'));
      expect(result, contains('منبع: Home Assistant'));
    },
  );

  test('missing report or future event does not certify freshness', () {
    final state = <String, dynamic>{
      'last_updated_local': '2026-11-19T12:00:00.000+00:00',
      'received_at_local': '2026-11-19T12:05:00.000+00:00',
      'last_reported_local': null,
      'freshness': 'unverified',
    };
    final result = LiveTimeAnswer.sensor('حسگر باغ', state);
    expect(result, contains('تازگی اندازه‌گیری نیست'));
    expect(result, contains('ثبت نشده'));
    final future = LiveTimeAnswer.sensor('باغ', {
      ...state,
      'last_reported_local': '2026-11-19T12:10:00.000+00:00',
      'report_age_seconds': -300,
      'freshness': 'clock_mismatch',
    });
    expect(future, contains('اختلاف ساعت'));
  });
}
