# محاكاة النمو — فجر الأندلس (ليلة 2)

> كل جدول بهذا الملف منسوخ حرفياً من مخرجات الأمر نفسه:
> `php artisan game:simulate-growth --markdown`، من دور CI `53223959839` على commit `988a624`.
> ما في رقم مكتوب بإيدي. الأمر للقراءة فقط وما بيكتب شي بقاعدة البيانات، وفيه اختبار بيثبت
> إنه نفس المدخلات بتعطي نفس المخرجات (`tests/Feature/SimulateGrowthReportTest.php`).

## 1. مخرجات الأمر

# Growth simulation (365 days)

Read-only: `php artisan game:simulate-growth --markdown`. No database writes, no rule changes.

## Assumptions (constants in the command, not game rules)
- عادي / normal: entries/day 2, builder duty 45%, research duty 45%, map hours/day 4, gold speedups/day 0, camps/day 2 (level 2)
- نشيط / active: entries/day 6, builder duty 85%, research duty 85%, map hours/day 16, gold speedups/day 0, camps/day 5 (level 3)
- دافع / spender: entries/day 8, builder duty 97%, research duty 97%, map hours/day 24, gold speedups/day 1000, camps/day 5 (level 4)
- Troop share of daily production: 35%.
- One map hour yields one hour of own production (x1).
- Gold buys builder seconds at 60 seconds per gold.

## Where each style stands

Power by source. Buildings, troops, heroes and research are simulated; the emir and
pets are not in this model yet, so they are missing from the total on purpose.

| day | style | palace | buildings | troops | heroes | research | total (4 sources) | soldiers | tier | hero level | research levels | first bottleneck |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | normal | 4 | 1,092 | 19 | 6 | 0 | 1,117 | 195 | T1 | 5 | 0 | stone |
| 3 | normal | 7 | 5,454 | 538 | 1,624 | 0 | 7,616 | 1,796 | T2 | 20 | 0 | stone |
| 7 | normal | 10 | 18,112 | 5,698 | 41,621 | 25 | 65,456 | 5,698 | T3 | 45 | 1 | wood |
| 14 | normal | 13 | 83,400 | 16,314 | 131,544 | 650 | 231,908 | 16,314 | T3 | 60 | 6 | wood |
| 30 | normal | 16 | 285,720 | 172,307 | 204,534 | 2,910 | 665,471 | 55,583 | T4 | 67 | 22 | wood |
| 60 | normal | 18 | 704,600 | 340,060 | 288,242 | 8,585 | 1,341,487 | 109,697 | T4 | 73 | 51 | wheat |
| 90 | normal | 19 | 1,152,000 | 551,455 | 356,803 | 15,165 | 2,075,423 | 177,889 | T4 | 77 | 81 | wheat |
| 180 | normal | 20 | 2,447,200 | 1,365,261 | 481,702 | 21,100 | 4,315,263 | 440,407 | T4 | 83 | 103 | wheat |
| 365 | normal | 22 | 5,485,200 | 9,781,180 | 581,491 | 21,100 | 15,868,971 | 1,018,873 | T5 | 87 | 103 | wheat |
| 1 | active | 4 | 1,092 | 28 | 6 | 0 | 1,126 | 280 | T1 | 5 | 0 | stone |
| 3 | active | 7 | 7,158 | 770 | 8,222 | 0 | 16,150 | 2,568 | T2 | 30 | 0 | stone |
| 7 | active | 11 | 30,120 | 8,225 | 80,088 | 25 | 118,458 | 8,225 | T3 | 53 | 1 | stone |
| 14 | active | 14 | 140,700 | 27,677 | 159,893 | 725 | 328,995 | 27,677 | T3 | 63 | 7 | wood |
| 30 | active | 17 | 455,820 | 231,446 | 243,702 | 3,110 | 934,078 | 74,660 | T4 | 70 | 23 | wood |
| 60 | active | 18 | 963,000 | 508,241 | 356,803 | 9,225 | 1,837,269 | 163,949 | T4 | 77 | 53 | wheat |
| 90 | active | 19 | 1,540,800 | 859,750 | 415,744 | 15,725 | 2,832,019 | 277,339 | T4 | 80 | 83 | wheat |
| 180 | active | 21 | 3,728,400 | 2,202,810 | 581,491 | 21,100 | 6,533,801 | 710,584 | T4 | 87 | 103 | wheat |
| 365 | active | 23 | 8,292,000 | 12,797,817 | 665,942 | 21,100 | 21,776,859 | 1,333,106 | T5 | 90 | 103 | wheat |
| 1 | spender | 4 | 1,092 | 33 | 6 | 0 | 1,131 | 336 | T1 | 5 | 0 | stone |
| 3 | spender | 7 | 9,892 | 718 | 15,231 | 25 | 25,866 | 2,395 | T2 | 35 | 1 | stone |
| 7 | spender | 12 | 50,800 | 10,384 | 107,143 | 400 | 168,727 | 10,384 | T3 | 57 | 4 | stone |
| 14 | spender | 15 | 200,780 | 37,623 | 204,534 | 1,280 | 444,217 | 37,623 | T3 | 67 | 11 | wood |
| 30 | spender | 17 | 584,220 | 281,582 | 288,242 | 3,870 | 1,157,914 | 90,833 | T4 | 73 | 27 | wood |
| 60 | spender | 19 | 1,324,800 | 654,053 | 356,803 | 9,865 | 2,345,521 | 210,985 | T4 | 77 | 57 | wheat |
| 90 | spender | 20 | 2,156,800 | 1,113,005 | 415,744 | 16,445 | 3,701,994 | 359,034 | T4 | 80 | 87 | wheat |
| 180 | spender | 22 | 4,687,200 | 8,659,728 | 581,491 | 21,100 | 13,949,519 | 902,055 | T5 | 87 | 103 | wheat |
| 365 | spender | 23 | 10,128,000 | 15,210,451 | 759,273 | 21,100 | 26,118,824 | 1,584,422 | T5 | 93 | 103 | wheat |

