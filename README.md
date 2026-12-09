# تطبيق المخزون SAM — أندرويد

نسخة أندرويد عربية RTL من نظام SAM لإدارة الأصناف والمخازن، مبنية بعد قراءة مستودع نسخة سطح المكتب:
https://github.com/sam734739366-oss/sam-management-system (إصدار v0.15.0، Electron + JavaScript + SQLite).

لا تُنشر هذه النسخة على Google Play. APK المرفق تجريبي للاختبار فقط.

## ما تتضمنه النسخة

| التبويب | الوظيفة |
|---|---|
| الرصيد | متبقي كل صنف بالقطع مع فلتر مخزن وبحث بالاسم أو الكود |
| دخول | تسجيل دخول بضاعة إلى مخزن محدد: قطع وكراتين وأكياس وتاريخ وملاحظة |
| خروج | تسجيل خروج من مخزن محدد، مع منع تجاوز متبقي نفس المخزن ونفس نوع البضاعة |
| الأصناف | إضافة وتعديل وحذف: كود واسم ووحدة أساسية وتصنيف وقطع/كرتون وقطع/كيس |
| المخازن | إضافة وتعديل وحذف: كود واسم ونوع رئيسي/فرعي وموقع وملاحظة |
| المزامنة | تصدير واستيراد ملف مزامنة، ومزامنة Google Drive عند إعدادها |

حقول البيانات مطابقة لمفاهيم سطح المكتب: الأصناف لها `code`, `name`, `base_unit`,
`category`, `pieces_per_carton`, `pieces_per_bag`، والمخازن لها `code`, `name`,
`kind` (main/sub), `location`, `note`، والحركات دفتر واحد: دخول/خروج،
جيد/تالف (`good`/`defect`)، مخزن، قطع/`piece_delta`، كراتين، أكياس، تاريخ، ملاحظة.

الرصيد يُحسب دائماً من الحركات ولا يُخزَّن: مجموع الدخول − مجموع الخروج لكل صنف
ومخزن ونوع بضاعة.

## الحفظ والمزامنة

- الحفظ المحلي SQLite على الجهاز ويعمل دون إنترنت.
- ملف المزامنة `sam-sync.json` يضم المخازن والأصناف والحركات بمعرفات `uuid`
  وطوابع `updated_at`. الاستيراد يدمج حسب uuid: الحركات لا تتكرر، والأصناف
  والمخازن يفوز فيها الأحدث. عند عدم توفر إعداد Google يمكن تصدير الملف
  وحفظه يدوياً في Google Drive واستيراده في الجهاز الآخر من شاشة المزامنة.
- قرار المستخدم المعتمد: كل حساب Google يزامن أجهزة صاحبه فقط، ببيانات
  منفصلة لكل مستخدم، ولا يوجد مجلد Drive مشترك. لذلك تستخدم المزامنة
  المباشرة Drive API بمجلد التطبيق الخاص `appDataFolder` لكل حساب مسجل،
  بعد إعداد Google أدناه وبناء APK بقيمة `GOOGLE_WEB_CLIENT_ID`:

```powershell
flutter build apk --debug --dart-define=GOOGLE_WEB_CLIENT_ID=<web-client-id>
```

### إعداد Google Cloud للمزامنة المباشرة (مرة واحدة، من حساب المالك)

1. أنشئ مشروعاً في Google Cloud Console وفعّل Google Drive API.
2. من قسم بيانات الاعتماد أنشئ OAuth client من نوع Android:
   الحزمة `com.sam.warehouse_inventory_app` وبصمة SHA-1 لمفتاح توقيع
   نسخة التطبيق التجريبية. للحصول على بصمة نسخة debug محلياً:
   `keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey`
   (كلمة المرور: `android`). بصمة نسخة debug الحالية على جهاز البناء:
   `F4:6B:73:D3:3C:6C:94:95:79:03:5F:B4:45:2E:BD:C0:A7:49:7A:9C`
3. أنشئ OAuth client من نوع Web application وضع قيمته في
   `GOOGLE_WEB_CLIENT_ID` عند البناء كما في الأمر أعلاه.
4. في شاشة موافقة OAuth أضف حسابات الاختبار المستخدمة، ثم جرّب زر
   «مزامنة Google Drive الآن» من التطبيق وسجّل الدخول بحساب Google.

لا تُرسل كلمات مرور أو مفاتيح سرية في المحادثة. ملفات الإعداد نفسها
ليست أسراراً خاصة بالمستخدم، لكن إنشاءها يتم في حساب المالك.

### حدود هذه النسخة

- شاشات سطح المكتب الكاملة (فواتير ومشتريات ومرتجعات وإنتاج وتقارير وقوالب
  طباعة ومستخدمون وصلاحيات) غير منقولة بعد؛ هذه نسخة أندرويد للمخزون الأساسي.
- مزامنة Drive المباشرة لم تُختبر بحساب Google حقيقي بعد لأنها تحتاج
  إعداد Google أعلاه. الاستيراد يدمج الحركات من ملف معروف uuid ولا
  يحذف حركات محلية عند الاستيراد.
- توافق `sam.db` ثنائي الاتجاه مهيأ في شاشة المزامنة: تصدير نسخة
  بجداول سطح المكتب نفسها (`lib/db/desktop_schema.dart`) واستيراد نسخة
  الكمبيوتر مع دمج المخازن والأصناف بالكود وعدم تكرار الحركات المستوردة.
  توجد قاعدة تجريبية مولدة من نفس المخطط في `testdata/sam_test.db`
  عبر `tool/generate_desktop_test_db.py`، دون أي بيانات حقيقية.
  المزامنة التلقائية تعمل أثناء فتح التطبيق بالفاصل الذي يحدده المستخدم
  (15 دقيقة إلى يوم) وتُعاد فور عودة الاتصال، دون أي واجهة دخول؛
  العمل في الخلفية بعد إغلاق التطبيق مرحلة لاحقة (WorkManager).

## التشغيل والبناء

```powershell
flutter pub get
flutter run
flutter analyze
flutter test
flutter build apk --debug
```

ناتج APK التجريبي:

```
build/app/outputs/flutter-apk/app-debug.apk
```

## البنية

- `lib/main.dart` — التطبيق والتنقل السفلي والعربية RTL
- `lib/screens/dashboard_screen.dart` — شاشة الرصيد
- `lib/screens/movement_screen.dart` — نموذجا الدخول والخروج
- `lib/screens/items_screen.dart` — الأصناف
- `lib/screens/warehouses_screen.dart` — المخازن
- `lib/screens/item_history_screen.dart` — سجل حركات صنف
- `lib/screens/sync_screen.dart` — واجهة المزامنة
- `lib/db/inventory_db.dart` — SQLite: جداول `warehouses`, `items`, `movements`
- `lib/sync/sync_service.dart` — ملف المزامنة ودمجه + Google Drive REST
- `lib/models/inventory_item.dart` — نماذج المخزن والصنف والحركة

## الرفع على GitHub

المستودع المحلي مهيأ على فرع `main` بتاريخ جاهز للرفع من حساب المالك.
بعد إنشاء مستودع فارغ بالاسم المطلوب في GitHub:

```powershell
git remote add origin https://github.com/<username>/<android-repo>.git
git push -u origin main
```

من GitHub Desktop يمكن أيضاً فتح هذا المجلد ونشره على حساب المالك بنفسه.
