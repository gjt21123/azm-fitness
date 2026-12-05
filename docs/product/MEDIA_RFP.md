# طلب عروض: وسائط تمارين لتطبيق عزم — Request for Proposal: AZM exercise media

Status: `DRAFT FOR THE OWNER TO SEND — NOT SENT`. Drafted 2026-10-17 by M1. The owner fills the
bracketed fields, attaches the two annexes, and sends it himself; no session contacts a vendor.
Annexes to attach: [MEDIA_SPEC.md](MEDIA_SPEC.md) (Annex A) and [MEDIA_SHOT_LIST.md](MEDIA_SHOT_LIST.md)
(Annex B), exported to PDF. Remove this status block before sending.

---

## النسخة العربية

### 1. عن عزم

عزم تطبيق تمارين منزلية عربي أولاً للمستخدمين في المملكة العربية السعودية (Android أولاً). نبني
مكتبة تمارين مملوكة بالكامل لنا، بعارض وعارضة، والعارضة بلباس رياضي محتشم وحجاب رياضي. نبحث عن
شركاء لإنتاج وسائط احترافية لنحو **80 تمريناً**، تبدأ بـ**تجربة مدفوعة (pilot) لخمسة تمارين**.

### 2. الحِزم (lots)

يمكن التقدّم لحزمة واحدة أو أكثر.

| الحزمة | النطاق |
|---|---|
| **1 — رسوم 3D للتمارين** | شخصيتان 3D (رجل وامرأة) مع rig، وحلقة حركة لكل تمرين لكل شخصية، و poster و thumbnail، وملفات المصدر. 80 تمريناً على دفعتين (47 ثم 33) بعد الـpilot |
| **2 — تصوير مدربين سعوديين** (الرياض أو جدة) | مدرب ومدربة سعوديان معتمدان: مقطع ترحيب لكل منهما، ونحو 10 مقاطع «خطأ مقابل صح» (3–4 ث)، وصور ثابتة للمتجر. نحو يوم إلى يومي تصوير |
| **3 — حزمة صوتية سعودية** | صوت رجل وصوت امرأة باللهجة السعودية البيضاء: نحو 70 تسجيلاً لكل صوت (عبارات التمرين بصيغتي المخاطَب)، و80 اسم تمرين لكل صوت (اختياري)، إنجليزي اختياري |

### 3. المواصفات المختصرة (التفاصيل في الملحق أ)

- **الحلقة:** MP4 H.264، مربّع 1:1 (720×720 للتسليم، master 1080×1080)، 30 fps، 4–8 ثوانٍ،
  2–3 تكرارات بإيقاع حقيقي، **حلقة سلسة** (يبدأ وينتهي في وضع البداية)، بلا صوت، **≤ 1 MB**
  (هدف 500–800 KB)، بلا أي نص أو شعار داخل الإطار.
- **poster** WebP 512×512 من الإطار الأول، و**thumbnail** WebP 256×256.
- **الكاميرا:** زاوية محددة لكل تمرين (الملحق ب)، عدسة 50 مم مكافئة، بلا حركة كاميرا، اتجاه
  ثابت للمكتبة كلها، **ولا عكس للصورة**.
- **العارضان:** بنية واقعية؛ لباس فضفاض غير ضيق ولا شفاف للعارضَين (بلا ملابس ضغط)؛ العارضة بأكمام
  طويلة وبنطال رياضي فضفاض كامل وقطعة علوية طويلة وحجاب رياضي؛ بلا علامات تجارية؛ نفس الحركة
  بالضبط بين العارضَين.
- **الخلفية والإضاءة:** خلفية سادة موحدة (كريمي `#F4F0E8` أو كحلي `#123B44`، يُحسم في الـpilot)،
  إضاءة ناعمة ثابتة.
- **الصوت:** WAV 48 kHz/24-bit mono masters، و AAC `.m4a` 96 kbps، −16 LUFS، true peak ≤ −1 dBTP،
  بلا موسيقى ولا reverb.
