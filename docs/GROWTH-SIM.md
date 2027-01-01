# محاكاة النمو — 365 يوم (الليلة الأولى، المرحلة 6)

الأمر: `php artisan game:simulate-growth --markdown`. قراءة بس: ما بيكتب بقاعدة البيانات وما بيغيّر ولا رقم باللعبة. الأرقام تحت طلعت من تشغيل حقيقي للأمر على قاعدة فاضية داخل GitHub Actions (اختبار `SimulateGrowthTest`).

## اللي بيخرب بالأرقام الحالية (قراءة بالتقرير، بدون تنفيذ)

1. **الحجر أول عقبة، وبعدها القمح.** كل اللاعبين الثلاثة أول مورد بيوقفهم هو الحجر من يوم 1، لأن المقلع ما بيفتح إلا على قصر 3 والحديد على قصر 15. من يوم 7–14 بيصير القمح هو اللي بيوقف الكل (كلف البناء + تدريب الجنود). يعني الاقتصاد بيمشي بموجة: حجر، وبعدها قمح للأبد.
2. **القصر بطيء جداً بعد 20.** حتى الدافع (8 دخول باليوم، 97% بناء، 1000 ذهب تسريع باليوم) وصل قصر 21 بعد سنة. نمو الوقت 1.45 وبعد 15 صار 1.852، فالمستويات 22–25 عملياً برّا السنة الأولى. القصر 25 هو شرط كل المباني، فآخر اللعبة مسدودة.
3. **الأبحاث بتوقف عند 103 مستوى.** بعد ما خلصت كل التقنيات المتاحة لمستوى دار الحكمة، ما في إشي جديد يفتح. اللاعب بيقف عند سقف محتوى، مش عند سقف قدرة.
4. **البطل بيوقف عند 44–46.** سقف البطل مربوط بقاعة الأبطال (مستويين لكل مستوى قاعة) والدينار، فالسقف الحقيقي هو القاعة مش البطل. الاقتراح (4 مستويات لكل قاعة) بيحرّك السقف من ~50 لـ100.
5. **الجنود بعيدين عن الهدف.** الدافع وصل 1.58 مليون جندي بعد سنة، والهدف المعروض 5 ملايين T5 = 48 مليون قوة. يعني هدف الجنود بيدّي سنة ونص–سنتين بالوتيرة الحالية.
6. **المباني وصلت 12.6 مليون قوة للدافع** — قريب من حصة 12% (36 مليون) لسا بعيد، بس منحنى 23ب-1 بيكفي إنه ما يسبق الباقي.

## جدول القرار المقترح (بدون تنفيذ)
- زيادة إنتاج الحجر قبل قصر 3، أو فتح المقلع على قصر 2.
- تقليل نمو وقت القصر بعد مستوى 20 (أو زيادة المصادر اللي بتسرّعه).
- مرحلة أبحاث ثانية (10 مستويات لكل تقنية) قبل ما يوصل اللاعب للسقف عند شهر 3–4.
- قاعة الأبطال 4 مستويات لكل مستوى (اقتراح البطل 100).
- هدف الجنود 48 مليون بدّه يا وتيرة تدريب أعلى يا هدف أقل.

---

# Growth simulation (365 days)

Read-only: `php artisan game:simulate-growth --markdown`. No database writes, no rule changes.

## Assumptions (constants in the command, not game rules)
- عادي / normal: entries/day 2, builder duty 45%, research duty 45%, map hours/day 4, gold speedups/day 0
- نشيط / active: entries/day 6, builder duty 85%, research duty 85%, map hours/day 16, gold speedups/day 0
- دافع / spender: entries/day 8, builder duty 97%, research duty 97%, map hours/day 24, gold speedups/day 1000
- Troop share of daily production: 35%.
- One map hour yields one hour of own production (x1).
- Gold buys builder seconds at 60 seconds per gold.

## Where each style stands