## Hero levels: dinar plus camp books (night 2)

Levels stop at the Hero Hall cap (`level_cap_by_hall`). Books are never sold, so the
camp count is play time, not money.

| style | book xp/day | one hero: day 50 | day 80 | day 100 | five heroes: day 100 | what blocks it |
| --- | --- | --- | --- | --- | --- | --- |
| عادي / normal | 20,000 | 8 | 111 | >365 | >365 | Hero Hall cap |
| نشيط / active | 100,000 | 6 | 75 | >365 | >365 | Hero Hall cap |
| دافع / spender | 200,000 | 5 | 62 | 803 | 803 | Hero Hall cap |

## Suggested curves (arithmetic only, nothing applied)

### 1. Hero level 100 (dinar only, no books)

| growth per level | total dinar to 50 | total dinar to 100 |
| --- | --- | --- |
| 1.1 | 174,440 | 20,669,270 |
| 1.11 | 250,171 | 46,449,639 |
| 1.12 | 359,854 | 104,401,434 |

### 2. Hero power for 26 heroes (config/game/power.php)

One hero at five stars, by rarity, at four levels; the last column is the whole roster.

| level | legendary | rare | common | 26 heroes at 5 stars |
| --- | --- | --- | --- | --- |
| 10 | 1,015 | 508 | 254 | 13,203 |
| 25 | 39,648 | 19,824 | 9,912 | 515,424 |
| 50 | 634,375 | 317,188 | 158,594 | 8,246,883 |
| 75 | 3,211,523 | 1,605,762 | 802,881 | 41,749,807 |
| 100 | 10,150,000 | 5,075,000 | 2,537,500 | 131,950,000 |

### 3. Research power: a curve that actually reaches 54,000,000

- 20 techs, base power sum 800.
- Proposal: the 10 extra levels of each tech are worth base_power × 1236 × 1.35^(n-1).
- That lands the stage on 53,978,750 (target 54,000,000).

| extra level | added by all 20 techs | running total | one tech with base 25 |
| --- | --- | --- | --- |
| 1 | 988,800 | 988,800 | 30,900 |
| 2 | 1,334,880 | 2,323,680 | 41,715 |
| 3 | 1,802,088 | 4,125,768 | 56,315 |
| 4 | 2,432,819 | 6,558,587 | 76,026 |
| 5 | 3,284,305 | 9,842,892 | 102,635 |
| 6 | 4,433,812 | 14,276,704 | 138,557 |
| 7 | 5,985,647 | 20,262,351 | 187,051 |
| 8 | 8,080,623 | 28,342,974 | 252,519 |
| 9 | 10,908,841 | 39,251,815 | 340,901 |
| 10 | 14,726,935 | 53,978,750 | 460,217 |

### 4. Troop power (config/game/power.php troop_tier_power)

