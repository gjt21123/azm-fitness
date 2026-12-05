# AZM Supabase backend

الخلفية هي Supabase modular monolith: PostgreSQL + Auth + Storage، وEdge Functions فقط للحالات الموثوقة أو السرية. لا يُستخدم Docker (ADR-0006): التحقق يجري على مشروع التطوير السحابي عبر Supabase CLI وMCP.

```text
backend/
├─ content/             # قوائم الإطلاق المجمّدة (D-010): التمارين (S11) والبرامج والتمارين اليومية (S14) بصيغة JSON قابلة للمراجعة
├─ scripts/             # catalog.mjs وprograms.mjs: تحقق من القوائم، توليد SQL الاستيراد، وتشغيله
└─ supabase/
   ├─ config.toml       # إعدادات المشروع بما فيها Auth (S08) وترتيب ملفات seed
   ├─ migrations/       # المصدر الوحيد للـschema وRLS (سلسلة S06 + ملفا S11 + ملفا S14 = خمسة عشر ملفاً)
   ├─ templates/        # قوالب بريد Auth ثنائية اللغة (contracts/backend/auth-email.v1.md)
   ├─ functions/        # secrets, webhooks, privileged workflows only
   ├─ seed.sql          # إعداد البيئة والبيانات المرجعية والوثائق القانونية
   ├─ seed/             # 010 كتالوج التمارين (مولّد) ثم 020 التمارين اليومية والبرامج (مولّد منذ S14)
   └─ tests/            # pgTAP (database/*.sql) + run.mjs + snapshot.sql
```

## المصادقة (S08)

- بريد إلكتروني وكلمة مرور فقط (D-001): لا OTP ولا magic link ولا هاتف ولا مزوّد خارجي ولا دخول مجهول. تأكيد البريد إلزامي، والحد الأدنى لكلمة المرور 8 أحرف.
- الإعدادات في `supabase/config.toml` قسم `[auth]` هي المصدر؛ بعد `supabase projects list` نفّذ `supabase config push` من مجلد `backend/`. الروابط العميقة المسموحة: `com.azm.fit://auth/confirm` و`com.azm.fit://auth/reset`.
- قوالب البريد في `supabase/templates/` معطّلة في `config.toml` حتى يُضبط SMTP مخصص (D-013): المشروع المجاني مع المزوّد الافتراضي يرفض تعديل القوالب. لا تُكتب بيانات SMTP في المستودع أبداً.
- تفاصيل التدفقات والأخطاء والروابط في `contracts/backend/auth-email.v1.md`.

## محتوى الكتالوج والاستيراد (S11)

- `content/exercise-catalog.v1.json` هي القائمة المجمّدة لثلاثين تمريناً (D-010) بترجمتين معتمدتين وعضلات ومعدات وبدائل وبيانات وسائط. تُراجَع كملف واحد ولا تُعدَّل قاعدة البيانات يدوياً.
- `node scripts/catalog.mjs check` يتحقق من القائمة ومن أن SQL المولّد مطابق لها؛ `build` يعيد توليد `supabase/seed/010_exercise_catalog.sql`؛ `import --dry-run|--apply` يشغّله على قاعدة بيانات عبر `SUPABASE_DB_URL` (لا يُكتب هذا المتغير في المستودع أبداً).
- كل المنطق في `private.import_exercise_catalog()` (migration 13): شروط مسبقة، وضع تجريبي لا يكتب شيئاً، تقرير بالمُنشأ/المُحدَّث/المتخطّى، وبصمة محتوى تجعل إعادة التشغيل بلا أثر. النشر يمر دائماً عبر آلة الحالات المحروسة.
- على التطوير: `supabase db reset --linked --yes` هو مسار الاستيراد الفعلي، لأن الملف المولّد أحد ملفات seed.
- التطوير يستخدم وسائط `bundled_placeholder` فقط برخصة `development_placeholder`؛ بيانات الوسائط المملوكة (`supabase_storage`, `azm_proprietary`, `rights_reference`, مسار الكائن) منمذجة ومُتحقَّق منها بلا رفع أي ملف (S04-D15، D-003).

## قواعد

- development وstaging وproduction مشاريع منفصلة؛ لا تعديل يدوي لأي schema بعيد.
- كل جدول exposed للـAPI يبدأ بـRLS deny-by-default واختبارات `anonymous/user A/user B/postgres`.
- لا `service_role` داخل Flutter.
- لا تُعدل migration مطبقة؛ أضف migration تصحيحية.
- المحتوى المنشور إصدار immutable.
- الكتابات العملية تمر عبر RPCs معاملية (`enroll_in_program`, `leave_program`, `start_workout`, `record_set_logs`, `complete_workout`, `abandon_workout`).
- seed وfixtures بيانات مصطنعة فقط.

## البرامج والتمارين اليومية (S14)

- `content/program-catalog.v1.json` هي القائمة المجمّدة لأحد عشر تمريناً يومياً وستة برامج مبنية من تمارين S11 فقط، بترجمتين معتمدتين. `node scripts/programs.mjs check` يتحقق منها ويثبت أن `supabase/seed/020_programs_workouts.sql` المولّد مطابق لها؛ `build` يعيد توليده.
- كل المنطق في `private.import_program_catalog()` (migration 14): شروط مسبقة، وضع تجريبي، تقرير، بصمة محتوى تشمل بصمة كل تمرين يومي يجدوله البرنامج، ونشر عبر آلة الحالات المحروسة فقط. لا يمكن استبدال تمرين يومي منشور ما دام برنامج منشور يجدوله غير موجود في الحمولة نفسها.
- migration 15 تعيد تعريف `enroll_in_program` و`start_workout` لمطابقة العقود (S14-D05, S14-D06).

راجع `docs/architecture/DATA_MODEL.md` و`docs/architecture/S06_ACCEPTANCE_CRITERIA.md` قبل أي تغيير.
