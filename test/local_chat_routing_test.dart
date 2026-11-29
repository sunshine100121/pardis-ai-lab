import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/features/chat/domain/local_chat_routing.dart';

void main() {
  group('R02 source-free explicit conversation', () {
    const model = LocalChatRoute.modelOnly;
    for (final question in [
      'سلام',
      'سلام پالا',
      'سلام پالا، خوبی؟',
      'درود، سپاس',
      'صبح بخیر پالا',
      'Hi there',
      'How are you doing?',
      'سلام پالا، خودت رو در دو جمله کوتاه فارسی معرفی کن.',
      'خودتو معرفی کن',
      'پالا کی هستی؟',
      'Introduce yourself.',
      'چرا برگ بیشتر گیاهان سبز است؟ فقط از دانش داخلی خودت پاسخ بده.',
      'چرا برگ سبز است؟ از دانش خودت توضیح بده.',
      'چرا برگ بیشتر گیاهان سبز است؟ از دانشنامه‌ها استفاده نکن.',
      'چرا برگ‌ها سبزند؟ بدون استفاده از منابع و فایل‌ها پاسخ بده.',
      'Why are leaves green? Only use your own knowledge.',
    ]) {
      test('model-only: $question', () {
        expect(LocalChatRouting.forQuestion(question), model);
      });
    }
  });

  group('R02 fails open to existing evidence and action safety gates', () {
    const evidence = LocalChatRoute.sourceAware;
    for (final question in [
      'مریخ',
      'چرا برگ بیشتر گیاهان سبز است؟',
      'سلام پالا، مقاله مریخ را در دانشنامه پیدا کن.',
      'فقط در دانشنامه wikipedia_fa_all_maxi_2026-10.zim مقاله مریخ را پیدا کن.',
      'فقط در فایل Dreame_X50_Pardis_Home_Assistant_Complete_FA_2026.pdf جستجو کن.',
      'در مقاله Protecting geranium outside in winter چه نوشته است؟',
      'بگو دمای باغ الان چقدره؟ فقط از دانشت.',
      'سلام پالا، الان ساعت چنده و امروز چه روزیه؟',
      'سلام پالا، آخرین قیمت دلار چقدره؟',
      'از اطلاعات خودت بگو امروز قیمت دلار چنده.',
      'سلام پالا چراغ آشپزخانه را روشن کن.',
      'از منابع پروژه باغبانی چه می‌دانی؟',
      'به https://example.com برو و توضیح بده.',
      'سلام پالا، مرا با مقاله‌ای درباره گیاهان آشنا کن.',
      'لطفاً همه اطلاعات دانشنامه را جستجو کن.',
      'فقط از دانشنامه Gardening StackExchange استفاده کن.',
      'از دانش خودت و مقاله مریخ در ویکی‌پدیا پاسخ بده.',
    ]) {
      test('source-aware: $question', () {
        expect(LocalChatRouting.forQuestion(question), evidence);
      });
    }
    test('long inputs are not silently stripped of evidence', () {
      expect(
        LocalChatRouting.forQuestion(
          'سلام پالا، ' + List.filled(550, 'ب').join(),
        ),
        evidence,
      );
    });
  });
}
