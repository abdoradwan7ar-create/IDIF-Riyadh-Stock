# تطبيق مخزون مستودع الرياض – IDIF

## المزايا
- عرض المخزون متاح لأي شخص لديه رابط GitHub Pages.
- الإضافة والتعديل وزيادة/صرف الكمية والحذف للمسؤول المسجل والمضاف إلى جدول `admin_users` فقط.
- سجل حركات مشترك يسجل الإضافة والصرف والتعديل والحذف.
- بحث وتصفية حسب التصنيف، وواجهة مناسبة للموبايل.

## مهم قبل التشغيل
GitHub Pages يستضيف الواجهة فقط. البيانات محفوظة في Supabase حتى تظهر نفس الكميات لكل المستخدمين. لا تضع Service Role Key داخل ملفات الموقع؛ استخدم anon/publishable key فقط.

## 1) إنشاء قاعدة البيانات
1. أنشئ مشروعًا على https://supabase.com/.
2. افتح SQL Editor في مشروعك.
3. انسخ محتوى `schema.sql` بالكامل وشغّله.
4. من Authentication > Providers تأكد أن Email مفعّل.
5. من Authentication > Users أنشئ مستخدمًا ببريد المسؤول وكلمة مرور قوية.
6. افتح المستخدم وانسخ UUID الخاص به.
7. في SQL Editor نفّذ الأمر التالي بعد استبدال UUID:
   `insert into public.admin_users(user_id) values ('UUID-HERE');`

## 2) ربط التطبيق
1. من Project Settings > API انسخ Project URL و anon/public key (أو publishable key).
2. انسخ `config.example.js` وسمّ النسخة `config.js`.
3. ضع الرابط والمفتاح في `config.js`:
   `window.IDIF_CONFIG = { SUPABASE_URL: "رابط مشروعك", SUPABASE_ANON_KEY: "المفتاح العام" };`
4. لا تستخدم `service_role` أو secret key في المتصفح.

## 3) رفعه على GitHub Pages
1. أنشئ Repository جديدًا، مثل `IDIF-Riyadh-Stock`.
2. ارفع الملفات: `index.html`, `style.css`, `app.js`, `config.js`.
3. من Settings > Pages اختر Deploy from a branch ثم `main` و`/(root)`.
4. افتح رابط GitHub Pages الناتج. اختبر تسجيل دخول المسؤول وإضافة صنف.
5. شارك الرابط مع من تريد؛ العرض عام، أما التعديل فيتطلب حساب المسؤول.

## 4) ملاحظات التشغيل
- أول مرة افتح التطبيق بعد إعداد Supabase. إذا ظهرت رسالة إعداد قاعدة البيانات، تأكد أن `config.js` موجود بجانب `index.html` وأن القيم صحيحة.
- لا ترفع `schema.sql` أو `config.example.js` بدل `config.js` فقط؛ التطبيق يحتاج `config.js`.
- الحذف يخفي الصنف من المخزون الحالي، لكنه يحتفظ بحركاته القديمة في السجل.
- سجل الحركات ظاهر للمشاهدين أيضًا في النسخة الحالية.
- يفضل إضافة حساب مسؤول واحد أو حسابات محددة فقط. لا تنشئ حسابات عامة للتعديل.
- هذه نسخة أولية. قبل الاعتماد التشغيلي، اختبرها بكميات تجريبية وتأكد من صلاحيات RLS.
