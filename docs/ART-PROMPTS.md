# دليل برومتات توليد الصور بـ Gemini — فجر الأندلس (`Fajr al-Andalus`)

هذا الدليل يحتوي على برومتات احترافية موحّدة الأسلوب لتوليد جميع أصول اللعبة بـ **Gemini Image Generation** (`gemini-nano-banana-3` / `imagen-3` عبر Gemini Developer API) بجودة واقعية سينمائية أندلسية فائقة التفاصيل، مع مطابقة تامة لأسماء الملفات داخل `app/assets/`.

---

## 0. دستور الأسلوب الموحد (`Master Style Suffix`)

أضف هذه الفقرة في نهاية كل برومت (أو كـ `style_suffix` في سكربت التوليد) لضمان أن تبدو كل صور اللعبة وكأنها من استوديو فني واحد:

```text
Style: Ultra-detailed realistic medieval Andalusian (8th–14th century Córdoba & Granada) historical realism, warm golden-hour Mediterranean sunlight, authentic carved limestone, red-and-white horseshoe arches, hammered aged brass, emerald and crimson woven silk, rich PBR material textures, cinematic lighting, museum-grade historical accuracy.
Strict rules: NO text, NO letters, NO numbers, NO Arabic or Latin calligraphy, NO watermarks, NO UI borders, NO logos, NO modern objects, NO cartoon or anime style.
```

> **ملاحظة حجم الملفات للموبايل:** بعد التوليد، اضغط كل صورة إلى `PNG` أو `WebP` بحجم `80–150 KB` قبل وضعها في `app/assets/` للحفاظ على حجم APK خفيف وسرعة تحميل عالية.

---

## 1. الأبطال الأندلسيون (`app/assets/heroes/` — `768×1024` بورتريه)

*(يطابق الأبطال الموجودين: `abd_al_rahman_i.png`، `musa_ibn_nusayr.png`، `abbas_ibn_firnas.png`)*

| الملف | البرومت |
| --- | --- |
| `tariq_ibn_ziyad.png` | `Heroic realistic half-body portrait of Tariq ibn Ziyad, legendary 8th-century Andalusian commander, weathered resolute face, dark beard, wearing ornate steel-and-brass lamellar armor over a deep crimson cloak, hand resting on the hilt of a curved Andalusian sword, standing on a rocky cliff overlooking the Strait of Gibraltar at dawn with wooden ships on the misty sea behind him. Dramatic golden-hour rim light.` + `Master Style Suffix` |
| `al_mansur.png` | `Commanding realistic half-body portrait of Al-Mansur ibn Abi Amir, 10th-century Grand Vizier and strategist of Córdoba, sharp intelligent gaze, groomed dark beard, wearing a richly embroidered dark navy and gold brocade robe over fine chainmail, white-and-gold Andalusian turban, holding a rolled parchment campaign map in the colonnade of Madinat al-Zahra with warm sunbeams.` + `Master Style Suffix` |
| `yusuf_ibn_tashfin.png` | `Stoic realistic half-body portrait of Yusuf ibn Tashfin, noble Almoravid desert commander, dignified mature features, wearing a dark indigo litham veil draped around the lower face and turban, layered leather and burnished iron armor, holding a long spear, standing before sunlit sandstone battlements and palm silhouettes under a warm amber sky.` + `Master Style Suffix` |
| `abd_al_rahman_iii.png` | `Regal realistic half-body portrait of Caliph Abd al-Rahman III of Córdoba, noble poised expression, wearing an imperial ivory-and-gold silk kaftan with intricate geometric brocade, emerald sash, ornate jeweled dagger at the waist, framed by the iconic red-and-white striped horseshoe arches of the Great Mosque of Córdoba bathed in golden sunlight.` + `Master Style Suffix` |
| `ziryab.png` | `Charismatic realistic half-body portrait of Ziryab, famed 9th-century Andalusian polymath and musician, warm confident expression, wearing refined turquoise and saffron silk garments with fine gold trim, holding an intricately inlaid wooden Andalusian oud, standing in a sunlit marble courtyard with orange trees and a softly bubbling fountain behind him.` + `Master Style Suffix` |
| `archer_captain.png` | `Realistic half-body portrait of an Andalusian Frontier Archer Captain (Thughur marksman), focused keen eyes, wearing lightweight quilted olive-and-brown leather brigandine armor, leather bracer, quiver of feathered arrows over his shoulder, holding a composite recurve bow, standing atop a sun-baked mountain watchtower overlooking rugged Sierra passes.` + `Master Style Suffix` |
| `caravan_sheikh.png` | `Realistic half-body portrait of a seasoned Andalusian Caravan Master and merchant leader, wise welcoming expression, silver-streaked beard, wearing layered desert ochre and burgundy robes with fine brass clasps, leather satchel and astrolabe hanging from his belt, standing before a bustling sunlit Andalusian caravanserai courtyard with silk bales and spice sacks.` + `Master Style Suffix` |
| `app/assets/city/emir_avatar.png` | `Prestigious realistic close-up portrait of a young Andalusian Emir, confident noble bearing, wearing a dark emerald and gold-trimmed ceremonial lamellar breastplate, crimson cape fastened with a brass crescent-free geometric clasp, finely wrapped white-and-gold turban, warm glowing lantern and Alhambra marble arch bokeh behind him, centered for circular avatar framing.` + `Master Style Suffix` |