- **التسمية:** `<slug>__<variant>__<media_role>__v<NN>.<ext>` مع ملف manifest لكل دفعة.

### 4. الـpilot المدفوع (إلزامي قبل أي عقد كامل)

- **خمسة تمارين:** bodyweight-squat، push-up، reverse-lunge، plank، jumping-jack.
- **لكل تمرين:** العارضان × خلفيتان (للاختيار)، بالمواصفة الكاملة، مع إطار أسلوب (style frame)
  لكل شخصية وملفات المصدر.
- **للحزمة 3:** نحو 10 عبارات من القائمة بالصوتين.
- **للحزمة 2:** اختبار كاميرا قصير للمدرب والمدربة المقترحين (نصف يوم) أو أعمال سابقة مماثلة.
- **السعر:** مبلغ ثابت يذكره المتقدم، يُدفع حسب الشروط في §8، وتنتقل ملكية مخرجات الـpilot
  لـ عزم كاملة حتى لو لم يُستكمل التعاقد.
- **التقييم:** يراجع مدرب قوة معتمد وأخصائي علاج طبيعي كل مقطع، ثم يقيّمه عزم بجدول §10.

### 5. الجدول الزمني (مقترح، يعدّله المتقدم)

| المرحلة | المدة |
|---|---|
| استلام الأسئلة | حتى [تاريخ] |
| آخر موعد للعروض | [تاريخ، نحو أسبوعين من الإرسال] |
| الـpilot | 2–3 أسابيع من التوقيع |
| التقييم والقرار | أسبوع |
| الدفعة الأولى (47 تمريناً × عارضَين) | 6–8 أسابيع، تسليم أسبوعي جزئي |
| الدفعة الثانية (33 تمريناً × عارضَين) | 4–6 أسابيع |
| تسليم المصادر النهائي | مع آخر دفعة |

### 6. الملكية الفكرية (شرط أساسي، غير قابل للتفاوض)

1. **نقل كامل لكل حقوق الملكية** (حقوق المؤلف والحقوق المالية كلها) في كل المخرجات لـ عزم: الحلقات،
   الصور، الشخصيات وتصميمها، الـrigs، بيانات الحركة، ملفات المشاهد والمصادر، التسجيلات الصوتية
   ونصوصها، في كل الأقاليم، لمدة غير محدودة، لكل الوسائط والاستخدامات بما فيها التعديل والاشتقاق
   وإعادة التدريب الداخلي. **هذا نقل ملكية، لا ترخيص.**
2. يُنص على النقل صراحةً لأن نظام حق المؤلف السعودي (نافذ منذ 2026-08-12) يُبقي العمل المكلَّف به
   للمؤلف ما لم يُتفق على غير ذلك. وتُنظَّم الحقوق المعنوية ببنود إسناد وعدم اعتراض على التعديل
   بأقصى ما يسمح به النظام.
3. **لا أصول طرف ثالث** (نماذج جاهزة، خامات، خطوط، موسيقى، أصوات) إلا بموافقة عزم الكتابية المسبقة
   وبرخصة قابلة للنقل لـ عزم كتابياً، مع ذكرها في الـmanifest.
4. **لا توليد بالذكاء الاصطناعي** للحركة أو الوجوه أو الأصوات. أي أداة مساعدة تُذكر في العرض.
5. **تصاريح الأشخاص:** كل من يظهر أو يُسجَّل صوته (مدرب، عارض، معلّق، ممثل mocap) يوقّع تصريح
   استخدام دائماً شاملاً لكل الوسائط **ونقلاً لحقوق الأداء**، يسلَّم أصله لـ عزم. للحزمة 2: الإنتاج
   عبر جهة سعودية مرخّصة من الهيئة العامة لتنظيم الإعلام، وهي من تستخرج أي تصريح تصوير لازم. لا تُستخدم ملامح شخص حقيقي في شخصية 3D
   دون تصريحه.
