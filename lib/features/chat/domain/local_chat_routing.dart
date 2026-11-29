import '../../tools/phone_actions.dart';
import 'chat_history_recall.dart';
import 'retrieval_plan.dart';

/// R02: conservative, deterministic source decision for a *new* chat turn.
///
/// A positive source request, a changing fact, an action or an unclear
/// message stays on the existing evidence path. Only unmistakable greetings,
/// introductions and explicit "answer from your own model knowledge" requests
/// can bypass all optional document and encyclopedia discovery.
/// This never changes a user's project permissions or Home Assistant grants.
enum LocalChatRoute { sourceAware, modelOnly }

class LocalChatRouting {
  const LocalChatRouting._();

  static LocalChatRoute forQuestion(String input) {
    final q = input
        .toLowerCase()
        .replaceAll('ي', 'ی')
        .replaceAll('ك', 'ک')
        .replaceAll('\u200c', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (q.isEmpty || q.length > 500) return LocalChatRoute.sourceAware;
    if (PhoneActions.wanted(input)) return LocalChatRoute.sourceAware;

    // Explicit locations, identifiable files and live requests must win even
    // if the turn starts with "hello" or contains the word "only".
    if (_namedSource.hasMatch(q) ||
        _positiveSource.hasMatch(q) ||
        _liveOrAction.hasMatch(q)) {
      return LocalChatRoute.sourceAware;
    }

    // R08: recalling an earlier turn in THIS conversation is not a request
    // for external facts, ZIM, PDFs or long-term memory.
    if (ChatHistoryRecall.asksAboutThisChat(input)) {
      return LocalChatRoute.modelOnly;
    }
    if (RetrievalPlan.greetingOnly(input) || _persianGreeting(q)) {
      return LocalChatRoute.modelOnly;
    }
    if (_selfIntro.hasMatch(q)) return LocalChatRoute.modelOnly;
    if (_ownKnowledge.hasMatch(q) || _excludeSources.hasMatch(q)) {
      return LocalChatRoute.modelOnly;
    }
    return LocalChatRoute.sourceAware;
  }

  static bool _persianGreeting(String q) {
    final plain = q
        .replaceAll(RegExp(r'[.!?,،؟؛:]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return RegExp(
      r'^(?:سلام|درود|صبح بخیر|روز بخیر|عصر بخیر|شب بخیر|'
      r'خوبی|حالت چطوره|خسته نباشی|ممنون|متشکرم|مرسی|سپاس|'
      r'خداحافظ|فعلا)(?: پالا)?'
      r'(?: (?:سلام|درود|خوبی|حالت چطوره|ممنون|مرسی|سپاس|'
      r'دوست من|عزیز))?$',
    ).hasMatch(plain);
  }

  static final _namedSource = RegExp(
    r'https?://|[\p{L}\p{N}_.-]+\.(?:zim|pdf)(?![\p{L}\p{N}])|'
    r'(?<![\p{L}\p{N}])(?:www\.|source:|file:)',
    caseSensitive: false,
    unicode: true,
  );
  static final _positiveSource = RegExp(
    r'(?:فقط|صرفا|تنها)\s+(?:در|از|از روی)\s+'
    r'(?:دانشنامه|آرشیو|فایل|سند|مقاله|کتاب|منابع|ویکی)|'
    r'(?:در|داخل|توی|طبق|بر اساس|براساس|با استناد به)\s+'
    r'(?:همان\s+)?(?:دانشنامه|آرشیو|فایل|سند|مقاله|کتاب|منابع|ویکی)|'
    r'(?:مقاله|دانشنامه|فایل|سند|کتاب|منبع).{0,35}'
    r'(?:پیدا کن|باز کن|جستجو کن|جست و جو کن|شماره صفحه|شاهد واقعی)|'
    r'(?:from|inside|according to|cite)\s+(?:the\s+)?'
    r'(?:document|archive|article|file|source|wikipedia)|'
    r'(?:جستجو|جست و جو|بگرد|بازیابی)\s+(?:کن|بکن|بده)',
    caseSensitive: false,
    unicode: true,
  );
  static final _liveOrAction = RegExp(
    r'(?:امروز|الان|اکنون|فعلی|لحظه ای|ساعت|تاریخ|قیمت|نرخ|'
    r'آب و هوا|هواشناسی|آخرین|جدیدترین|اینترنت|آنلاین|'
    r'حسگر|سنسور|دما|رطوبت|ولتاژ|برق|شارژ|باتری|'
    r'روشن کن|خاموش کن|Home Assistant|هوم اسیستنت|'
    r'پروژه|today|right now|current|latest|weather|'
    r'price|news|search the web|browser|web search)',
    caseSensitive: false,
    unicode: true,
  );
  static final _selfIntro = RegExp(
    r'(?:خودت|خودتو).{0,70}معرفی\s*(?:کن|بکن)|'
    r'(?:تو|پالا)\s+کی\s+هستی|'
    r'who are you|introduce yourself',
    caseSensitive: false,
    unicode: true,
  );
  static final _ownKnowledge = RegExp(
    r'(?:از|بر اساس|براساس|با)\s+'
    r'(?:دانش|دانسته(?: های)?|اطلاعات|حافظه)\s+'
    r'(?:داخلی\s+)?(?:خودت|خود|مدل|کوئن|qwen)|'
    r'(?:فقط|صرفا|تنها).{0,75}'
    r'(?:دانش داخلی|دانش خودت|دانسته های خودت|اطلاعات خودت|'
    r'دانش مدل|کوئن|qwen|own knowledge|internal knowledge)|'
    r'(?:only|just)\s+(?:use\s+)?(?:your\s+)?'
    r'(?:own knowledge|internal knowledge|model knowledge)',
    caseSensitive: false,
    unicode: true,
  );
  static final _excludeSources = RegExp(
    r'(?:دانشنامه(?: ها)?|منابع|فایل(?: های)?|سند(?: ها)?|'
    r'آرشیو|مقاله(?: ها)?|ویکی).{0,70}'
    r'(?:استفاده نکن|جستجو نکن|جست و جو نکن|بازیابی نکن|'
    r'باز نکن|نخوان|نخون)|'
    r'بدون\s+استفاده\s+از\s+(?:منابع|فایل|دانشنامه|آرشیو)|'
    r'(?:do not|don.t)\s+(?:use|search|read)\s+'
    r'(?:the\s+)?(?:documents|encyclopedia|archives|files|sources)',
    caseSensitive: false,
    unicode: true,
  );
}
