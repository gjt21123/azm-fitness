# W14f Arabic copy review (L10N1)

Status: **review for owner sign-off.** Produced by session L10N1 (frontend/l10n lane) on `main` `d5279e4`.
Scope: every key added or changed in `frontend/lib/app/l10n/app_ar.arb` between `8ce1271` and `d5279e4`
(`git diff 8ce1271 d5279e4 -- frontend/lib/app/l10n/app_ar.arb`): **209 keys** (207 added, 2 changed values:
`error_entitlement_required`, `settingsAccountDeleteRowSubtitle`; 2 keys removed: `settingsDeleteRequestTitle`,
`settingsDeleteRequestBody`). Screen/context comes from the Dart code that reads each key under `frontend/lib/`.

The English column is the current `app_en.arb` value (unchanged by this session). The Arabic column is the value
**after** this session's fixes; every changed value is listed with its before/after in §2.

## 1. Summary

- Keys reviewed: **209**. Flagged: **82** (including the **16** in §7, all flagged for physio/legal review). Fixed in `app_ar.arb`: **24**; one more fix proposed but deferred (`accountDeletionHelp`, see §6). `app_en.arb`: no change (no English value was wrong).
- Rules applied: `AGENTS.md` (every string localized, AR RTL + EN LTR), `docs/design/UI_CONTRACT.md` (digits stay Latin in both locales; quit-sheet and paywall copy rules), `docs/product/CONTENT_PLAN_V2.md` (gendered imperatives wait for D-022; prefer neutral verbal-noun phrasing where it reads naturally).
- Issue codes: **G** gendered verb/pronoun where a neutral form exists · **T** inconsistent terminology across screens · **E** English left untranslated · **P** punctuation/numerals inconsistent with the app · **R** placeholder breaks RTL word order · **O** over-promise · **Q** grammar, calque or other quality issue · **—** no issue.
- Fix policy: value-only edits; every key, placeholder and key order unchanged; the last value of the file (next to the tail parallel sessions append to) untouched; §7 strings untouched. A fix was made only when the issue is clear and the replacement is already an established form in this app. CTA buttons and titles that are imperative by design (D-022 voice decision) were flagged, not rewritten.
- Not applicable: the SR5 in-app review prompt is the platform's native dialog and added no app strings; no separate «health notice» key was added in W14f (the pain safety copy is the only health copy, §7).

## 2. Fixes applied (before → after)

| # | key | English | Arabic before | Arabic after | why |
|---|---|---|---|---|---|
| F01 | `freeWorkoutPremium` | Premium | مميّز | بريميوم | T: «مميّز» while every other Premium surface says «بريميوم» (badge, paywall, offers) |
| F02 | `freeWorkoutLockedLabel` | {title}, Premium, locked | {title}، مميّز، مقفل | {title}، بريميوم، مقفل | T: same «مميّز» vs «بريميوم» |
| F03 | `onboardingPlanReadyDurationRow` | Session length: {value} | مدة الجلسة: {value} | مدة الحصة: {value} | T: «الجلسة» here, but the same flow's question (`onboardingSessionDurationLabel`) says «مدة الحصة المفضلة» |
| F04 | `feedbackSkip` | Skip | تخطٍّ | تخطّي | P/Q: «تخطٍّ» (tanween kasra) reads like a typo of the app's «تخطَّ»; the neutral noun «تخطّي» is already the app's form in «تخطّي هذا التمرين؟» |
| F05 | `freeWorkoutOfflineTitle` | You're offline | أنت غير متصل | لا يوجد اتصال بالإنترنت | G: «أنت غير متصل» (masculine pronoun/adjective) |
| F06 | `freeWorkoutOfflineMessage` | Connect to the internet to see the ready workouts. | اتصل بالإنترنت لعرض التمارين الجاهزة. | يلزم اتصال بالإنترنت لعرض التمارين الجاهزة. | G: «اتصل» |
| F07 | `freeWorkoutEmptyCellAction` | Show {level} | اعرض {level} | عرض {level} | G: «اعرض» imperative button; neutral «عرض …» is the app's button pattern |
| F08 | `freeWorkoutEmptyCellMessage` | Try another level for this body area. | جرّب مستوى آخر لمنطقة الجسم هذه. | يمكن تجربة مستوى آخر لمنطقة الجسم هذه. | G: «جرّب» |
| F09 | `freeWorkoutDiscoverSubtitle` | Pick a body area and level and train without a programme | اختر منطقة الجسم والمستوى وتمرّن دون برنامج | تمارين حسب منطقة الجسم والمستوى، دون برنامج | G: «اختر … وتمرّن» in a description line |
| F10 | `freeWorkoutPlayerHomeResumeBody` | Pick up {title} where you stopped. | تابع «{title}» من حيث توقفت. | متابعة «{title}» من حيث توقفت. | G: «تابع» imperative in body text |
| F11 | `paywallOfferSeePlans` | See Premium plans | اطّلع على خطط بريميوم | عرض خطط بريميوم | G: «اطّلع» imperative button; the app's neutral button pattern is «عرض …» («عرض الجدول», «عرض البرنامج») |
| F12 | `paywallOfferPlayerLocked` | This workout is part of Premium, so it can't be saved without it. See the plans, or discard it. | هذا التمرين ضمن بريميوم، فلا يمكن حفظه بدونه. اطّلع على الخطط أو تجاهل التمرين. | هذا التمرين ضمن بريميوم، فلا يمكن حفظه بدونه. يمكن الاطلاع على الخطط أو تجاهل التمرين. | G: «اطّلع» in body text |
| F13 | `paywallOfferWorkoutBody` | You're building a real habit. When you want more, Premium adds more programmes. | أنت تبني عادة حقيقية. ومتى أردت المزيد، يضيف بريميوم برامج أكثر. | هذه عادة حقيقية تتكوّن. ومتى أردت المزيد، يضيف بريميوم برامج أكثر. | G: «أنت تبني» (masculine pronoun + verb) |
| F14 | `paywallBenefitPrograms` | All Premium programmes, including dumbbell strength and advanced conditioning | كل برامج بريميوم، ومنها قوة الدمبل واللياقة المتقدمة | كل برامج بريميوم، ومنها القوة بالدمبل واللياقة المتقدمة | Q: «قوة الدمبل» is a calque of «dumbbell strength» |
| F15 | `paywallPlansError` | We couldn't load the plans from the store. Check your connection and try again. | تعذّر تحميل الخطط من المتجر. تحقق من اتصالك وحاول مرة أخرى. | تعذّر تحميل الخطط من المتجر. يمكن التحقق من الاتصال وإعادة المحاولة. | G: «تحقق … وحاول» |
| F16 | `paywallRestoreUnavailable` | Restoring purchases isn't available right now. Try again later. | استعادة المشتريات غير متاحة الآن. حاول لاحقًا. | استعادة المشتريات غير متاحة الآن. يمكن المحاولة لاحقًا. | G: «حاول لاحقًا» |
| F17 | `paywallGuestBody` | A subscription belongs to an account. Save your progress so Premium stays yours on any device. | الاشتراك مرتبط بحساب. احفظ تقدّمك ليبقى بريميوم لك على أي جهاز. | الاشتراك مرتبط بحساب. حفظ تقدّمك يُبقي بريميوم لك على أي جهاز. | G: «احفظ تقدّمك» in body text |
| F18 | `onboardingGoalsEmptyMessage` | We couldn't load any goals. Check your connection and try again. | تعذّر تحميل الأهداف. تحقق من اتصالك وحاول مرة أخرى. | تعذّر تحميل الأهداف. يمكن التحقق من الاتصال وإعادة المحاولة. | G: «تحقق … وحاول» (masculine imperatives) in body text |
| F19 | `reminderEditorDayFull` | {day} already has three reminders. | يوم {day} عليه ثلاثة تذكيرات بالفعل. | في يوم {day} ثلاثة تذكيرات بالفعل. | Q: «يوم {day} عليه ثلاثة تذكيرات» is colloquial |
| F20 | `feedbackQuitSubtitle` | Optional — it helps us improve your plan | اختياري — يساعدنا على تحسين خطتك | اختياري، ويساعدنا على تحسين خطتك | P: the only em dash in the Arabic file; sibling FB2a strings already turned the EN dash into «،» |
| F21 | `feedbackDontKnowHowHint` | Next time, tap "Instructions" on any exercise to see how it's done. | في المرة القادمة، اضغط «التعليمات» في أي تمرين لترى طريقة أدائه. | في المرة القادمة، يعرض زر «التعليمات» في أي تمرين طريقة أدائه. | G: «اضغط … لترى» |
| F22 | `adjustOffline` | Connect to the internet to change your plan | تحتاج إلى اتصال بالإنترنت لتعديل الخطة | يلزم اتصال بالإنترنت لتعديل الخطة | G: «تحتاج» (2nd-person masculine) |
| F23 | `accountDeletionOfflineTitle` | Connect to delete | اتصل بالإنترنت للحذف | يلزم اتصال بالإنترنت للحذف | G: «اتصل» |
| F24 | `accountDeletionOfflineBody` | Deleting your account needs an internet connection. Connect, then try again. Nothing has been deleted. | يحتاج حذف الحساب إلى اتصال بالإنترنت. اتصل ثم حاول مجددًا. لم يُحذف شيء. | يحتاج حذف الحساب إلى اتصال بالإنترنت. بعد الاتصال يمكن إعادة المحاولة. لم يُحذف شيء. | G: «اتصل ثم حاول» |

