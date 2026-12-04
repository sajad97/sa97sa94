# بوابة الرحلة — Journey Gate

تطبيق سفر (Flutter) بهوية «بوابة الرحلة»: طيران، فنادق، شرائح eSIM وفيزا، بالعربية (افتراضي) والإنجليزية.

## التشغيل

```bash
cd journey_gate
flutter pub get
flutter run            # هاتف أو محاكي
flutter build apk      # نسخة أندرويد
```

## ما يحتويه

- **طيران**: ذهاب فقط / ذهاب وعودة / وجهات متعددة، اختيار المطار حسب المنطقة، تقويم، المسافرون والدرجة، نتائج مع ترتيب وفلاتر وشريط أسعار الأيام، مراجعة الرحلة، المسافرون المحفوظون، تأكيد، دفع.
- **فنادق**، **eSIM** (محلية/إقليمية/عالمية + أسئلة شائعة)، **فيزا**.
- **رحلاتي** (نشطة/سابقة/ملغاة) و**حسابي** (البيانات، المسافرون، اللغة، الدعم).

## قبل النشر

- البيانات تجريبية ومولَّدة محلياً في `lib/data/mock.dart` (رحلات، أسعار، فنادق، باقات، فيزا). اربطها بمزوّد حجز حقيقي.
- لا توجد بوابة دفع: «ادفع الآن» يحفظ الطلب على الجهاز ويتيح إرساله عبر واتساب.
- غيّر أرقام التواصل في `AppConfig` داخل `lib/core/app.dart` (القيم الحالية مؤقتة).
- رمز الخصم التجريبي: `GATE10`.

## النشر على Cloudflare

المجلد `site/` جاهز للنشر كما هو، و`wrangler.jsonc` يعرّف Worker يخدمه:

- `/` صفحة الهبوط (`site/index.html`)
- `/app/` نسخة الويب من التطبيق
- `/download/journey-gate.apk` ملف أندرويد

```bash
cd journey_gate
npx wrangler deploy        # ينشر على journey-gate.<حسابك>.workers.dev
```

بعد تعديل كود التطبيق أعد توليد `/app/` وملف APK:

```bash
flutter build web --release --no-web-resources-cdn --base-href /app/
rm -rf site/app && cp -r build/web site/app
flutter build apk --release --split-per-abi --target-platform android-arm64
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk site/download/journey-gate.apk
```

ملف APK موقّع بمفتاح التجربة (debug)، وهذا يكفي للتثبيت المباشر. للنشر على Google Play أنشئ مفتاح توقيع خاصاً.
