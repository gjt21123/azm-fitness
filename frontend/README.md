# AZM Flutter frontend

يحتوي هذا المجلد مباشرة على مشروع Flutter (اسم حزمة Dart هو `azm_app`)، بحيث تكون أوامر العمل من `frontend/` ولا نضيف طبقة مجلد غير ضرورية.

أُنشئ المشروع في الجلسة S05 بالأمر:

```powershell
flutter create --platforms=android,ios --org com.azm --project-name azm_app .
```

ثم غُيّرت المعرفات الأصلية إلى `com.azm.fit` (D-008 المؤقت) على Android وiOS، مع `com.azm.fit.RunnerTests` لهدف الاختبارات.

## المعمارية المعتمدة

```text
lib/
├─ app/
│  ├─ bootstrap.dart     # تهيئة التطبيق واستعادة الجلسة قبل أول إطار
│  ├─ app.dart           # MaterialApp.router واللغة والثيم
│  ├─ router/            # go_router، الخرائط، shell التنقل
│  ├─ state/             # providers عامة: config، backend، locale، theme
│  ├─ theme/             # tokens وThemeData فاتح/داكن
│  └─ l10n/              # ملفات ARB والملفات المولدة (gen-l10n)
├─ core/
│  ├─ backend/           # AzmBackend (الحد الوحيد) + تنفيذ Supabase
│  ├─ config/            # AppConfig وأوضاع الخادم
│  ├─ errors/            # AzmFailure وتصنيف الأخطاء وربطها بالنصوص
│  ├─ mocks/             # بيانات العقود والخادم الوهمي
│  ├─ models/            # DTOs بـjson_serializable
│  └─ ui/                # widgets مشتركة
└─ features/
   ├─ launch/  auth/  onboarding/  home/
   ├─ catalog/  programs/  workout/
   └─ progress/  profile/
```

- Feature-first مع فصل خفيف إلى `application/presentation` (و`data` عند وجود حاجة فعلية).
- Riverpod للحالة والاعتماديات، `go_router` للتنقل، `json_serializable` لتحويل DTOs، وARB/Flutter gen-l10n للترجمة، وفق `docs/architecture/OVERVIEW.md`.
- DTOs تبقى داخل `core/models`، ولا تصل خرائط JSON خام إلى widgets.
- الأخطاء لا تعبر حد `AzmBackend`: كل استثناء من Supabase يُحوَّل إلى `AzmFailure` وفق `contracts/backend/error-codes.v1.md`.
- online-first، مع حفظ التمرين النشط محلياً وإعادة الإرسال بمفتاح UUID idempotent (S13/S15).

## الخادم الوهمي هو الافتراضي

كل بناء يعمل على `MockBackend` المبني من بيانات `contracts/backend/*.md`. لا يُستخدم Supabase إلا عند تمرير القيم الثلاث معاً، وبالمفتاح المنشور (anon/publishable) فقط؛ ولا يوجد `service_role` أو أي سر في التطبيق:

```powershell
flutter run --dart-define=AZM_BACKEND=supabase --dart-define=AZM_SUPABASE_URL=<url> --dart-define=AZM_SUPABASE_PUBLISHABLE_KEY=<key>
```

أو باستخدام ملف الإعداد المُودَع لمشروع التطوير (`config/README.md` يشرح لماذا المفتاح
المنشور ليس سراً):

```powershell
flutter run --dart-define-from-file=config/development.json
```

أي قيمة ناقصة تُعيد التطبيق إلى الوضع الوهمي، حتى لا يشير بناء خاطئ إلى مشروع حقيقي بالخطأ.

## الروابط العميقة للمصادقة

روابط تأكيد البريد وإعادة تعيين كلمة المرور تصل إلى التطبيق عبر مخطّط
`com.azm.fit://auth/confirm` و`com.azm.fit://auth/reset` المسجَّل في
`android/app/src/main/AndroidManifest.xml` و`ios/Runner/Info.plist`. لا يحمل
الرابط أي رمز: خادم GoTrue يتحقق من الرمز بنفسه ثم يعيد التوجيه بجلسة، فيلتقطها
`supabase_flutter`، بينما يتولّى `lib/app/router/auth_deep_link_listener.dart`
توجيه المستخدم إلى الشاشة الصحيحة. التفاصيل في
`contracts/backend/auth-email.v1.md`.

## اللغة والاتجاه

- العربية هي لغة المنتج الأساسية، والإنجليزية مدعومة بالكامل.
- لا يُضبط `TextDirection` يدوياً في أي مكان؛ `MaterialApp` يستنتجه من اللغة النشطة.
- لغة الجهاز تُحترم إذا كانت `ar` أو `en`، وأي لغة أخرى ترجع إلى العربية.
- كل نص ظاهر للمستخدم يأتي من ARB، ولكل رمز خطأ في العقد مفتاح `error_<code>` في اللغتين.

## الخطوط

خطا الهوية (Inter للاتيني، Cairo للعربي) غير مضمَّنين بعد: `docs/design/TOKENS.md` يشترط تأكيد ملفات الخط وترخيصها أولاً، وتحميل الخطوط من الشبكة في وقت التشغيل ممنوع. الثيم يسمّي العائلتين ويرجع إلى خط النظام حتى وصول الملفات.

## أوامر العمل

```powershell
flutter pub get
flutter gen-l10n                                  # بعد أي تعديل على ARB
dart run build_runner build                       # بعد أي تعديل على DTOs
dart format lib test
flutter analyze
flutter test
```

الملفات المولدة (`*.g.dart` و`app_localizations*.dart`) مُلتزَمة في Git حتى يعمل `flutter analyze` و`flutter test` دون خطوة توليد مسبقة.

بناء Android وiOS وتفاصيل البيئة في `docs/runbooks/LOCAL_SETUP.md`. على المضيف الحالي لا يوجد Android SDK، فبناء Android لم يُشغَّل بعد، وبناء iOS يحتاج macOS.