Tests asserting exact Arabic copy were updated to the new values: `test/features/catalog/presentation/free_workout_screens_test.dart` (F01), `test/features/workout/presentation/fw2a_free_workout_player_screen_test.dart` (F10), `test/features/workout/presentation/fb2a_feedback_screens_test.dart` (F21). Golden impact is in §8.

## 3. Terminology decisions for the owner (flagged, not changed)

These need one glossary decision each; changing them piecemeal would make the inconsistency worse.

| concept | current Arabic | where | recommendation |
|---|---|---|---|
| *exercise* (a movement) | «تمرين» in the catalogue count, preview `workoutExerciseCount`, player («تخطَّ التمرين»), `substitutionAction`, `adjustColumnExercise`; «حركة» in SF2b `coreFixExerciseCount`, `coreFixWorkoutsWithExercise*` | Discover, preview, player, schedule, exercise detail | Pick one. «تمرين» is used for both *workout* and *exercise* across the older app, so «حركة» for *exercise* (as SF2b did) is the clearer long-term choice, but it means re-wording ~10 older strings in one pass. |
| *free workout* (outside a programme) | «التمارين الجاهزة» (Discover, list), «تمرين جاهز» (exercise detail tag), «تمرين حر» (history chip) | UI-18, exercise detail, history | Pick «تمرين جاهز / التمارين الجاهزة» everywhere. The English also mixes «Free workout» / «Ready-made workout» / «Ready workouts», and «Free» reads as free-of-charge next to Premium-locked rows. |
| *plan* | «الخطة» = training plan (onboarding, quit sheet, adjust plan) and «الخطط» = store subscription plans (paywall, offers) | onboarding, FB2a/FB2b, PAY-01 | Use «الباقات» (or «خطط الاشتراك») for store plans. |
| *Premium* | «بريميوم» everywhere after F01/F02 | paywall, badges, offers, free workouts | Keep «بريميوم» (transliteration) consistently; no Latin «Premium» remains in the Arabic file. |
| *session* | «حصة» (onboarding question, programme «حصص في الأسبوع»), «جلسة» (Home weekly goal, history, reminder notification) | onboarding, Home, programmes, reminders | F03 fixed the one in-flow clash; a single word app-wide is an owner choice. |
| *programme* (English) | «programme» (paywall, free workouts) vs «program» (SF2b tags, older strings) | EN only | Pick one English spelling; not changed (English is not wrong, only inconsistent). |
| reminders | «تذكيرات التمرين» (Android channel) vs «تذكير التمرين» (Settings row, list title) | SR6 | Minor; plural for the list title is more natural. |

## 4. Punctuation and numerals

- **Digits:** Latin everywhere (e.g. «30 دقيقة», «24 ساعة»), matching UI_CONTRACT «digits stay Latin in both locales». No issue.
- **Tanween on alef:** the app mixes «اً» (before alef: «جداً», «قليلاً», «شكراً», «كاملاً») and «ًا» (on alef: «قريبًا», «سنويًا», «لاحقًا», «أولًا»). W14f copy follows the same mix (FB2a/FB2b use «اً», SP1/SR6/SB2 use «ًا»), and the older strings were already mixed. Flagged for a single app-wide normalisation pass (recommend «ًا»); not done here because it touches ~80 strings outside W14f and every Arabic golden.
- **Dash:** F20 removed the only em dash in the Arabic file.
- **Ellipsis and quotes:** «…» and «» match the app. Arabic comma «،» and semicolon «؛» are used correctly.
- **English left untranslated:** only «Google Play» (brand name, correct) in `paywallRenewalTerms`.

## 5. Gendered forms

The app's older copy uses masculine singular imperatives («اختر», «سجّل», «أعد المحاولة») and D-022 is still open. Fixed here: body text, error/empty/offline states and button labels where the app already has a neutral form (verbal noun «عرض …», «يلزم …», «يمكن …», as SR6's reminder copy does). Left flagged: imperative CTAs and titles («اشترك», «احفظ تقدّمك أولًا», «اختر بديلًا», «تمرّن بلا حدود», «افتح مع بريميوم») and the medical copy in §7.

## 6. Review by feature

### Shared actions and error codes

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `actionNext` | Next | التالي | onboarding stepper Next button | — |
| `actionBack` | Back | رجوع | onboarding stepper Back button | — |
| `actionEdit` | Edit | تعديل | onboarding plan-ready summary, edit a row | — |
| `error_entitlement_required` | This content is not included in your access. | هذا المحتوى غير مشمول في صلاحيتك. | generic failure message (`failure_messages.dart`) for `ENTITLEMENT_REQUIRED`; changed value | Q: «صلاحيتك» (permission) reads technical; «اشتراكك» would be clearer but the code also covers founders' access, so left for the owner. |
| `error_feedback_invalid` | Your answer could not be saved for this workout. | تعذّر حفظ إجابتك لهذا التمرين. | failure message, feedback write rejected | — |
| `error_adjustment_invalid` | That plan change is not possible right now. | لا يمكن إجراء هذا التعديل على الخطة الآن. | failure message, plan adjustment rejected | — |
| `error_adjustment_unavailable` | Adjusting the plan is not available yet. | تعديل صعوبة الخطة غير متاح بعد. | failure message, adjusting unavailable | — |