---

## 2. أرضية المدينة الواقعية (`app/assets/city/ground.png` — `2000×1700`)

*(حسب مواصفات `app/assets/city/README.md` بدقة: بدون أي مباني!)*

```text
Top-down 3/4 isometric realistic aerial painting of an EMPTY medieval Andalusian fortified city terrain, aspect ratio 2000x1700, NO buildings inside the city at all.
Layout:
- A grand diamond-shaped fortified sandstone city perimeter wall with corner watch-bastions enclosing open flat terraced marble and warm stone courtyards ready for building placement.
- Exact center plaza at (50% horizontal, 46% vertical): a wide octagonal white-and-terracotta marble ceremonial terrace with subtle geometric inlay, completely empty.
- Bottom south corner at (50% horizontal, 82% vertical): an ornate fortified Andalusian horseshoe-arch main stone gate opening onto a cobblestone approach road.
- Winding crystal-blue Andalusian river (inspired by the Guadalquivir) flowing along the upper-right edge with a gentle sunlit waterfall, stone bridge, cypress trees, and lush orange groves.
- Outside the diamond walls: sunlit Mediterranean rolling hills, fertile flat golden-green agricultural plots, olive terraces, and rocky quarry foothills.
Lighting: crisp warm Mediterranean golden-hour sunlight casting soft consistent shadows to the lower-left. Completely clean terrain with ZERO buildings, ZERO people, ZERO text.
```

---

## 3. المباني الـ 16 الأندلسية (`app/assets/buildings/<type>.png` — `512×512`)

> **قاعدة ثابتة لكل مبنى:** زاوية `isometric 3/4` موحّدة، إضاءة من الأعلى-اليمين، ظل ناعم تحت القاعدة، **خلفية شفافة بالكامل (`isolated on transparent background`)**، والمبنى في منتصف الصورة تماماً.

