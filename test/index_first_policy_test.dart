import 'package:flutter_test/flutter_test.dart';
import 'package:ondevice_llm/data/network/web_search/search_models.dart';
import 'package:ondevice_llm/features/knowledge/index_first_policy.dart';

const garden = SearchResult(
  title: 'Plant care — Gardening fixture',
  url:
      'zim://01000000000000000000000000000000/Plant_care?entry=0&source=garden',
  snippet: '',
  rank: 0,
  source: 'Gardening',
  archiveId: '01000000000000000000000000000000',
  pageText:
      'Walnut trees need periodic watering in dry weather. '
      'Their soil should be mulched, and drainage should be checked.',
);
const mars = SearchResult(
  title: 'مریخ — ویکی‌پدیا',
  url: 'zim://01000000000000000000000000000000/Mars?entry=1&source=fa',
  snippet: '',
  rank: 0,
  archiveId: '01000000000000000000000000000000',
  pageText:
      'مریخ چهارمین سیاره از خورشید است و سطحی سرخ‌رنگ دارد. '
      'اتمسفر آن بسیار نازک‌تر از جو زمین است.',
);
const wrong = SearchResult(
  title: 'تلسکوپ فضایی اسپیتزر — ویکی‌پدیا',
  url: 'zim://01000000000000000000000000000000/Spitzer?entry=2&source=fa',
  snippet: '',
  rank: 0,
  archiveId: '01000000000000000000000000000000',
  pageText:
      'رصدخانه فضایی اسپیتزر یک تلسکوپ مادون قرمز است. '
      'این رصدخانه از اجرام دوردست عکس‌برداری می‌کرد.',
);

bool use(
  String question,
  List<SearchResult> hits, {
  bool valid = true,
  bool cancelled = false,
}) => IndexFirstPolicy.useIndexedOnly(
  question: question,
  indexed: hits,
  scopeValid: valid,
  cancelled: cancelled,
);

void main() {
  group('R04 index-first avoids expensive duplicate direct work', () {
    test(
      'genuine indexed passage is enough for a normal relevant question',
      () {
        expect(use('آبیاری درخت گردو چگونه است؟', [garden]), isTrue);
        expect(use('مقاله «مریخ» را پیدا کن', [mars]), isTrue);
        expect(use('مقاله مریخ را پیدا کن', [mars]), isTrue);
      },
    );

    test('missing/empty/invalid index never suppresses direct fallback', () {
      expect(use('آبیاری درخت گردو', []), isFalse);
      expect(use('آبیاری درخت گردو', [garden], valid: false), isFalse);
      expect(use('آبیاری درخت گردو', [garden], cancelled: true), isFalse);
      const noText = SearchResult(
        title: 'Plant care',
        url: 'zim://valid/article',
        snippet: '',
        rank: 0,
        archiveId: 'some-archive',
      );
      expect(use('آبیاری درخت گردو', [noText]), isFalse);
      const status = SearchResult(
        title: 'Plant care',
        url: 'pala-status:missing',
        snippet: '',
        rank: 0,
        archiveId: 'some-archive',
        pageText: 'A long fallback description from metadata is not real article content.',
      );
      expect(use('آبیاری درخت گردو', [status]), isFalse);
    });

    test('exact F01 heading always bypasses unrelated ZIM shortcuts', () {
      expect(use('F01 اولین آزمایش قطعی WAN چیست؟', [garden]), isFalse);
      expect(use('قطعی اینترنت را بررسی کن؛ طبق F۰۱ بگو', [mars]), isFalse);
    });

    test('unrelated title for an explicitly named article keeps fallback', () {
      expect(use('مقاله «مریخ» را پیدا کن', [wrong]), isFalse);
      expect(use('مقاله مریخ را پیدا کن', [wrong]), isFalse);
      expect(
        use('مقاله Protecting geranium outside in winter را پیدا کن', [garden]),
        isFalse,
      );
    });

    test(
      'explicit PDF/document and Home Assistant data always keep direct route',
      () {
        for (final question in [
          'فقط در راهنمای دریمی.pdf جست‌وجو کن',
          'در PDF درباره آبیاری گردو چه نوشته؟',
          'از فایل راهنما درباره گیاه بگو',
          'در سند درباره آبیاری گردو توضیح بده',
          'آلودگی هوای باغ الان چقدره؟',
          'حسگر باغ در Home Assistant چه می‌گوید؟',
          'میزان PM2.5 باغ چقدر است؟',
        ]) {
          expect(use(question, [garden]), isFalse, reason: question);
        }
      },
    );
  });
}