### Onboarding stepper (SF3c, UI-03)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `onboardingStepProgress` | Question {current} of {total} | السؤال {current} من {total} | stepper header «question n of N» | — |
| `onboardingPlanReadyTitle` | Your plan is ready | خطتك جاهزة | final step «your plan is ready» | — |
| `onboardingPlanReadySubtitle` | Here's what we'll start you on. You can change anything in Settings later. | هذا ما سنبدأ به. يمكنك تغيير أي شيء من الإعدادات لاحقًا. | final step subtitle | — |
| `onboardingPlanReadyGoalRow` | Goal: {value} | الهدف: {value} | final step summary row | — |
| `onboardingPlanReadyLevelRow` | Level: {value} | المستوى: {value} | final step summary row | — |
| `onboardingPlanReadyEquipmentRow` | Equipment: {value} | المعدات: {value} | final step summary row | — |
| `onboardingPlanReadyDaysRow` | Training days: {value} | أيام التدريب: {value} | final step summary row | — |
| `onboardingPlanReadyDurationRow` | Session length: {value} | مدة الحصة: {value} | final step summary row (session length) | T: «الجلسة» here, but the same flow's question (`onboardingSessionDurationLabel`) says «مدة الحصة المفضلة». **FIXED** (F03). |
| `onboardingPlanReadyNoEquipment` | Bodyweight only | وزن الجسم فقط | summary value when no equipment chosen | — |
| `onboardingGoalsEmptyTitle` | No goals to choose from | لا توجد أهداف لاختيارها | goals step, empty state title | — |
| `onboardingGoalsEmptyMessage` | We couldn't load any goals. Check your connection and try again. | تعذّر تحميل الأهداف. يمكن التحقق من الاتصال وإعادة المحاولة. | goals step, empty/error body | G: «تحقق … وحاول» (masculine imperatives) in body text. **FIXED** (F18). Also P/T: the app's older error copy says «أعد المحاولة»; new copy now uses the reminders' neutral «يمكن إعادة المحاولة». |
| `onboardingEquipmentEmptyMessage` | No equipment options to show. Most exercises use just your bodyweight, so you can continue. | لا توجد معدات لعرضها. معظم التمارين تعتمد على وزن الجسم فقط، فيمكنك الاستمرار. | equipment step, empty state | O (minor): «معظم التمارين تعتمد على وزن الجسم» is a content claim; true for the v2 catalogue (CONTENT_PLAN_V2), keep only while it stays true. |