| tier | today (troops.php) | displayed (power.php) |
| --- | --- | --- |
| T1 | 0.1 | 0.1 |
| T2 | 0.2 | 0.3 |
| T3 | 0.4 | 1 |
| T4 | 0.8 | 3.1 |
| T5 | 1.6 | 9.6 |

### 5. Emir and gear (config/game/power.php and forge.php)

- Emir level: 6 × (level³ − 1) = 5,999,994 at level 100.
- Gear: 6 slots, eight pieces when the two accessory slots are both filled.
- One piece per quality: grey 25, green 600, blue 6000, purple 45000, gold 280000, red 1500000.
- Eight red pieces = 12,000,000.

### 6. Target mix at completion

| source | target share | target power |
| --- | --- | --- |
| heroes | 44% | 132,000,000 |
| research | 18% | 54,000,000 |
| troops | 16% | 48,000,000 |
| buildings | 12% | 36,000,000 |
| emir | 6% | 18,000,000 |
| pets | 4% | 12,000,000 |


## 2. الجواب على أسئلة المرحلة 8

### ليش اللاعب العادي كان يوصل قصر 10 باليوم الثالث (وكان غلط)

الجواب: الغلط كان بالمحاكاة، مش بأرقام اللعبة. المحاكاة كانت تعتبر القصر جاهز دايماً وتبني
المباني اللي بتقدر عليه بس، وما كانت تفحص شرطين اللعبة الحقيقيين:

- `palace_requires_previous_level`: من قصر 8 لازم يكون السور ومعسكر من المعسكرات على مستوى 7، ومن 16 كمان المخزن على 15.
- `palaceNeededFor`: أي مبنى تاني ما بيطلع فوق مستوى القصر.

صلّحتها بالكود (`upgradeCandidates` صار يفحص الشرطين، وبيعرف يقرأ `any_camp`)، وبعد التصليح
اللاعب العادي بيوصل قصر 7 باليوم الثالث، وقصر 10 باليوم السابع. هاد الرقم الجديد هو الصح.

### منحنى الأبحاث: من آلاف لـ54 مليون

الاقتراح القديم كان مجموعه آلاف، والهدف 54 مليون (18% من 300 مليون). المنحنى الجديد بالجدول
تحت «Research power»: 20 بحث، 10 مستويات إضافية لكل بحث، وقوة المستوى = `base_power × k × 1.35^(n-1)`،
و`k` محسوبة بالكود من الهدف نفسه مش مكتوبة بإيدي. المجموع بيطلع 54 مليون ±1%.

### العتاد: ثماني قطع، مش ست

الأمير عنده 6 خانات، بس خانة الإكسسوار بتاخد قطعتين، فالمكتمل 8 قطع. 8 قطع حمراء = 12 مليون،
والقوة لكل قطعة بجدول العتاد.

### ساحات التدريب على الخريطة: كم خبرة باليوم؟

من الجدول: النشيط بيجيب 100,000 خبرة باليوم من كتب المعسكرات، وبيوصل بطل واحد لمستوى 80 باليوم 75،
وما بيوصل 100 خلال سنة لأن سقف قاعة الأبطال هو اللي بيوقفه مش الخبرة.

المطلوب: أول بطل يوصل 100 خلال 120 يوم للنشيط. مجموع الخبرة للطريق كامل (نمو 1.10) ≈ 20.6 مليون.
- من الكتب: 100,000 × 120 = 12 مليون.
- الناقص: ≈ 8.6 مليون على 120 يوم ≈ **72,000 خبرة باليوم** من ساحات التدريب.

يعني ساحة تدريب لازم تعطي النشيط حوالي 72 ألف خبرة باليوم (تقريباً 3.6 كتب متوسطة باليوم)،
وهاد اقتراح بس، ما انطبق ولا انحط بأي ملف أرقام.

## 3. شو لسا مش بالمحاكاة

- **الأمير والعتاد والحيوانات**: ما إلهم نمو بالمحاكاة، فمش داخلين بمجموع القوة بالجدول. القوة
  المعروضة بالسيرفر بتحسبهم (`power.php`)، بس المحاكاة ما بتعرف شو الأمير بيعمل كل يوم.
- **ساحات التدريب**: أرقامها لسا مش باللعبة، فالمحاكاة ما بتقرأها.
- **الأبحاث**: القوة محسوبة، بس منحنى الـ54 مليون اقتراح، مش مطبق.