| الملف | البرومت (أضف `Isometric 3/4 view game building sprite, centered, isolated on pure transparent background, soft ambient occlusion under stone base.` + `Master Style Suffix`) |
| --- | --- |
| `palace.png` | `Grand Andalusian Alcázar Palace inspired by Alhambra & Madinat al-Zahra: multi-tiered warm limestone and carved stucco citadel, central golden-tiled dome, red-and-white horseshoe arch portico, lush courtyard cypresses, emerald banners fluttering gently.` |
| `hero_hall.png` | `Noble Andalusian Hall of Heroes: stately octagonal marble pavilion with red-and-white striped arches, bronze braziers glowing softly at the entrance, ceremonial crimson-and-gold banners, carved geometric relief facade.` |
| `house_of_wisdom.png` | `Andalusian House of Wisdom (Bayt al-Hikma): magnificent domed library and observatory with turquoise ceramic roof tiles, brass armillary sphere on the terrace, arched sunlit galleries filled with scroll shelves.` |
| `barracks.png` | `Medieval Andalusian Military Barracks: sturdy sandstone fortress compound with crenelated parapets, arched courtyard, wooden weapon racks, painted shields, and crimson-gold military pennants.` |
| `drill_ground.png` | `Andalusian Military Drill Ground: wide sandy training arena enclosed by low stone walls, wooden archery targets, spear racks, red-and-white command tent canopy, dust tracks in warm sunlight.` |
| `hospital.png` | `Andalusian Bimaristan (Historical Hospital): peaceful courtyard sanctuary with whitewashed arches, turquoise tiled healing fountain in the center, shaded herb garden, hanging brass lanterns, warm serene atmosphere.` |
| `market.png` | `Bustling Andalusian Souq & Market: vaulted stone archway entrance surrounded by vibrant saffron, crimson, and indigo fabric awnings, spice baskets, copper vessels, woven carpets, and wooden merchant carts.` |
| `warehouse.png` | `Fortified Andalusian Royal Granary & Warehouse: heavy thick-walled limestone storehouse with iron-bound cedar double doors, tiled pitched roof, neatly stacked grain sacks, timber beams, and cut stone blocks beside it.` |
| `forge.png` | `Andalusian Master Smithy & Forge: robust stone workshop with a glowing orange-amber hearth chimney, heavy iron anvil outside, cooling water trough, hanging Damascus blades and brass armor plates.` |
| `embassy.png` | `Andalusian Diplomatic Embassy: elegant two-story Moorish-style palace pavilion with twin horseshoe-arch balconies, ornate fountain courtyard, and colorful silk diplomatic banners representing allied cities.` |
| `watchtower.png` | `Tall Andalusian Stone Watchtower (Atalaya): cylindrical-to-square fortified sandstone beacon tower with narrow arrow slits, wooden lookout balcony, glowing signal brazier at the summit.` |
| `mews.png` | `Royal Andalusian Falconry Mews & Stables (Dar al-Suqur): refined sandstone-and-cedar timber pavilion with arched shaded perches, leather falconry stands, a perched Saker falcon, small courtyard stable awning.` |
| `wall.png` | `Section of Medieval Andalusian Fortified City Wall: thick weathered ochre sandstone rampart with stepped merlons, recessed horseshoe archways, wooden walkway, and iron-studded guard post.` |
| `farm.png` | `Andalusian Irrigated Wheat Farm: golden ripe wheat field crisscrossed by narrow stone acequia irrigation channels, a traditional wooden noria waterwheel turning beside a small terracotta stone farmhouse.` |
| `sawmill.png` | `Andalusian Timber Sawmill: rustic stone-and-cedar open-air lumber workshop beside tall Mediterranean pine and cedar trees, neatly stacked cut planks, timber logs, and a water-powered wooden saw frame.` |
| `quarry.png` | `Andalusian Limestone Quarry: terraced sunlit rocky hillside excavation with carved cream-and-ochre marble blocks, sturdy wooden timber crane winch, chisels, and a loaded stone cart.` |

---

## 4. المعارك وتقارير المعارك والتشكيلات (`app/assets/battle/`)

### 4.1 صور التشكيلات التكتيكية الـ 4 (`512×320` — عرض سينمائي جوي بزاوية 45°)

| الملف | البرومت |
| --- | --- |
| `formation_balanced.png` | `Epic realistic 45-degree aerial tactical battle scene of a medieval Andalusian army in BALANCED formation on sunlit dusty plains: disciplined front line of shielded infantry, archers positioned behind them drawing bows, heavy cavalry flanking both wings, crimson and gold banners flying in golden-hour dust.` + `Master Style Suffix` |
| `formation_shield_wall.png` | `Epic realistic 45-degree aerial tactical battle scene of a medieval Andalusian army in impenetrable SHIELD WALL formation: tightly interlocked round and kite iron-rimmed shields forming a gleaming bronze-and-steel wall, long spears bristling forward like a hedge, archers firing volleys from behind cover.` + `Master Style Suffix` |
| `formation_spearhead.png` | `Epic realistic 45-degree aerial tactical battle scene of a medieval Andalusian army in aggressive SPEARHEAD wedge formation: armored Andalusian heavy cavalry thundering forward in a sharp V-shaped wedge, lances lowered, billowing golden desert dust, infantry charging closely behind the point.` + `Master Style Suffix` |
| `formation_skirmish.png` | `Epic realistic 45-degree aerial tactical battle scene of a medieval Andalusian army in fluid SKIRMISH formation: spread-out swift horse-archers and light infantry darting across rocky Mediterranean hills, loosing arcs of feathered arrows while maneuvering in crescent arcs around the battlefield.` + `Master Style Suffix` |