6. **ضمان وتعويض:** يضمن المتقدم أصالة العمل وخلوّه من حقوق الغير، ويتحمّل أي مطالبة بخلاف ذلك.
7. **السرية:** المواد والنصوص سرية. لا عرض في معرض الأعمال (portfolio) إلا بموافقة عزم الكتابية.
8. لكل ملف يصدر عزم مرجع حقوق `AZM-MEDIA-RIGHTS-2026-NNNN` يربطه بالعقد والتصاريح.

### 7. المراجعات (revisions)

- **جولتا مراجعة مشمولتان لكل مقطع** لتصحيح الحركة بناءً على ملاحظات المدرب والأخصائي (بتوقيت
  وإطار محددين).
- أي مخالفة للمواصفة الفنية (الحجم، الحلقة، الأبعاد، التسمية) تُصحَّح مجاناً ولا تُحسب جولة.
- تغيير التمرين أو زاويته بعد اعتماد الـshot list يُعامل طلب تغيير بسعر يُذكر في العرض.
- مدة الرد على كل جولة: [5] أيام عمل.

### 8. شروط الدفع المقترحة

- الـpilot: 50% عند التوقيع و50% عند القبول (أو حسب عرض المتقدم).
- العقد الكامل: 20% عند البدء، ثم دفعات عند **قبول** كل مجموعة، وتُحجز 10% حتى تسليم المصادر
  كاملة وقبولها.
- الأسعار بالريال السعودي أو بالدولار، شاملة الضريبة أو مع ذكرها منفصلة.

### 9. المطلوب في العرض

1. نبذة عن الفريق والأدوات (برامج 3D، mocap أو keyframe، محرك الـrender).
2. **عينات إلزامية:** 3 حلقات تمارين سابقة على الأقل، منها واحدة بشخصية أنثى، وعرض rig أو
   turnaround لشخصية. للحزمة 2: أعمال تصوير رياضي أو تجاري سابقة. للحزمة 3: عينات صوتية
   باللهجة السعودية للصوتين المقترحين. **لا نطلب عملاً مجانياً جديداً.**
3. **الأسعار:** سعر الـpilot الثابت؛ سعر التمرين لكل شخصية (لكل دفعة)؛ سعر تصميم الشخصيتين
   والـrigs؛ سعر جولة المراجعة الإضافية؛ سعر طلب التغيير؛ للحزمة 2 سعر يوم التصوير وما يشمله؛
   للحزمة 3 سعر الساعة أو العبارة أو المشروع.
4. الجدول الزمني والسعة (عدد المقاطع في الأسبوع).
5. **قبول صريح** لبنود §6 و§7، أو ذكر أي تحفظ بنداً بنداً.
6. جهتان مرجعيتان (اختياري).

### 10. معايير التقييم (من 100)

**شروط إلزامية (نجاح/رسوب) قبل التقييم:** قبول نقل الملكية الكاملة (§6)؛ قبول الـpilot المدفوع؛
عدم استخدام الذكاء الاصطناعي للحركة؛ القدرة على عارضة بلباس محتشم وحجاب.

| المعيار | الوزن |
|---|---|
| دقة الحركة وسلامتها (biomechanics) في العينات ثم في الـpilot، بتقييم المدرب والأخصائي | 30 |
| الجودة البصرية واتساق الأسلوب والإضاءة | 20 |
| الملاءمة الثقافية: العارضة المحتشمة، الملامح، الصوت السعودي الطبيعي | 15 |
| السعر والقيمة لكامل المكتبة | 15 |
| الالتزام الفني (الحجم، الحلقة السلسة، الصيغ، التسمية) | 10 |
| الجدول والسعة | 5 |
| تسليم المصادر وسهولة الإضافة لاحقاً | 5 |

حد النجاح في الـpilot: **80/100**، وتوقيع المدرب والأخصائي على المقاطع الخمسة.

### 11. التقديم والتواصل