### Paywall and Premium (SP1, PAY-01, programme detail, founders)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `paywallTitle` | Train without limits with Premium | تمرّن بلا حدود مع بريميوم | PAY-01 sheet title | O: «بلا حدود» / «without limits» over-promises (the catalogue is finite; free content is also unlimited). G: «تمرّن» masculine imperative headline (D-022 voice). Not fixed: marketing headline, owner decision. |
| `paywallSubtitle` | Every programme, now and as new ones arrive. | كل البرامج، الحالية والجديدة عند صدورها. | PAY-01 subtitle | O: promises every future programme («والجديدة عند صدورها»); owner to confirm this is a commitment ADR-0009 §3 makes. |
| `paywallBenefitPrograms` | All Premium programmes, including dumbbell strength and advanced conditioning | كل برامج بريميوم، ومنها القوة بالدمبل واللياقة المتقدمة | PAY-01 benefit row | Q: «قوة الدمبل» is a calque of «dumbbell strength». **FIXED** (F14). |
| `paywallBenefitNew` | New programmes as they are released | البرامج الجديدة فور صدورها | PAY-01 benefit row | O: same future-content promise as `paywallSubtitle`. |
| `paywallClose` | Close | إغلاق | PAY-01 close button | — |
| `paywallPlanAnnual` | Annual | سنوي | PAY-01 plan tile | — |
| `paywallPlanMonthly` | Monthly | شهري | PAY-01 plan tile | — |
| `paywallPlansError` | We couldn't load the plans from the store. Check your connection and try again. | تعذّر تحميل الخطط من المتجر. يمكن التحقق من الاتصال وإعادة المحاولة. | PAY-01 store error | G: «تحقق … وحاول». **FIXED** (F15). T: «الخطط» = subscription plans here, while «الخطة» everywhere else (onboarding, adjust plan, quit sheet) is the training plan; owner glossary decision (e.g. «الباقات» for store plans), not changed. |
| `paywallPlansEmpty` | No plans are available right now. | لا توجد خطط متاحة الآن. | PAY-01 empty state | T: «خطط» = subscription plans (see `paywallPlansError`). |
| `paywallPurchase` | Subscribe | اشترك | PAY-01 purchase button | G: «اشترك» masculine imperative CTA; app CTAs are imperative today («ابدأ التمرين»), D-022 voice. Not fixed. |
| `paywallComingSoon` | Coming soon | قريبًا | PAY-01 disabled purchase label | — |
| `paywallRestore` | Restore purchases | استعادة المشتريات | PAY-01 restore link | — |
| `paywallRestoreDone` | Your purchases were restored. | تمت استعادة مشترياتك. | PAY-01 restore result | — |
| `paywallRestoreNone` | No purchases to restore for this account. | لا توجد مشتريات لاستعادتها لهذا الحساب. | PAY-01 restore result | — |
| `paywallRestoreUnavailable` | Restoring purchases isn't available right now. Try again later. | استعادة المشتريات غير متاحة الآن. يمكن المحاولة لاحقًا. | PAY-01 restore result | G: «حاول لاحقًا». **FIXED** (F16). |
| `paywallGuestTitle` | Save your progress first | احفظ تقدّمك أولًا | PAY-01 guest step title | G: «احفظ» masculine imperative title; kept (CTA-style title, D-022). |
| `paywallGuestBody` | A subscription belongs to an account. Save your progress so Premium stays yours on any device. | الاشتراك مرتبط بحساب. حفظ تقدّمك يُبقي بريميوم لك على أي جهاز. | PAY-01 guest step body | G: «احفظ تقدّمك» in body text. **FIXED** (F17). |
| `paywallGuestAction` | Save progress | حفظ التقدّم | PAY-01 guest step button | — |
| `paywallFoundersTitle` | Founders' membership | عضوية المؤسسين | Settings founders' card title | — |
| `paywallFoundersBody` | You have Premium until {date}. | لديك بريميوم حتى {date}. | Settings founders' card body | — |
| `paywallFoundersEndingBody` | {days, plural, =0{Your founders' membership ends today ({date}).} =1{Your founders' membership ends in 1 day, on {date}.} other{Your founders' membership ends in {days} days, on {date}.}} After that, the free programmes stay yours. | {days, plural, =0{تنتهي عضوية المؤسسين اليوم ({date}).} =1{تنتهي عضوية المؤسسين بعد يوم واحد، في {date}.} =2{تنتهي عضوية المؤسسين بعد يومين، في {date}.} few{تنتهي عضوية المؤسسين بعد {days} أيام، في {date}.} other{تنتهي عضوية المؤسسين بعد {days} يومًا، في {date}.}} بعدها تبقى البرامج المجانية لك. | Settings founders' card, 7-day pre-expiry | — (Arabic plural forms correct: «بعد يومين» genitive dual, few «أيام», many/other «يومًا»; `{days}` never exceeds 7 here). |
| `paywallPremiumBadge` | Premium | بريميوم | programme card/hero Premium pill | T: reference term «بريميوم». |
| `paywallLockedBody` | This programme is part of Premium. You can browse it; enrolling needs Premium. | هذا البرنامج ضمن بريميوم. يمكنك تصفحه، والتسجيل فيه يحتاج بريميوم. | programme detail, locked notice | — |
| `paywallUnlockAction` | Unlock with Premium | افتح مع بريميوم | programme detail, replaces Enrol | Q: «افتح مع بريميوم» is a literal calque of «Unlock with Premium»; G: imperative CTA. Owner wording decision (e.g. «متاح مع بريميوم»), not changed. |

### Paywall soft offers and player lock (SP1b)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `paywallOfferWorkoutTitle` | Three workouts done | أنهيت ثلاثة تمارين | summary soft offer after the 3rd workout, title | T (minor): «تمارين» for workouts; see glossary note §3. |
| `paywallOfferWorkoutBody` | You're building a real habit. When you want more, Premium adds more programmes. | هذه عادة حقيقية تتكوّن. ومتى أردت المزيد، يضيف بريميوم برامج أكثر. | summary soft offer body | G: «أنت تبني» (masculine pronoun + verb). **FIXED** (F13). |
| `paywallOfferWelcomeTitle` | Welcome back | أهلًا بعودتك | Home soft offer after onboarding, title | — |
| `paywallOfferWelcomeBody` | Your free programmes are ready. When you want more, Premium adds more programmes. | برامجك المجانية جاهزة. ومتى أردت المزيد، يضيف بريميوم برامج أكثر. | Home soft offer body | — |
| `paywallOfferSeePlans` | See Premium plans | عرض خطط بريميوم | offer card and player-lock notice button | G: «اطّلع» imperative button; the app's neutral button pattern is «عرض …» («عرض الجدول», «عرض البرنامج»). **FIXED** (F11). |
| `paywallOfferNotNow` | Not now | ليس الآن | offer card dismiss | — |
| `paywallOfferPlayerLocked` | This workout is part of Premium, so it can't be saved without it. See the plans, or discard it. | هذا التمرين ضمن بريميوم، فلا يمكن حفظه بدونه. يمكن الاطلاع على الخطط أو تجاهل التمرين. | player notice when `start_workout` answers `ENTITLEMENT_REQUIRED` | G: «اطّلع» in body text. **FIXED** (F12). «تجاهل التمرين» kept: it matches the existing «تجاهل هذا التمرين» discard action. |

### Free workouts (FW2a/FW2b, UI-18)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `freeWorkoutDiscoverTitle` | Ready workouts | التمارين الجاهزة | Discover entry row title | T: «التمارين الجاهزة» (ready workouts) vs the history chip «تمرين حر» and EN «Free workout»; also «تمارين» is the exercise catalogue's word. Owner glossary decision, not changed. |
| `freeWorkoutDiscoverSubtitle` | Pick a body area and level and train without a programme | تمارين حسب منطقة الجسم والمستوى، دون برنامج | Discover entry row subtitle | G: «اختر … وتمرّن» in a description line. **FIXED** (F09). |
| `freeWorkoutListTitle` | Ready workouts | التمارين الجاهزة | UI-18 list app bar | T: see `freeWorkoutDiscoverTitle`. |
| `freeWorkoutFocusLabel` | Body area | منطقة الجسم | UI-18 focus chips label | — |
| `freeWorkoutLevelLabel` | Level | المستوى | UI-18 level selector label | — |
| `freeWorkoutFocusFullBody` | Full body | الجسم كاملاً | focus chip | P: «كاملاً» uses tanween-before-alef; see §4 tanween note. |
| `freeWorkoutFocusUpperBody` | Upper body | الجزء العلوي | focus chip | — |
| `freeWorkoutFocusLowerBody` | Lower body | الجزء السفلي | focus chip | — |
| `freeWorkoutFocusCore` | Core | الجذع | focus chip | — |
| `freeWorkoutFocusConditioning` | Conditioning | لياقة وتحمّل | focus chip | — |
| `freeWorkoutRowMeta` | {minutes, plural, =1{1 min} other{{minutes} min}} · {level} | {minutes, plural, =1{دقيقة واحدة} =2{دقيقتان} few{{minutes} دقائق} many{{minutes} دقيقة} other{{minutes} دقيقة}} · {level} | workout row «N min · level» | R: OK, «·» separator and `{level}` stay in reading order in RTL. |
| `freeWorkoutPremium` | Premium | بريميوم | workout row badge; exercise detail workouts list badge | T: «مميّز» while every other Premium surface says «بريميوم» (badge, paywall, offers). **FIXED** (F01). |
| `freeWorkoutLockedLabel` | {title}, Premium, locked | {title}، بريميوم، مقفل | locked row semantics label (screen reader) | T: same «مميّز» vs «بريميوم». **FIXED** (F02). |
| `freeWorkoutEmptyCellTitle` | No workout at this level yet | لا يوجد تمرين بهذا المستوى بعد | UI-18 empty cell | — |
| `freeWorkoutEmptyCellMessage` | Try another level for this body area. | يمكن تجربة مستوى آخر لمنطقة الجسم هذه. | UI-18 empty cell body | G: «جرّب». **FIXED** (F08). |
| `freeWorkoutEmptyCellAction` | Show {level} | عرض {level} | UI-18 empty cell button | G: «اعرض» imperative button; neutral «عرض …» is the app's button pattern. **FIXED** (F07). |
| `freeWorkoutOfflineTitle` | You're offline | لا يوجد اتصال بالإنترنت | UI-18 offline state title | G: «أنت غير متصل» (masculine pronoun/adjective). **FIXED** (F05), aligned with `error_kind_network` «لا يوجد اتصال». |
| `freeWorkoutOfflineMessage` | Connect to the internet to see the ready workouts. | يلزم اتصال بالإنترنت لعرض التمارين الجاهزة. | UI-18 offline state body | G: «اتصل». **FIXED** (F06). |
| `freeWorkoutErrorTitle` | Couldn't load the workouts | تعذّر تحميل التمارين | UI-18 error state | — |
| `freeWorkoutHistoryChip` | Free workout | تمرين حر | history row chip | T: «تمرين حر» vs «تمرين جاهز» (`coreFixWorkoutFree`) vs «التمارين الجاهزة»; EN also mixes «Free workout» / «Ready-made workout» / «Ready workouts» — and «Free» collides with free-of-charge when some are Premium. Owner glossary decision; the Arabic «حر» is at least unambiguous. |
| `freeWorkoutNotFound` | This workout is no longer available. | هذا التمرين لم يعد متاحًا. | player, free workout no longer published | — |
| `freeWorkoutPlayerMoreWorkouts` | More workouts | تمارين أخرى | free-workout summary button | — |
| `freeWorkoutPlayerHomeResumeBody` | Pick up {title} where you stopped. | متابعة «{title}» من حيث توقفت. | Home resume card body for a free workout | G: «تابع» imperative in body text. **FIXED** (F10). R: OK, the title sits inside «» so a Latin/mixed title keeps its place. |

### Exercise ↔ workouts and schedule labels (SF2b)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `coreFixExerciseCount` | {count, plural, =1{1 exercise} other{{count} exercises}} | {count, plural, =0{بلا حركات} =1{حركة واحدة} =2{حركتان} few{{count} حركات} many{{count} حركة} other{{count} حركة}} | schedule day row «N exercises» | T: «حركة/حركات» for *exercise*, while the preview's `workoutExerciseCount`, the catalogue count and the player («تخطَّ التمرين») say «تمرين». Two words for one concept across screens; owner glossary decision (see §3), not changed. |
| `coreFixWorkoutsWithExercise` | Workouts with this exercise | التمارين التي تحوي هذه الحركة | exercise detail, section title | T: «الحركة» for exercise (see above). |
| `coreFixWorkoutsWithExerciseEmpty` | No workout includes this exercise yet. | لا يوجد تمرين يحوي هذه الحركة بعد. | exercise detail section, empty | T: as above. |
| `coreFixWorkoutsWithExerciseError` | The workouts could not be loaded. | تعذّر تحميل التمارين. | exercise detail section, error | — |
| `coreFixWorkoutInYourProgram` | In your program | ضمن برنامجك | workout row tag | T: EN «program» (US) here vs «programme» (UK) in paywall/FW strings — English inconsistency, not changed (value-only English fixes were reserved for wrong English). |
| `coreFixWorkoutInProgram` | In a program | ضمن برنامج | workout row tag | T: EN «program»/«programme» as above. |
| `coreFixWorkoutFree` | Ready-made workout | تمرين جاهز | workout row tag | T: see `freeWorkoutHistoryChip`. |
| `coreFixWorkoutMinutes` | {minutes, plural, =1{1 min} other{{minutes} min}} | {minutes, plural, =1{دقيقة واحدة} =2{دقيقتان} few{{minutes} دقائق} many{{minutes} دقيقة} other{{minutes} دقيقة}} | workout row / schedule duration | — |

### Reminders (SR6/SR6b, ONB-13, SET reminders)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `reminderNotificationTitle` | Your workout time | موعد تمرينك | OS notification title | — |
| `reminderNotificationBody` | Today's session is ready — a few minutes is enough. | حان وقت جلسة اليوم، وبضع دقائق تكفي. | OS notification body | T: «جلسة اليوم» while the title says «تمرينك»; acceptable (Home uses «جلسة» too) but see §3. |
| `reminderSnoozeAction` | Remind me in 30 min | ذكّرني بعد 30 دقيقة | notification action button | P: Latin «30», per the digits rule. |
| `reminderChannelName` | Workout reminders | تذكيرات التمرين | Android channel name (system settings) | T: plural «تذكيرات التمرين» here vs singular «تذكير التمرين» on the Settings row and list title; minor, not changed (may follow the Figma label). |
| `reminderChannelDescription` | Reminders at the workout times you chose. | تذكيرات في مواعيد التمرين المختارة. | Android channel description | — |
| `reminderSettingsRow` | Workout reminders | تذكير التمرين | Settings hub row | T: singular vs channel plural (see above). |
| `reminderSettingsValueOn` | On | مفعّلة | Settings row value | — |
| `reminderSettingsValueOff` | Off | متوقفة | Settings row value | — |
| `reminderSettingsValueSilenced` | Notifications off | الإشعارات غير مفعّلة | Settings row value | — |
| `reminderListTitle` | Workout reminders | تذكير التمرين | reminders list app bar | T: see `reminderChannelName`. |
| `reminderEmptyTitle` | No reminders yet | لا توجد تذكيرات بعد | list empty state | — |
| `reminderEmptyBody` | A reminder at the time and on the days that suit your training. It arrives around that time and turns off with one tap. | تذكير في الوقت والأيام التي تناسب تدريبك. يصلك قرابة ذلك الوقت، ويمكن إيقافه بلمسة واحدة. | list empty state body | — |
| `reminderAddAction` | Add a reminder | إضافة تذكير | list add button | — |
| `reminderLimitReached` | Up to five reminders can be kept. | يمكن الاحتفاظ بخمسة تذكيرات كحد أقصى. | list notice at 5 | — |
| `reminderNextLabel` | Next: {when} | التالي: {when} | reminder row «next: …» | Q (minor): «التالي» is also the stepper's Next button; «القادم» would disambiguate. Not changed. |
| `reminderNotScheduled` | Not scheduled | غير مجدول | reminder row | — |
| `reminderEveryDay` | Every day | كل يوم | reminder row days | — |
| `reminderListSeparator` | ,  | ،  | weekday list joiner | P: Arabic comma «،» — correct. |
| `reminderDeleteAction` | Delete reminder | حذف التذكير | row delete | — |
| `reminderSwitchSemantics` | Reminder at {time} | تذكير الساعة {time} | row switch semantics | — |
| `reminderLoadErrorTitle` | Reminders couldn't be loaded | تعذّر تحميل التذكيرات | list error | — |
| `reminderLoadErrorBody` | Nothing was changed. Try again. | لم يتغيّر شيء. يمكن إعادة المحاولة. | list error body | — (already neutral; the pattern other fixes follow). |
| `reminderUnreadableNotice` | Saved reminders couldn't be read, so none are scheduled. Adding a reminder replaces them. | تعذّرت قراءة التذكيرات المحفوظة، لذلك لا يوجد تذكير مجدول. إضافة تذكير جديد تستبدلها. | list notice | — |
| `reminderAroundNote` | Reminders arrive around the chosen time, not to the minute. | يصل التذكير قرابة الوقت المختار وليس بالدقيقة. | list footnote | — |
| `reminderOemHelp` | Some phones stop apps in the background, which can delay or block reminders. The phone's battery settings control this. | بعض الهواتف توقف التطبيقات في الخلفية، فقد يتأخر التذكير أو لا يصل. يتحكم في ذلك إعداد البطارية في الهاتف. | list battery help | — |
| `reminderDeniedTitle` | Notifications are off | الإشعارات غير مفعّلة | STATE-04 denied panel | — |
| `reminderDeniedBody` | Your reminders are saved but silent. Notifications can be turned on in the phone's settings. | تذكيراتك محفوظة لكنها صامتة. يمكن تفعيل الإشعارات من إعدادات الجهاز. | denied panel body | — |
| `reminderOpenSettingsAction` | Open notification settings | فتح إعدادات الإشعارات | denied panel button | — |
| `reminderExplainTitle` | A reminder from AZM at the right time | تذكير من عزم في الوقت المناسب | ONB-13 title | — |
| `reminderExplainBody` | One reminder at the time you pick, nothing more, and never a promotion. | تذكير واحد في الوقت المختار، لا أكثر، ومن دون أي عروض. | ONB-13 body | O: «من دون أي عروض» is a standing promise; matches RFC-0002 (reminders never promote). Keep only while that holds. |
| `reminderExplainPointTitle` | Only at the times you choose | فقط في الأوقات المختارة | ONB-13 point | — |
| `reminderExplainPointBody` | No random notifications and no offers. | لا إشعارات عشوائية ولا عروض. | ONB-13 point | O: same promise as above. |
| `reminderExplainPreviewLabel` | Preview of a reminder | معاينة التذكير | ONB-13 preview semantics | — |
| `reminderExplainEnable` | Turn on reminders | تفعيل التذكيرات | ONB-13 primary | — |
| `reminderExplainNotNow` | Not now | ليس الآن | ONB-13 secondary | — |
| `reminderPermissionErrorTitle` | Couldn't ask for permission | تعذّر طلب الإذن | ONB-13 OS-call error | — |
| `reminderPermissionErrorBody` | Nothing was saved. Try again. | لم يُحفظ شيء. يمكن إعادة المحاولة. | ONB-13 OS-call error body | — |
| `reminderEditorNewTitle` | New reminder | تذكير جديد | editor title | — |
| `reminderEditorEditTitle` | Edit reminder | تعديل التذكير | editor title | — |
| `reminderEditorDays` | Training days | أيام التدريب | editor section | — |
| `reminderEditorTime` | Reminder time | وقت التذكير | editor section | — |
| `reminderEditorTimeHint` | A time that fits around prayer times works best. | يُفضَّل وقت يناسب مواعيد الصلاة. | editor hint | — |
| `reminderEditorChangeTime` | Change reminder time, now {time} | تغيير وقت التذكير، الآن {time} | editor time semantics | — |
| `reminderEditorSave` | Save reminder | حفظ التذكير | editor save | — |
| `reminderEditorNoDays` | Choose at least one day. | يلزم اختيار يوم واحد على الأقل. | editor validation | — |
| `reminderEditorDayFull` | {day} already has three reminders. | في يوم {day} ثلاثة تذكيرات بالفعل. | editor validation, 3 reminders on one day | Q: «يوم {day} عليه ثلاثة تذكيرات» is colloquial. **FIXED** (F19). R: OK. |
| `reminderSaveError` | Couldn't save. Try again. | تعذّر الحفظ. يمكن إعادة المحاولة. | editor save error | — |
| `reminderWeekdaySelected` | {day}, selected | {day}، محدد | weekday chip semantics | — |
| `reminderWeekdayNotSelected` | {day}, not selected | {day}، غير محدد | weekday chip semantics | — |
| `reminderOfferTitle` | A reminder for your next workout | تذكير بتمرينك القادم | SR6b summary offer card title | — |
| `reminderOfferBody` | Choose the days and a time, and AZM will remind you. You can change it any time in Settings. | بتحديد الأيام والوقت يذكّرك عزم بالتمرين، ويمكن تغيير ذلك في أي وقت من الإعدادات. | SR6b offer body | — |
| `reminderOfferPickTime` | Pick a time | تحديد الوقت | SR6b offer primary | — |
| `reminderOfferNotNow` | Not now | ليس الآن | SR6b offer dismiss | — |

### Session feedback and quit sheet, non-medical (FB2a, WKO-21)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `feedbackFeelTitle` | How did that feel? | كيف كان التمرين؟ | UI-12 «how did it feel» card title | — |
| `feedbackFeelJustRight` | Just right | مناسب | feel option | — |
| `feedbackFeelTooEasy` | Too easy | سهل جداً | feel option | P: «جداً» tanween-before-alef (see §4). |
| `feedbackSkip` | Skip | تخطّي | feel card and quit sheet Skip | P/Q: «تخطٍّ» (tanween kasra) reads like a typo of the app's «تخطَّ»; the neutral noun «تخطّي» is already the app's form in «تخطّي هذا التمرين؟». **FIXED** (F04). |
| `feedbackFeelThanks` | Thanks — we'll use this to suggest what fits you. | شكراً، سنستخدم إجابتك لاقتراح ما يناسبك. | feel card confirmation | P: «شكراً» (see §4). |
| `feedbackQuitTitle` | Why are you stopping? | لماذا توقفت؟ | quit sheet title | — |
| `feedbackQuitSubtitle` | Optional — it helps us improve your plan | اختياري، ويساعدنا على تحسين خطتك | quit sheet subtitle | P: the only em dash in the Arabic file; sibling FB2a strings already turned the EN dash into «،». **FIXED** (F20). |
| `feedbackQuitJustLooking` | Just looking around | كنت أتصفح فقط | quit option | — |
| `feedbackQuitDontKnowHow` | I don't know how to do the exercises | لا أعرف كيف أؤدي التمارين | quit option | — |
| `feedbackQuitNoTime` | No time right now | ليس لدي وقت الآن | quit option | — |
| `feedbackQuitOther` | Something else | سبب آخر | quit option | — |
| `feedbackDontKnowHowHint` | Next time, tap "Instructions" on any exercise to see how it's done. | في المرة القادمة، يعرض زر «التعليمات» في أي تمرين طريقة أدائه. | quit sheet hint after «don't know how» | G: «اضغط … لترى». **FIXED** (F21); «التعليمات» still names the real `playerInstructionsLabel` button. |
| `feedbackSuggestPreview` | Preview change | عرض التغيير | suggestion card button | — |
| `feedbackSuggestNotNow` | Not now | ليس الآن | suggestion card dismiss | — |
| `feedbackLevelAppliesNext` | Applies from your next workout | يُطبَّق من التمرين القادم | suggestion card / adjust sheet note | — |

### Substitution (SF2c)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `substitutionAction` | Swap exercise | استبدال التمرين | preview row «swap exercise» | T: «التمرين» = exercise (player convention) vs «الحركة» in SF2b strings; see §3. |
| `substitutionSheetTitle` | Choose an alternative | اختر بديلًا | alternatives sheet title | G: «اختر» imperative title (D-022). Not changed. |
| `substitutionSheetBody` | Sets, targets and rest stay as planned. | تبقى المجموعات والأهداف والراحة كما هي في الخطة. | alternatives sheet body | — |
| `substitutionPrescribed` | Planned exercise | التمرين المقرر | alternatives sheet, planned item | — |
| `substitutionInsteadOf` | Instead of {exercise} | بدلًا من {exercise} | preview row after a swap | R: OK. |

### Adjust plan difficulty (FB2b)

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `adjustPlanTitle` | Adjust plan difficulty | تعديل صعوبة الخطة | schedule row / sheet title | — |
| `adjustPlanCurrent` | Current: {level} | الصعوبة الحالية: {level} | schedule row value | — |
| `adjustLevelMuchEasier` | Much easier | أسهل بكثير | sheet option / label | — |
| `adjustLevelLittleEasier` | A little easier | أسهل قليلاً | sheet option / label | P: «قليلاً» (see §4). |
| `adjustLevelAsDesigned` | As designed | كما صُممت | label | — |
| `adjustLevelLittleHarder` | A little harder | أصعب قليلاً | sheet option / label | P: «قليلاً» (see §4). |
| `adjustLevelMuchHarder` | Much harder | أصعب بكثير | sheet option / label | — |
| `adjustBackToOriginal` | Back to the original plan | العودة إلى الخطة الأصلية | sheet option | — |
| `adjustLimitReached` | This is the largest change available | هذا أقصى تعديل متاح | sheet note at ±2 | — |
| `adjustPreviewTitle` | Preview: {level} | معاينة: {level} | preview title | — |
| `adjustColumnExercise` | Exercise | التمرين | preview table header | T: «التمرين» = exercise (see §3). |
| `adjustColumnNow` | Now | الآن | preview table header | — |
| `adjustColumnAfter` | After | بعد التعديل | preview table header | — |
| `adjustTargetSets` | {target} × {sets} | {target} × {sets} | preview cell «target × sets» | R: in RTL the cell reads target first, × , sets — same logical order as EN; OK. |
| `adjustRowSemantics` | {exercise}, now {now}, after {after} | {exercise}، الآن {now}، بعد التعديل {after} | preview row semantics | — |
| `adjustWorkoutDays` | {count, plural, =1{1 day} other{{count} days}} | {count, plural, =1{يوم واحد} =2{يومان} few{{count} أيام} many{{count} يومًا} other{{count} يوم}} | preview count | — |
| `adjustNoteWarmup` | Warm-up and cool-down stay the same. | الإحماء والتهدئة لا تتغير. | preview note | — |
| `adjustNoteCompleted` | Workouts you've completed don't change. | التمارين المكتملة لا تتغير. | preview note | — |
| `adjustAppliesToDays` | {count, plural, =1{Applies to your 1 remaining training day} other{Applies to your {count} remaining training days}} | {count, plural, =1{ينطبق على يوم تدريب واحد متبقٍ} =2{ينطبق على يومَي تدريب متبقيين} few{ينطبق على {count} أيام تدريب متبقية} many{ينطبق على {count} يومًا تدريبيًا متبقيًا} other{ينطبق على {count} يوم تدريب متبقٍ}} | preview note | — |
| `adjustNothingRemaining` | No remaining workouts to change. | لا توجد تمارين متبقية لتعديلها. | preview note | — |
| `adjustApply` | Apply | تطبيق | preview primary | — |
| `adjustCancel` | Cancel | إلغاء | preview secondary | — |
| `adjustOffline` | Connect to the internet to change your plan | يلزم اتصال بالإنترنت لتعديل الخطة | sheet offline state | G: «تحتاج» (2nd-person masculine). **FIXED** (F22). |
| `adjustUpdated` | Your plan was updated | تم تعديل خطتك | snackbar after apply | — |
| `adjustUndo` | Undo | تراجع | snackbar action | — |
| `adjustUndoLast` | Undo last change | التراجع عن آخر تعديل | sheet option | — |
| `adjustedLabel` | {level, select, muchEasier{Adjusted: much easier} littleEasier{Adjusted: a little easier} littleHarder{Adjusted: a little harder} muchHarder{Adjusted: much harder} other{Adjusted}} | {level, select, muchEasier{معدّلة: أسهل بكثير} littleEasier{معدّلة: أسهل قليلاً} littleHarder{معدّلة: أصعب قليلاً} muchHarder{معدّلة: أصعب بكثير} other{معدّلة}} | preview/player label from the snapshot | — |

### Account deletion (SB2, SET-12), non-legal

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `settingsAccountDeleteRowSubtitle` | Delete your account and all of its data | حذف حسابك وكل بياناته | Settings account row subtitle; changed value | — |
| `accountDeletionTitle` | Delete account | حذف الحساب | SET-12 app bar | — |
| `accountDeletionWarningTitle` | Permanent deletion | حذف نهائي | SET-12 warning title | — |
| `accountDeletionScopeTitle` | What is deleted | ما الذي يُحذف | SET-12 scope title | — |
| `accountDeletionAction` | Delete my account | حذف حسابي | SET-12 destructive button | — |
| `accountDeletionChecking` | Checking your connection… | جارٍ التحقق من الاتصال… | SET-12 reachability probe | P: «…» matches the app's ellipsis. |
| `accountDeletionOfflineTitle` | Connect to delete | يلزم اتصال بالإنترنت للحذف | SET-12 offline title | G: «اتصل». **FIXED** (F23). |
| `accountDeletionOfflineBody` | Deleting your account needs an internet connection. Connect, then try again. Nothing has been deleted. | يحتاج حذف الحساب إلى اتصال بالإنترنت. بعد الاتصال يمكن إعادة المحاولة. لم يُحذف شيء. | SET-12 offline body | G: «اتصل ثم حاول». **FIXED** (F24). |
| `accountDeletionDeleting` | Deleting your account… | جارٍ حذف حسابك… | SET-12 in-progress | — |
| `accountDeletionFailedTitle` | Your account was not deleted | لم يُحذف حسابك | SET-12 failed | — |
| `accountDeletionDoneTitle` | Your account was deleted | حُذف حسابك | SET-12 deleted | — |
| `accountDeletionHelp` | Need help? Email {supportEmail}. | تحتاج مساعدة؟ راسلنا على {supportEmail}. | SET-12 support footer | G: «تحتاج … راسلنا» (masculine). **Proposed, not applied:** «للمساعدة يمكن مراسلتنا على {supportEmail}.» — this key is the last value in `app_ar.arb`, adjacent to the tail that parallel sessions append to, so editing it here would conflict with their merges; apply after they land. |

## 7. Needs physio/legal review (not rewritten)

These strings were deliberately **not changed**. Issues are recorded so the reviewers see them; the wording belongs to the physiotherapist (medical/safety) and legal (store terms, deletion, standing commitments).

### 7.1 Medical and safety — needs physio/legal review

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `feedbackFeelTooHard` | Too hard | صعب جداً | feel option «too hard» (feeds difficulty adaptation) | P: «جداً» (§4). Not reviewed for wording; left as is. |
| `feedbackQuitTooHard` | It's too hard | التمرين صعب جداً | quit option «too hard» | Not changed. |
| `feedbackQuitPain` | I felt pain or discomfort | شعرت بألم أو انزعاج | quit option «pain or discomfort»; opens the safety copy | Not changed. |
| `feedbackPainSafety` | Stop exercising now. If the pain is severe or doesn't go away, see a doctor or physiotherapist. | توقف عن التمرين الآن. إذا كان الألم شديداً أو استمر، استشر طبيباً أو أخصائي علاج طبيعي. | safety copy under the pain option (RFC-0004 §C.5; EN description already says «pending physiotherapist and legal review») | G: «توقف … استشر» masculine imperatives — flagged only, **must not be rewritten without physio/legal**. Q: «أخصائي علاج طبيعي» is the common Saudi term; physio to confirm. |
| `feedbackSuggestHarder` | Your last two workouts felt too easy. Make the plan a little harder? | آخر تمرينين كانا سهلين عليك. هل نجعل الخطة أصعب قليلاً؟ | suggestion card after two «too easy» answers (progression advice) | Not changed; progression advice, physio to confirm tone. |
| `feedbackSuggestEasier` | Your last two workouts felt too hard. Make the plan a little easier? | آخر تمرينين كانا صعبين عليك. هل نجعل الخطة أسهل قليلاً؟ | suggestion card after two «too hard» answers | Not changed. |

### 7.2 Store terms, deletion and commitments — needs legal review

| key | English | Arabic | screen/context | issue |
|---|---|---|---|---|
| `paywallAnnualTrialTerms` | {days}-day free trial, then {price} a year. Renews every year until you cancel. | تجربة مجانية لمدة {days} أيام، ثم {price} سنويًا. يتجدد كل سنة حتى تلغيه. | PAY-01 annual trial terms | Q: «لمدة {days} أيام» is correct only for 3–10 days (e.g. 14 → «14 يومًا»); needs an ICU plural on `{days}` (int). Store-terms copy, so **not changed** here; recommend the plural in a legal-approved pass. |
| `paywallAnnualTerms` | {price} a year. Renews every year until you cancel. | {price} سنويًا. يتجدد كل سنة حتى تلغيه. | PAY-01 annual terms | Not changed. |
| `paywallMonthlyTerms` | {price} a month. Renews every month until you cancel. | {price} شهريًا. يتجدد كل شهر حتى تلغيه. | PAY-01 monthly terms | Not changed. |
| `paywallRenewalTerms` | Payment is charged to your Google Play account. The subscription renews automatically unless you cancel at least 24 hours before the period ends. Cancel any time in Google Play. | يُخصم المبلغ من حسابك في Google Play. يتجدد الاشتراك تلقائيًا ما لم تلغه قبل نهاية الفترة بـ 24 ساعة على الأقل. يمكنك الإلغاء في أي وقت من Google Play. | PAY-01 store renewal terms | E: «Google Play» kept in Latin (brand; correct). P: Latin «24». Not changed. |
| `paywallComingSoonBody` | Subscriptions open soon. Nothing is charged today. | الاشتراكات تُفتح قريبًا. لا يُخصم أي مبلغ اليوم. | PAY-01 pre-billing note «nothing is charged» | Not changed. |
| `paywallBenefitFreeStays` | The exercise library, the free programmes and your history stay free | مكتبة التمارين والبرامج المجانية وسجلّك تبقى مجانية | PAY-01 benefit «library, free programmes and history stay free» | O: a standing commitment; legal/owner to confirm. Not changed. |
| `accountDeletionWarningBody` | Your account and all of its data will be deleted from our servers and from this device. This cannot be undone. | سيُحذف حسابك وكل بياناته من خوادمنا ومن هذا الجهاز. لا يمكن التراجع عن ذلك. | SET-12 permanence warning | Not changed. |
| `accountDeletionScopeBody` | Your profile, goals and consents; your programmes and plan changes; every workout, set and answer you logged; any membership; and the reminders and settings saved on this device. | ملفك وأهدافك وموافقاتك؛ برامجك وتعديلات خطتك؛ كل تمرين ومجموعة وإجابة سجّلتها؛ أي عضوية؛ والتذكيرات والإعدادات المحفوظة على هذا الجهاز. | SET-12 what is deleted | Not changed; Arabic «؛» list punctuation is fine. |
| `accountDeletionConfirm` | I understand that my account and its data will be deleted permanently. | أفهم أن حسابي وبياناته ستُحذف نهائيًا. | SET-12 confirmation checkbox | Not changed (first person, gender-neutral). |
| `accountDeletionDoneBody` | Everything we held about you is gone from our servers and from this device. | لم يعد لدينا ولا على هذا الجهاز أي شيء من بياناتك. | SET-12 deleted body | O: «لم يعد لدينا … أي شيء من بياناتك» is absolute; confirm against the retention section of SECURITY_AND_PRIVACY (backups, logs, store records) before release. Not changed. |

## 8. Goldens affected by the fixes (for the coordinator)

Per the golden policy in `.github/workflows/flutter.yml`, goldens are rendered on Windows; this session ran on Linux and **committed no PNG**. The affected set was measured, not guessed: Linux goldens were rendered from the unchanged copy (`flutter test --update-goldens test/golden`), the fixes were applied, and `flutter test test/golden` was re-run against that Linux baseline; exactly these 18 Arabic goldens differed (the other 178 matched). The Linux PNGs were then discarded (`git checkout -- test/golden/goldens`). Regenerate these on Windows (`flutter test --update-goldens <file>`), inspect, and commit them with the merge:

| golden (`frontend/test/golden/goldens/`) | test file | changed by |
|---|---|---|
| `fb2a_quit_ar_100.png` | `fb2a_feedback_golden_test.dart` | F04 Skip, F20 subtitle |
| `fb2a_quit_ar_200.png` | `fb2a_feedback_golden_test.dart` | F04 Skip, F20 subtitle |
| `fw2b_free_workout_list_ar_100.png` | `fw2b_free_workout_golden_test.dart` | F01 badge |
| `fw2b_free_workout_list_ar_200.png` | `fw2b_free_workout_golden_test.dart` | F01 badge |
| `sb2_offline_ar.png` | `sb2_account_deletion_golden_test.dart` | F23/F24 offline state |
| `sd3_exercise_catalog_ar_100.png` | `sd3_training_surfaces_golden_test.dart` | F09 Discover free-workout row subtitle |
| `sd3_exercise_catalog_ar_200.png` | `sd3_training_surfaces_golden_test.dart` | F09 Discover free-workout row subtitle |
| `sd3b_workout_completion_ar_100.png` | `sd3b_workout_player_golden_test.dart` | F04 Skip on the feel card |
| `sd3b_workout_completion_ar_200.png` | `sd3b_workout_player_golden_test.dart` | F04 Skip on the feel card |
| `sf0_dark_exercise_catalog_ar_100.png` | `sf0_dark_surfaces_golden_test.dart` | F09 Discover free-workout row subtitle |
| `sp1_paywall_error_ar.png` | `sp1_paywall_golden_test.dart` | F14 benefit row (and F15 on the error state) |
| `sp1_paywall_guest_ar.png` | `sp1_paywall_golden_test.dart` | F14 benefit row, F17 guest body |
| `sp1_paywall_loading_ar.png` | `sp1_paywall_golden_test.dart` | F14 benefit row (and F15 on the error state) |
| `sp1_paywall_plans_ar.png` | `sp1_paywall_golden_test.dart` | F14 benefit row (and F15 on the error state) |
| `sp1b_offer_home_ar.png` | `sp1b_paywall_offers_golden_test.dart` | F11 button |
| `sp1b_offer_summary_ar.png` | `sp1b_paywall_offers_golden_test.dart` | F11 button, F13 body |
| `sr6b_reminder_offer_ar_100.png` | `sr6b_reminder_offer_golden_test.dart` | F04 Skip on the feel card above the offer |
| `sr6b_reminder_offer_ar_200.png` | `sr6b_reminder_offer_golden_test.dart` | F04 Skip on the feel card above the offer |

Until they are regenerated, the hosted `verify-goldens` (windows-latest) job is expected to fail on exactly these 18.

## 9. Follow-ups proposed

1. Owner: decide the §3 glossary rows (exercise word, free-workout name, store plans word, one *session* word, English *programme*).
2. Owner: D-022 voice (imperatives vs neutral) for CTAs/titles; then one pass over the flagged **G** rows, including the deferred `accountDeletionHelp` once the parallel appends have merged.
3. One normalisation pass for tanween placement (§4), done together with the golden refresh.
4. Physio + legal: §7, including the `{days}` plural in `paywallAnnualTrialTerms` and the absolute claim in `accountDeletionDoneBody`.
