# بيتنا — تطبيق الحافظة المشتركة (Expo)

«فلوسنا في بيت واحد». تطبيق أندرويد لزوجين، عربي RTL، يشتغل أوفلاين أولًا.

> **الحالة الحالية:** هذا أساس المشروع فقط: الحسابات (Pure TS) مع اختبارات، والـ UUID والمال، ومسار أيقونة/شاشة بداية، وتجميع Android ناجح.
> الشاشات الكاملة (الإعداد، الربط، الإضافة، الفواتير، التقارير، المزامنة، الإشعارات) **لم تُنفَّذ بعد**. انظر قسم "الناقص" أدناه.

## التشغيل

```bash
cd expo
npm install
npx expo start          # ثم امسح الـ QR من تطبيق Expo Go أو شغّل على محاكي Android
npm test                # اختبارات Jest (الحسابات، الذهبي، المال، UUID)
npm run typecheck
npx expo export --platform android --output-dir /tmp/beitna-export   # تحقق من التجميع
```

## إعداد Supabase (مطلوب قبل الربط بالسيرفر)

1. أنشئ مشروع Supabase جديد خاص بـ«بيتنا» (ما تستخدمش مشروع تاني).
2. شغّل `supabase/schema.sql` كما هو في SQL Editor (أو `supabase db push`)، ثم `supabase/tests/parity.sql` و`supabase/tests/security_tests.sql`.
3. فعّل إضافة `pg_cron` من Database → Extensions (الملف يطلبها).
4. في Authentication: `password_min_length = 8`، `mailer_autoconfirm = false`، وأضف `baytna://auth/callback` إلى `uri_allow_list`.
5. متغيرات البيئة (ملف `.env` محلي، **لا يُرفع**):
   - `EXPO_PUBLIC_SUPABASE_URL`
   - `EXPO_PUBLIC_SUPABASE_ANON_KEY`
   
   ممنوع وضع `service_role` في التطبيق.
6. نشر Edge Function: `supabase/functions/send-push` مع سرّي `SUPABASE_SERVICE_ROLE_KEY` و`FCM_SERVICE_ACCOUNT_JSON` (كلاهما سرّ على السيرفر فقط).
7. Database Webhook: على جدول `notifications`، حدث INSERT، إلى `/functions/v1/send-push`.

## بناء APK

- محليًا: `npx expo prebuild -p android` ثم `cd android && ./gradlew assembleRelease`، مع توقيع من keystore **خارج** الريبو.
- أو EAS Build (`eas build -p android --profile production`) مع المفاتيح في EAS Secrets.

التوقيع والـ keystore وملف البيئة لا تدخل الريبو أبدًا.

## الهيكل

```
expo/
  App.tsx                    شاشة البداية (مؤقتة)
  src/core/money/            المبالغ بالقروش (أعداد صحيحة)، تحليل وتنسيق
  src/core/ids/              SHA-1 خالص، UUID v5 (فواتير)، UUID v7 (عمليات)
  src/core/ledger/           قواعد الخزينة والمستحقات والأهداف (منقولة من lib/core)
  src/core/__tests__/        اختبارات، منها الاختبار الذهبي test/fixtures/golden.json
  assets/                    أيقونة، أيقونة adaptive، سبلاش (مولّدة)
```

## الناقص (لم يُنفَّذ في هذه الدفعة)

- الشاشات: /welcome، /auth، /onboarding، /pair، /add، /feed، /bills، /budgets، /goals، /reports، /settle، /notifications، /settings.
- الربط بالسيرفر (supabase-js، تخزين الجلسة في SecureStore، deep link baytna://auth/callback).
- قاعدة SQLite المحلية، Outbox، المزامنة، Realtime، مؤشر المزامنة.
- الفواتير المتكررة (تُولّد بـ `deterministicBillId`، والمنطق الزمني لم يُنقل بعد).
- الإشعارات (المحلية والـ Push)، قفل PIN والبصمة، النسخ الاحتياطي، التصدير PDF/CSV.
- الخطوط Marhey وAmiri وAlexandria (لم تُضف بعد)، والوضع الداكن، والرسوم المخصصة (البرطمان).
- اختبارات Maestro/Detox على جهازين، واختبار تحديث التطبيق، واختبار الأداء.
- لم يُختبر التطبيق على جهاز أو محاكي؛ التجميع فقط.