- يرسل العرض إلى: [اسم المسؤول] — [البريد الإلكتروني] قبل [التاريخ والساعة بتوقيت الرياض].
- الأسئلة إلى العنوان نفسه حتى [تاريخ]؛ تُجاب الأسئلة لكل المتقدمين بلا ذكر أسمائهم.
- هذا الطلب لا يُلزم عزم بالتعاقد، ولعزم قبول أي عرض أو رفضه أو تجزئة الحزم.

---

## English version

### 1. About AZM

AZM is an Arabic-first home-workout app for users in Saudi Arabia (Android first). We are building
an exercise library that we fully own, with a male and a female model, the female model in modest
athletic wear and a sports hijab. We are looking for partners to produce professional media for
about **80 exercises**, starting with a **paid pilot of five exercises**.

### 2. Lots

You may bid on one or more lots.

| Lot | Scope |
|---|---|
| **1 — 3D exercise animation** | Two rigged 3D characters (male and female), one looping clip per exercise per character, poster and thumbnail, and all source files. 80 exercises in two batches (47, then 33) after the pilot |
| **2 — Saudi coach filming** (Riyadh or Jeddah) | A certified Saudi male coach and female coach: one welcome clip each, about ten 3–4 s "wrong vs right" form clips, and store stills. About one to two shoot days |
| **3 — Saudi voice pack** | A male and a female voice in clear urban Saudi dialect: about 70 recordings per voice (workout phrases in both addressee forms), 80 exercise names per voice (optional), English optional |

### 3. Summary specification (full detail in Annex A)

- **Loop:** MP4 H.264, square 1:1 (720×720 delivery, 1080×1080 master), 30 fps, 4–8 s, 2–3 reps at
  real tempo, **seamless loop** (starts and ends in the start position), no audio, **≤ 1 MB**
  (target 500–800 KB), no text or logo in frame.
- **Poster** WebP 512×512 from frame 0; **thumbnail** WebP 256×256.
- **Camera:** a defined angle per exercise (Annex B), 50 mm-equivalent lens, no camera move, one
  fixed orientation for the whole library, **never mirrored**.
- **Models:** realistic builds; loose, non-tight, non-transparent clothing for both models (no
  compression wear); the female model in long sleeves, loose full-length athletic trousers, a long
  top and a sports hijab; no brand marks; identical movement between the two models.
- **Background and lighting:** one plain background for the library (cream `#F4F0E8` or navy
  `#123B44`, decided in the pilot), soft, constant lighting.
- **Audio:** WAV 48 kHz/24-bit mono masters plus AAC `.m4a` 96 kbps, −16 LUFS, true peak ≤ −1 dBTP,
  no music or reverb.
- **Naming:** `<slug>__<variant>__<media_role>__v<NN>.<ext>` with a manifest per batch.

### 4. Paid pilot (required before any full contract)

- **Five exercises:** bodyweight-squat, push-up, reverse-lunge, plank, jumping-jack.
- **Per exercise:** both models × both backgrounds, to the full specification, plus a style frame
  per character and the source files.
- **Lot 3:** about ten phrases from the list in both voices.
- **Lot 2:** a short camera test of the proposed coaches (half a day), or equivalent past work.
- **Price:** a fixed fee stated by the bidder, paid per §8. AZM owns the pilot output outright
  even if no further contract follows.
- **Evaluation:** a certified strength coach and a physiotherapist review every clip, then AZM
  scores it with the rubric in §10.

### 5. Timeline (proposed; bidders may adjust)

| Stage | Duration |
|---|---|
| Questions accepted | until [date] |
| Proposal deadline | [date, about two weeks after sending] |
| Pilot | 2–3 weeks from signature |
| Evaluation and decision | one week |
| Batch 1 (47 exercises × 2 models) | 6–8 weeks, weekly partial deliveries |
| Batch 2 (33 exercises × 2 models) | 4–6 weeks |
| Final source handover | with the last batch |

### 6. Intellectual property (essential, non-negotiable)