### 4.2 خلفيات تقارير المعارك (`1024×480` — بانر عريض أعلى تقرير المعركة)

| الملف | البرومت |
| --- | --- |
| `report_victory.png` | `Cinematic wide historical battle aftermath banner — GLORIOUS VICTORY: Andalusian knights raising golden and emerald silk banners atop a sunlit ridge at golden sunset, gleaming armor catching warm sunbeams, shafts of light breaking through dramatic clouds over the valleys of al-Andalus, triumphant heroic atmosphere, no gore.` + `Master Style Suffix` |
| `report_defeat.png` | `Cinematic wide historical battle aftermath banner — SOLEMN DEFEAT: dusk over a windswept Andalusian valley after battle, a weathered crimson banner planted at an angle in the dusty earth, discarded dented shield and broken spear in the foreground, moody amber-and-slate twilight clouds, respectful solemn atmosphere, no gore.` + `Master Style Suffix` |
| `report_draw.png` | `Cinematic wide historical battle banner — STALEMATE DRAW: two medieval Andalusian armies facing each other across a misty dust-veiled plain at twilight, shields raised and spears poised in tense equilibrium, glowing campfires beginning to spark on both horizons under dramatic purple-gold clouds.` + `Master Style Suffix` |

### 4.3 أيقونات/بطاقات أنواع الجنود الـ 3 (`512×512` خلفية شفافة)

| الملف | البرومت |
| --- | --- |
| `troop_infantry.png` | `Realistic full-body medieval Andalusian heavy infantry soldier in dynamic ready stance, pointed conical steel helmet with chainmail aventail, lamellar cuirass, ornate round metal-rimmed shield, curved sword, isolated on transparent background.` + `Master Style Suffix` |
| `troop_cavalry.png` | `Realistic full-body medieval Andalusian heavy knight mounted on a caparisoned Arabian warhorse in dynamic charging pose, gleaming steel-and-brass armor, crimson silk horse barding, raised lance with fluttering pennant, isolated on transparent background.` + `Master Style Suffix` |
| `troop_archers.png` | `Realistic full-body medieval Andalusian composite-bow archer drawing a feathered arrow in poised stance, quilted leather armor, wrapped desert scarf, ornate leather quiver, isolated on transparent background.` + `Master Style Suffix` |

---

## 5. الخريطة العالمية الواقعية (`app/assets/map/`)

### 5.1 خامات أقاليم الخريطة الأربعة (`1024×1024` seamless top-down)
- `region_cordoba.png`: `Seamless top-down satellite-style realistic medieval Andalusian fertile river valley terrain (Córdoba), lush green-gold meadows, winding blue riverbanks, olive groves, dusty dirt trade roads, warm Mediterranean sunlight, zero buildings, tileable.` + `Master Style Suffix`
- `region_mountains.png`: `Seamless top-down realistic rugged Sierra Nevada Andalusian mountain terrain, weathered ochre and slate rocky ridges, pine forests in valleys, winding mountain passes, warm afternoon shadows, zero buildings, tileable.` + `Master Style Suffix`
- `region_coasts.png`: `Seamless top-down realistic Andalusian Mediterranean coastline terrain, turquoise shallow coastal waters meeting golden sandy coves, rocky cliffs, and sun-baked coastal scrub, zero buildings, tileable.` + `Master Style Suffix`
- `region_plains.png`: `Seamless top-down realistic open golden Andalusian plains and steppes, sun-dried ochre grasslands, scattered cypress clusters, ancient caravan trails, warm sunlit clarity, zero buildings, tileable.` + `Master Style Suffix`

