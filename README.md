# بيتنا — دفتر الحسابات المشترك بين زوج وزوجة

تطبيق أندرويد أولًا، مكتوب بـ Flutter، لـ «بيت» مؤلف من شخصين اثنين فقط. كل الحسابات
تُحسب على الجهاز بالـ Dart، وتُزامَن مع سحابة Supabase عبر طابور عمليات محلي، فيبقى الدفتر
صحيحًا تمامًا حتى عند انقطاع الشبكة.

العربية هي لغة الواجهة كلها، والتطبيق يُعرض من اليمين إلى اليسار.

## المتطلبات

- Flutter 3.19 أو أحدث (يُنصح 3.24 أو أحدث)، مع Dart 3.3+.
- JDK 17 وأحدث.
- حساب على [supabase.com](https://supabase.com) (الخطة المجانية تكفي).
- اختياري: مفتاح iOS/Android لتوقيع الإصدار.

## 1. استنساخ وتشغيل الواجهة

```bash
git clone https://github.com/100bedo100momo-eng/beitna.git
cd beitna
flutter pub get
flutter run
```

يُنصح بتشغيل `flutter doctor` أولًا. لا يحتاج التطبيق إلى أي ملف إعداد محلي ليُشغَّل؛
فإن لم تُضبط قيم Supabase فإن التطبيق يعرض شاشة «الإعدادات» بدل أن يبدأ بتسجيل الدخول.

## 2. إنشاء مشروع Supabase

1. أنشئ مشروعًا جديدًا في [supabase.com](https://supabase.com) وانتظر اكتمال الإنشاء.
2. من «SQL Editor» افتح ملف `supabase/schema.sql` وألصق محتواه ثم شغّله كاملًا.
   الملف يُنشئ الجداول، و`RLS`، والدوال الآمنة، والرموز (UUID) المطلوبة، وكل شيء في معاملة واحدة.
3. تأكد من انتهاء التشغيل بخطأ، وأن `commit;` آخر الأسطر.
4. في «Project Settings → API» انسخ: عنوان `Project URL` والمفتاح `anon public`.

ملاحظة: الملف لا ينشئ مشروعًا، بل يجهّز مشروعًا جديدًا فارغًا. إذا سبق تشغيله، فأعد تشغيله من
فرقعة فارغة بعد حذف ما أنشئه أولًا.

## 3. تفعيل المهام الدورية (pg_cron)

```sql
-- يُشغَّل مرة واحدة من SQL Editor داخل المشروع نفسه:
create extension if not exists pg_cron;
```

ثم أعد تشغيل `schema.sql` مرة واحدة، فإنه سيضبط الجدول `cron.job`، وسيجدُ المهام الأربع
المنتظرة:

| المهمة | التوقيت | الوظيفة |
| --- | --- | --- |
| `baytna-bills-monthly` | يوم ١ من كل شهر، ٠٢:٠٠ | إنشاء فواتير الشهر |
| `baytna-bill-reminders` | يوميًا ٠٧:٠٠ | تذكير الفواتير القريبة |
| `baytna-expire-pairings` | كل ١٥ دقيقة | إنهاء رموز الاقتران |
| `baytna-expire-unlinks` | كل ساعة | إنهاء طلبات الفصل |

إن لم يكن `pg_cron` متاحًا في خطة المشروع، فلن تُنشأ التذكيرات التلقائية؛ أما فواتير الشهر فتُنشأ
من عند التطبيق عند أول فتح له في الشهر.

## 4. دوال الحسابات

لا تعتمد على حساباتك الخاصة؛ وجميع الأرقام مبنية على:

- `v_household_balance(household_id)` — رصيد البيت.
- `v_member_entitlement(household_id, user_id)` — مبلغ عضو «شضر من جيبه».
- `fn_month_expense_total` و`fn_month_deposit_total`.
- `report_month(...)` — التقرير الكامل (نفس مخرجات دوال Dart في `lib/core/ledger/report_math.dart`).
- `ledger_checksum(month)` — بصمة المحتوى تُقارَن مع بصمة الجهاز قبل أن يُنقل رصيد.

## 5. رابط الدخول العميق

أضف إلى `AndroidManifest.xml` (موجود أصلًا في المستودع):

```xml
<intent-filter android:autoVerify="true">
    <action android:name="android.intent.action.VIEW" />
    <category android:name="android.intent.category.DEFAULT" />
    <category android:name="android.intent.category.BROWSABLE" />
    <data android:scheme="baytna" android:host="auth" android:pathPrefix="/callback" />
</intent-filter>
```

وعند إنشاء رابط التحقق من البريد استخدم:

```
baytna://auth/callback?token=...&type=signup
```

(الرمز يمرُّ من الـ URL ثم يُستهلك فورًا؛ لا يُحفظ في السجل.)

## 6. إعدادات البناء (دون أسرار في المستودع)

```bash
flutter pub get
flutter build apk --release \
  --dart-define=SUPABASE_URL=https://<project-ref>.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=<anon-key> \
  --dart-define=USE_FIREBASE=false
```

- `SUPABASE_URL` و`SUPABASE_ANON_KEY` هما القيمتان الوحيدتان اللتان يحتاجهما التطبيقان في المثال.
- `USE_FIREBASE` يُضبط إلى `true` فقط عند إضافة ملف `google-services.json` (انظر `lib/firebase_options.dart`).
- لا تُضع مفتاح `service_role` في أي ملف داخل المستودع ولا في `--dart-define`؛ بل في بيئة Edge Function.

## 7. نشر دالة الإشعارات `send-push`

في مجلد `supabase/functions/send-push`:

```bash
supabase login
supabase link --project-ref <project-ref>
supabase functions deploy send-push
```

ثم اضبط أسرار الدالة من لوحة «Project Settings → Edge Functions» أو عبر:

```bash
supabase secrets set SUPABASE_URL=https://<project-ref>.supabase.co
supabase secrets set SUPABASE_SERVICE_ROLE_KEY=<service-role-key>
supabase secrets set FCM_SERVICE_ACCOUNT_JSON='{"type":"service_account", ...}'
```

## 8. ربط قاعدة البيانات بالدالة

في «Database → Webhooks» أنشئ Webhook:

- Event: `INSERT` على الجدول `notifications`.
- URL: `https://<project-ref>.supabase.co/functions/v1/send-push`
- Headers: لا حاجة لأي رأس؛ الدالة تقرأ الـ payload مباشرة.

بديل: من «Project Settings → API → Database Webhooks» استخدم «Add a new hook» بنفس القيم.
سيستدعي الدالة `push_notification` للصف، ويسجّل `delivered_at` في `notifications` بعد الإرسال.

## 9. إشعارات الفاتورة على الجهاز

1. فعّل «الإشعارات» في الإعدادات.
2. شغّل التطبيق مرة، ثم افتح «الإشعارات» لتفتح القناة.

## 10. بناء APK

### على الجهاز المحلي

```bash
flutter build apk --release --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

الملف الناتج: `build/app/outputs/flutter-apk/app-release.apk`.

### التوقيع الرسمي

```bash
keytool -genkeypair -v -keystore ~/baytna-release.jks -alias baytna \
  -keyalg RSA -keysize 4096 -validity 10000
```

ثم أنشئ `android/key.properties` (غير مُضمّن في المستودع):

```properties
storeFile=/home/<user>/baytna-release.jks
storePassword=...
keyAlias=baytna
keyPassword=...
```

وأعد البناء بنفس أمر الإصدار؛ سيُقرأ المفتاح من ذلك الملف.

### عبر GitHub Actions

Workflow في `.github/workflows/build.yml` يبني APK تجميليًا وإصداريًا، ويرفع كـ artifact.
لإصدار موقَّع: أضف أسرار المستودع `KEYSTORE_BASE64`، `KEYSTORE_PASSWORD`، `KEY_ALIAS`،
`KEY_PASSWORD`، و`SUPABASE_URL`/`SUPABASE_ANON_KEY`.

## 11. الاختبارات

```bash
flutter test
flutter test integration_test
```

الاختبارات تشمل: حساب الرصيد وحساب المطالبة، وأثر المعكوس، وتقسيم المبلغ، وتحويل التقارير
(مقارنة مع `test/fixtures/golden.json` و`supabase/tests/parity.sql`)، وحدود الشهرين
والتقويم القمري، والليلة التي يبدّل فيها التوقيت، واختبارات خصوصية SQL، واختبارات اتحاد
العمليات (أن أي ترتيب للإرسال يمنح الرصيد نفسه).

## 12. هيكل المشروع

```
lib/core/        حسابات نقيّة بالـ Dart: المال، الوقت، المعرّفات، الدفعات، التقارير
lib/data/        قاعدة SQLite المحلية، المخزن، وعمليات RPC مع السحابة
lib/sync/        محرك المزامنة وطابور العمليات
lib/services/    المصادقة، القفل، الإشعارات، الروابط العميقة
lib/features/    شاشات التطبيق
lib/ui/          نظام التصميم والرسم
supabase/        schema.sql، function and tests
android/         مشروع Android وتطبيق الأيقونات
assets/          الخطوط والأيقونات وخلفيات البدء
```

## 13. قواعد التصميم التي يجب الاحتفاظ بها

- لا أوركيد أرجواني ولا أزرق متدرج، ولا زجاج معتم.
- لا أيقونات حرفية ولا حزم أيقونات افتراضية؛ الأيقونات مرسومة بخط واحد.
- الخطوط: El Messiri للعناوين، Amiri للنصوص الطويلة، IBM Plex Sans Arabic للأرقام.
- الأرقام تُكتب بأرقام عربية افتراضيًا، وتبقى قابلة للتبديل في الإعدادات.