1. **Full assignment of all rights** (copyright and all economic rights) in every deliverable to
   AZM: clips, images, the characters and their design, rigs, motion data, scene and source files,
   voice recordings and their scripts, worldwide, in perpetuity, for all media and uses including
   modification and derivative works. **This is an assignment, not a licence.**
2. The assignment is express because the Saudi Copyright Law (in force since 2026-08-12) leaves a
   commissioned work with its author unless the parties agree otherwise. Moral rights are handled
   by attribution and no-objection-to-modification clauses to the fullest extent the law allows.
3. **No third-party assets** (stock models, textures, fonts, music, sounds) without AZM's prior
   written approval and a licence transferable to AZM in writing, listed in the manifest.
4. **No AI generation** of movement, faces or voices. Any assistive tool is disclosed in the
   proposal.
5. **Releases:** everyone who appears or is recorded (coach, model, voice artist, mocap performer)
   signs a perpetual, all-media release **and an assignment of performer rights**, whose original
   goes to AZM. Lot 2 is produced by a Saudi company licensed by the General Authority for Media
   Regulation, which obtains any filming permit required. No real person's likeness is
   used for a 3D character without that person's release.
6. **Warranty and indemnity:** the bidder warrants originality and freedom from third-party rights
   and indemnifies AZM against any claim to the contrary.
7. **Confidentiality:** materials and scripts are confidential. Portfolio use only with AZM's
   written consent.
8. AZM assigns every file a rights reference `AZM-MEDIA-RIGHTS-2026-NNNN` linking it to the
   contract and releases.

### 7. Revisions

- **Two revision rounds included per clip** for movement corrections from the coach and
  physiotherapist (with timecode and frame).
- Any breach of the technical specification (size, loop, dimensions, naming) is fixed free of
  charge and does not count as a round.
- Changing an exercise or its angle after the shot list is approved is a change order, priced in
  the proposal.
- Turnaround per round: [5] working days.

### 8. Proposed payment terms

- Pilot: 50 % on signature and 50 % on acceptance (or as the bidder proposes).
- Full contract: 20 % at start, then payments on **acceptance** of each group, with 10 % retained
  until the complete source handover is accepted.
- Prices in SAR or USD, stating VAT separately or inclusive.

### 9. What the proposal must include

1. Team and tools (3D software, mocap or keyframe, render engine).
2. **Required samples:** at least three past exercise loops, one with a female character, and a
   rig or turnaround demo. Lot 2: past sport or commercial shoots. Lot 3: Saudi-dialect samples
   of both proposed voices. **We do not ask for new unpaid work.**
3. **Prices:** fixed pilot fee; price per exercise per character (per batch); price for designing
   and rigging both characters; price per extra revision round; change-order rate; Lot 2 day rate
   and inclusions; Lot 3 price per hour, phrase or project.
4. Timeline and capacity (clips per week).
5. **Explicit acceptance** of §6 and §7, or any reservation clause by clause.
6. Two references (optional).

### 10. Evaluation rubric (out of 100)

**Pass/fail gates before scoring:** accepts full IP assignment (§6); accepts the paid pilot; no AI
generation of movement; can deliver a modestly dressed female model with a hijab.

| Criterion | Weight |
|---|---|
| Movement accuracy and safety (biomechanics) in samples, then in the pilot, scored by the coach and physiotherapist | 30 |
| Visual quality and consistency of style and lighting | 20 |
| Cultural fit: modest female model, appearance, natural Saudi voice | 15 |
| Price and value for the full library | 15 |
| Technical compliance (size, seamless loop, formats, naming) | 10 |
| Timeline and capacity | 5 |
| Source handover and ease of adding exercises later | 5 |

Pilot pass mark: **80/100**, with the coach's and physiotherapist's sign-off on all five clips.

### 11. Submission and contact

- Send proposals to: [contact name] — [email] before [date and time, Riyadh time].
- Questions to the same address until [date]; answers are shared with all bidders anonymously.
- This request does not oblige AZM to contract; AZM may accept or reject any proposal or split
  the lots.