### 5.2 عناصر وموارد الخريطة (`256×256` isometric 3/4, transparent background)
- `tile_wheat.png`: `Isometric 3/4 miniature golden wheat harvest field with tied sheaves and stone irrigation ditch, transparent background.`
- `tile_wood.png`: `Isometric 3/4 miniature dense Mediterranean cedar and olive forest grove with stacked cut logs, transparent background.`
- `tile_stone.png`: `Isometric 3/4 miniature sunlit limestone and marble outcrop with carved stone blocks, transparent background.`
- `tile_dinar.png`: `Isometric 3/4 miniature ancient Andalusian silver-and-gold mine entrance with wooden mine supports and gleaming ore cart, transparent background.`
- `tile_bandit_camp.png`: `Isometric 3/4 miniature rugged mountain bandit encampment with tattered dark tents, wooden palisade spikes, and smoky campfire, transparent background.`
- `tile_city_castle.png`: `Isometric 3/4 miniature fortified Andalusian player castle with diamond sandstone walls, central palace dome, and fluttering banner, transparent background.`

### 5.3 الأعداء الـ 7 على الخريطة (`256×256` isometric 3/4, transparent background)
*(مرتبطين بأطقم الحدادة السبعة في `server/config/game/forge.php`)*
1. `enemy_murabitun.png`: `Isometric 3/4 elite desert fortress vanguard camp with indigo banners and armored cavalry patrol, transparent background.`
2. `enemy_muwahhidun.png`: `Isometric 3/4 fortified mountain bastion camp with white-and-gold banners and heavy spearman guards, transparent background.`
3. `enemy_thughur_archers.png`: `Isometric 3/4 hillside wooden watch-fort with archers on battlements and arrow racks, transparent background.`
4. `enemy_fleet.png`: `Isometric 3/4 coastal corsair war-galley moored beside a rocky cove with dark lateen sails, transparent background.`
5. `enemy_caliphs_guard.png`: `Isometric 3/4 royal armored guard pavilion with gleaming brass standards and elite heavy halberdiers, transparent background.`
6. `enemy_zahra_builders.png`: `Isometric 3/4 ancient stoneworks siege-engineer camp with timber scaffolding and marble pillars, transparent background.`
7. `enemy_cordoba_scholars.png`: `Isometric 3/4 ruined desert observatory encampment guarded by armored relic hunters with lanterns and scrolls, transparent background.`

---

## 6. الحيوانات الأندلسية والصيد اليومي (`app/assets/pets/` & `app/assets/hunt/`)

### 6.1 الحيوانات الـ 5 (`512×512` realistic portrait, transparent background)
- `saker_falcon.png`: `Majestic realistic Saker falcon perched proudly on an ornate leather-and-brass Andalusian falconry perch, sharp golden eyes, rich brown-and-cream plumage, tiny braided leather jesses, isolated on transparent background.` + `Master Style Suffix`
- `arabian_horse.png`: `Magnificent realistic purebred white-grey Arabian horse in proud stance, arched neck, flowing mane, adorned with an ornate crimson-and-gold embroidered Andalusian bridle and saddlecloth, isolated on transparent background.` + `Master Style Suffix`
- `saluki.png`: `Graceful realistic desert Saluki sighthound standing alert, sleek golden-cream coat, feathered ears and tail, wearing a fine tooled-leather and brass collar, isolated on transparent background.` + `Master Style Suffix`
- `andalusian_lynx.png`: `Fierce realistic Iberian Andalusian lynx crouched on a sunlit limestone rock, distinctive tufted ears, spotted tawny fur, intense amber eyes, isolated on transparent background.` + `Master Style Suffix`
- `desert_eagle.png`: `Powerful realistic Golden Desert Eagle with wings half-spread on a rocky crag, gleaming bronze-gold nape feathers, fierce gaze, dramatic golden-hour rim light, isolated on transparent background.` + `Master Style Suffix`