| day | style | palace | building power | troops | tier | hero | research levels | first bottleneck |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | normal | 4 | 1,244 | 195 | T1 | 2 | 0 | stone |
| 3 | normal | 10 | 6,956 | 4,049 | T1 | 6 | 0 | stone |
| 7 | normal | 12 | 21,020 | 7,907 | T2 | 14 | 1 | wood |
| 14 | normal | 14 | 75,740 | 17,106 | T3 | 24 | 5 | wood |
| 30 | normal | 15 | 281,820 | 51,037 | T4 | 30 | 20 | wheat |
| 60 | normal | 16 | 734,700 | 111,777 | T4 | 34 | 50 | wheat |
| 90 | normal | 17 | 1,187,200 | 192,807 | T4 | 36 | 80 | wheat |
| 180 | normal | 19 | 2,822,800 | 486,658 | T5 | 40 | 103 | wheat |
| 365 | normal | 21 | 5,961,600 | 893,845 | T5 | 44 | 103 | wheat |
| 1 | active | 4 | 1,332 | 280 | T1 | 2 | 0 | stone |
| 3 | active | 11 | 12,858 | 2,970 | T2 | 12 | 0 | stone |
| 7 | active | 13 | 36,670 | 9,199 | T3 | 20 | 1 | wheat |
| 14 | active | 15 | 144,380 | 26,018 | T3 | 28 | 6 | wheat |
| 30 | active | 16 | 457,960 | 71,203 | T4 | 34 | 22 | wheat |
| 60 | active | 16 | 1,128,700 | 173,479 | T4 | 36 | 52 | wheat |
| 90 | active | 18 | 1,853,800 | 309,979 | T4 | 38 | 82 | wheat |
| 180 | active | 19 | 4,170,000 | 662,719 | T5 | 42 | 103 | wheat |
| 365 | active | 21 | 9,222,000 | 1,332,087 | T5 | 46 | 103 | wheat |
| 1 | spender | 4 | 1,436 | 336 | T1 | 2 | 0 | stone |
| 3 | spender | 12 | 19,886 | 4,556 | T2 | 14 | 0 | stone |
| 7 | spender | 14 | 59,900 | 11,785 | T3 | 22 | 3 | wheat |
| 14 | spender | 15 | 194,220 | 36,391 | T3 | 30 | 8 | wheat |
| 30 | spender | 16 | 593,300 | 87,773 | T4 | 34 | 24 | wheat |
| 60 | spender | 17 | 1,383,400 | 222,510 | T4 | 38 | 54 | wheat |
| 90 | spender | 18 | 2,239,400 | 386,310 | T4 | 40 | 84 | wheat |
| 180 | spender | 20 | 5,220,400 | 720,794 | T5 | 42 | 103 | wheat |
| 365 | spender | 21 | 12,658,000 | 1,576,852 | T5 | 46 | 103 | wheat |

## Suggested curves (arithmetic only, nothing applied)

### 1. Hero level 100

| growth per level | total dinar to 50 | total dinar to 100 |
| --- | --- | --- |
| 1.22 | 14,178,641 | 294,884,295,712 |
| 1.09 | 122,114 | 9,213,253 |
| 1.1 | 174,440 | 20,669,270 |
| 1.11 | 250,171 | 46,449,639 |

### 2. Hero power for 26 heroes at level 100 and 5 stars (target 132,000,000)

| level | legendary | rare | common | 26-hero total at 5 stars |
| --- | --- | --- | --- | --- |
| 10 | 10,154 | 5,077 | 2,538 | 131,997 |
| 25 | 158,654 | 79,327 | 39,663 | 2,062,497 |
| 50 | 1,269,231 | 634,615 | 317,308 | 16,500,000 |
| 75 | 4,283,654 | 2,141,827 | 1,070,913 | 55,687,497 |
| 100 | 10,153,846 | 5,076,923 | 2,538,462 | 132,000,003 |

### 3. Research power (20 techs, 10 more levels each, target 54,000,000)

- Today: 20 techs with base power sum 800.
- Proposed second stage: power(n) = base_power * 1.9^(n-1) for the 10 extra levels, so the stage adds about 4,800 power in total.

### 4. Troop power (5,000,000 T5 at 9.6 each = 48,000,000)

| tier | today | suggested |
| --- | --- | --- |
| T1 | 0.1 | 0.1 |
| T2 | 0.2 | 0.3 |
| T3 | 0.4 | 1 |
| T4 | 0.8 | 3.1 |
| T5 | 1.6 | 9.6 |

### 5. Emir and gear (target 18,000,000)

- Suggested split: emir level 6,000,000 (level 1-25) and gear 12,000,000 (6 slots, quality and gems).

### 6. Target mix at completion

| source | target share | target power |
| --- | --- | --- |
| heroes | 44% | 132,000,000 |
| research | 18% | 54,000,000 |
| troops | 16% | 48,000,000 |
| buildings | 12% | 36,000,000 |
| emir | 6% | 18,000,000 |
| pets | 4% | 12,000,000 |