### 6.2 طرائد الصيد اليومي (`256×256` side-profile running/flying, transparent background) + خلفية الوادي
- `hunt_valley_bg.png` (`1024×512`): `Realistic wide panoramic landscape of a sunlit Andalusian hunting valley at dawn, golden grass meadows, olive trees, distant Sierra mountains, clear warm sky with soft clouds, no animals, no people.` + `Master Style Suffix`
- `hare.png`: `Realistic Mediterranean wild hare bounding swiftly in side profile, warm sunlit fur, isolated on transparent background.`
- `partridge.png`: `Realistic red-legged Andalusian partridge flying gracefully in side profile, detailed barred feathers, isolated on transparent background.`
- `gazelle.png`: `Realistic slender desert gazelle leaping gracefully in side profile, curved horns, golden-sand coat, isolated on transparent background.`
- `boar.png`: `Realistic wild Iberian boar charging in side profile, coarse dark bristled coat, curved ivory tusks, isolated on transparent background.`
- `white_oryx.png`: `Mythic-looking realistic rare Arabian White Oryx running gracefully in side profile, gleaming snow-white coat, long straight black horns, subtle golden sunlight halo, isolated on transparent background.`

---

## 7. الحاجات الدقيقة جداً (`256×256` أيقونات الحدادة والمواد والأحجار — `app/assets/icons/`)

> **مفتاح الجودة في الأيقونات الصغيرة:** `Macro studio product-photography style, centered ornate medieval Andalusian artifact, dark neutral vignette or transparent background, crisp metallic specular highlights, readable silhouette at 48x48px.`

- **المواد الـ 6 (`materials/`):**
  - `steel`: `Forged Damascus folded steel ingot with swirling wavy watered-steel grain, warm metallic sheen, centered icon.`
  - `leather`: `Rolled cordovan crimson-brown tanned Andalusian leather hide tied with a brass buckle strap, centered icon.`
  - `wood`: `Carved fragrant Atlas cedar wood beam inlaid with tiny mother-of-pearl geometric stars, centered icon.`
  - `silk`: `Folded bolt of shimmering Granada emerald-and-gold brocade silk fabric, centered icon.`
  - `brass`: `Intricately pierced hammered Andalusian brass filigree plate with geometric star patterns, centered icon.`
  - `marble`: `Polished cream-and-gold veined Sierra marble slab with chiseled bevel edges, centered icon.`
- **الأحجار الكريمة الـ 7 (`gems/`):**
  - `ruby_infantry`: `Faceted deep pigeon-blood red ruby gemstone in an octagonal antique brass bezel, glowing inner fire, centered icon.`
  - `emerald_archer`: `Faceted vivid Andalusian green emerald gemstone in a delicate gold-filigree setting, crisp light refraction, centered icon.`
  - `amber_cavalry`: `Polished honey-gold Baltic amber cabochon glowing with warm sunlit translucence, antique bronze rim, centered icon.`
  - `onyx_defense`: `Faceted jet-black onyx shield-cut gemstone with silver geometric edge inlay, dramatic rim light, centered icon.`
  - `topaz_builder`: `Faceted imperial golden-yellow topaz crystal with sharp geometric facets, warm golden sparkle, centered icon.`
  - `sapphire_scholar`: `Faceted deep royal-blue sapphire gemstone with star-like inner gleam in an ornate silver mount, centered icon.`
  - `garnet_trainer`: `Faceted dark crimson-violet garnet gemstone with rich metallic lustre, antique gold bezel, centered icon.`

---

## 8. نصيحة التنفيذ السريع على الكمبيوتر (Batch Script بـ Gemini API)

1. ضع مفتاح `GEMINI_API_KEY` في `server/.env` (موجود في `.gitignore` — لا ترفعه أبداً).
2. ولّد **Batch 1 (الأبطال)** أولاً وقارنهم بـ `abd_al_rahman_i.png` الموجود حالياً لضبط التطابق البصري.
3. ولّد **Batch 2 + 3 (`ground.png` + الـ 16 مبنى)** مع التأكد من إزالة الخلفية (أو استخدام `--background transparent`) وحفظهم مباشرة في `app/assets/buildings/` و `app/assets/city/ground.png`.
4. بعد وضع الصور في `app/assets/`، شغّل `flutter run` (إعادة تشغيل كاملة وليس Hot Reload) لتظهر فوراً في اللعبة.
