import 'package:flutter/widgets.dart';

/// Rounding mode for compact resource/cost display:
/// balances round down ([floor]), costs round up ([ceil]).
enum CompactRounding { floor, ceil }

/// App texts, Arabic first. Use: `AppStrings.of(context).login`.
///
/// Kept as plain Dart maps for milestone 1 so the project builds with no
/// code generation; can move to ARB files later without touching screens.
class AppStrings {
  const AppStrings(this.locale);

  final Locale locale;

  static const supportedLocales = [Locale('ar'), Locale('en')];

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ??
      const AppStrings(Locale('ar'));

  static const LocalizationsDelegate<AppStrings> delegate =
      _AppStringsDelegate();

  /// Every text of one language, for the strings audit test only.
  @visibleForTesting
  static Map<String, String> rawValues(String code) =>
      Map.unmodifiable(_values[code] ?? const {});

  static const Map<String, Map<String, String>> _values = {
    'ar': {
      'app_title': 'فجر الأندلس',
      'tagline': 'ابنِ مدينتك، اجمع أبطالك، واصنع مجد الأندلس',
      'login': 'تسجيل الدخول',
      'register': 'حساب جديد',
      'logout': 'تسجيل الخروج',
      'logout_confirm': 'بدك تطلع من حسابك؟ مدينتك بتضل زي ما هي، وبترجعلها لما تسجّل دخولك.',
      'email': 'البريد الإلكتروني',
      'password': 'كلمة المرور',
      'player_name': 'اسم الأمير',
      'city_name': 'اسم المدينة (اختياري)',
      'have_account': 'عندي حساب، سجّل دخولي',
      'no_account': 'ما عندي حساب، أنشئ حساباً جديداً',
      'required': 'هذا الحقل مطلوب',
      'invalid_email': 'البريد غير صحيح',
      'password_short': 'كلمة المرور 8 أحرف على الأقل',
      'name_length': 'الاسم من 3 إلى 20 حرفاً',
      'error_network': 'تعذّر الاتصال بالخادم. تحقّق من الإنترنت وحاول مجدداً.',
      'error_unknown': 'حدث خطأ غير متوقّع. حاول مجدداً.',
      'err_action_not_helpable': 'ما بينفع تساعد بهذا الطلب.',
      'err_action_not_pending': 'هذا الطلب مش قيد التنفيذ.',
      'err_already_arrived': 'القوات وصلت أصلاً.',
      'err_already_unlocked': 'مفتوح أصلاً.',
      'err_cannot_help_self': 'ما بتقدر تساعد حالك.',
      'err_cannot_kick_leader': 'ما بتقدر تشيل قائد التحالف.',
      'err_fake_billing_forbidden_in_production': 'الدفع الوهمي ممنوع على السيرفر الحقيقي.',
      'err_favorites_full': 'قائمة المفضلة مليانة.',
      'err_google_play_auth_failed': 'فشل التحقق من Google Play. جرّب مرة ثانية.',
      'err_invalid_count': 'العدد غير صحيح.',
      'err_invalid_donation_resource': 'هذا المورد ما بينفع للتبرع.',
      'err_invalid_emblem': 'الشعار غير صحيح.',
      'err_invalid_item': 'الغرض هذا مش كتاب تدريب.',
      'err_mail_starred': 'الرسالة المفضلة ما بتنحذف. شيل النجمة أول.',
      'err_already_friends': 'إنتو أصحاب من قبل.',
      'err_request_pending': 'في طلب معلّق بينكم.',
      'err_too_many_requests': 'طلباتك المعلّقة كتير.',
      'err_friend_list_full': 'قائمة الأصدقاء مليانة.',
      'err_no_request': 'ما في طلب.',
      'err_own_request': 'هاد الطلب إلك إنت.',
      'err_not_friends': 'إنتو مش أصحاب.',
      'err_invalid_policy': 'خيار مش معروف.',
      'err_invalid_message': 'الرسالة فاضية أو طويلة كتير.',
      'err_cannot_message': 'هاي اللاعب ما بيقدر يستقبل رسالتك.',
      'err_message_rate_limited': 'رسايل كتير بسرعة. مهّل شوي.',
      'err_self_target': 'هاي مدينتك إنت.',
      'err_city_not_found': 'ما في مدينة بهذا الاسم بمملكتك.',
      'err_blocked': 'هاي اللاعب ما بينضاف.',
      'err_mail_star_limit': 'وصلت حد الرسائل المفضلة.',
      'err_mail_not_yours': 'هاي الرسالة مش إلك.',
      'err_mail_not_a_report': 'هاي الرسالة ما فيها تقرير معركة.',
      'err_no_alliance': 'انضم لحلف أول.',
      'err_not_in_alliance': 'أنت لست في حلف.',
      'err_message_not_in_alliance': 'هاي الرسالة مش بحلفك.',
      'err_report_gone': 'تقرير المعركة هذا ما عاد موجود.',
      'err_report_already_shared': 'هذا التقرير منشور بالدردشة من قبل.',
      'err_share_rate_limited': 'شاركت كتير. جرّب بعد شوي.',
      'err_not_a_share': 'هاي الرسالة ما بتحمل تقرير.',
      'err_invalid_item_quantity': 'كمية الغرض غير صحيحة.',
      'err_invalid_join_mode': 'طريقة الانضمام غير صحيحة.',
      'err_invalid_moderation_action': 'الإجراء غير صحيح.',
      'err_invalid_preset_slot': 'خانة التشكيلة غير صحيحة.',
      'err_invalid_purpose': 'الغرض غير صحيح.',
      'err_invalid_rank': 'الرتبة غير صحيحة.',
      'err_invalid_report_reason': 'سبب الإبلاغ غير صحيح.',
      'err_invalid_report_target': 'الهدف المُبلَّغ عنه غير صحيح.',
      'err_invalid_request': 'الطلب غير صحيح.',
      'err_invalid_slot': 'الخانة غير صحيحة.',
      'err_invalid_socket': 'مكان تركيب الجوهرة غير صحيح.',
      'err_invalid_target_type': 'نوع الهدف غير صحيح.',
      'err_invalid_troop_count': 'عدد الجنود غير صحيح.',
      'err_invalid_troop_tier': 'رتبة الجندي غير صحيحة.',
      'err_invalid_troop_type': 'نوع الجندي غير صحيح.',
      'err_no_shots_submitted': 'ما في لقطات مرفوعة.',
      'err_not_enough_items': 'ما عندك غرض كفاية.',
      'err_out_of_bounds': 'هذا المكان برّا الخريطة.',
      'err_target_not_found': 'الهدف مش موجود.',
      'err_tutorial_already_completed': 'خلصت التدريب أصلاً.',
      'err_unknown_achievement': 'الإنجاز غير معروف.',
      'err_unknown_alliance_tech': 'تقنية التحالف غير معروفة.',
      'err_unknown_banner': 'الراية غير معروفة.',
      'err_unknown_chest': 'الصندوق غير معروف.',
      'err_unknown_event': 'الحدث غير معروف.',
      'err_unknown_formation': 'التشكيلة غير معروفة.',
      'err_unknown_gem': 'الجوهرة غير معروفة.',
      'err_unknown_hero': 'البطل غير معروف.',
      'err_unknown_item': 'الغرض غير معروف.',
      'err_unknown_material': 'المادة غير معروفة.',
      'err_unknown_milestone': 'المحطة غير معروفة.',
      'err_unknown_pet': 'الحيوان غير معروف.',
      'err_unknown_preset': 'القالب غير معروف.',
      'err_unknown_product': 'المنتج غير معروف.',
      'err_unknown_quality': 'الجودة غير معروفة.',
      'err_unknown_set': 'الطقم غير معروف.',
      'err_unknown_shield': 'الدرع غير معروف.',
      'err_unknown_shop_item': 'غرض المتجر غير معروف.',
      'err_unknown_skill': 'المهارة غير معروفة.',
      'err_unknown_slot': 'الخانة غير معروفة.',
      'err_unknown_starter_quest': 'مهمة البداية غير معروفة.',
      'err_unknown_tier': 'الرتبة غير معروفة.',
      'err_unknown_title': 'اللقب غير معروف.',
      'err_unknown_troop': 'الجندي غير معروف.',
      'err_unknown_tutorial_step': 'خطوة التدريب غير معروفة.',
      'err_unknown_type': 'النوع غير معروف.',
      'error_no_kingdom': 'لا توجد مملكة مفتوحة الآن. حاول لاحقاً.',
      'retry': 'إعادة المحاولة',
      'my_city': 'مدينتي',
      'power': 'القوة',
      'power_breakdown': 'تفصيل القوة',
      'power_breakdown_note': 'جنودك اللي برّا المدينة أو بالترقية محسوبين. الجرحى بينحسبوا لما يتعالجوا.',
      'power_part_buildings': 'المباني',
      'power_part_troops': 'الجنود',
      'power_part_research': 'الأبحاث',
      'power_part_heroes': 'الأبطال',
      'power_part_emir': 'الأمير وعتاده',
      'power_part_pets': 'الحيوانات',
      'hero_books': 'كتب التدريب',
      'bag_tab_hero_book': 'كتب التدريب',
      'bag_use_hero_book': 'استعمال',
      'hero_books_hint': 'بتيجي من معسكرات الغزاة الكبيرة',
      'hero_books_max': 'الأقصى',
      'hero_books_use': 'استعمال',
      'hero_books_result': 'المستوى {from} ← {to}',
      'hero_books_power': 'القوة {from} ← {to}',
      'hero_xp': 'الخبرة',
      'emir_info': 'معلومات الأمير',
      'emir_info_power': 'القوة',
      'emir_info_record': 'سجل المعارك',
      'emir_info_economy': 'الاقتصاد',
      'emir_info_military': 'الخصائص العسكرية',
      'emir_no_battles': 'لسا ما خضت ولا معركة',
      'emir_open_power': 'تفصيل القوة',
      'emir_open_bonuses': 'تفصيل البونص',
      'record_attack_wins': 'انتصارات هجومية',
      'record_attack_losses': 'خسائر هجومية',
      'record_defense_wins': 'انتصارات دفاعية',
      'record_defense_losses': 'خسائر دفاعية',
      'record_pve_wins': 'انتصارات على المعسكرات',
      'record_pve_losses': 'خسائر ضد المعسكرات',
      'record_win_rate': 'نسبة الفوز',
      'palace_milestones': 'محطات القصر',
      'milestone_kind_building': 'مبنى جديد',
      'milestone_kind_plot': 'أرض جديدة',
      'milestone_kind_builder': 'بنّاء إضافي',
      'milestone_kind_requires': 'شرط ترقية',
      'milestone_levels_left': 'باقي {n} مستوى',
      'milestone_reached': 'وصلت',
      'milestone_any_camp': 'أي معسكر',
      'building_levels': 'كل المستويات',
      'levels_my_level': 'مستواي',
      'levels_cost': 'الكلفة',
      'eff_production_per_hour': 'الإنتاج بالساعة',
      'eff_capacity': 'سعة المخزن',
      'eff_protected': 'المحمي من النهب',
      'eff_training_batch_cap': 'دفعة التدريب',
      'eff_training_speed': 'سرعة التدريب',
      'eff_top_tier': 'أعلى رتبة',
      'eff_hospital_capacity': 'سعة دار الشفاء',
      'eff_march_cap': 'سعة المسير',
      'eff_reinforcement_capacity': 'سعة التعزيز',
      'eff_defense_line_cap': 'سعة خط الدفاع',
      'eff_hero_level_cap': 'أعلى مستوى بطل',
      'eff_research_unlocked': 'أبحاث مفتوحة',
      'palace_level': 'مستوى القصر',
      'kingdom': 'المملكة',
      'coordinates': 'الإحداثيات',
      'buildings': 'المباني',
      'level': 'مستوى',
      'level_short': 'م',
      'per_hour': '/س',
      'plot': 'قطعة',
      'gold': 'ذهب',
      'res_wheat': 'قمح',
      'res_wood': 'خشب',
      'res_stone': 'حجر',
      'res_dinar': 'دينار',
      'res_iron': 'حديد',
      'b_palace': 'القصر',
      'b_farm': 'المزرعة',
      'b_sawmill': 'المنشرة',
      'b_quarry': 'المحجر',
      'b_iron_mine': 'منجم الحديد',
      'b_market': 'السوق',
      'b_warehouse': 'المخزن',
      'b_barracks': 'الثكنة',
      'b_infantry_camp': 'معسكر المشاة',
      'b_archery_camp': 'معسكر الرماة',
      'b_cavalry_camp': 'معسكر الفرسان',
      'b_siege_workshop': 'ورشة الحصار',
      'b_any_camp': 'أي معسكر',
      'b_drill_ground': 'ساحة التدريب',
      'b_hospital': 'دار الشفاء',
      'b_house_of_wisdom': 'بيت الحكمة',
      'b_wall': 'السور',
      'b_hero_hall': 'دار الأبطال',
      'b_forge': 'دار الصناعة',
      'b_embassy': 'دار السفراء',
      'b_watchtower': 'برج المراقبة',
      'b_mews': 'دار الصقور',
      'upgrade': 'ترقية',
      'build': 'بناء',
      'upgrade_to': 'ترقية إلى المستوى {n}',
      'build_title': 'بناء {n}',
      'cost': 'التكلفة',
      'duration': 'المدة',
      'power_gain': 'القوة',
      'production': 'الإنتاج',
      'max_level': 'وصل هذا المبنى لأعلى مستوى',
      'needs_palace': 'يحتاج القصر مستوى {n}',
      'needs_building': 'يحتاج {b} مستوى {n}',
      'warehouse_capacity': 'سعة المخزن',
      'warehouse_protected': 'الحماية من النهب',
      'warehouse_wheat_note': 'جيشك ما بياكل القمح المحمي.',
      'warehouse_after_upgrade': 'بعد الترقية',
      'production_paused_over_capacity': 'الإنتاج متوقف حتى تصرف',
      'exact_balance': 'الرصيد الحالي',
      'exact_cost': 'التكلفة المطلوبة',
      'thousand_short': 'ألف',
      'million_short': 'مليون',
      'billion_short': 'مليار',
      'builders_busy': 'البنّاؤون مشغولون بمبنى آخر',
      'builders_idle': 'البنّاؤون جاهزون',
      'builders': 'البنّاؤون',
      'builder_slot_n': 'البنّاء {n}',
      'builder_idle_short': 'جاهز',
      'second_builder_locked': 'يُفتح عند القصر {n}',
      'second_builder_unlocked': 'تهانينا! فُتح البنّاء الثاني الدائم في مدينتك.',
      'speedup_short': 'تسريع',
      'details_short': 'تفاصيل',
      'radial_train': 'تدريب',
      'radial_heal': 'علاج',
      'radial_forge': 'حدادة',
      'radial_hunt': 'صيد',
      'radial_reinforce': 'تعزيز',
      'finish_free': 'إنهاء مجاني',
      'spend_gold_title': 'تأكيد صرف الذهب',
      'spend_gold_confirm': 'ادفع',
      'spend_gold_price': 'السعر',
      'spend_gold_after': 'الرصيد بعد الصرف',
      'spend_gold_finish': 'إنهاء {n} الآن؟',
      'spend_gold_train': 'إنهاء التدريب الآن؟',
      'spend_gold_heal': 'إنهاء العلاج الآن؟',
      'spend_gold_repair': 'إنهاء الإصلاح الآن؟',
      'spend_gold_shield': 'شراء {n} وتفعيله الآن؟',
      'spend_gold_loadout': 'فتح مكان جديد للأطقم الجاهزة؟',
      'finish_gold': 'إنهاء الآن · {n} ذهب',
      'under_construction': 'قيد البناء',
      'upgrading': 'جارٍ الترقية',
      'locked': 'مقفل',
      'opens_at_palace': 'يفتح مع القصر {n}',
      'empty_plot': 'قطعة فارغة',
      'empty_slot': 'أرض فارغة',
      'choose_building': 'اختر ما تبنيه هنا',
      'not_enough': 'الموارد لا تكفي',
      'city_info': 'معلومات المدينة',
      'tap_hint': 'اضغط على أي مبنى لترقيته',
      'desc_palace': 'قلب المدينة. كل المباني تتبع مستواه.',
      'desc_farm': 'تنتج القمح لإطعام الجيش.',
      'desc_sawmill': 'تنتج الخشب للبناء.',
      'desc_quarry': 'ينتج الحجر للأسوار والمباني الكبيرة.',
      'desc_iron_mine': 'ينتج الحديد للمباني العالية والأبحاث العميقة.',
      'desc_market': 'ينتج الدينار ويفتح التجارة.',
      'desc_warehouse': 'يرفع سعة تخزين الموارد.',
      'desc_barracks': 'تدريب الجنود.',
      'desc_drill_ground': 'يرفع عدد الجنود في كل مسيرة.',
      'desc_hospital': 'يعالج الجرحى بعد المعارك.',
      'desc_house_of_wisdom': 'الأبحاث والعلوم.',
      'desc_wall': 'يحمي المدينة من الهجمات.',
      'desc_hero_hall': 'استدعاء الأبطال وتطويرهم.',
      'desc_forge': 'صناعة عتاد الأمير.',
      'desc_embassy': 'مساعدة الحلفاء وتعزيزاتهم.',
      'desc_watchtower': 'يكشف الجيوش القادمة.',
      'desc_mews': 'تربية الصقور للصيد.',
      'err_not_enough_resources': 'الموارد لا تكفي لهذه الترقية.',
      'err_builder_busy': 'البنّاؤون مشغولون. انتظر أو سرّع المبنى الحالي.',
      'err_already_upgrading': 'هذا المبنى قيد الترقية.',
      'err_palace_too_low': 'ارفع مستوى القصر أولاً.',
      'err_max_level': 'وصل المبنى لأعلى مستوى.',
      'err_locked': 'هذا المبنى يُفتح مع مستوى قصر أعلى.',
      'err_plot_locked': 'هذه القطعة تُفتح مع مستوى قصر أعلى.',
      'err_plot_taken': 'هذه القطعة مستخدمة.',
      'err_plot_reserved': 'هذه القطعة مخصّصة لمنجم الحديد فقط.',
      'err_wrong_plot': 'لا يمكن بناء هذا المبنى إلا في قطعته المخصّصة.',
      'err_missing_prerequisite_building': 'يجب ترقية المباني المطلوبة أولاً.',
      'err_plot_required': 'اختر قطعة فارغة خارج السور.',
      'err_already_built': 'هذا المبنى موجود في المدينة.',
      'err_not_free_yet': 'الإنهاء المجاني متاح في آخر 3 دقائق.',
      'err_not_enough_gold': 'الذهب لا يكفي.',
      'err_action_done': 'انتهى هذا المؤقّت.',
      'menu_heroes': 'الأبطال',
      'menu_army': 'الجيش',
      'menu_map': 'الخريطة',
      'menu_alliance': 'الحلف',
      'menu_bag': 'الحقيبة',
      'menu_gifts': 'الهدايا',
      'menu_tasks': 'المهام',
      'menu_events': 'الأحداث',
      'side_menu_show': 'إظهار الأزرار الجانبية',
      'side_menu_hide': 'إخفاء الأزرار الجانبية',
      'menu_shop': 'المتجر',
      'coming_soon': 'قريباً',
      'troop_infantry': 'مشاة',
      'troop_archer': 'رماة',
      'troop_cavalry': 'فرسان',
      'troop_siege': 'آلات الحصار',
      'siege_t1': 'منجنيق',
      'siege_t2': 'العرّادة',
      'siege_t3': 'المنجنيق الخفيف',
      'siege_t4': 'المنجنيق الثقيل',
      'siege_t5': 'برج الحصار',
      'siege_tab': 'الحصار',
      'repair_siege': 'إصلاح',
      'repairing_in_progress': 'جارٍ الإصلاح',
      'damaged_siege': 'معطوب',
      'needs_siege_research': 'يتطلب بحث «هندسة الحصار» مستوى 1 في بيت الحكمة.',
      'siege_outside_triangle':
          'خارج مثلث الأنواع · قوية ضد الأسوار وتحتاج خطاً أمامياً',
      'siege_ratio_label': 'نسبة آلات الحصار: {n}%',
      'siege_optimal_hint': 'النسبة المثالية للحصار 20–25%',
      'err_research_required': 'يتطلب إكمال البحث المطلوب أولاً.',
      'army_overview': 'الجيش',
      'tab_train': 'تدريب',
      'tab_heal': 'علاج',
      'train_troops': 'تدريب الجنود',
      'heal_troops': 'علاج الجرحى',
      'upgrade_required': 'المطلوب',
      'you_own_short': 'عندك {n}',
      'total_troops': 'إجمالي الجنود',
      'wounded_troops': 'الجرحى',
      'upkeep': 'الإعالة',
      'hungry_badge': 'المدينة جائعة',
      'hungry_warning': 'نفد القمح! لا يمكن التدريب، والهجوم أضعف بـ 20%.',
      'tier': 'رتبة',
      'count': 'العدد',
      'max': 'أقصى',
      'enter_count': 'اكتب العدد',
      'per_soldier': 'الجندي الواحد',
      'per_machine': 'الآلة الواحدة',
      'seconds_short': '{n} ث',
      'training_in_progress': 'جارٍ التدريب',
      'healing_in_progress': 'جارٍ العلاج',
      'no_troops_yet': 'لا يوجد جنود بعد. ابدأ التدريب من الثكنة.',
      'no_wounded': 'لا يوجد جرحى حالياً.',
      'beats': 'قوي ضد',
      'weak_to': 'ضعيف ضد',
      'needs_barracks': 'يحتاج المعسكر مستوى {n}',
      'needs_camp': 'يحتاج {b} مستوى {n}',
      'needs_hospital': 'ابنِ دار الشفاء أولاً لعلاج الجرحى.',
      'hospital_capacity': 'سعة دار الشفاء',
      'batch_cap': 'الحد الأقصى للدفعة',
      'camp_speed_bonus': 'ميزة المعسكر: سرعة التدريب',
      'troop_mode_train': 'تدريب',
      'troop_mode_upgrade': 'ترقية الجنود',
      'upgrade_troops_btn': 'ترقية الجنود',
      'upgrading_troops': 'جاري ترقية الجنود',
      'upgrade_from_tier': 'من الرتبة',
      'upgrade_cost_diff_hint': 'التكلفة فرق السعر فقط وبوقت أسرع من تدريب جديد',
      'no_lower_tier_troops': 'لا يوجد جنود سليمون من رتبة أقل لترقيتهم الآن.',
      'stat_attack': 'الهجوم',
      'stat_defense': 'الدفاع',
      'stat_hp': 'الحيوية',
      'stat_load': 'سعة الغنائم',
      'stat_power': 'القوة',
      'demolish': 'هدم',
      'demolishing': 'جاري الهدم',
      'demolish_confirm_title': 'تأكيد هدم المبنى',
      'demolish_confirm_level': 'سيُخفض مستوى {b} إلى {n} خلال {t}.',
      'demolish_confirm_remove': 'سيُزال {b} بالكامل من القطعة خلال {t}.',
      'demolish_refund_label': 'الاسترداد عند الانتهاء',
      'demolish_no_refund': 'بدون استرداد موارد لمباني الموارد.',
      'err_protected_building': 'لا يمكن هدم هذا المبنى الأساسي.',
      'err_building_busy': 'لا يمكن هدم المبنى أثناء عمله أو وجود جرحى فيه.',
      'err_required_by_palace': 'هذا المعسكر مطلوب لمستوى القصر الحالي ولا يمكن هدمه.',
      'err_not_built': 'المبنى لم يكتمل بناؤه بعد.',
      'err_invalid_upgrade_tier': 'اختر رتبة أعلى من الرتبة الحالية.',
      'err_city_hungry': 'القمح فارغ! اجمع قمحاً قبل تدريب جنود جدد.',
      'err_no_barracks': 'ابنِ المعسكر أولاً.',
      'err_barracks_too_low': 'ارفع مستوى المعسكر أولاً لفتح هذه الرتبة.',
      'err_batch_too_large': 'العدد أكبر من سعة الدفعة الحالية.',
      'err_training_busy': 'هذا المعسكر مشغول بدفعة حالياً.',
      'err_no_hospital': 'ابنِ دار الشفاء أولاً.',
      'err_healing_busy': 'دار الشفاء مشغولة بعلاج دفعة حالياً.',
      'err_not_enough_wounded': 'عدد الجرحى غير كافٍ.',
      'research_tree': 'الأبحاث',
      'start_research': 'بدء البحث',
      'researching': 'جارٍ البحث',
      'research_busy': 'يوجد بحث قيد التنفيذ حالياً',
      'needs_house': 'يحتاج بيت الحكمة مستوى {n}',
      'requires_tech': 'يتطلب بحثاً سابقاً',
      'research_max': 'وصل هذا البحث لأعلى مستوى',
      'branch_economy': 'الاقتصاد',
      'branch_city': 'العمران',
      'branch_military': 'الحرب',
      'branch_defense': 'الدفاع',
      'branch_siege': 'الحصار',
      'tech_agriculture': 'الزراعة المتقدمة',
      'tech_forestry': 'قطع الأخشاب',
      'tech_storage': 'توسعة المخازن',
      'tech_masonry': 'نحت الحجارة',
      'tech_commerce': 'التجارة الأندلسية',
      'tech_architecture': 'الهندسة المعمارية',
      'tech_scholarship': 'مناهج البحث',
      'tech_logistics': 'الإمداد والتدريب',
      'tech_medicine': 'الطب الأندلسي',
      'tech_infantry_tactics': 'تكتيكات المشاة',
      'tech_archery_drills': 'رماية السهام',
      'tech_cavalry_charge': 'كرّ الفرسان',
      'tech_war_command': 'قيادة الجيوش',
      'tech_fortification': 'تحصين الأسوار',
      'tech_iron_shields': 'الدروع الحديدية',
      'tech_field_hospitals': 'توسعة دار الشفاء',
      'tech_siege_engineering': 'هندسة الحصار',
      'tech_reinforced_frames': 'هياكل مقوّاة',
      'tech_counterweight_arms': 'أذرع المنجنيق',
      'tech_siege_logistics': 'إمداد الحصار',
      'stat_wheat_production': 'إنتاج القمح',
      'stat_wood_production': 'إنتاج الخشب',
      'stat_stone_production': 'إنتاج الحجر',
      'stat_dinar_production': 'إنتاج الدينار',
      'stat_warehouse_capacity': 'سعة المخزن',
      'stat_construction_speed': 'سرعة البناء',
      'stat_research_speed': 'سرعة البحث',
      'stat_training_speed': 'سرعة التدريب',
      'stat_healing_speed': 'سرعة العلاج',
      'stat_infantry_attack': 'هجوم المشاة',
      'stat_infantry_defense': 'دفاع المشاة',
      'stat_archer_attack': 'هجوم الرماة',
      'stat_archer_defense': 'دفاع الرماة',
      'stat_siege_attack': 'هجوم الحصار',
      'stat_siege_defense': 'دفاع الحصار',
      'stat_cavalry_attack': 'هجوم الفرسان',
      'stat_cavalry_defense': 'دفاع الفرسان',
      'stat_forge_speed': 'سرعة الصناعة',
      'stat_all_attack': 'هجوم الجيش',
      'stat_wall_defense': 'دفاع السور',
      'stat_all_defense': 'دفاع الجيش',
      'stat_hospital_capacity': 'سعة دار الشفاء',
      'err_unknown_tech': 'هذا البحث غير معروف.',
      'err_no_house_of_wisdom': 'ابنِ بيت الحكمة أولاً.',
      'err_research_busy': 'يوجد بحث جارٍ حالياً. انتظر أو سرّعه.',
      'err_research_max_level': 'وصل هذا البحث لأعلى مستوى.',
      'err_house_too_low': 'ارفع مستوى بيت الحكمة أولاً.',
      'err_research_prereq_missing': 'أكمل الأبحاث المطلوبة أولاً.',
      'heroes_tab': 'أبطالي',
      'recruit_tab': 'الاستدعاء',
      'unrecruited_heroes': 'أبطال لسا ما جنّدتهم',
      'hero_stats_tab': 'الخصائص',
      'rarity_common': 'عادي',
      'rarity_rare': 'نادر',
      'rarity_legendary': 'أسطوري',
      'hero_scope_city': 'تأثير دائم في المدينة',
      'hero_scope_march': 'قائد في المعارك والمسير',
      'hero_attack': 'الهجوم',
      'hero_defense': 'الدفاع',
      'hero_leadership': 'القيادة',
      'hero_skills': 'المهارات',
      'hero_shards': 'بطاقات',
      'hero_summon': 'تجنيد البطل',
      'hero_level_up': 'رفع المستوى',
      'hero_star_up': 'رفع النجوم',
      'sort_by_level': 'المستوى',
      'unlocked_by_achievements': 'بينفتح من الإنجازات',
      'sort_by_stars': 'النجوم',
      'sort_by_rarity': 'الندرة',
      'hero_max_stars': 'وصل لأعلى نجوم (★5)',
      'hero_level_cap': 'الحد الأقصى {n}',
      'banner_basic': 'استدعاء عادي',
      'banner_advanced': 'استدعاء متقدّم',
      'free_pull': 'استدعاء مجاني',
      'pull_seals': 'استدعاء · {n}',
      'seal_reward_one': 'ختم استدعاء',
      'seal_reward_two': 'ختمين استدعاء',
      'seal_reward_few': '{n} أختام استدعاء',
      'seal_reward_many': '{n} ختم استدعاء',
      'universal_reward_one': 'بطاقة شاملة',
      'universal_reward_two': 'بطاقتين شاملتين',
      'universal_reward_few': '{n} بطاقات شاملة',
      'universal_reward_many': '{n} بطاقة شاملة',
      'shards_one': 'بطاقة واحدة',
      'shards_two': 'بطاقتين',
      'shards_few': '{n} بطاقات',
      'shards_many': '{n} بطاقة',
      'pet_shards_one': 'شظية واحدة',
      'pet_shards_two': 'شظيتين',
      'pet_shards_few': '{n} شظايا',
      'pet_shards_many': '{n} شظية',
      'points_one': 'نقطة واحدة',
      'points_two': 'نقطتين',
      'points_few': '{n} نقاط',
      'points_many': '{n} نقطة',
      'times_one': 'مرة واحدة',
      'times_two': 'مرتين',
      'times_few': '{n} مرات',
      'times_many': '{n} مرة',
      'help_requests_one': 'طلب واحد بيستنّى',
      'help_requests_two': 'طلبين بيستنّوا',
      'help_requests_few': '{n} طلبات بتستنّى',
      'help_requests_many': '{n} طلب بيستنّى',
      'seals_one': 'ختم واحد',
      'seals_two': 'ختمين',
      'seals_few': '{n} أختام',
      'seals_many': '{n} ختم',
      'pity_label': 'ضمان بطل أسطوري',
      'odds_label': 'نسب الاستدعاء',
      'new_hero_title': 'انضمّ بطل جديد!',
      'duplicate_hero_title': 'بطاقات بطل!',
      'hero_tariq_ibn_ziyad': 'طارق بن زياد',
      'hero_abd_al_rahman_i': 'عبد الرحمن الداخل',
      'hero_al_mansur': 'المنصور بن أبي عامر',
      'hero_yusuf_ibn_tashfin': 'يوسف بن تاشفين',
      'hero_musa_ibn_nusayr': 'موسى بن نصير',
      'hero_abd_al_rahman_iii': 'عبد الرحمن الناصر',
      'hero_abbas_ibn_firnas': 'عباس بن فرناس',
      'hero_ziryab': 'زرياب',
      'hero_archer_captain': 'قائد رماة الثغور',
      'hero_caravan_sheikh': 'شيخ القوافل',
      'hero_al_samh_ibn_malik': 'السمح بن مالك الخولاني',
      'hero_standard_bearer': 'حامل الراية',
      'hero_frontier_guard_sheikh': 'شيخ حرس الثغور',
      'hero_abd_al_rahman_al_ghafiqi': 'عبد الرحمن الغافقي',
      'hero_ghalib_al_nasiri': 'غالب الناصري',
      'hero_tarif_ibn_malik': 'طريف بن مالك',
      'hero_desert_rider': 'فارس البادية',
      'hero_yaqub_al_mansur_muwahhidi': 'يعقوب المنصور الموحدي',
      'hero_granada_archer_captain': 'قائد رماة غرناطة',
      'hero_fleet_archer': 'رامي الأسطول',
      'hero_mountain_hunter': 'صيّاد الجبال',
      'hero_abd_al_mumin_ibn_ali': 'عبد المؤمن بن علي',
      'hero_siege_master': 'مهندس الحصار',
      'hero_mangonel_sheikh': 'شيخ المنجنيق',
      'hero_ram_crew_chief': 'رئيس فرقة الكبش',
      'hero_tower_builder': 'بنّاء الأبراج',
      'hero_filter_city': 'المدينة',
      'hero_filter_siege': 'الحصار',
      'skill_burn_the_ships': 'إحراق السفن',
      'skill_jabal_tariq': 'جبل طارق',
      'skill_conqueror_andalus': 'فاتح الأندلس',
      'skill_falcon_of_quraysh': 'صقر قريش',
      'skill_emirate_banner': 'راية الإمارة',
      'skill_cordoba_legacy': 'مجد قرطبة',
      'skill_summer_campaign': 'صائفة المنصور',
      'skill_unbroken_charge': 'الكرّ المتواصل',
      'skill_victorious_standard': 'اللواء المنصور',
      'skill_zallaqa_shield': 'درع الزلاقة',
      'skill_desert_resolve': 'عزيمة الصحراء',
      'skill_iron_discipline': 'الانضباط الحديدي',
      'skill_grand_muster': 'النفير العام',
      'skill_campaign_logistics': 'إمداد الحملة',
      'skill_supreme_rally': 'الحشد الأعظم',
      'skill_madinat_al_zahra': 'مدينة الزهراء',
      'skill_royal_treasury': 'بيت المال',
      'skill_golden_caliphate': 'الخلافة الذهبية',
      'skill_wings_of_cordoba': 'أجنحة قرطبة',
      'skill_crystal_optics': 'علم البصريات',
      'skill_polymath_genius': 'عبقرية الأندلس',
      'skill_cordoba_court': 'بلاط قرطبة',
      'skill_andalusian_harvest': 'خيرات الأندلس',
      'skill_patron_of_arts': 'راعي الفنون',
      'skill_volley_fire': 'وابل السهام',
      'skill_tower_watch': 'حراس الأبراج',
      'skill_keen_eyes': 'الرمي الدقيق',
      'skill_timber_routes': 'دروب الأخشاب',
      'skill_quarry_guilds': 'نقابات المحاجر',
      'skill_silk_caravans': 'قوافل الحرير',
      'skill_cordoba_bridge': 'قنطرة قرطبة',
      'skill_northern_march': 'حملة الثغور',
      'skill_khawlani_order': 'تنظيم الخولاني',
      'skill_hold_the_line': 'ثبات الصفوف',
      'skill_banner_resolve': 'عزم الراية',
      'skill_steadfast_rank': 'الصف المتماسك',
      'skill_fortress_watch': 'حراسة القلاع',
      'skill_gate_defense': 'دفاع البوابة',
      'skill_border_veteran': 'مرابط الثغر',
      'skill_pyrenees_charge': 'انطلاقة البرانس',
      'skill_united_banners': 'الرايات الموحّدة',
      'skill_swift_pursuit': 'المطاردة الخاطفة',
      'skill_medinaceli_guard': 'حرس مدينة سالم',
      'skill_frontier_patrol': 'دورية الثغر',
      'skill_middle_march_shield': 'درع الثغر الأوسط',
      'skill_tarifa_landing': 'إنزال طريفة',
      'skill_swift_scouts': 'سرايا الاستطلاع',
      'skill_vanguard_raid': 'غارة الطليعة',
      'skill_hit_and_run': 'الكرّ والفرّ',
      'skill_flank_strike': 'ضربة الجناح',
      'skill_nomad_endurance': 'جلد البادية',
      'skill_battle_of_alarcos': 'ملحمة الأرك',
      'skill_muwahhid_volley': 'رشقة الموحدين',
      'skill_caliph_precision': 'دقة الخليفة',
      'skill_alpujarras_bow': 'قوس البشرات',
      'skill_highland_volley': 'وابل المرتفعات',
      'skill_granada_marksmen': 'رماة غرناطة',
      'skill_sea_volley': 'رمي الأسطول',
      'skill_galley_discipline': 'انضباط السفن',
      'skill_mediterranean_watch': 'حارس المتوسط',
      'skill_sierra_ambush': 'كمين الجبال',
      'skill_ridge_cover': 'غطاء القمم',
      'skill_sure_shot': 'الرمية المصيبة',
      'skill_marrakesh_siege': 'حصار مراكش',
      'skill_almohad_engines': 'آلات الموحدين',
      'skill_wall_shatterer': 'محطّم الأسوار',
      'skill_calculated_arc': 'حساب الرمي',
      'skill_bastion_breach': 'اختراق الحصن',
      'skill_master_engineer': 'كبير المهندسين',
      'skill_heavy_counterweight': 'ثقل المنجنيق',
      'skill_opening_barrage': 'القصف الافتتاحي',
      'skill_steady_crews': 'ثبات الطواقم',
      'skill_iron_ram': 'الكبش المدرّع',
      'skill_shielded_approach': 'التقدّم المحمي',
      'skill_gate_breaker': 'كاسر البوابات',
      'skill_timber_plating': 'التصفيح الخشبي',
      'skill_assault_bridge': 'جسر الاقتحام',
      'skill_field_carpenter': 'نجّار الميدان',
      'err_no_hero_hall': 'ابنِ دار الأبطال أولاً.',
      'err_free_recruit_not_ready': 'الاستدعاء المجاني غير جاهز بعد.',
      'err_not_enough_shards': 'البطاقات غير كافية.',
      'err_hero_level_capped': 'ارفع مستوى دار الأبطال لرفع الحد الأقصى.',
      'err_hero_max_stars': 'وصل البطل لأعلى عدد نجوم.',
      'err_hero_already_recruited': 'البطل مجنّد بالفعل.',
      'err_hero_not_recruited': 'جنّد البطل أولاً.',
      'err_not_enough_summon_seals':
          'أختام الاستدعاء غير كافية. اجمعها من المهام والأحداث والصيد والحلف.',
      'err_not_enough_universal_shards': 'البطاقات الشاملة غير كافية.',
      'err_legendary_weekly_cap':
          'وصلت للحد الأسبوعي للبطاقات الشاملة للأبطال الأسطوريين (10/أسبوع).',
      'legendary_weekly_cap_status':
          'الحد الأسبوعي للأسطوريين: {used}/{cap} (يتصفّر الإثنين)',
      'legendary_weekly_cap_reached':
          'انتهى الحد الأسبوعي لتحويل البطاقات الشاملة للأسطوريين؛ يتصفّر يوم الإثنين.',
      'err_inappropriate_content': 'النص يحتوي على كلمات غير مسموحة.',
      'err_cannot_report_self': 'لا يمكنك الإبلاغ عن نفسك.',
      'err_already_reported': 'تم إرسال بلاغ مفتوح مسبقاً.',
      'summon_seals_balance': 'أختام الاستدعاء: {n} (تُجمع من اللعب فقط)',
      'universal_shards': 'بطاقات شاملة',
      'convert_universal': 'تحويل بطاقة شاملة',
      'hero_of_the_month': 'بطل الشهر',
      'all': 'الكل',
      'emir_tab': 'الأمير',
      'forge_tab': 'دار الصناعة',
      'inventory_tab': 'المخزن',
      'materials_tab': 'المواد',
      'gear_tab': 'العتاد',
      'slot_head': 'خوذة',
      'slot_chest': 'درع',
      'slot_weapon': 'سلاح',
      'slot_gloves': 'قفاز',
      'slot_boots': 'حذاء',
      'slot_accessory': 'زينة',
      'slot_accessory_1': 'خاتم',
      'slot_accessory_2': 'قلادة',
      'slot_accessory_3': 'حزام',
      'q_grey': 'رمادي',
      'q_green': 'أخضر',
      'q_blue': 'أزرق',
      'q_purple': 'بنفسجي',
      'q_gold': 'ذهبي',
      'q_red': 'المجد',
      'mat_map_scroll': 'خريطة',
      'mat_hilt': 'مقبض',
      'mat_fang': 'ناب',
      'mat_lantern': 'قنديل',
      'mat_manuscript': 'مخطوطة',
      'mat_bone': 'عظم',
      'set_murabitun': 'المرابطون',
      'set_muwahhidun': 'الموحّدون',
      'set_thughur_archers': 'رماة الثغور',
      'set_fleet': 'الأسطول',
      'set_caliphs_guard': 'حرس الخليفة',
      'set_zahra_builders': 'بنّاؤو الزهراء',
      'set_cordoba_scholars': 'علماء قرطبة',
      'set_siege_engineers': 'مهندسو الحصار',
      'enemy_mountain_raiders': 'غزاة الجبال',
      'enemy_border_riders': 'فرسان الثغور',
      'enemy_forest_bandits': 'لصوص الغابات',
      'enemy_coastal_pirates': 'قراصنة الساحل',
      'enemy_rebel_fortresses': 'معاقل الثوار',
      'enemy_ruins_exploration': 'الأطلال',
      'enemy_caravan_events': 'القوافل',
      'emir_energy': 'الهمة',
      'emir_stamina': 'الحيوية',
      'equip': 'لبس',
      'unequip': 'خلع',
      'equipped': 'مُجهّز',
      'craft': 'تصنيع',
      'can_craft_only': 'أقدر أصنعها',
      'forge_missing': 'ناقص',
      'forge_busy_short': 'مشغولة',
      'forge_resources_missing': 'ناقصك حجر أو دينار لهاي الجودة',
      'crafting': 'جارٍ التصنيع',
      'dismantle': 'تفكيك (50%)',
      'merge_4': 'دمج \u20664→1\u2069',
      'split_3': 'تفكيك \u20661→3\u2069',
      'starter_chest': 'صندوق البداية المجاني',
      'daily_chest': 'صندوق المواد اليومي',
      'claim': 'استلام',
      'claimed': 'تم الاستلام',
      'set_bonuses': 'مكافآت الطقم',
      'set_bonus_total': 'مجموع بونصات الطقم',
      'pieces_one': 'قطعة واحدة',
      'pieces_two': 'قطعتين',
      'pieces_few': '{n} قطع',
      'pieces_many': '{n} قطعة',
      'select_base_item': 'اختر القطعة السابقة للترقية',
      'no_base_item': 'تحتاج قطعة غير ملبوسة من الجودة السابقة أولاً.',
      'no_items_yet': 'لا توجد قطع عتاد بعد. اصنع أول قطعة من دار الصناعة.',
      'no_materials_yet':
          'لا توجد مواد بعد. استلم الصندوق اليومي أو صندوق البداية!',
      'phase_2_locked': 'المرحلة الثانية',
      'err_no_forge': 'ابنِ دار الصناعة أولاً.',
      'err_forge_busy': 'دار الصناعة مشغولة بتصنيع قطعة حالياً.',
      'err_quality_disabled': 'جودة المجد متاحة في المرحلة الثانية.',
      'err_base_item_required': 'اختر قطعة من الجودة السابقة أولاً.',
      'err_invalid_base_item': 'القطعة المختارة غير صالحة للترقية.',
      'err_item_equipped': 'اخلع القطعة أولاً.',
      'err_item_in_forge': 'هذه القطعة قيد التطوير في دار الصناعة.',
      'err_not_enough_materials': 'المواد المطلوبة غير كافية.',
      'err_emir_level_too_low': 'مستوى الأمير غير كافٍ للبس هذه الجودة.',
      'err_daily_chest_not_ready': 'الصندوق اليومي غير جاهز بعد.',
      'err_starter_chest_claimed': 'تم استلام صندوق البداية بالفعل.',
      'err_cannot_merge': 'لا يمكن دمج هذه الجودة لأعلى.',
      'err_cannot_split': 'لا يمكن تفكيك المواد الرمادية.',
      'skills_tab': 'المهارات',
      'gems_tab': 'الأحجار',
      'loadouts_title': 'الأطقم الجاهزة',
      'save_loadout': 'حفظ',
      'apply_loadout': 'تبديل',
      'unlock_loadout': 'فتح ({n} ذهب)',
      'merge_3': 'دمج \u20663→1\u2069',
      'gem_grade': 'درجة {n}',
      'remove_gem': 'إزالة (مجاني)',
      'no_gems_yet': 'لا توجد أحجار بعد. استلم صندوق البداية!',
      'gem_ruby_infantry': 'ياقوت المشاة',
      'gem_emerald_archer': 'زمرد الرماة',
      'gem_amber_cavalry': 'كهرمان الفرسان',
      'gem_onyx_defense': 'عقيق الدفاع',
      'gem_topaz_builder': 'توباز البناء',
      'gem_sapphire_scholar': 'ياقوت العلم',
      'gem_garnet_trainer': 'عقيق التدريب',
      'gem_obsidian_siege': 'عقيق الحصار',
      'skill_points_left': 'نقاط متاحة: {n}',
      'reset_free': 'إعادة ضبط مجانية',
      'stage_n': 'المرحلة {n}',
      'activate_skill': 'تفعيل',
      'active_now': 'مفعّل',
      'es_emir_construction': 'إشراف البناء',
      'es_emir_research': 'رعاية العلماء',
      'es_emir_infantry': 'قيادة المشاة',
      'es_emir_training': 'تنظيم الثكنات',
      'es_emir_cavalry': 'فروسية الأندلس',
      'es_emir_archer': 'دقة الرماة',
      'es_emir_all_attack': 'بأس الجيش',
      'es_emir_all_defense': 'صمود الحصون',
      'es_emir_economy': 'رخاء الغلال',
      'as_al_nafir': 'النفير العام (\u2066+5%\u2069 هجوم)',
      'as_bayt_al_mal': 'بيت المال (موارد فورية)',
      'as_master_artisan': 'الصانع الماهر (\u2066+15%\u2069 صناعة)',
      'err_not_enough_gems': 'الأحجار غير كافية.',
      'err_cannot_merge_gem': 'وصل الحجر لأعلى درجة.',
      'err_loadout_slot_locked': 'هذه الخانة مقفلة.',
      'err_loadout_empty': 'لا يوجد طقم محفوظ في هذه الخانة.',
      'err_loadouts_max': 'كل خانات الأطقم مفتوحة.',
      'err_no_skill_points': 'لا توجد نقاط مهارة متاحة.',
      'err_stage_locked': 'أكمل نقاط المراحل السابقة أولاً.',
      'err_skill_max_level': 'وصلت المهارة لأعلى مستوى.',
      'err_skill_on_cooldown': 'المهارة في فترة التهدئة.',
      'err_reset_not_free_yet': 'الإعادة المجانية متاحة مرة كل أسبوع.',
      'battle_sim': 'المعارك والمحاكي',
      'battle_reports': 'تقارير المعارك',
      'run_simulation': 'محاكاة مجانية',
      'run_practice': 'هجوم تدريبي (PvE)',
      'formation_balanced': 'متوازن',
      'formation_shield_wall': 'جدار المشاة',
      'formation_spearhead': 'رأس الحربة',
      'formation_skirmish': 'المناوشة',
      'preset_bandits_1': 'قطاع طرق (مستوى 1)',
      'preset_bandits_5': 'قطاع طرق (مستوى 5)',
      'preset_bandits_10': 'قطاع طرق (مستوى 10)',
      'victory': 'انتصار!',
      'defeat': 'هزيمة',
      'draw': 'تعادل',
      'enemy_side': 'العدو',
      'ok': 'تمام',
      'emblem_crescent': 'هلال',
      'emblem_falcon': 'صقر',
      'emblem_castle': 'قلعة',
      'emblem_sword': 'سيف',
      'emblem_palm': 'نخلة',
      'emblem_star': 'نجمة',
      'summon_seals_name': 'أختام استدعاء',
      'round_n': 'الجولة {n} / 6',
      'wounded_label': 'جرحى',
      'dead_label': 'قتلى',
      'no_reports_yet': 'لا توجد تقارير معارك بعد.',
      'no_hero_selected': 'بدون بطل',
      'err_not_enough_troops': 'عدد الجنود غير كافٍ.',
      'err_empty_army': 'اختر جندياً واحداً على الأقل.',
      'world_map': 'خريطة الأندلس',
      'region_cordoba': 'قرطبة الكبرى',
      'region_mountains': 'الجبال الشمالية',
      'region_coasts': 'السواحل الجنوبية',
      'region_plains': 'السهول الوسطى',
      'enemy_bandits': 'قطاع الطرق',
      'back_to_city': 'مدينتي',
      'shield': 'الدرع',
      'shield_active': 'درع نشط',
      'shield_loss_body':
          'مهاجمة مدينة لاعب أو استطلاعها بتنهي درعك فوراً، وما بيرجع. بدك تكمّل؟',
      'shield_8h': 'درع 8 ساعات',
      'shield_24h': 'درع 24 ساعة',
      'shield_3d': 'درع 3 أيام',
      'chest_wheat_small': 'صندوق قمح صغير',
      'chest_wood_small': 'صندوق خشب صغير',
      'chest_stone_small': 'صندوق حجر صغير',
      'chest_dinar_small': 'صندوق دينار صغير',
      'chest_resources_small': 'صندوق موارد صغير',
      'chest_resources_medium': 'صندوق موارد متوسط',
      'chest_wheat_50k': 'صندوق قمح (50 ألف)',
      'chest_wood_50k': 'صندوق خشب (50 ألف)',
      'chest_stone_50k': 'صندوق حجر (50 ألف)',
      'chest_dinar_50k': 'صندوق دينار (50 ألف)',
      'chest_iron_50k': 'صندوق حديد (50 ألف)',
      'chest_resources_50k': 'صندوق موارد (50 ألف)',
      'chest_wheat_500k': 'صندوق قمح (500 ألف)',
      'chest_wood_500k': 'صندوق خشب (500 ألف)',
      'chest_stone_500k': 'صندوق حجر (500 ألف)',
      'chest_dinar_500k': 'صندوق دينار (500 ألف)',
      'chest_iron_500k': 'صندوق حديد (500 ألف)',
      'chest_resources_500k': 'صندوق موارد (500 ألف)',
      'chest_wheat_5m': 'صندوق قمح (5 مليون)',
      'chest_wood_5m': 'صندوق خشب (5 مليون)',
      'chest_stone_5m': 'صندوق حجر (5 مليون)',
      'chest_dinar_5m': 'صندوق دينار (5 مليون)',
      'chest_iron_5m': 'صندوق حديد (5 مليون)',
      'chest_resources_5m': 'صندوق موارد (5 مليون)',
      'map_gather': 'جمع',
      'map_attack': 'هجوم',
      'map_enter': 'دخول',
      'march_gather': 'جمع موارد',
      'march_attack_pve': 'هجوم على عدو',
      'march_attack_city': 'هجوم على مدينة',
      'march_reinforce': 'تعزيز حليف',
      'march_rally': 'حشد',
      'status_marching': 'في الطريق',
      'status_garrisoned': 'مرابط',
      'status_returning': 'عائد',
      'status_rally_waiting': 'بانتظار الانطلاق',
      'scout': 'استطلاع',
      'scout_report': 'تقرير الاستطلاع',
      'dispatch_march': 'إرسال الحملة',
      'active_marches': 'الحملات النشطة',
      'err_not_enough_energy': 'الهمة غير كافية (يتطلب 10 همة).',
      'err_march_slots_full': 'كل خانات الحملات مشغولة حالياً.',
      'err_target_shielded': 'هذه المدينة محمية بدرع.',
      'shield_use': 'استعمل',
      'shield_rules':
          'الهجوم على لاعب أو استطلاعه ينهي درعك. الشراء بالذهب محدود، والدروع تُكسب من المهام اليومية والفعاليات.',
      'shield_next_purchase': 'الشراء التالي بالذهب بعد {time}',
      'err_shield_purchase_cooldown': 'اشتريت درعًا قبل قليل. انتظر حتى ينتهي الوقت.',
      'err_shield_while_attacking': 'لا يمكن رفع الدرع وجيشك في طريقه إلى الهجوم.',
      'err_no_shield_item': 'لا يوجد عندك درع من هذا النوع.',
      'err_billing_disabled': 'الشراء غير متاح حاليًا.',
      'shop_closed': 'الشراء غير متاح حاليًا. كل ما في اللعبة يُكسب باللعب.',
      'err_hero_busy': 'هذا البطل يقود حملة أخرى حالياً.',
      'err_invalid_target': 'الهدف غير صالح أو اختفى من الخريطة.',
      'err_cannot_attack_self': 'لا يمكنك مهاجمة مدينتك.',
      'err_cannot_attack_ally': 'لا يمكنك مهاجمة عضو في حلفك.',
      'err_cannot_scout_self': 'لا يمكنك التجسس على مدينتك.',
      'alliance_title': 'الحلف',
      'alliance_browse': 'تصفح الأحلاف',
      'search_btn': 'بحث',
      'alliance_search_hint': 'اسم الحلف أو الاختصار',
      'alliance_create': 'إنشاء حلف',
      'alliance_name': 'اسم الحلف',
      'alliance_tag': 'الاختصار (3 حروف)',
      'alliance_emblem': 'الشعار',
      'alliance_join_mode': 'طريقة الانضمام',
      'join_open': 'مفتوح',
      'join_approval': 'بطلب موافقة',
      'join_now': 'انضمام',
      'request_join': 'طلب انضمام',
      'request_sent': 'تم الإرسال',
      'leave_alliance': 'مغادرة الحلف',
      'alliance_manage': 'الإدارة',
      'alliance_chat_short': 'الدردشة',
      'alliance_tech_card': 'التقنيات والتبرع',
      'alliance_help_card': 'مساعدة الحلفاء',
      'alliance_shop_card': 'متجر الحلف',
      'alliance_war_card_sub': 'الحشود والدفاع وسجل الحرب',
      'alliance_reinf_card_sub': 'تعزيزاتك وجنود الحلفاء',
      'alliance_donations_left': 'بتقدر تتبرع {n}',
      'alliance_members_ratio': 'الأعضاء: {n}',
      'alliance_no_events': 'ما في أحداث بعد',
      'alliance_no_requests': 'ما في طلبات انضمام معلّقة',
      'alliance_by_rank': 'حسب الرتبة',
      'alliance_by_power': 'حسب القوة',
      'alliance_donated_today': 'تبرعت {used} من {cap} اليوم',
      'alliance_choose_resource': 'اختر المورد للتبرع',
      'alliance_rank_r5': 'قائد الحلف',
      'alliance_rank_r4': 'المستشارون',
      'alliance_rank_r3': 'الفرسان',
      'alliance_rank_r2': 'المقاتلون',
      'alliance_rank_r1': 'الجدد',
      'alliance_weekly_cap': 'الأسبوعي: {n}',
      'alliance_open_profile': 'الملف الشخصي',
      'alliance_last_seen': 'آخر ظهور: {n}',
      'you_label': 'أنت',
      'alliance_all_resources_prod': 'إنتاج الموارد',
      'tab_members': 'الأعضاء',
      'tab_help': 'المساعدة',
      'tab_alliance_tech': 'الأبحاث',
      'tab_alliance_shop': 'المتجر',
      'honor_points': 'نقاط الحلف',
      'help_all': 'مساعدة الكل',
      'help_one': 'مساعدة',
      'no_helps_now': 'لا توجد مؤقّتات تحتاج مساعدة الآن.',
      'pending_requests': 'طلبات الانضمام',
      'approve': 'قبول',
      'reject': 'رفض',
      'change_rank': 'تغيير الرتبة',
      'kick': 'طرد',
      'member_actions': 'خيارات العضو',
      'transfer_leader': 'نقل القيادة',
      'recent_events': 'آخر الأحداث',
      'donate': 'تبرع',
      'donations_today_label': 'تبرعات اليوم: {used} / {cap}',
      'buy': 'شراء',
      'no_alliances_found': 'لا توجد أحلاف بعد. أنشئ أول حلف!',
      'at_collective_builders': 'البناء الجماعي',
      'at_scholars_guild': 'رابطة العلماء',
      'at_brotherhood_steel': 'أخوّة السلاح',
      'at_united_granaries': 'مخازن الحلف',
      'ashop_shield_8h': 'درع 8 ساعات',
      'ashop_material_chest': 'صندوق 3 مواد',
      'ashop_gem_pouch': 'كيس حجر درجة 1',
      'ashop_universal_shard': 'بطاقة بطل شاملة',
      'ashop_summon_seal': 'ختم استدعاء أبطال',
      'ashop_wheat_crate': 'صندوق قمح (2,500)',
      'ashop_dinar_pouch': 'كيس دينار (1,500)',
      'aev_created': 'أسّس الحلف',
      'aev_joined': 'انضم إلى الحلف',
      'aev_left': 'غادر الحلف',
      'aev_kicked': 'تم طرده من الحلف',
      'aev_promoted': 'تم تعديل رتبته',
      'aev_leader_transferred': 'تسلّم قيادة الحلف',
      'aev_helped': 'ساعد زميلاً في مؤقّته',
      'aev_donated': 'تبرع لأبحاث الحلف',
      'aev_tech_leveled': 'ارتقى بمستوى بحث للحلف',
      'err_invalid_tag': 'الاختصار يجب أن يكون 3 حروف بالضبط.',
      'err_tag_taken': 'هذا الاختصار مستخدم بالفعل.',
      'err_name_taken': 'اسم الحلف مستخدم بالفعل.',
      'err_already_in_alliance': 'أنت بالفعل في حلف.',
      'err_alliance_full': 'الحلف مكتمل العدد.',
      'err_insufficient_rank': 'رتبتك لا تسمح بهذا الإجراء.',
      'err_not_enough_honor': 'نقاط الحلف غير كافية.',
      'err_daily_donation_limit': 'وصلت للحد اليومي للتبرع.',
      'err_tech_max_level': 'وصل بحث الحلف لأعلى مستوى.',
      'err_help_limit_reached': 'وصل هذا المؤقّت للحد الأقصى (10 مساعدات).',
      'err_already_helped': 'لقد ساعدت هذا المؤقّت مسبقاً.',
      'err_weekly_shop_limit': 'وصلت للحد الأسبوعي لشراء هذا العنصر.',
      'err_alliance_cooldown':
          'يجب الانتظار 24 ساعة بعد الخروج أو الطرد قبل الانضمام لحلف آخر.',
      'events_title': 'المهام والأحداث',
      'events_screen_title': 'الأحداث',
      'tasks_screen_title': 'المهام',
      'events_tab_running': 'شغّالة',
      'events_tab_upcoming': 'جاية',
      'event_tab_details': 'التفاصيل',
      'event_tab_milestones': 'جوائز النقاط',
      'event_tab_ranking': 'جوائز الترتيب',
      'event_how_to_earn': 'كيف تكسب نقاط',
      'event_my_points': 'نقاطي: {n}',
      'event_resets_in': 'يتجدد بعد {t}',
      'event_big_raider_title': 'معسكر الغزاة الكبير',
      'event_big_raider_sub': 'احشد مع حلفك على الخريطة',
      'event_big_raider_how':
          'افتح حشداً مع حلفك على معسكر الغزاة الكبير بالخريطة لربح غنائم وموارد.',
      'event_race_how_1': 'نفّذ مهام موضوع اليوم لجمع نقاط سباق الأمراء.',
      'event_race_how_2': 'استلم صناديق النقاط فور وصولك لكل حد قبل نهاية اليوم.',
      'event_seasonal_how':
          'ادخل كل يوم طوال الموسم لاستلام هدية اليوم المجانية.',
      'event_live_now': 'شغّال الآن',
      'event_no_upcoming': 'لا توجد أحداث قادمة مجدولة حالياً.',
      'event_daily_gift': 'هدية اليوم',
      'tab_daily': 'اليومية',
      'tab_sign_in': 'التسجيل',
      'tab_titles': 'الألقاب',
      'tab_calendar': 'التقويم',
      'dq_daily_login': 'تسجيل الدخول اليومي',
      'dq_upgrade_building': 'ترقية أو بناء مبنى',
      'dq_train_troops': 'تدريب جنود في الثكنة',
      'dq_start_research': 'بدء بحث في بيت الحكمة',
      'dq_alliance_action': 'مساعدة أو تبرع للحلف',
      'dq_map_march': 'إرسال حملة على الخريطة',
      'ach_palace_builder': 'باني القصر (مستوى 5)',
      'ach_lord_of_hosts': 'قائد الجيوش (1,000 جندي)',
      'ach_wisdom_seeker': 'طالب الحكمة (3 مستويات بحث)',
      'ach_hero_commander': 'جامع الأبطال (بطلان)',
      'ach_forge_master': 'شيخ الصناعة (قطعة عتاد)',
      'ach_brotherhood_pillar': 'ركن الحلف (الانضمام لحلف)',
      'title_architect_of_zahra': 'معمار الزهراء (\u2066+4%\u2069 بناء)',
      'title_sword_of_andalus': 'سيف الأندلس (\u2066+4%\u2069 هجوم)',
      'title_scholar_of_cordoba': 'عالم قرطبة (\u2066+4%\u2069 بحث)',
      'title_banner_bearer': 'حامل الراية (\u2066+4%\u2069 دفاع)',
      'title_master_smith': 'شيخ الصناعة (\u2066+5%\u2069 صناعة)',
      'title_ally_of_honor': 'حليف الشرف (\u2066+4%\u2069 قمح ودينار)',
      'race_title': 'سباق الأمراء الأسبوعي',
      'race_zahra_architecture': 'الإثنين — عمارة الزهراء',
      'race_toledo_councils': 'الثلاثاء — مجالس طليطلة',
      'race_cordoba_knights': 'الأربعاء — فرسان قرطبة',
      'race_thughur_camps': 'الخميس — معسكرات الثغور',
      'race_cordoba_market': 'الجمعة — سوق قرطبة',
      'race_day_of_march': 'السبت — يوم الزحف',
      'race_grand_citadel': 'الأحد — معقل الثوار الكبير',
      'seasonal_title': 'الأحداث الموسمية',
      'seas_ramadan': 'شهر رمضان المبارك',
      'seas_eid_al_fitr': 'عيد الفطر السعيد',
      'seas_eid_al_adha': 'عيد الأضحى المبارك',
      'day_n': 'اليوم {n}',
      'active_badge': 'نشط الآن',
      'upcoming_badge': 'مجدول',
      'err_already_claimed': 'تم استلام هذه المكافأة مسبقاً.',
      'err_already_signed_in': 'تم استلام هدية التسجيل اليومي لهذا اليوم.',
      'err_not_enough_points': 'النقاط غير كافية بعد.',
      'err_achievement_not_ready': 'لم يكتمل شرط الإنجاز بعد.',
      'err_title_locked': 'افتح هذا اللقب من الإنجازات أولاً.',
      'err_event_not_active': 'هذا الحدث الموسمي غير نشط اليوم.',
      'pets_hunt_title': 'دار الصقور والصيد',
      'tab_hunt': 'الصيد اليومي',
      'tab_pets': 'الحيوانات',
      'tab_hunt_shop': 'متجر الصيد',
      'go_to_hunt': 'روح للصيد',
      'daily_arrows_label': 'الأسهم اليومية',
      'pet_food_label': 'طعام الحيوانات',
      'hunt_tokens_label': 'عملات الصيد',
      'weekly_hunt_points': 'نقاط الصيد الأسبوعية',
      'start_hunt': 'ابدأ جولة صيد',
      'tap_to_shoot': 'اضغط على الطريدة لإطلاق الصقر!',
      'hunt_summary': 'نتيجة جولة الصيد',
      'bullseye_label': 'إصابة دقيقة',
      'hit_label': 'إصابة',
      'miss_label': 'أخطأت',
      'feed_pet': 'إطعام ({n})',
      'activate_pet': 'تفعيل',
      'unlock_pet': 'فتح ({n})',
      'active_pet_badge': 'الحيوان النشط',
      'pet_saker_falcon': 'الصقر الحر',
      'pet_arabian_horse': 'الحصان العربي',
      'pet_saluki': 'السلوقي',
      'pet_andalusian_lynx': 'الوشق الأندلسي',
      'pet_desert_eagle': 'عقاب الصحراء',
      'animal_hare': 'أرنب بري',
      'animal_partridge': 'حجل',
      'animal_gazelle': 'غزال',
      'animal_boar': 'خنزير بري',
      'animal_white_oryx': 'المها البيضاء',
      'hshop_pet_food_pack': 'حزمة طعام حيوانات (+30)',
      'hshop_shard_arabian_horse': 'شظايا الحصان العربي (×2)',
      'hshop_shard_saluki': 'شظايا السلوقي (×2)',
      'hshop_shard_andalusian_lynx': 'شظايا الوشق الأندلسي (×2)',
      'hshop_shard_desert_eagle': 'شظايا عقاب الصحراء (×2)',
      'hshop_gem_chest': 'صندوق حجر كريم (رتبة 1)',
      'hshop_summon_seal_pack': 'ختم استدعاء أبطال',
      'stat_scouting_speed': 'سرعة الاستطلاع',
      'stat_march_speed': 'سرعة المسير',
      'stat_gather_speed': 'سرعة الجمع',
      'err_mews_required': 'ابنِ دار الصقور أولاً (تفتح عند القصر مستوى 8).',
      'err_no_arrows_left': 'نفدت أسهم الصيد اليومية، تعود الساعة 00:00.',
      'err_pet_locked': 'افتح هذا الحيوان أولاً.',
      'err_pet_max_level': 'وصل الحيوان إلى أعلى مستوى (60).',
      'err_not_enough_pet_food': 'طعام الحيوانات غير كافٍ.',
      'err_not_enough_hunt_tokens': 'عملات الصيد غير كافية.',
      'err_invalid_hunt_run': 'جولة الصيد غير صالحة أو مكتملة مسبقاً.',
      'err_hunt_run_expired': 'انتهت صلاحية جولة الصيد مع بداية اليوم الجديد.',
      'shop_vip_title': 'المتجر وVIP',
      'tab_shop': 'المتجر',
      'tab_vip': 'VIP والمظاهر',
      'tab_account': 'الحساب',
      'billing_fake_banner': 'وضع تجربة الدفع (للتطوير فقط — بدون خصم حقيقي)',
      'buy_test_button': 'شراء تجريبي',
      'buy_button': 'شراء',
      'vip_daily_claim': 'استلام نقاط VIP اليومية',
      'vip_comfort_note':
          'مزايا VIP للراحة والمظاهر فقط — لا تمنح أي قوة قتالية.',
      'shop_fair_play': 'الشراء بيعطي وقت ومظاهر بس، وما بيعطي قوة',
      'loading_label': 'جارٍ التحميل...',
      'loading_tip_prefix': 'نصيحة:',
      'loading_tip_1': 'المشاة يغلبون الفرسان، والفرسان يغلبون الرماة، والرماة يغلبون المشاة.',
      'loading_tip_2': 'آلات الحصار تفتتح المعركة بقصف الصفوف قبل الالتحام، لكن احمِ صفّك الأمامي.',
      'loading_tip_3': 'ارفع القصر إلى المستوى 10 لفتح البنّاء الثاني مجاناً وبشكل دائم.',
      'loading_tip_4': 'انضم إلى حلف لتسريع البناء عبر المساعدات والدفاع المشترك بالتعزيزات.',
      'loading_tip_5': 'رقِّ المستشفى بانتظام لإنقاذ جرحاك في المعارك وتقليل الخسائر.',
      'loading_tip_6': 'الحديد يفتح عند القصر 15؛ استعد ببناء منجمك وجمع عقد الحديد من الخريطة.',
      'story_skip': 'تخطي',
      'story_next': 'التالي',
      'story_start': 'ابدأ حكمك',
      'story_caption_1': 'عام 711م: أشرقت رايات الفجر على أرض الأندلس وبوابات عهدٍ جديد.',
      'story_caption_2': 'بين الجبال والوديان، تنتظر قلاعك من يبنيها ويجمع حولها الموارد والعلماء.',
      'story_caption_3': 'جنّد الأبطال ودرّب المشاة والفرسان والرماة وآلات الحصار لحماية ثغورك.',
      'story_caption_4': 'عقد الأحلاف وقيادة الحشود طريقك إلى مجد الأندلس — الآن يبدأ دورك.',
      'bag_whats_inside': 'شو جواته؟',
      'event_on_the_map': 'على الخريطة',
      'vip_perk_header': 'الميزة',
      'vip_auto_help': 'المساعدة التلقائية',
      'vip_frame': 'إطار الصورة',
      'vip_yes': 'نعم',
      'vip_no': 'لا',
      'vip_max_reached': 'أعلى مستوى',
      'vip_daily_chest_title': 'صندوق المكانة اليومي',
      'vip_free_finish': 'إنهاء مجاني للبناء حتى',
      'vip_extra_loadouts': 'خانات أطقم إضافية (راحة)',
      'privacy_policy': 'سياسة الخصوصية',
      'delete_account': 'حذف حسابي نهائياً',
      'delete_account_warn':
          'سيتم حذف حسابك ومدينتك نهائياً ولا يمكن التراجع. أدخل كلمة المرور للتأكيد.',
      'cancel': 'إلغاء',
      'exit_game_title': 'الخروج من اللعبة',
      'exit_game_message': 'بدك تطلع من اللعبة؟',
      'exit_game_confirm': 'خروج',
      'leave_confirm':
          'بتطلع من [{tag}] {name} وبتخسر نقاط الحلف ({honor}). ما بتقدر تنضم لأي حلف أو ترجع قبل {hours} ساعة.',
      'leave_confirm_leader':
          'أنت القائد: القيادة بتنتقل تلقائياً لأعلى عضو رتبة.',
      'disband_alliance': 'حل الحلف',
      'disband_confirm':
          'أنت آخر عضو: خروجك بيحل [{tag}] {name} نهائياً، وبتضيع أبحاثه ونقاطك ({honor}). ما بتقدر تنضم لحلف أو تأسس واحد قبل {hours} ساعة.',
      'kick_confirm':
          'بيطلع {name} من الحلف وبيخسر نقاطه، وما بيقدر ينضم لأي حلف قبل {hours} ساعة.',
      'transfer_confirm':
          '{name} بيصير القائد (R5) وأنت بتصير R4. ما بترجعلك القيادة إلا إذا هو نقلها.',
      'dismantle_confirm':
          'بتختفي القطعة «{name}» نهائياً. بيرجعلك {percent}% من موادها، وكل أحجارها.',
      'merge': 'دمج',
      'split': 'تفكيك',
      'merge_confirm': '{count} × {from} بتصير 1 × {to}.',
      'merge_material_note': 'التفكيك بعدها بيرجّع {n} بس.',
      'merge_gem_note': 'ما في طريقة ترجّع الأحجار بعد الدمج.',
      'split_confirm':
          '1 × {from} بتصير {count} × {to}. الدمج من جديد بدّه {n}.',
      'upgrade_gear': 'ترقية العتاد',
      'upgrade_gear_confirm':
          'قطعة «{name}» ({from}) بتدخل بالتصنيع وبتصير ({to}). المواد والموارد بتنخصم فوراً وما بترجع.',
      'convert_shards': 'تحويل بطاقات شاملة',
      'convert': 'تحويل',
      'convert_confirm':
          'بتتحول {n} لبطاقات {name}، وما بترجع شاملة.',
      'reset_skills': 'إعادة ضبط المهارات',
      'reset': 'إعادة ضبط',
      'reset_confirm':
          'كل المهارات بترجع للصفر، ونقاطها بترجعلك لتوزعها من جديد.',
      'reset_confirm_free': 'هاي إعادة الضبط المجانية.',
      'overwrite_loadout': 'استبدال الطقم',
      'replace': 'استبدال',
      'overwrite_confirm':
          'العتاد والأحجار الحالية بتحل محل المحفوظ بـ «{name}».',
      'confirm_delete': 'تأكيد الحذف',
      'prod_gold_pouch_100': 'كيس ذهب (100 ذهب)',
      'prod_gold_chest_500': 'صندوق ذهب (550 ذهب)',
      'prod_monthly_andalus_pass': 'بطاقة الأندلس الشهرية (30 يوماً)',
      'prod_speedup_bundle_small': 'حزمة التسريع (250 ذهب)',
      'prod_frame_alhambra_gold': 'إطار الحمراء الذهبي',
      'prod_castle_skin_zahra': 'مظهر قلعة الزهراء الرخامي',
      'err_duplicate_receipt': 'تمت معالجة هذا الإيصال مسبقاً.',
      'err_invalid_receipt': 'إيصال الشراء غير صالح.',
      'err_monthly_cap_reached': 'وصلت للحد الشهري لهذه الحزمة.',
      'err_google_play_not_configured':
          'بوابة Google Play غير مفعّلة بعد على الخادم.',
      'err_device_account_limit':
          'تم الوصول للحد الأقصى للحسابات على هذا الجهاز.',
      'err_invalid_password': 'كلمة المرور غير صحيحة.',
      'err_cosmetic_locked': 'هذا المظهر غير مفتوح بعد.',
      'tut_header': 'دليل الأمير الجديد',
      'tut_skip': 'تخطي',
      'tut_claim': 'استلام المكافأة',
      'tut_go': 'انتقال',
      'tut_welcome_palace': 'طوّر القصر أو أي مبنى إلى المستوى 2',
      'tut_start_first_research': 'ابنِ بيت الحكمة أو ابدأ أول بحث',
      'tut_first_world_march': 'أرسل أول حملة على الخريطة العالمية',
      'err_tutorial_step_not_ready': 'أكمل هدف هذه الخطوة أولاً.',
      'err_tutorial_skipped': 'تم تخطي الشرح مسبقاً.',
      'bonus_breakdown_title': 'تفاصيل التعزيزات',
      'bonus_empty':
          'لا توجد تعزيزات نشطة بعد. طوّر الأبحاث أو جهّز عتاد الأمير والألقاب.',
      'bonus_cap_label': 'السقف',
      'src_research': 'بيت الحكمة (الأبحاث)',
      'src_hero': 'الأبطال',
      'src_emir_gear': 'عتاد الأمير والأحجار',
      'src_emir_skills': 'مهارات الأمير',
      'src_pets': 'الحيوانات الأندلسية',
      'src_titles': 'الألقاب',
      'src_buffs': 'التأثيرات المؤقتة',
      'src_alliance': 'تقنيات الحلف',
      'report_attacked': 'هجومك',
      'report_defended': 'دفاعك عن مدينتك',
      'loot_gained': 'غنمت',
      'loot_lost': 'انسرق منك',
      'troop_mixed': 'كل الأنواع',
      'heal_all': 'علاج الكل',
      'heal_all_note': 'كل الجرحى وتصليح الآلات دفعة وحدة',
      'ready_badge': 'جاهز',
      'go_button': 'روح',
      'ready_after': 'بتجهز بعد {n}',
      'storage_too_small': 'السعر أكبر من سعة المخزن، وسّعه أول',
      'no_income': '{n}: ما رح توصل بالدخل الحالي',
      'congrats': 'مبروك!',
      'you_received': 'وصلك',
      'chest_contents': 'محتوى الصندوق',
      'show_contents': 'شوف المحتوى',
      'arrow': '←',
      'materials_count': 'مواد \u2066×{n}\u2069',
      'gems_count': 'أحجار \u2066×{n}\u2069',
      'random_materials': 'مواد عشوائية',
      'random_gems': 'أحجار عشوائية',
      'vip_points': 'نقاط VIP',
      'new_title': 'لقب «{n}»',
      'better_gear': 'عندك أحسن',
      'upgrade_mark': 'أحسن من الملبوس',
      'compared_to_worn': 'مقارنة بالملبوس',
      'compared_to_empty': 'المكان فاضي',
      'same_stats': 'نفس الأرقام',
      'emir_level_needed': 'بتقدر تلبسها من مستوى الأمير {n}',
      'base_piece_needed': 'بيلزمك نفس القطعة بالجودة اللي قبلها',
      'materials_missing': 'ناقصك مواد: بتلاقيها عند أعداء الخريطة',
      'settings_title': 'الإعدادات',
      'settings_language': 'اللغة',
      'march_travel_time': 'وقت المسير',
      'march_load': 'سعة الغنائم',
      'march_slots': 'الحملات',
      'march_recall': 'إرجاع',
      'march_recalled': 'تم إرجاع الحملة',
      'march_already_arrived': 'الحملة وصلت بالفعل ولا يمكن إرجاعها',
      'army_presets_title': 'تركيبات الجيش',
      'army_preset_slot': 'تركيبة',
      'army_preset_save': 'حفظ',
      'army_preset_saved': 'تم حفظ التركيبة',
      'army_preset_shortage': 'بعض الجنود ناقصون — تم ملء المتوفر',
      'army_preset_empty': 'فارغة',
      'map_search': 'بحث بالخريطة',
      'map_search_enemy': 'عدو',
      'map_search_resource': 'مورد',
      'map_search_all_resources': 'الكل',
      'map_search_go': 'ابحث',
      'map_search_next': 'التالي',
      'map_search_empty': 'لا توجد نتائج بهذا المستوى',
      'map_favorites': 'المفضلة',
      'map_favorite_save_here': 'حفظ الإحداثي الحالي',
      'map_favorite_label_hint': 'اسم اختياري للموقع',
      'map_favorite_saved': 'تم الحفظ في المفضلة',
      'map_favorite_full': 'المفضلة ممتلئة (الحد الأقصى 10)',
      'map_favorite_empty': 'لا توجد إحداثيات محفوظة بعد',
      'march_your_power': 'قوتك',
      'march_recommended_power': 'المقترحة',
      'difficulty_easy': 'سهل',
      'difficulty_even': 'متكافئ',
      'difficulty_hard': 'صعب',
      'bag_title': 'الحقيبة',
      'bag_empty': 'حقيبتك فارغة حالياً',
      'bag_cat_speedup': 'التسريعات',
      'bag_cat_resource_chest': 'صناديق الموارد',
      'bag_cat_shield': 'الدروع',
      'bag_use': 'استخدام',
      'bag_pick_timer': 'اختر إجراءً جارياً لتسريعه',
      'bag_troop_upgrade': 'ترقية',
      'bag_no_running_timers': 'لا توجد إجراءات جارية حالياً',
      'bag_confirm_chest': 'فتح الصندوق وإضافة موارده لمدينتك؟',
      'bag_confirm_shield': 'تفعيل درع الحماية الآن؟',
      'bag_used_speedup': 'تم تطبيق التسريع بنجاح',
      'bag_used_shield': 'تم تفعيل درع الحماية',
      'rankings_title': 'الترتيب',
      'rankings_cities': 'المدن',
      'rankings_alliances': 'الأحلاف',
      'rankings_empty': 'لا توجد بيانات بعد',
      'rankings_your_rank': 'ترتيبك',
      'rankings_members': 'عضو',
      'rankings_not_in_alliance': 'لست عضواً في حلف بعد',
      'reinforce_title': 'تعزيز حليف',
      'reinforce_send': 'إرسال تعزيز حليف',
      'reinforce_sent': 'تم إرسال تعزيز حليف بنجاح',
      'reinforce_troops_only_note': 'جنود فقط — بدون بطل وبدون آلات حصار.',
      'reinforce_tab_garrisoned': 'مرابطة لديك',
      'reinforce_tab_incoming': 'في الطريق',
      'reinforce_tab_outgoing': 'مُرسَلة',
      'reinforce_empty_garrisoned': 'لا يوجد جنود حلفاء مرابطون في مدينتك حالياً.',
      'reinforce_empty_incoming': 'لا يوجد تعزيز حليف في طريقه إليك حالياً.',
      'reinforce_empty_outgoing': 'لم ترسل تعزيز حليف لأي مدينة حالياً.',
      'reinforce_withdraw': 'سحب',
      'reinforce_withdraw_confirm': 'هل تريد سحب جنودك العائدين من مدينة الحليف؟',
      'reinforce_withdrawn': 'جاري سحب جنودك إلى مدينتك',
      'reinforce_send_back': 'إرجاع',
      'reinforce_send_back_confirm': 'هل تريد إرجاع جنود هذا الحليف إلى مدينته؟',
      'reinforce_sent_back': 'تم إرجاع جنود الحليف إلى مدينته',
      'reinforce_build_embassy_hint': 'ابنِ دار السفراء لاستقبال تعزيز حليف في مدينتك.',
      'reinforce_ally_battle_losses': 'خسائر تعزيزك لمدينة',
      'scout_reinforcement_troops': 'جنود تعزيز حليف',
      'alliance_leader_label': 'القائد',
      'alliance_joined_success': 'تم الانضمام إلى الحلف',
      // Batch 20b: Rallies, War screen, Defense Line, Big Raider Camp
      'err_too_far_for_rally': 'جيشك أبعد من أن يصل قبل انطلاق الحشد.',
      'err_target_palace_too_low': 'قصر الهدف أقل من قصرك بـ 5 مستويات أو أكثر.',
      'err_march_cap_exceeded': 'عدد الجنود يتجاوز حد المسير المسموح.',
      'err_rally_full': 'اكتمل عدد المشاركين في الحشد.',
      'err_rally_capacity_exceeded': 'السعة المتبقية للحشد لا تكفي لهذا العدد.',
      'err_rally_already_launched': 'لا يمكن تنفيذ هذا الإجراء بعد انطلاق الحشد.',
      'err_rally_not_gathering': 'هذا الحشد لم يعد يقبل مشاركين جدد.',
      'err_kicked_from_rally': 'أخرجك القائد من هذا الحشد، ولا يمكنك العودة إليه.',
      'formation': 'التشكيلة',
      'rally_min_participants': 'إذا قلّ عدد المشاركين عن {n} عند الانطلاق، يُلغى الحشد.',
      'err_already_joined': 'لقد انضممت إلى هذا الحشد مسبقاً.',
      'err_not_same_alliance': 'هذا الإجراء متاح لأعضاء نفس الحلف فقط.',
      'err_not_rally_leader': 'فقط قائد الحشد يمكنه تنفيذ هذا الإجراء.',
      'err_not_rally_participant': 'أنت لست مشاركاً نشطاً في هذا الحشد.',
      'err_leader_must_cancel': 'على قائد الحشد إلغاء الحشد بدلاً من الانسحاب.',
      'err_invalid_rally_duration': 'مدة الحشد غير صالحة.',
      'err_rally_only_target': 'معسكر الغزاة الكبير لا يُهاجم إلا بحشد حلف.',
      'err_rally_march_cannot_recall': 'استخدم الانسحاب أو إلغاء الحشد قبل الانطلاق.',
      'war_screen_title': 'الحروب والحشود',
      'war_tab_rallies': 'الحشود',
      'war_tab_defense': 'الدفاع',
      'war_tab_history': 'السجل',
      'war_empty_rallies': 'لا توجد حشود جارية حالياً.',
      'war_empty_defense': 'لا توجد هجمات قادمة على مدن الحلف.',
      'war_updating': 'يتم التحديث…',
      'incoming_attack_banner_one': 'هجوم قادم على مدينتك · {t}',
      'incoming_attack_banner_two': 'هجومان قادمان على مدينتك · {t}',
      'incoming_attack_banner_few': '{n} هجمات قادمة على مدينتك · {t}',
      'incoming_attack_banner_many': '{n} هجوم قادم على مدينتك · {t}',
      'incoming_attacks_sheet_title': 'هجمات قادمة على مدينتك',
      'incoming_attacks_sheet_empty': 'لا توجد هجمات قادمة على مدينتك الآن.',
      'war_empty_history': 'لا توجد حشود سابقة في السجل.',
      'war_no_alliance_msg': 'يجب أن تنضم إلى حلف أولاً لمتابعة الحروب والحشود.',
      'war_join_alliance_btn': 'الانضمام إلى حلف',
      'war_incoming_rally': 'حشد قادم',
      'war_incoming_solo': 'هجوم فردي',
      'war_target_label': 'الهدف',
      'war_view_report_btn': 'عرض التقرير',
      'rally_open_title': 'فتح حشد',
      'rally_open_btn': 'فتح الحشد',
      'rally_join_title': 'انضمام للحشد',
      'rally_join_btn': 'انضمام',
      'rally_withdraw_btn': 'انسحاب',
      'rally_withdraw_confirm': 'هل تريد الانسحاب من الحشد وإعادة جيشك؟',
      'rally_cancel_btn': 'إلغاء الحشد',
      'rally_cancel_confirm': 'هل تريد إلغاء الحشد وإعادة جيوش جميع المشاركين؟',
      'rally_kick_btn': 'طرد',
      'rally_kick_confirm': 'هل تريد طرد {name} من الحشد؟',
      'rally_duration_label': 'مدة التجمع',
      'rally_minutes': '{m} د',
      'rally_leader_hero_label': 'بطل القائد (اختياري)',
      'rally_march_cap_label': 'حد المسير',
      'rally_remaining_cap_label': 'السعة المتبقية',
      'rally_travel_time_label': 'وقت الوصول',
      'rally_participants_label': 'المشاركون',
      'rally_status_gathering': 'تجمع',
      'rally_status_marching': 'في المسير',
      'rally_status_resolved': 'منتهٍ',
      'rally_status_cancelled': 'ملغى',
      'rally_winner_attacker': 'انتصار الحشد',
      'rally_winner_defender': 'هزيمة الحشد',
      'rally_winner_draw': 'تعادل',
      'rally_cancel_leader_cancelled': 'أُلغي بواسطة القائد',
      'rally_cancel_not_enough_participants': 'أُلغي (مشاركون غير كافين)',
      'rally_cancel_leader_left_alliance': 'أُلغي (مغادرة القائد)',
      'rally_cancel_target_disappeared': 'اختفى الهدف قبل الوصول',
      'rally_cancel_no_participants_remaining': 'انتهى دون مشاركين',
      'rally_shield_warning_title': 'تحذير: الدرع سينتهي',
      'rally_shield_warning_body': 'الحشد ضد مدينة لاعب سينهي درع مدينتك فوراً ولن يعود عند الإلغاء. هل تريد المتابعة؟',
      'big_raider_camp_name': 'معسكر غزاة كبير',
      'map_search_big_raider_camp': 'معسكر غزاة كبير',
      'map_action_rally': 'حشد',
      'defense_line_cap_label': 'سعة خط الدفاع',
      'defense_line_fighting': 'مقاتلو خط الدفاع',
      'defense_line_reserve': 'الاحتياط المحفوظ',
      'rally_participant_report_title': 'جيشك في الحشد',
      'rally_your_share': 'حصتك',
      'rally_total_loot': 'إجمالي غنائم الحشد',
      'rally_reward_capped': 'وصلت للحد اليومي لمكافآت المعسكرات',
      'rally_no_longer_available': 'هذا الحشد لم يعد متاحاً',
      'war_refresh_failed': 'تعذّر تحديث القائمة. اضغط زر التحديث للمحاولة مجدداً.',
      'mail_report_gone': 'هذا التقرير لم يعد موجوداً في بريدك.',
      'rally_chat_open_war': 'عرض الحشد',
      'rally_chat_notice_camp': 'حشد جديد ضد معسكر غزاة كبير (مستوى\u00A0{level}) ({x}, {y}) — الانطلاق خلال {m} د',
      'rally_chat_notice_city': 'حشد جديد ضد {target} ({x}, {y}) — الانطلاق خلال {m} د',
      'err_reinforce_no_hero': 'لا يمكن إرسال بطل مع تعزيز حليف.',
      'err_reinforce_no_siege': 'لا يمكن إرسال آلات حصار مع تعزيز حليف.',
      'err_cannot_reinforce_self': 'لا يمكنك إرسال تعزيز حليف لمدينتك.',
      'err_no_embassy': 'لا توجد دار سفراء في مدينة الحليف لاستقبال التعزيز.',
      'err_reinforce_capacity_exceeded': 'تجاوزت سعة دار السفراء المتاحة لدى الحليف.',
      'err_not_garrisoned': 'هذا الجيش غير مرابط في مدينتك حالياً.',
      'err_already_returned': 'عاد هذا الجيش بالفعل.',
      'err_different_kingdom': 'هذا الحلف في مملكة أخرى.',
      'settings_audio_motion': 'الصوت والحركة',
      'settings_music': 'الموسيقى',
      'settings_sfx': 'المؤثرات الصوتية',
      'settings_reduced_motion': 'تقليل الحركة',
      'settings_reduced_motion_note': 'يوقف حركات المدينة والانتقالات لتوفير البطارية.',
      'settings_notifications': 'الإشعارات',
      'settings_notifications_note':
          'اختيارك محفوظ، والإشعارات رح توصلك لما نشغّلها بالنسخة الجاية.',
      'settings_blocked': 'قائمة الحظر',
      'settings_messages': 'مين بيراسلني',
      'message_policy_everyone': 'الكل',
      'message_policy_friends_alliance': 'أصدقائي وحلفي',
      'message_policy_nobody': 'ولا حدا',
      'settings_blocked_note':
          'اللاعب المحظور ما بتظهرلك رسائله بالدردشة ولا طلباته للانضمام لحلفك.',
      'settings_no_blocked': 'ما حظرت حدا.',
      'settings_help': 'المساعدة',
      'settings_account': 'الحساب والخصوصية',
      'settings_load_error': 'ما قدرنا نجيب إعداداتك.',
      'copy_link': 'انسخ الرابط',
      'link_copied': 'انتسخ الرابط',
      'block_player': 'حظر',
      'unblock_player': 'فك الحظر',
      'block_player_ask':
          'بدك تحظر «{n}»؟ ما رح تشوف رسائله بالدردشة ولا طلباته للانضمام لحلفك.',
      'player_blocked': 'انحظر «{n}»',
      'notify_timers': 'خلص البناء أو التدريب أو البحث',
      'notify_attacks': 'هجوم جاي على مدينتك',
      'notify_gifts': 'الهدايا والصناديق الجاهزة',
      'notify_alliance': 'أخبار الحلف وطلبات المساعدة',
      'help_city_title': 'البناء والموارد',
      'help_city_body':
          'المزارع والمناشر والمحاجر بتنتج لحالها كل ساعة، والمخزن هو اللي بيحدد كم بتقدر تجمع. طوّر القصر عشان تفتح مباني وأراضي جديدة، لأن ما في مبنى بيعلى فوق مستواه.',
      'help_army_title': 'الجيش والجرحى',
      'help_army_body':
          'المشاة بيغلبوا الفرسان، والفرسان بيغلبوا الرماة، والرماة بيغلبوا المشاة. الجرحى بيتعالجوا بدار الشفاء، وفيك تعالجهم كلهم بكبسة. كل جندي بياكل قمح، وإذا خلص القمح بيضعف الجيش.',
      'help_heroes_title': 'الأبطال',
      'help_heroes_body':
          'استدعِ الأبطال بالأختام اللي بتكسبها من اللعب، أو بالاستدعاء المجاني. البطاقات بترفع نجوم البطل، والدينار بيرفع مستواه.',
      'help_gear_title': 'عتاد الأمير',
      'help_gear_body':
          'المواد بتجي من صندوقك اليومي ومن أعداء الخريطة. اصنع القطعة الرمادية من دار الصناعة، وبعدها ارفعها جودة ورا جودة. قطع الطقم الواحد بتعطي مكافأة زيادة.',
      'help_map_title': 'الخريطة والحلف',
      'help_map_body':
          'ابعث جيشك يجمع موارد أو يقاتل قطاع الطرق، وكل هجوم عليهم بياخد 10 همة. انضم لحلف عشان يقصّروا وقت بنائك، والدرع بيحمي مدينتك من الهجوم.',
      'err_unknown_player': 'ما لقينا هاللاعب.',
      'err_cannot_block_self': 'ما بتقدر تحظر حالك.',
      'err_block_list_full': 'قائمة الحظر مليانة، شيل حدا منها أول.',
      // Alliance chat (Batch 15a)
      'alliance_chat_title': 'دردشة الحلف',
      'alliance_chat_empty': 'ما في رسائل بعد. ابدأ المحادثة مع حلفائك!',
      'alliance_chat_load_error': 'تعذّر تحميل الدردشة.',
      'alliance_chat_retry': 'إعادة المحاولة',
      'alliance_chat_edit': 'تعديل',
      'alliance_chat_delete': 'حذف',
      'alliance_chat_new_messages': 'رسائل جديدة',
      'alliance_chat_load_older': 'تحميل رسائل أقدم',
      'alliance_chat_hint': 'اكتب رسالة لحلفائك...',
      'alliance_chat_send': 'إرسال',
      'alliance_chat_sending': 'جاري الإرسال...',
      'alliance_chat_send_failed': 'فشل الإرسال',
      'alliance_chat_report': 'إبلاغ عن الرسالة',
      'alliance_chat_report_ask': 'هل تريد الإبلاغ عن رسالة «{n}» للمراجعة؟',
      'alliance_chat_reported': 'تم إرسال البلاغ للمراجعة.',
      'alliance_chat_kicked': 'لم تعد عضواً في هذا الحلف.',
      'player_profile': 'الملف',
      'profile_emir_level': 'مستوى الأمير',
      'profile_no_alliance': 'بدون حلف',
      'player_unblocked': 'تم فك الحظر عن «{n}».',
      'report_player': 'إبلاغ عن اللاعب',
      'report_player_why': 'شو سبب الإبلاغ عن «{n}»؟',
      'report_reason_offensive_name': 'اسم مسيء',
      'report_reason_harassment': 'إساءة أو مضايقة',
      'report_reason_impersonation': 'انتحال شخصية',
      'report_reason_other': 'سبب آخر',
      'close': 'إغلاق',
      'err_chat_rate_limited': 'أرسلت رسائل كثيرة بسرعة، انتظر قليلاً.',
      'err_message_too_long': 'الرسالة أطول من الحد المسموح.',
      'err_empty_message': 'لا يمكن إرسال رسالة فارغة.',
      'err_invalid_client_message_id': 'تعذّر إرسال الرسالة، حاول مجدداً.',
      'err_duplicate_client_message_id': 'تم إرسال هذه الرسالة مسبقاً.',
      // Mail & world map coordinates (Batch 10)
      'report_title': 'تقرير المعركة',
      'report_tab_summary': 'الملخص',
      'report_tab_armies': 'تفاصيل الجيوش',
      'report_tab_rounds': 'الجولات',
      'report_won': 'نصر',
      'report_held': 'صمدت',
      'report_rally_won': 'نصر الحشد',
      'report_vs': 'ضد',
      'report_attack_on': 'الهجوم على {n}',
      'report_defend_from': 'الدفاع عن المدينة ضد {n}',
      'report_lost_power': 'القوة المفقودة',
      'report_army': 'الجيش',
      'report_killed': 'قتلى العدو',
      'report_survivors': 'الناجون',
      'report_loot': 'الغنائم',
      'report_why_won': 'ليش فزت؟',
      'report_why_lost': 'ليش خسرت؟',
      'report_defense': 'الدفاع',
      'report_won_res': '+{n} من الموارد',
      'report_lost_res': 'خسرت {n} من الموارد',
      'report_killed_n': 'قتلت {n}',
      'report_left': 'بقي',
      'report_hurt': 'جريح',
      'report_dead': 'قتيل',
      'report_no_details': 'ما في تفاصيل لهاي المعركة.',
      'log_title': 'سجل المعارك',
      'log_select_all': 'اختيار الكل',
      'log_unselect': 'إلغاء الاختيار',
      'log_mark_read': 'مقروء',
      'log_delete_many_title': 'حذف الرسائل',
      'log_delete_many_body': 'بدك تحذف الرسائل المختارة ({n})؟',
      'log_delete_unclaimed_many': 'في رسائل مختارة ({n}) فيها جوائز ما استلمتها. الحذف بيضيّعها.',
      'log_deleting_progress': 'جاري حذف الرسائل: {done} من {total}',
      'log_reading_progress': 'جاري تعليم القراءة: {done} من {total}',
      'scout_report_title': 'تقرير الاستطلاع',
      'scout_success': 'نجح الاستطلاع',
      'scout_word': 'استطلاع',
      'scout_army': 'الجيش المدافع',
      'scout_no_shield': 'ما في درع',
      'today_at': 'اليوم {n}',
      'yesterday_at': 'أمس {n}',
      'yesterday': 'أمس',
      'just_now': 'الآن',
      'time_ago': 'قبل {n}',
      'bag_tab_all': 'الكل',
      'bag_tab_resource_chest': 'موارد',
      'bag_tab_speedup': 'تسريع',
      'bag_tab_shield': 'دروع',
      'bag_owned': 'عندك {n}',
      'bag_about_speedup': 'بينقص {n} من بناء أو بحث أو تدريب أو علاج شغّال.',
      'bag_about_chest': 'بتفتحه وبتنزل موارده على مدينتك.',
      'bag_about_shield': 'بيحمي مدينتك من الهجوم والاستطلاع {n}. بينكسر إذا هاجمت أو استطلعت.',
      'mail_title': 'البريد',
      'mail_tab_battle': 'المعارك',
      'mail_tab_scout': 'الاستطلاع',
      'mail_tab_system': 'النظام',
      'mail_tab_starred': 'المفضلة',
      'mail_star': 'نجمة',
      'mail_unstar': 'شيل النجمة',
      'mail_expired': 'خلصت مدتها',
      'mail_share': 'شارك مع الحلف',
      'mail_shared': 'التقرير اننشر بدردشة الحلف.',
      'mail_open_report': 'اعرض التقرير',
      'smart_speedup': 'تسريع ذكي',
      'smart_speedup_spends': 'بينصرف: {item}',
      'smart_speedup_after': 'بيضل على المؤقت: {t}',
      'smart_speedup_left': 'بيضل بالحقيبة: {n}',
      'smart_speedup_none': 'ما في تسريع بالحقيبة. جرّب الذهب أو استنى.',
      'smart_speedup_use': 'استعمل',
      'speedup_minutes': 'تسريع {n} دقيقة',
      'cancel_action': 'إلغاء',
      'cancel_timer_button': 'إلغاء المؤقت',
      'cancel_confirm_title': 'تلغي المؤقت؟',
      'cancel_refund': 'بيرجعلك: {r}',
      'cancel_no_speedup_refund': 'التسريعات اللي انصرفت عليه ما بترجع.',
      'cancel_confirm_yes': 'إلغاء',
      'cancel_keep': 'خليه',
      'cancel_refund_full': 'بيرجعلك كل اللي دفعته على هالمؤقت.',
      'alliance_needs_palace': 'قصر {n}+',
      'alliance_needs_power': 'قوة {n}+',
      'alliance_lacks': 'بينقصك: {x}',
      'alliance_lacks_palace': '{n} مستوى قصر',
      'alliance_lacks_power': '{n} قوة',
      'week_day_1': 'الإثنين',
      'week_day_2': 'الثلاثاء',
      'week_day_3': 'الأربعاء',
      'week_day_4': 'الخميس',
      'week_day_5': 'الجمعة',
      'week_day_6': 'السبت',
      'week_day_7': 'الأحد',
      'week_empty': 'ما في جدول هلأ.',
      'events_tab_week': 'جدول الأسبوع',
      'week_today': 'اليوم',
      'week_tip': 'بكرا {day}: {tip}',
      'week_tip_upgrade_building': 'يوم البناء، وفّر تسريعاتك',
      'week_tip_start_research': 'يوم البحث، خلّي بيت الحكمة فاضي',
      'week_tip_hero_action': 'يوم الأبطال، جهّز خبرة بطلك',
      'week_tip_train_troops': 'يوم التدريب، فاضي معسكرك',
      'week_tip_alliance_action': 'يوم الحلف، ساعد رفاقك',
      'week_tip_map_march': 'يوم المسير، جهّز جيشك',
      'week_tip_any': 'يوم مفتوح، اعمل اللي بدك',
      'week_event_starts': 'بيبلّش: {name}',
      'week_event_ends': 'بيخلص: {name}',
      'week_event_running': 'شغّال: {name}',
      'alliance_settings': 'إعدادات الحلف',
      'alliance_settings_desc': 'الوصف',
      'alliance_settings_mode': 'طريقة الانضمام',
      'alliance_settings_palace': 'أقل قصر للانضمام',
      'alliance_settings_power': 'أقل قوة للانضمام',
      'alliance_settings_none': 'بدون شرط',
      'alliance_settings_save': 'احفظ',
      'alliance_settings_saved': 'انحفظت إعدادات الحلف.',
      'alliance_donations_card': 'ترتيب التبرعات',
      'alliance_donations_sub': 'هالأسبوع والمجموع',
      'alliance_donations_week': 'هالأسبوع',
      'alliance_donations_total': 'المجموع',
      'alliance_donations_since': 'بنسجّل من {d}',
      'alliance_donations_none': 'ما في تبرعات مسجّلة بعد.',
      'alliance_donations_me': 'أنا',
      'alliance_donations_all': 'مجموع الحلف',
      'err_alliance_palace_too_low': 'قصرك أقل من المطلوب بهالحلف.',
      'err_alliance_power_too_low': 'قوتك أقل من المطلوب بهالحلف.',
      'err_invalid_min_palace': 'مستوى القصر المطلوب مش صح.',
      'err_gift_code_invalid': 'الكود غلط أو منتهي.',
      'err_gift_code_used': 'هاد الكود استعملته قبل.',
      'err_gift_code_gold_too_high': 'الكود بيحمل ذهب أكتر من المسموح.',
      'err_gift_code_reward_forbidden': 'هاد الكود فيه شي ممنوع.',
      'err_gift_code_reward_invalid': 'هدية الكود فيها غلط.',
      'err_gift_code_max_uses_invalid': 'عدد مرات استعمال الكود غلط.',
      'err_code_taken': 'هاد الكود موجود من قبل.',
      'gift_code': 'كود الهدية',
      'gift_code_hint': 'اكتب الكود هون',
      'gift_code_redeem': 'استلم',
      'gift_code_invalid': 'الكود غلط أو منتهي.',
      'gift_code_used': 'هاد الكود استعملته قبل.',
      'gift_code_too_many': 'محاولات كتير. استنى شوي.',
      'next_steps_title': 'شو أعمل هلأ؟',
      'next_steps_empty': 'ما في شي مستعجل هلأ. ارتاح شوي.',
      'next_steps_go': 'روح',
      'next_steps_failed': 'ما قدرنا نجيب الاقتراحات.',
      'ns_claim_reward': 'عندك {n} جائزة جاهزة للاستلام.',
      'ns_upgrade_building': 'البنّاء فاضي: ارفع {b} للمستوى {n}.',
      'ns_upgrade_for_palace': 'القصر الجاي بدو {b} مستوى {n}.',
      'ns_free_builder': 'البنّاء فاضي وعندك مبنى جاهز للترقية.',
      'ns_start_research': 'بيت الحكمة فاضي: ابدأ بحث.',
      'ns_train_troops': 'المعسكر فاضي: درّب جنود.',
      'ns_heal_wounded': 'عندك {n} جريح بالمستشفى.',
      'ns_level_up_hero': 'بطلك جمع خبرة كفاية: اطلع مستوى.',
      'ns_palace_requirement': 'قبل ترقية القصر: {b} لازم يوصل مستوى {n}.',
      'exposed_line': 'مدينتك مكشوفة: ما في درع ولا جندي بالبيت.',
      'exposed_shield': 'درع',
      'exposed_recall': 'رجّع الجيش',
      'revenge_title': 'اللي هاجموني',
      'revenge_empty': 'ما حدا هاجمك بآخر ٣ أيام.',
      'revenge_attacks': 'هجمات: {n}',
      'revenge_took': 'أخذ منك',
      'revenge_show_on_map': 'اعرضه على الخريطة',
      'revenge_shielded': 'عليه درع.',
      'revenge_palace_gap': 'فرق القصر بيمنع الهجوم.',
      'revenge_same_alliance': 'هو هلأ معك بنفس الحلف.',
      'revenge_blocked': 'ما بينفع تهاجمه هلأ.',
      'social_title': 'الأصدقاء والرسائل',
      'social_friends': 'الأصدقاء',
      'social_messages': 'الرسائل',
      'social_search_hint': 'دوّر باسم المدينة',
      'social_search_results': 'نتائج البحث',
      'social_add': 'أضِف',
      'social_requests': 'طلبات صداقة',
      'social_accept': 'اقبل',
      'social_decline': 'ارفض',
      'social_my_friends': 'أصدقائي',
      'social_no_friends': 'ما عندك أصدقاء لسا. دوّر باسم مدينة وأضِفها.',
      'social_message': 'رسالة',
      'social_remove': 'احذف',
      'social_no_messages': 'ما في رسائل.',
      'social_message_hint': 'اكتب رسالة',
      'social_seen_today': 'اليوم',
      'social_seen_days': 'من يوم لثلاثة',
      'social_seen_week': 'من ثلاثة لسبعة',
      'social_seen_long': 'من مدة',
      'mail_empty': 'ما في رسائل بهالقسم حالياً.',
      'mail_claim_all': 'استلام الكل',
      'mail_mark_all_read': 'قراءة الكل',
      'mail_claim': 'استلام المرفقات',
      'mail_claimed': 'تم الاستلام',
      'mail_delete': 'حذف',
      'mail_delete_unclaimed_title': 'حذف رسالة بمرفقات',
      'mail_delete_unclaimed_body':
          'هالرسالة فيها مرفقات ما انستلمت لسا. إذا حذفتها بتروح عليك.',
      'mail_welcome_title': 'أهلاً بك في فجر الأندلس',
      'mail_welcome_body':
          'يا أمير، هذه هدية البداية لمساعدتك في إعمار مدينتك وتجهيز جيشك. تفقّد البريد دوماً لتقارير المعارك والاستطلاع ورسائل النظام.',
      'mail_battle_victory': 'نصر ضد {n}',
      'mail_battle_defeat': 'هزيمة أمام {n}',
      'mail_battle_draw': 'تعادل مع {n}',
      'mail_scout_title': 'استطلاع {n}',
      'mail_unread_tag': 'جديد',
      'mail_attachments_tag': 'مرفقات',
      'mail_battle_reasons': 'سبب النتيجة',
      'mail_reason_type_counter_win': 'تفوق نوع الجيش',
      'mail_reason_type_counter_lose': 'تفوق نوع جيش الخصم',
      'mail_reason_formation_win': 'تفوق التشكيلة',
      'mail_reason_formation_lose': 'تفوق تشكيلة الخصم',
      'mail_reason_heroes_win': 'تفوق الأبطال',
      'mail_reason_heroes_lose': 'تفوق أبطال الخصم',
      'mail_reason_wall_win': 'حماية السور',
      'mail_reason_wall_lose': 'صمود سور الخصم',
      'mail_reason_siege_wall_win': 'المنجنيق أضعف السور',
      'mail_reason_siege_wall_lose': 'منجنيق الخصم أضعف السور',
      'mail_reason_army_size_win': 'تفوق حجم الجيش',
      'mail_reason_pursuit_win': 'لاحقنا جيشهم وهو منهزم',
      'mail_reason_pursuit_lose': 'جيشنا انهزم ولاحقوه',
      'mail_reason_army_size_lose': 'تفوق حجم جيش الخصم',
      'mail_reason_hungry_win': 'نقص القمح أضعف الخصم',
      'mail_reason_hungry_lose': 'نقص القمح أضعف جيشك',
      'mail_reason_even_match': 'معركة متكافئة',
      'mail_armies_and_losses': 'الجيشين والخسائر',
      'mail_attacker_side': 'المهاجم',
      'mail_defender_side': 'المدافع',
      'mail_initial': 'الأصل',
      'mail_remaining': 'المتبقي',
      'hero': 'البطل',
      'mail_replay_rounds': 'عرض الجولات',
      'mail_scout_resources': 'الموارد',
      'mail_scout_troops': 'تفاصيل القوات',
      'mail_scout_watchtower_hint':
          'طوّر برج المراقبة للمستوى 3 لكشف تفاصيل أنواع القوات.',
      'mail_view_on_map': 'عرض على الخريطة',
      'mail_expires_in_days': 'تنتهي خلال {n}',
      'mail_expires_today': 'تنتهي اليوم',
      'err_mail_not_found': 'الرسالة غير موجودة.',
      'err_mail_expired': 'انتهت صلاحية هذه الرسالة.',
      'err_no_attachments': 'ما في مرفقات بهذه الرسالة.',
      'map_jump_coords': 'إحداثيات',
      'map_jump_title': 'الانتقال لإحداثيات',
      'map_jump_go': 'انتقال',
      'map_jump_invalid': 'أدخل إحداثيات صحيحة بين 0 و {n}.',
      'map_my_city': 'مدينتي',
      'map_rallies': 'الحشود',
      'map_reports': 'التقارير',
      'map_skills': 'المهارات',
      'map_search_short': 'بحث',
      'map_to_city': 'المدينة',
      'map_distance': 'المسافة: {n}',
      'map_palace_of': 'القصر {n}',
      'march_more': 'باقي الحملات: {n}',
      'march_less': 'إخفاء',
      'march_news_arrived': 'وصل جيشك',
      'march_news_home': 'رجع جيشك',
      'march_news_victory': 'انتصر جيشك',
      'march_news_defeat': 'خسر جيشك',
      'march_news_draw': 'انتهت المعركة بالتعادل',
      'march_news_gathered': 'جمع جيشك الموارد وراجع',
      'target_rewards': 'ممكن تكسب',
      'target_power': 'القوة المقترحة',
      'target_my_power': 'قوة كل جيشك',
      'win_chance_easy': 'فرصة فوز عالية',
      'win_chance_even': 'فرصة فوز متوسطة',
      'win_chance_hard': 'فرصة فوز ضعيفة',
      'march_prepare': 'تجهيز المسير',
      'march_go': 'انطلاق',
      'march_total': 'المجموع',
      'march_arrival': 'الوصول بعد',
      'march_pick_hero': 'اختر البطل',
      'march_troops': 'الجنود',
      // Batch 11 — New-player onboarding & 3-day starter quests
      'tut_upgrade_palace_2': 'طوّر القصر للمستوى 2 لفتح مبانٍ جديدة.',
      'tut_build_warehouse': 'ابنِ المخزن لحفظ مواردك من النهب.',
      'tut_train_first_troops': 'درّب 200 جندي من الثكنة لتشكيل جيشك.',
      'tut_build_hero_hall': 'ابنِ دار الأبطال لاستدعاء القادة.',
      'tut_recruit_first_hero':
          'استدعِ أول بطل قتالي مجاناً (بطل نادر مضمون).',
      'tut_upgrade_palace_3': 'طوّر القصر للمستوى 3 لفتح بيت الحكمة.',
      'tut_first_research': 'ابنِ بيت الحكمة وابدأ أول بحث علمي.',
      'tut_first_bandit_battle':
          'اهجم على معسكر قطاع الطرق القريب على الخريطة.',
      'tut_open_mail': 'افتح البريد واقرأ تقرير معركتك أو رسالة الترحيب.',
      'tut_claim_daily_quest': 'افتح المهام اليومية واستلم أول صندوق مكافآت.',
      'tut_skip_confirm_title': 'تخطي دليل البداية؟',
      'tut_skip_confirm_body':
          'يمكنك إعادة تشغيل دليل البداية في أي وقت من الإعدادات دون خسارة ما استلمته.',
      'tut_resume': 'إعادة دليل البداية',
      'tut_resumed': 'تمت إعادة تشغيل دليل البداية',
      'speedup_free_mark': 'مجاني',
      'beginner_speedup': 'تسريع مجاني (باقي {n})',
      'err_no_beginner_speedups': 'خلصت تسريعات البداية المجانية.',
      'err_beginner_speedups_expired':
          'انتهت صلاحية تسريعات البداية (7 أيام).',
      'err_timer_too_long':
          'تسريع البداية المجاني للمؤقتات حتى 15 دقيقة فقط.',
      'err_starter_day_locked': 'تفتح هذه المهمة في يومها المحدد.',
      'err_starter_expired': 'انتهت مهلة مهام البداية.',
      'err_starter_quest_not_ready': 'أكمل شرط المهمة أولاً.',
      'tab_starter': 'البداية',
      'starter_title': 'مهام البداية (أول 3 أيام)',
      'starter_day_n': 'اليوم {n}',
      'starter_locked_day': 'يفتح في اليوم {n}',
      'sq_d1_palace_3': 'ارفع القصر إلى المستوى 3',
      'sq_d1_train_30': 'درّب 300 جندي',
      'sq_d1_gather_once': 'أرسل حملة جمع موارد على الخريطة',
      'sq_d1_heroes_2': 'جنّد بطلين في دار الأبطال',
      'sq_d2_palace_4': 'ارفع القصر إلى المستوى 4',
      'sq_d2_build_hospital': 'ابنِ دار الشفاء',
      'sq_d2_join_or_create_alliance': 'انضم أو أنشئ حلفاً',
      'sq_d2_research_2': 'أكمل مستويين من الأبحاث',
      'sq_d3_palace_5': 'ارفع القصر إلى المستوى 5',
      'sq_d3_hero_level_5': 'ارفع مستوى أي بطل إلى 5',
      'sq_d3_win_pve_3': 'اربح 3 معارك ضد أعداء الخريطة',
      'sq_d3_power_1500': 'صل بقوتك إلى 1,500',
    },
    'en': {
      'app_title': 'Fajr al-Andalus',
      'tagline':
          'Build your city, gather heroes, forge the glory of al-Andalus',
      'login': 'Sign in',
      'register': 'Create account',
      'logout': 'Sign out',
      'logout_confirm': 'Sign out of your account? Your city stays as it is and waits for your next sign-in.',
      'email': 'Email',
      'password': 'Password',
      'player_name': 'Emir name',
      'city_name': 'City name (optional)',
      'have_account': 'I have an account',
      'no_account': 'Create a new account',
      'required': 'Required',
      'invalid_email': 'Invalid email',
      'password_short': 'At least 8 characters',
      'name_length': '3 to 20 characters',
      'error_network':
          "Can't reach the server. Check your connection and try again.",
      'error_unknown': 'Something went wrong. Try again.',
      'err_action_not_helpable': 'This request cannot be helped.',
      'err_action_not_pending': 'This request is not in progress.',
      'err_already_arrived': 'The troops have already arrived.',
      'err_already_unlocked': 'Already unlocked.',
      'err_cannot_help_self': 'You cannot help yourself.',
      'err_cannot_kick_leader': 'The alliance leader cannot be removed.',
      'err_fake_billing_forbidden_in_production': 'Fake billing is not allowed on the live server.',
      'err_favorites_full': 'Your favorites list is full.',
      'err_google_play_auth_failed': 'Google Play verification failed. Try again.',
      'err_invalid_count': 'Invalid count.',
      'err_invalid_donation_resource': 'This resource cannot be donated.',
      'err_invalid_emblem': 'Invalid emblem.',
      'err_invalid_item': 'That item is not a training book.',
      'err_mail_starred': 'A favourite mail cannot be deleted. Remove the star first.',
      'err_already_friends': 'You are already friends.',
      'err_request_pending': 'There is already a pending request.',
      'err_too_many_requests': 'Too many pending requests.',
      'err_friend_list_full': 'Your friend list is full.',
      'err_no_request': 'There is no request.',
      'err_own_request': 'That request is yours.',
      'err_not_friends': 'You are not friends.',
      'err_invalid_policy': 'Unknown option.',
      'err_invalid_message': 'The message is empty or too long.',
      'err_cannot_message': 'This player cannot receive your message.',
      'err_message_rate_limited': 'Too many messages. Slow down.',
      'err_self_target': 'That is your own city.',
      'err_city_not_found': 'No such city in your kingdom.',
      'err_blocked': 'This player cannot be added.',
      'err_mail_star_limit': 'You reached the limit of favourite mails.',
      'err_mail_not_yours': 'That mail is not yours.',
      'err_mail_not_a_report': 'This mail has no battle report to share.',
      'err_no_alliance': 'Join an alliance first.',
      'err_not_in_alliance': 'You are not in an alliance.',
      'err_message_not_in_alliance': 'That message is not in your alliance.',
      'err_report_gone': 'That battle report is no longer available.',
      'err_report_already_shared': 'This report is already in the alliance chat.',
      'err_share_rate_limited': 'Too many shares. Try again later.',
      'err_not_a_share': 'That message does not carry a report.',
      'err_invalid_item_quantity': 'Invalid item quantity.',
      'err_invalid_join_mode': 'Invalid join mode.',
      'err_invalid_moderation_action': 'Invalid moderation action.',
      'err_invalid_preset_slot': 'Invalid preset slot.',
      'err_invalid_purpose': 'Invalid purpose.',
      'err_invalid_rank': 'Invalid rank.',
      'err_invalid_report_reason': 'Invalid report reason.',
      'err_invalid_report_target': 'Invalid report target.',
      'err_invalid_request': 'Invalid request.',
      'err_invalid_slot': 'Invalid slot.',
      'err_invalid_socket': 'Invalid gem socket.',
      'err_invalid_target_type': 'Invalid target type.',
      'err_invalid_troop_count': 'Invalid troop count.',
      'err_invalid_troop_tier': 'Invalid troop tier.',
      'err_invalid_troop_type': 'Invalid troop type.',
      'err_no_shots_submitted': 'No screenshots were submitted.',
      'err_not_enough_items': 'Not enough items.',
      'err_out_of_bounds': 'That place is outside the map.',
      'err_target_not_found': 'Target not found.',
      'err_tutorial_already_completed': 'The tutorial is already completed.',
      'err_unknown_achievement': 'Unknown achievement.',
      'err_unknown_alliance_tech': 'Unknown alliance tech.',
      'err_unknown_banner': 'Unknown banner.',
      'err_unknown_chest': 'Unknown chest.',
      'err_unknown_event': 'Unknown event.',
      'err_unknown_formation': 'Unknown formation.',
      'err_unknown_gem': 'Unknown gem.',
      'err_unknown_hero': 'Unknown hero.',
      'err_unknown_item': 'Unknown item.',
      'err_unknown_material': 'Unknown material.',
      'err_unknown_milestone': 'Unknown milestone.',
      'err_unknown_pet': 'Unknown pet.',
      'err_unknown_preset': 'Unknown preset.',
      'err_unknown_product': 'Unknown product.',
      'err_unknown_quality': 'Unknown quality.',
      'err_unknown_set': 'Unknown set.',
      'err_unknown_shield': 'Unknown shield.',
      'err_unknown_shop_item': 'Unknown shop item.',
      'err_unknown_skill': 'Unknown skill.',
      'err_unknown_slot': 'Unknown slot.',
      'err_unknown_starter_quest': 'Unknown starter quest.',
      'err_unknown_tier': 'Unknown tier.',
      'err_unknown_title': 'Unknown title.',
      'err_unknown_troop': 'Unknown troop.',
      'err_unknown_tutorial_step': 'Unknown tutorial step.',
      'err_unknown_type': 'Unknown type.',
      'error_no_kingdom': 'No kingdom is open right now. Try later.',
      'retry': 'Retry',
      'my_city': 'My city',
      'power': 'Power',
      'power_breakdown': 'Power breakdown',
      'power_breakdown_note': 'Soldiers on the march or being upgraded count. Wounded ones count again once healed.',
      'power_part_buildings': 'Buildings',
      'power_part_troops': 'Troops',
      'power_part_research': 'Research',
      'power_part_heroes': 'Heroes',
      'power_part_emir': 'Emir and gear',
      'power_part_pets': 'Pets',
      'hero_books': 'Training books',
      'bag_tab_hero_book': 'Training books',
      'bag_use_hero_book': 'Use',
      'hero_books_hint': 'They come from Big Raider Camps',
      'hero_books_max': 'Max',
      'hero_books_use': 'Use',
      'hero_books_result': 'Level {from} to {to}',
      'hero_books_power': 'Power {from} to {to}',
      'hero_xp': 'XP',
      'emir_info': 'Emir info',
      'emir_info_power': 'Power',
      'emir_info_record': 'Battle record',
      'emir_info_economy': 'Economy',
      'emir_info_military': 'Military bonuses',
      'emir_no_battles': 'No battles yet',
      'emir_open_power': 'Power breakdown',
      'emir_open_bonuses': 'Bonus breakdown',
      'record_attack_wins': 'Attack wins',
      'record_attack_losses': 'Attack losses',
      'record_defense_wins': 'Defense wins',
      'record_defense_losses': 'Defense losses',
      'record_pve_wins': 'Camp wins',
      'record_pve_losses': 'Camp losses',
      'record_win_rate': 'Win rate',
      'palace_milestones': 'Palace milestones',
      'milestone_kind_building': 'New building',
      'milestone_kind_plot': 'New plot',
      'milestone_kind_builder': 'Extra builder',
      'milestone_kind_requires': 'Upgrade needs',
      'milestone_levels_left': '{n} levels to go',
      'milestone_reached': 'Reached',
      'milestone_any_camp': 'Any camp',
      'building_levels': 'All levels',
      'levels_my_level': 'My level',
      'levels_cost': 'Cost',
      'eff_production_per_hour': 'Production per hour',
      'eff_capacity': 'Warehouse capacity',
      'eff_protected': 'Protected from raiding',
      'eff_training_batch_cap': 'Training batch',
      'eff_training_speed': 'Training speed',
      'eff_top_tier': 'Top tier',
      'eff_hospital_capacity': 'Hospital capacity',
      'eff_march_cap': 'March capacity',
      'eff_reinforcement_capacity': 'Reinforcement capacity',
      'eff_defense_line_cap': 'Defense line',
      'eff_hero_level_cap': 'Hero level cap',
      'eff_research_unlocked': 'Research open',
      'palace_level': 'Palace level',
      'kingdom': 'Kingdom',
      'coordinates': 'Coordinates',
      'buildings': 'Buildings',
      'level': 'Lv',
      'level_short': 'Lv',
      'per_hour': '/h',
      'plot': 'Plot',
      'gold': 'Gold',
      'res_wheat': 'Wheat',
      'res_wood': 'Wood',
      'res_stone': 'Stone',
      'res_dinar': 'Dinar',
      'res_iron': 'Iron',
      'b_palace': 'Palace',
      'b_farm': 'Farm',
      'b_sawmill': 'Sawmill',
      'b_quarry': 'Quarry',
      'b_iron_mine': 'Iron mine',
      'b_market': 'Market',
      'b_warehouse': 'Warehouse',
      'b_barracks': 'Barracks',
      'b_infantry_camp': 'Infantry Camp',
      'b_archery_camp': 'Archery Camp',
      'b_cavalry_camp': 'Cavalry Camp',
      'b_siege_workshop': 'Siege Workshop',
      'b_any_camp': 'Any Camp',
      'b_drill_ground': 'Drill ground',
      'b_hospital': 'Hospital',
      'b_house_of_wisdom': 'House of Wisdom',
      'b_wall': 'Wall',
      'b_hero_hall': 'Hero hall',
      'b_forge': 'Forge',
      'b_embassy': 'Embassy',
      'b_watchtower': 'Watchtower',
      'b_mews': 'Mews',
      'upgrade': 'Upgrade',
      'build': 'Build',
      'upgrade_to': 'Upgrade to level {n}',
      'build_title': 'Build {n}',
      'cost': 'Cost',
      'duration': 'Time',
      'power_gain': 'Power',
      'production': 'Production',
      'max_level': 'This building is at its highest level',
      'needs_palace': 'Needs palace level {n}',
      'needs_building': 'Needs {b} level {n}',
      'warehouse_capacity': 'Storage capacity',
      'warehouse_protected': 'Loot protection',
      'warehouse_wheat_note': 'Your army does not eat the protected wheat.',
      'warehouse_after_upgrade': 'After upgrade',
      'production_paused_over_capacity': 'Production paused until you spend',
      'exact_balance': 'Current balance',
      'exact_cost': 'Required cost',
      'thousand_short': 'K',
      'million_short': 'M',
      'billion_short': 'B',
      'builders_busy': 'The builders are busy',
      'builders_idle': 'Builders ready',
      'builders': 'Builders',
      'builder_slot_n': 'Builder {n}',
      'builder_idle_short': 'Idle',
      'second_builder_locked': 'Unlocks at palace {n}',
      'second_builder_unlocked': 'Congrats! Your permanent 2nd builder is now unlocked.',
      'speedup_short': 'Speed up',
      'details_short': 'Details',
      'radial_train': 'Train',
      'radial_heal': 'Heal',
      'radial_forge': 'Forge',
      'radial_hunt': 'Hunt',
      'radial_reinforce': 'Reinforce',
      'finish_free': 'Finish free',
      'spend_gold_title': 'Spend gold?',
      'spend_gold_confirm': 'Pay',
      'spend_gold_price': 'Price',
      'spend_gold_after': 'Balance after',
      'spend_gold_finish': 'Finish {n} now?',
      'spend_gold_train': 'Finish the training now?',
      'spend_gold_heal': 'Finish the healing now?',
      'spend_gold_repair': 'Finish the repair now?',
      'spend_gold_shield': 'Buy {n} and raise it now?',
      'spend_gold_loadout': 'Open another loadout slot?',
      'finish_gold': 'Finish now · {n} gold',
      'under_construction': 'Under construction',
      'upgrading': 'Upgrading',
      'locked': 'Locked',
      'opens_at_palace': 'Opens at palace {n}',
      'empty_plot': 'Empty plot',
      'empty_slot': 'Empty ground',
      'choose_building': 'Choose what to build here',
      'not_enough': 'Not enough resources',
      'city_info': 'City info',
      'tap_hint': 'Tap any building to upgrade it',
      'desc_palace': 'The heart of the city. Every building follows its level.',
      'desc_farm': 'Grows wheat to feed the army.',
      'desc_sawmill': 'Produces wood for building.',
      'desc_quarry': 'Produces stone for walls and great buildings.',
      'desc_iron_mine': 'Produces iron for high-level buildings and deep research.',
      'desc_market': 'Produces dinars and opens trade.',
      'desc_warehouse': 'Raises resource storage.',
      'desc_barracks': 'Trains soldiers.',
      'desc_drill_ground': 'Raises the troops per march.',
      'desc_hospital': 'Heals the wounded after battle.',
      'desc_house_of_wisdom': 'Research and science.',
      'desc_wall': 'Protects the city from attacks.',
      'desc_hero_hall': 'Summon and train heroes.',
      'desc_forge': 'Crafts gear for the emir.',
      'desc_embassy': 'Helps allies and their reinforcements.',
      'desc_watchtower': 'Spots incoming armies.',
      'desc_mews': 'Raises falcons for the hunt.',
      'err_not_enough_resources': 'Not enough resources for this upgrade.',
      'err_builder_busy': 'Builders are busy. Wait or speed up.',
      'err_already_upgrading': 'This building is already upgrading.',
      'err_palace_too_low': 'Upgrade the palace first.',
      'err_max_level': 'Highest level reached.',
      'err_locked': 'Opens at a higher palace level.',
      'err_plot_locked': 'This plot opens at a higher palace level.',
      'err_plot_taken': 'This plot is in use.',
      'err_plot_reserved': 'This plot is reserved for the Iron Mine.',
      'err_wrong_plot': 'This building can only be built on its dedicated plot.',
      'err_missing_prerequisite_building': 'Upgrade the required buildings first.',
      'err_plot_required': 'Choose a free plot outside the wall.',
      'err_already_built': 'Already built.',
      'err_not_free_yet': 'Free finish opens in the last 3 minutes.',
      'err_not_enough_gold': 'Not enough gold.',
      'err_action_done': 'This timer has finished.',
      'menu_heroes': 'Heroes',
      'menu_army': 'Army',
      'menu_map': 'Map',
      'menu_alliance': 'Alliance',
      'menu_bag': 'Bag',
      'menu_gifts': 'Gifts',
      'menu_tasks': 'Tasks',
      'menu_events': 'Events',
      'side_menu_show': 'Show side buttons',
      'side_menu_hide': 'Hide side buttons',
      'menu_shop': 'Shop',
      'coming_soon': 'Coming soon',
      'troop_infantry': 'Infantry',
      'troop_archer': 'Archers',
      'troop_cavalry': 'Cavalry',
      'troop_siege': 'Siege Engines',
      'siege_t1': 'Mangonel',
      'siege_t2': 'Arrada',
      'siege_t3': 'Light Mangonel',
      'siege_t4': 'Heavy Mangonel',
      'siege_t5': 'Siege Tower',
      'siege_tab': 'Siege',
      'repair_siege': 'Repair',
      'repairing_in_progress': 'Repairing',
      'damaged_siege': 'Damaged',
      'needs_siege_research':
          'Requires Siege Engineering Lv 1 in the House of Wisdom.',
      'siege_outside_triangle':
          'Outside counter triangle · Strong vs walls, needs frontline',
      'siege_ratio_label': 'Siege share: {n}%',
      'siege_optimal_hint': 'Optimal siege share is 20–25%',
      'err_research_required': 'Complete the required research first.',
      'army_overview': 'Army',
      'tab_train': 'Train',
      'tab_heal': 'Heal',
      'train_troops': 'Train troops',
      'heal_troops': 'Heal wounded',
      'upgrade_required': 'Required',
      'you_own_short': 'Owned {n}',
      'total_troops': 'Total troops',
      'wounded_troops': 'Wounded',
      'upkeep': 'Upkeep',
      'hungry_badge': 'Hungry',
      'hungry_warning': 'Wheat is empty! Training paused and attack -20%.',
      'tier': 'Tier',
      'count': 'Count',
      'max': 'Max',
      'enter_count': 'Enter count',
      'per_soldier': 'Per soldier',
      'per_machine': 'Per machine',
      'seconds_short': '{n} s',
      'training_in_progress': 'Training',
      'healing_in_progress': 'Healing',
      'no_troops_yet': 'No troops yet. Train some at the barracks.',
      'no_wounded': 'No wounded soldiers right now.',
      'beats': 'Beats',
      'weak_to': 'Weak to',
      'needs_barracks': 'Needs camp Lv {n}',
      'needs_camp': 'Needs {b} Lv {n}',
      'needs_hospital': 'Build the hospital first to heal wounded troops.',
      'hospital_capacity': 'Hospital capacity',
      'batch_cap': 'Max batch',
      'camp_speed_bonus': 'Camp perk: training speed',
      'troop_mode_train': 'Train',
      'troop_mode_upgrade': 'Upgrade',
      'upgrade_troops_btn': 'Upgrade Troops',
      'upgrading_troops': 'Upgrading troops',
      'upgrade_from_tier': 'From tier',
      'upgrade_cost_diff_hint': 'Costs only the price difference and finishes faster than fresh training',
      'no_lower_tier_troops': 'No healthy lower-tier troops available in the city to upgrade.',
      'stat_attack': 'Attack',
      'stat_defense': 'Defense',
      'stat_hp': 'HP',
      'stat_load': 'Loot capacity',
      'stat_power': 'Power',
      'demolish': 'Demolish',
      'demolishing': 'Demolishing',
      'demolish_confirm_title': 'Confirm Demolition',
      'demolish_confirm_level': 'Lowers {b} to level {n} in {t}.',
      'demolish_confirm_remove': 'Removes {b} completely from its plot in {t}.',
      'demolish_refund_label': 'Refund on completion',
      'demolish_no_refund': 'Resource buildings give no refund.',
      'err_protected_building': 'This core building cannot be demolished.',
      'err_building_busy': 'Cannot demolish while this building is busy or holds wounded.',
      'err_required_by_palace': 'This camp is required by your current Palace level.',
      'err_not_built': 'Building is not finished yet.',
      'err_invalid_upgrade_tier': 'Choose a higher tier than the current tier.',
      'err_city_hungry': 'Wheat is empty. Gather wheat before training.',
      'err_no_barracks': 'Build the camp first.',
      'err_barracks_too_low': 'Upgrade the camp first for this tier.',
      'err_batch_too_large': 'Exceeds max training batch size.',
      'err_training_busy': 'This camp is already busy.',
      'err_no_hospital': 'Build the hospital first.',
      'err_healing_busy': 'The hospital is already healing troops.',
      'err_not_enough_wounded': 'Not enough wounded troops.',
      'research_tree': 'Research',
      'start_research': 'Start research',
      'researching': 'Researching',
      'research_busy': 'Another research is in progress',
      'needs_house': 'Needs House of Wisdom Lv {n}',
      'requires_tech': 'Requires prerequisite research',
      'research_max': 'Max level reached',
      'branch_economy': 'Economy',
      'branch_city': 'City',
      'branch_military': 'Military',
      'branch_defense': 'Defense',
      'branch_siege': 'Siege',
      'tech_agriculture': 'Advanced Agriculture',
      'tech_forestry': 'Forestry',
      'tech_storage': 'Granaries & Storage',
      'tech_masonry': 'Masonry',
      'tech_commerce': 'Andalusian Commerce',
      'tech_architecture': 'Architecture',
      'tech_scholarship': 'Scholarship',
      'tech_logistics': 'Training Logistics',
      'tech_medicine': 'Andalusian Medicine',
      'tech_infantry_tactics': 'Infantry Tactics',
      'tech_archery_drills': 'Archery Drills',
      'tech_cavalry_charge': 'Cavalry Charge',
      'tech_war_command': 'War Command',
      'tech_fortification': 'Fortification',
      'tech_iron_shields': 'Iron Shields',
      'tech_field_hospitals': 'Field Hospitals',
      'tech_siege_engineering': 'Siege Engineering',
      'tech_reinforced_frames': 'Reinforced Frames',
      'tech_counterweight_arms': 'Counterweight Arms',
      'tech_siege_logistics': 'Siege Logistics',
      'stat_wheat_production': 'Wheat production',
      'stat_wood_production': 'Wood production',
      'stat_stone_production': 'Stone production',
      'stat_dinar_production': 'Dinar production',
      'stat_warehouse_capacity': 'Warehouse capacity',
      'stat_construction_speed': 'Construction speed',
      'stat_research_speed': 'Research speed',
      'stat_training_speed': 'Training speed',
      'stat_healing_speed': 'Healing speed',
      'stat_infantry_attack': 'Infantry attack',
      'stat_infantry_defense': 'Infantry defense',
      'stat_archer_attack': 'Archer attack',
      'stat_archer_defense': 'Archer defense',
      'stat_siege_attack': 'Siege attack',
      'stat_siege_defense': 'Siege defense',
      'stat_cavalry_attack': 'Cavalry attack',
      'stat_cavalry_defense': 'Cavalry defense',
      'stat_forge_speed': 'Forge speed',
      'stat_all_attack': 'Army attack',
      'stat_wall_defense': 'Wall defense',
      'stat_all_defense': 'Army defense',
      'stat_hospital_capacity': 'Hospital capacity',
      'err_unknown_tech': 'Unknown research.',
      'err_no_house_of_wisdom': 'Build the House of Wisdom first.',
      'err_research_busy': 'Another research is already in progress.',
      'err_research_max_level': 'This research is at max level.',
      'err_house_too_low': 'Upgrade House of Wisdom first.',
      'err_research_prereq_missing': 'Complete prerequisite research first.',
      'heroes_tab': 'My Heroes',
      'recruit_tab': 'Recruit',
      'unrecruited_heroes': 'Not Yet Recruited',
      'hero_stats_tab': 'Stats',
      'rarity_common': 'Common',
      'rarity_rare': 'Rare',
      'rarity_legendary': 'Legendary',
      'hero_scope_city': 'Active city bonus',
      'hero_scope_march': 'March & battle commander',
      'hero_attack': 'Attack',
      'hero_defense': 'Defense',
      'hero_leadership': 'Leadership',
      'hero_skills': 'Skills',
      'hero_shards': 'Shards',
      'hero_summon': 'Recruit hero',
      'hero_level_up': 'Level up',
      'hero_star_up': 'Star up',
      'sort_by_level': 'Level',
      'unlocked_by_achievements': 'Unlocked by achievements',
      'sort_by_stars': 'Stars',
      'sort_by_rarity': 'Rarity',
      'hero_max_stars': 'Max stars reached (★5)',
      'hero_level_cap': 'Max Lv {n}',
      'banner_basic': 'Basic Recruit',
      'banner_advanced': 'Advanced Recruit',
      'free_pull': 'Free recruit',
      'pull_seals': 'Recruit · {n}',
      'seal_reward_one': '1 summon seal',
      'seal_reward_two': '2 summon seals',
      'seal_reward_few': '{n} summon seals',
      'seal_reward_many': '{n} summon seals',
      'universal_reward_one': '1 universal shard',
      'universal_reward_two': '2 universal shards',
      'universal_reward_few': '{n} universal shards',
      'universal_reward_many': '{n} universal shards',
      'shards_one': '1 shard',
      'shards_two': '2 shards',
      'shards_few': '{n} shards',
      'shards_many': '{n} shards',
      'pet_shards_one': '1 shard',
      'pet_shards_two': '2 shards',
      'pet_shards_few': '{n} shards',
      'pet_shards_many': '{n} shards',
      'points_one': '1 pt',
      'points_two': '2 pts',
      'points_few': '{n} pts',
      'points_many': '{n} pts',
      'times_one': '1 donation',
      'times_two': '2 donations',
      'times_few': '{n} donations',
      'times_many': '{n} donations',
      'help_requests_one': '1 request waiting',
      'help_requests_two': '2 requests waiting',
      'help_requests_few': '{n} requests waiting',
      'help_requests_many': '{n} requests waiting',
      'seals_one': '1 seal',
      'seals_two': '2 seals',
      'seals_few': '{n} seals',
      'seals_many': '{n} seals',
      'pity_label': 'Legendary guarantee',
      'odds_label': 'Odds',
      'new_hero_title': 'New Hero Joined!',
      'duplicate_hero_title': 'Hero Shards!',
      'hero_tariq_ibn_ziyad': 'Tariq ibn Ziyad',
      'hero_abd_al_rahman_i': 'Abd al-Rahman I',
      'hero_al_mansur': 'Al-Mansur',
      'hero_yusuf_ibn_tashfin': 'Yusuf ibn Tashfin',
      'hero_musa_ibn_nusayr': 'Musa ibn Nusayr',
      'hero_abd_al_rahman_iii': 'Abd al-Rahman III',
      'hero_abbas_ibn_firnas': 'Abbas ibn Firnas',
      'hero_ziryab': 'Ziryab',
      'hero_archer_captain': 'Frontier Archer Captain',
      'hero_caravan_sheikh': 'Caravan Sheikh',
      'hero_al_samh_ibn_malik': 'Al-Samh ibn Malik',
      'hero_standard_bearer': 'Standard Bearer',
      'hero_frontier_guard_sheikh': 'Frontier Guard Sheikh',
      'hero_abd_al_rahman_al_ghafiqi': 'Abd al-Rahman al-Ghafiqi',
      'hero_ghalib_al_nasiri': 'Ghalib al-Nasiri',
      'hero_tarif_ibn_malik': 'Tarif ibn Malik',
      'hero_desert_rider': 'Desert Rider',
      'hero_yaqub_al_mansur_muwahhidi': 'Yaqub al-Mansur',
      'hero_granada_archer_captain': 'Granada Archer Captain',
      'hero_fleet_archer': 'Fleet Archer',
      'hero_mountain_hunter': 'Mountain Hunter',
      'hero_abd_al_mumin_ibn_ali': 'Abd al-Mumin ibn Ali',
      'hero_siege_master': 'Siege Master',
      'hero_mangonel_sheikh': 'Mangonel Sheikh',
      'hero_ram_crew_chief': 'Ram Crew Chief',
      'hero_tower_builder': 'Tower Builder',
      'hero_filter_city': 'City',
      'hero_filter_siege': 'Siege',
      'skill_burn_the_ships': 'Burn the Ships',
      'skill_jabal_tariq': 'Jabal Tariq',
      'skill_conqueror_andalus': 'Conqueror of al-Andalus',
      'skill_falcon_of_quraysh': 'Falcon of Quraysh',
      'skill_emirate_banner': 'Emirate Banner',
      'skill_cordoba_legacy': 'Cordoba Legacy',
      'skill_summer_campaign': 'Summer Campaign',
      'skill_unbroken_charge': 'Unbroken Charge',
      'skill_victorious_standard': 'Victorious Standard',
      'skill_zallaqa_shield': 'Shield of Zallaqa',
      'skill_desert_resolve': 'Desert Resolve',
      'skill_iron_discipline': 'Iron Discipline',
      'skill_grand_muster': 'Grand Muster',
      'skill_campaign_logistics': 'Campaign Logistics',
      'skill_supreme_rally': 'Supreme Rally',
      'skill_madinat_al_zahra': 'Madinat al-Zahra',
      'skill_royal_treasury': 'Royal Treasury',
      'skill_golden_caliphate': 'Golden Caliphate',
      'skill_wings_of_cordoba': 'Wings of Cordoba',
      'skill_crystal_optics': 'Crystal Optics',
      'skill_polymath_genius': 'Polymath Genius',
      'skill_cordoba_court': 'Cordoba Court',
      'skill_andalusian_harvest': 'Andalusian Harvest',
      'skill_patron_of_arts': 'Patron of Arts',
      'skill_volley_fire': 'Volley Fire',
      'skill_tower_watch': 'Tower Watch',
      'skill_keen_eyes': 'Keen Eyes',
      'skill_timber_routes': 'Timber Routes',
      'skill_quarry_guilds': 'Quarry Guilds',
      'skill_silk_caravans': 'Silk Caravans',
      'skill_cordoba_bridge': 'Cordoba Bridge',
      'skill_northern_march': 'Northern March',
      'skill_khawlani_order': 'Khawlani Order',
      'skill_hold_the_line': 'Hold the Line',
      'skill_banner_resolve': 'Banner Resolve',
      'skill_steadfast_rank': 'Steadfast Rank',
      'skill_fortress_watch': 'Fortress Watch',
      'skill_gate_defense': 'Gate Defense',
      'skill_border_veteran': 'Border Veteran',
      'skill_pyrenees_charge': 'Pyrenees Charge',
      'skill_united_banners': 'United Banners',
      'skill_swift_pursuit': 'Swift Pursuit',
      'skill_medinaceli_guard': 'Medinaceli Guard',
      'skill_frontier_patrol': 'Frontier Patrol',
      'skill_middle_march_shield': 'Middle March Shield',
      'skill_tarifa_landing': 'Tarifa Landing',
      'skill_swift_scouts': 'Swift Scouts',
      'skill_vanguard_raid': 'Vanguard Raid',
      'skill_hit_and_run': 'Hit and Run',
      'skill_flank_strike': 'Flank Strike',
      'skill_nomad_endurance': 'Nomad Endurance',
      'skill_battle_of_alarcos': 'Battle of Alarcos',
      'skill_muwahhid_volley': 'Almohad Volley',
      'skill_caliph_precision': 'Caliph Precision',
      'skill_alpujarras_bow': 'Alpujarras Bow',
      'skill_highland_volley': 'Highland Volley',
      'skill_granada_marksmen': 'Granada Marksmen',
      'skill_sea_volley': 'Sea Volley',
      'skill_galley_discipline': 'Galley Discipline',
      'skill_mediterranean_watch': 'Mediterranean Watch',
      'skill_sierra_ambush': 'Sierra Ambush',
      'skill_ridge_cover': 'Ridge Cover',
      'skill_sure_shot': 'Sure Shot',
      'skill_marrakesh_siege': 'Siege of Marrakesh',
      'skill_almohad_engines': 'Almohad Engines',
      'skill_wall_shatterer': 'Wall Shatterer',
      'skill_calculated_arc': 'Calculated Arc',
      'skill_bastion_breach': 'Bastion Breach',
      'skill_master_engineer': 'Master Engineer',
      'skill_heavy_counterweight': 'Heavy Counterweight',
      'skill_opening_barrage': 'Opening Barrage',
      'skill_steady_crews': 'Steady Crews',
      'skill_iron_ram': 'Armored Ram',
      'skill_shielded_approach': 'Shielded Approach',
      'skill_gate_breaker': 'Gate Breaker',
      'skill_timber_plating': 'Timber Plating',
      'skill_assault_bridge': 'Assault Bridge',
      'skill_field_carpenter': 'Field Carpenter',
      'err_no_hero_hall': 'Build the Hero Hall first.',
      'err_free_recruit_not_ready': 'Free recruit is not ready yet.',
      'err_not_enough_shards': 'Not enough shards.',
      'err_hero_level_capped': 'Upgrade Hero Hall to raise the level cap.',
      'err_hero_max_stars': 'Hero is already at 5 stars.',
      'err_hero_already_recruited': 'Hero is already recruited.',
      'err_hero_not_recruited': 'Recruit this hero first.',
      'err_not_enough_summon_seals':
          'Not enough summon seals. Earn them from quests, events, hunt, and alliance.',
      'err_not_enough_universal_shards': 'Not enough universal shards.',
      'err_legendary_weekly_cap':
          'Weekly universal shard limit for Legendary heroes reached (10/week).',
      'legendary_weekly_cap_status':
          'Legendary weekly cap: {used}/{cap} (resets Monday)',
      'legendary_weekly_cap_reached':
          'Weekly universal shard limit for Legendaries reached; resets Monday.',
      'err_inappropriate_content': 'Text contains prohibited language.',
      'err_cannot_report_self': 'You cannot report yourself.',
      'err_already_reported': 'You already submitted an open report.',
      'summon_seals_balance': 'Summon Seals: {n} (earned via gameplay only)',
      'universal_shards': 'Universal shards',
      'convert_universal': 'Convert universal shards',
      'hero_of_the_month': 'Hero of the Month',
      'all': 'All',
      'emir_tab': 'Emir',
      'forge_tab': 'Forge',
      'inventory_tab': 'Inventory',
      'materials_tab': 'Materials',
      'gear_tab': 'Gear',
      'slot_head': 'Helmet',
      'slot_chest': 'Chest',
      'slot_weapon': 'Weapon',
      'slot_gloves': 'Gloves',
      'slot_boots': 'Boots',
      'slot_accessory': 'Accessory',
      'slot_accessory_1': 'Ring',
      'slot_accessory_2': 'Amulet',
      'slot_accessory_3': 'Belt',
      'q_grey': 'Common',
      'q_green': 'Good',
      'q_blue': 'Rare',
      'q_purple': 'Epic',
      'q_gold': 'Legendary',
      'q_red': 'Glory',
      'mat_map_scroll': 'Map',
      'mat_hilt': 'Hilt',
      'mat_fang': 'Fang',
      'mat_lantern': 'Lantern',
      'mat_manuscript': 'Manuscript',
      'mat_bone': 'Bone',
      'set_murabitun': 'Murabitun',
      'set_muwahhidun': 'Muwahhidun',
      'set_thughur_archers': 'Thughur Archers',
      'set_fleet': 'Fleet',
      'set_caliphs_guard': "Caliph's Guard",
      'set_zahra_builders': 'Zahra Builders',
      'set_cordoba_scholars': 'Cordoba Scholars',
      'set_siege_engineers': 'Siege Engineers',
      'enemy_mountain_raiders': 'Mountain Raiders',
      'enemy_border_riders': 'Border Riders',
      'enemy_forest_bandits': 'Forest Bandits',
      'enemy_coastal_pirates': 'Coastal Pirates',
      'enemy_rebel_fortresses': 'Rebel Fortresses',
      'enemy_ruins_exploration': 'Ruins Exploration',
      'enemy_caravan_events': 'Caravan Events',
      'emir_energy': 'Energy',
      'emir_stamina': 'Stamina',
      'equip': 'Equip',
      'unequip': 'Unequip',
      'equipped': 'Equipped',
      'craft': 'Craft',
      'can_craft_only': 'Craftable only',
      'forge_missing': 'Missing',
      'forge_busy_short': 'Busy',
      'forge_resources_missing': 'Not enough stone or dinars for this quality',
      'crafting': 'Crafting',
      'dismantle': 'Dismantle (50%)',
      'merge_4': 'Merge 4→1',
      'split_3': 'Split 1→3',
      'starter_chest': 'Starter Materials Chest',
      'daily_chest': 'Daily Materials Chest',
      'claim': 'Claim',
      'claimed': 'Claimed',
      'set_bonuses': 'Set Bonuses',
      'set_bonus_total': 'Total set bonuses',
      'pieces_one': '1 pc',
      'pieces_two': '2 pcs',
      'pieces_few': '{n} pcs',
      'pieces_many': '{n} pcs',
      'select_base_item': 'Select previous quality piece',
      'no_base_item': 'You need an unequipped piece of the previous quality.',
      'no_items_yet': 'No equipment yet. Craft your first piece at the Forge.',
      'no_materials_yet': 'No materials yet. Claim the starter or daily chest!',
      'phase_2_locked': 'Phase 2',
      'err_no_forge': 'Build the Forge first.',
      'err_forge_busy': 'The Forge is already crafting a piece.',
      'err_quality_disabled': 'Glory quality opens in Phase 2.',
      'err_base_item_required': 'Select a previous-quality piece first.',
      'err_invalid_base_item': 'Invalid base piece for this upgrade.',
      'err_item_equipped': 'Unequip the piece first.',
      'err_item_in_forge': 'This piece is being upgraded in the Forge.',
      'err_not_enough_materials': 'Not enough materials.',
      'err_emir_level_too_low': 'Emir level is too low for this quality.',
      'err_daily_chest_not_ready': 'Daily chest is not ready yet.',
      'err_starter_chest_claimed': 'Starter chest already claimed.',
      'err_cannot_merge': 'Cannot merge higher.',
      'err_cannot_split': 'Grey materials cannot be split.',
      'skills_tab': 'Skills',
      'gems_tab': 'Gems',
      'loadouts_title': 'Loadouts',
      'save_loadout': 'Save',
      'apply_loadout': 'Equip',
      'unlock_loadout': 'Unlock ({n}g)',
      'merge_3': 'Merge 3→1',
      'gem_grade': 'Grade {n}',
      'remove_gem': 'Remove (Free)',
      'no_gems_yet': 'No gems yet. Claim the starter chest!',
      'gem_ruby_infantry': 'Infantry Ruby',
      'gem_emerald_archer': 'Archer Emerald',
      'gem_amber_cavalry': 'Cavalry Amber',
      'gem_onyx_defense': 'Defense Onyx',
      'gem_topaz_builder': 'Builder Topaz',
      'gem_sapphire_scholar': 'Scholar Sapphire',
      'gem_garnet_trainer': 'Trainer Garnet',
      'gem_obsidian_siege': 'Siege Obsidian',
      'skill_points_left': 'Available points: {n}',
      'reset_free': 'Free Reset',
      'stage_n': 'Stage {n}',
      'activate_skill': 'Activate',
      'active_now': 'Active',
      'es_emir_construction': 'Construction',
      'es_emir_research': 'Scholarship',
      'es_emir_infantry': 'Infantry Command',
      'es_emir_training': 'Drill Master',
      'es_emir_cavalry': 'Cavalry Mastery',
      'es_emir_archer': 'Archery Mastery',
      'es_emir_all_attack': 'Army Might',
      'es_emir_all_defense': 'Fortress Guard',
      'es_emir_economy': 'Rich Harvest',
      'as_al_nafir': 'Al-Nafir (+5% Attack)',
      'as_bayt_al_mal': 'Bayt al-Mal (Instant Res)',
      'as_master_artisan': 'Master Artisan (+15% Forge)',
      'err_not_enough_gems': 'Not enough gems.',
      'err_cannot_merge_gem': 'Gem is already at max grade.',
      'err_loadout_slot_locked': 'This loadout slot is locked.',
      'err_loadout_empty': 'No loadout saved here.',
      'err_loadouts_max': 'All loadout slots are unlocked.',
      'err_no_skill_points': 'No skill points available.',
      'err_stage_locked': 'Spend points in earlier stages first.',
      'err_skill_max_level': 'Skill is at max level.',
      'err_skill_on_cooldown': 'Skill is on cooldown.',
      'err_reset_not_free_yet': 'Free reset is available once a week.',
      'battle_sim': 'Battle Simulator',
      'battle_reports': 'Battle Reports',
      'run_simulation': 'Free Simulate',
      'run_practice': 'Practice Raid (PvE)',
      'formation_balanced': 'Balanced',
      'formation_shield_wall': 'Shield Wall',
      'formation_spearhead': 'Spearhead',
      'formation_skirmish': 'Skirmish',
      'preset_bandits_1': 'Bandits (Lv 1)',
      'preset_bandits_5': 'Bandits (Lv 5)',
      'preset_bandits_10': 'Bandits (Lv 10)',
      'victory': 'Victory!',
      'defeat': 'Defeat',
      'draw': 'Draw',
      'enemy_side': 'Enemy',
      'ok': 'OK',
      'emblem_crescent': 'Crescent',
      'emblem_falcon': 'Falcon',
      'emblem_castle': 'Castle',
      'emblem_sword': 'Sword',
      'emblem_palm': 'Palm',
      'emblem_star': 'Star',
      'summon_seals_name': 'Summon seals',
      'round_n': 'Round {n} / 6',
      'wounded_label': 'Wounded',
      'dead_label': 'Dead',
      'no_reports_yet': 'No battle reports yet.',
      'no_hero_selected': 'No hero',
      'err_not_enough_troops': 'Not enough troops.',
      'err_empty_army': 'Select at least one troop.',
      'world_map': 'Map of al-Andalus',
      'region_cordoba': 'Greater Cordoba',
      'region_mountains': 'Northern Mountains',
      'region_coasts': 'Southern Coasts',
      'region_plains': 'Central Plains',
      'enemy_bandits': 'Bandits',
      'back_to_city': 'My City',
      'shield': 'Shield',
      'shield_active': 'Shield Active',
      'shield_loss_body':
          'Attacking or scouting a player city ends your shield at once, and it does not come back. Go on?',
      'shield_8h': '8h Shield',
      'shield_24h': '24h Shield',
      'shield_3d': '3d Shield',
      'chest_wheat_small': 'Small Wheat Chest',
      'chest_wood_small': 'Small Wood Chest',
      'chest_stone_small': 'Small Stone Chest',
      'chest_dinar_small': 'Small Dinar Chest',
      'chest_resources_small': 'Small Resource Chest',
      'chest_resources_medium': 'Medium Resource Chest',
      'chest_wheat_50k': 'Wheat Chest (50K)',
      'chest_wood_50k': 'Wood Chest (50K)',
      'chest_stone_50k': 'Stone Chest (50K)',
      'chest_dinar_50k': 'Dinar Chest (50K)',
      'chest_iron_50k': 'Iron Chest (50K)',
      'chest_resources_50k': 'Resource Chest (50K)',
      'chest_wheat_500k': 'Wheat Chest (500K)',
      'chest_wood_500k': 'Wood Chest (500K)',
      'chest_stone_500k': 'Stone Chest (500K)',
      'chest_dinar_500k': 'Dinar Chest (500K)',
      'chest_iron_500k': 'Iron Chest (500K)',
      'chest_resources_500k': 'Resource Chest (500K)',
      'chest_wheat_5m': 'Wheat Chest (5M)',
      'chest_wood_5m': 'Wood Chest (5M)',
      'chest_stone_5m': 'Stone Chest (5M)',
      'chest_dinar_5m': 'Dinar Chest (5M)',
      'chest_iron_5m': 'Iron Chest (5M)',
      'chest_resources_5m': 'Resource Chest (5M)',
      'map_gather': 'Gather',
      'map_attack': 'Attack',
      'map_enter': 'Enter',
      'march_gather': 'Gather',
      'march_attack_pve': 'Attack Enemy',
      'march_attack_city': 'Attack City',
      'march_reinforce': 'Reinforce Ally',
      'march_rally': 'Rally',
      'status_marching': 'Marching',
      'status_garrisoned': 'Garrisoned',
      'status_returning': 'Returning',
      'status_rally_waiting': 'Waiting to set off',
      'scout': 'Scout',
      'scout_report': 'Scout Report',
      'dispatch_march': 'Send March',
      'active_marches': 'Active Marches',
      'err_not_enough_energy': 'Not enough energy (10 required).',
      'err_march_slots_full': 'All march slots are busy.',
      'err_target_shielded': 'This city is protected by a shield.',
      'shield_use': 'Use',
      'shield_rules':
          'Attacking or scouting a player ends your shield. Gold purchases are limited; shields are earned from daily quests and events.',
      'shield_next_purchase': 'Next gold purchase in {time}',
      'err_shield_purchase_cooldown':
          'You bought a shield recently. Wait for the timer.',
      'err_shield_while_attacking':
          'No shield while your army is on its way to attack.',
      'err_no_shield_item': 'You have no shield of this kind.',
      'err_billing_disabled': 'Purchases are not available now.',
      'shop_closed':
          'Purchases are not available now. Everything is earned by playing.',
      'err_hero_busy': 'This hero is already leading a march.',
      'err_invalid_target': 'Invalid or missing target.',
      'err_cannot_attack_self': 'Cannot attack your own city.',
      'err_cannot_attack_ally': 'Cannot attack a member of your own alliance.',
      'err_cannot_scout_self': 'Cannot scout your own city.',
      'alliance_title': 'Alliance',
      'alliance_browse': 'Browse',
      'search_btn': 'Search',
      'alliance_search_hint': 'Alliance name or tag',
      'alliance_create': 'Create Alliance',
      'alliance_name': 'Alliance Name',
      'alliance_tag': 'Tag (3 letters)',
      'alliance_emblem': 'Emblem',
      'alliance_join_mode': 'Join Mode',
      'join_open': 'Open',
      'join_approval': 'Approval',
      'join_now': 'Join',
      'request_join': 'Request',
      'request_sent': 'Requested',
      'leave_alliance': 'Leave Alliance',
      'alliance_manage': 'Manage',
      'alliance_chat_short': 'Chat',
      'alliance_tech_card': 'Tech & Donate',
      'alliance_help_card': 'Alliance Help',
      'alliance_shop_card': 'Alliance Shop',
      'alliance_war_card_sub': 'Rallies, defense & war log',
      'alliance_reinf_card_sub': 'Allied garrisons & marches',
      'alliance_donations_left': '{n} left',
      'alliance_members_ratio': 'Members: {n}',
      'alliance_no_events': 'No events yet',
      'alliance_no_requests': 'No pending join requests',
      'alliance_by_rank': 'By Rank',
      'alliance_by_power': 'By Power',
      'alliance_donated_today': 'Donated {used} of {cap} today',
      'alliance_choose_resource': 'Choose resource to donate',
      'alliance_rank_r5': 'Leader',
      'alliance_rank_r4': 'Counselors',
      'alliance_rank_r3': 'Knights',
      'alliance_rank_r2': 'Warriors',
      'alliance_rank_r1': 'Recruits',
      'alliance_weekly_cap': 'Weekly: {n}',
      'alliance_open_profile': 'Profile',
      'alliance_last_seen': 'Last seen: {n}',
      'you_label': 'You',
      'alliance_all_resources_prod': 'Resource production',
      'tab_members': 'Members',
      'tab_help': 'Help',
      'tab_alliance_tech': 'Tech',
      'tab_alliance_shop': 'Shop',
      'honor_points': 'Honor Points',
      'help_all': 'Help All',
      'help_one': 'Help',
      'no_helps_now': 'No ally timers need help right now.',
      'pending_requests': 'Join Requests',
      'approve': 'Approve',
      'reject': 'Reject',
      'change_rank': 'Change rank',
      'kick': 'Kick',
      'member_actions': 'Member options',
      'transfer_leader': 'Transfer R5',
      'recent_events': 'Recent Activity',
      'donate': 'Donate',
      'donations_today_label': 'Donations today: {used} / {cap}',
      'buy': 'Buy',
      'no_alliances_found': 'No alliances yet. Found the first one!',
      'at_collective_builders': 'Collective Builders',
      'at_scholars_guild': 'Scholars Guild',
      'at_brotherhood_steel': 'Brotherhood of Steel',
      'at_united_granaries': 'United Granaries',
      'ashop_shield_8h': '8h Shield',
      'ashop_material_chest': '3x Materials Chest',
      'ashop_gem_pouch': 'Grade-1 Gem Pouch',
      'ashop_universal_shard': 'Universal Hero Shard',
      'ashop_summon_seal': 'Hero Summon Seal',
      'ashop_wheat_crate': 'Wheat Crate (2,500)',
      'ashop_dinar_pouch': 'Dinar Pouch (1,500)',
      'aev_created': 'founded the alliance',
      'aev_joined': 'joined the alliance',
      'aev_left': 'left the alliance',
      'aev_kicked': 'was removed from the alliance',
      'aev_promoted': 'had their rank updated',
      'aev_leader_transferred': 'became the new R5 leader',
      'aev_helped': 'helped an ally timer',
      'aev_donated': 'donated to alliance tech',
      'aev_tech_leveled': 'leveled up an alliance tech',
      'err_invalid_tag': 'Alliance tag must be exactly 3 characters.',
      'err_tag_taken': 'That tag is already taken.',
      'err_name_taken': 'That alliance name is already taken.',
      'err_already_in_alliance': 'You are already in an alliance.',
      'err_alliance_full': 'This alliance is full.',
      'err_insufficient_rank': 'Your rank does not allow this action.',
      'err_not_enough_honor': 'Not enough honor points.',
      'err_daily_donation_limit': 'Daily donation limit reached.',
      'err_tech_max_level': 'Alliance tech is already at max level.',
      'err_help_limit_reached': 'Timer reached the 10-help maximum.',
      'err_already_helped': 'You already helped this timer.',
      'err_weekly_shop_limit': 'Weekly purchase limit reached.',
      'err_alliance_cooldown':
          'Wait 24 hours after leaving or being kicked before joining another alliance.',
      'events_title': 'Quests & Events',
      'events_screen_title': 'Events',
      'tasks_screen_title': 'Tasks',
      'events_tab_running': 'Active',
      'events_tab_upcoming': 'Upcoming',
      'event_tab_details': 'Details',
      'event_tab_milestones': 'Point Rewards',
      'event_tab_ranking': 'Rank Rewards',
      'event_how_to_earn': 'How to earn points',
      'event_my_points': 'My points: {n}',
      'event_resets_in': 'Resets in {t}',
      'event_big_raider_title': 'Big Raider Camp',
      'event_big_raider_sub': 'Rally with your alliance on the map',
      'event_big_raider_how':
          'Start an alliance rally against Big Raider Camps on the map to earn loot and resources.',
      'event_race_how_1': 'Complete today\'s theme actions to earn Race of Emirs points.',
      'event_race_how_2': 'Claim point chests as you reach each milestone before reset.',
      'event_seasonal_how':
          'Sign in every day during the season to claim today\'s free gift.',
      'event_live_now': 'Live now',
      'event_no_upcoming': 'No upcoming events scheduled right now.',
      'event_daily_gift': 'Today\'s gift',
      'tab_daily': 'Daily',
      'tab_sign_in': 'Sign-In',
      'tab_titles': 'Titles',
      'tab_calendar': 'Calendar',
      'dq_daily_login': 'Daily Login',
      'dq_upgrade_building': 'Build or Upgrade',
      'dq_train_troops': 'Train Troops',
      'dq_start_research': 'Start Research',
      'dq_alliance_action': 'Alliance Help or Donate',
      'dq_map_march': 'Dispatch a World March',
      'ach_palace_builder': 'Palace Builder (Lv 5)',
      'ach_lord_of_hosts': 'Lord of Hosts (1,000 Troops)',
      'ach_wisdom_seeker': 'Wisdom Seeker (3 Research Lvls)',
      'ach_hero_commander': 'Hero Commander (2 Heroes)',
      'ach_forge_master': 'Forge Master (1 Gear Piece)',
      'ach_brotherhood_pillar': 'Brotherhood Pillar (Join Alliance)',
      'title_architect_of_zahra': 'Architect of Zahra (+4% Build)',
      'title_sword_of_andalus': 'Sword of al-Andalus (+4% Atk)',
      'title_scholar_of_cordoba': 'Scholar of Cordoba (+4% Research)',
      'title_banner_bearer': 'Banner Bearer (+4% Def)',
      'title_master_smith': 'Master Smith (+5% Forge)',
      'title_ally_of_honor': 'Ally of Honor (+4% Wheat & Dinar)',
      'race_title': 'Weekly Race of Emirs',
      'race_zahra_architecture': 'Mon — Zahra Architecture',
      'race_toledo_councils': 'Tue — Toledo Councils',
      'race_cordoba_knights': 'Wed — Cordoba Knights',
      'race_thughur_camps': 'Thu — Thughur Camps',
      'race_cordoba_market': 'Fri — Cordoba Market',
      'race_day_of_march': 'Sat — Day of March',
      'race_grand_citadel': 'Sun — Grand Citadel',
      'seasonal_title': 'Seasonal Events',
      'seas_ramadan': 'Blessed Ramadan',
      'seas_eid_al_fitr': 'Eid al-Fitr',
      'seas_eid_al_adha': 'Eid al-Adha',
      'day_n': 'Day {n}',
      'active_badge': 'Active',
      'upcoming_badge': 'Scheduled',
      'err_already_claimed': 'Reward already claimed.',
      'err_already_signed_in': 'Today sign-in reward already claimed.',
      'err_not_enough_points': 'Not enough points yet.',
      'err_achievement_not_ready': 'Achievement requirement not met yet.',
      'err_title_locked': 'Unlock this title via achievements first.',
      'err_event_not_active': 'This seasonal event is not active today.',
      'pets_hunt_title': 'Mews & Daily Hunt',
      'tab_hunt': 'Daily Hunt',
      'tab_pets': 'Pets',
      'tab_hunt_shop': 'Hunt Shop',
      'go_to_hunt': 'Go Hunting',
      'daily_arrows_label': 'Daily Arrows',
      'pet_food_label': 'Pet Food',
      'hunt_tokens_label': 'Hunt Tokens',
      'weekly_hunt_points': 'Weekly Hunt Points',
      'start_hunt': 'Start Hunt Wave',
      'tap_to_shoot': 'Tap a passing animal to strike!',
      'hunt_summary': 'Hunt Wave Results',
      'bullseye_label': 'Bullseye',
      'hit_label': 'Hit',
      'miss_label': 'Miss',
      'feed_pet': 'Feed ({n})',
      'activate_pet': 'Activate',
      'unlock_pet': 'Unlock ({n})',
      'active_pet_badge': 'Active Pet',
      'pet_saker_falcon': 'Saker Falcon',
      'pet_arabian_horse': 'Arabian Horse',
      'pet_saluki': 'Saluki',
      'pet_andalusian_lynx': 'Andalusian Lynx',
      'pet_desert_eagle': 'Desert Eagle',
      'animal_hare': 'Wild Hare',
      'animal_partridge': 'Partridge',
      'animal_gazelle': 'Gazelle',
      'animal_boar': 'Wild Boar',
      'animal_white_oryx': 'White Oryx',
      'hshop_pet_food_pack': 'Pet Food Pack (+30)',
      'hshop_shard_arabian_horse': 'Arabian Horse Shards (×2)',
      'hshop_shard_saluki': 'Saluki Shards (×2)',
      'hshop_shard_andalusian_lynx': 'Andalusian Lynx Shards (×2)',
      'hshop_shard_desert_eagle': 'Desert Eagle Shards (×2)',
      'hshop_gem_chest': 'Gem Chest (Grade 1)',
      'hshop_summon_seal_pack': 'Hero Summon Seal',
      'stat_scouting_speed': 'Scouting Speed',
      'stat_march_speed': 'March speed',
      'stat_gather_speed': 'Gathering speed',
      'err_mews_required': 'Build the Mews first (unlocks at Palace Lv 8).',
      'err_no_arrows_left':
          'No daily arrows left; resets at 00:00 kingdom time.',
      'err_pet_locked': 'Unlock this pet first.',
      'err_pet_max_level': 'Pet is already at max level (60).',
      'err_not_enough_pet_food': 'Not enough pet food.',
      'err_not_enough_hunt_tokens': 'Not enough hunt tokens.',
      'err_invalid_hunt_run': 'Hunt run is invalid or already completed.',
      'err_hunt_run_expired': 'This hunt run expired with the daily reset.',
      'shop_vip_title': 'Shop & VIP',
      'tab_shop': 'Shop',
      'tab_vip': 'VIP & Cosmetics',
      'tab_account': 'Account',
      'billing_fake_banner': 'Dev Fake Billing Mode — No real charge',
      'buy_test_button': 'Test Buy',
      'buy_button': 'Buy',
      'vip_daily_claim': 'Claim Daily VIP Points',
      'vip_comfort_note':
          'VIP grants comfort & cosmetics only — never combat power.',
      'shop_fair_play': 'Purchases grant time and cosmetics only, never combat power',
      'loading_label': 'Loading...',
      'loading_tip_prefix': 'Tip:',
      'loading_tip_1': 'Infantry beat Cavalry, Cavalry beat Archers, and Archers beat Infantry.',
      'loading_tip_2': 'Siege engines strike before melee begins — protect them behind a strong front line.',
      'loading_tip_3': 'Reach Palace level 10 to unlock your permanent second builder for free.',
      'loading_tip_4': 'Join an alliance to speed up builds with help and defend together with reinforcements.',
      'loading_tip_5': 'Upgrade your Hospital regularly so wounded troops recover instead of being lost.',
      'loading_tip_6': 'Iron unlocks at Palace 15 — build your Iron Mine and gather nodes on the world map.',
      'story_skip': 'Skip',
      'story_next': 'Next',
      'story_start': 'Begin Your Reign',
      'story_caption_1': '711 AD: Dawn rises over Al-Andalus, opening the gates to a new era.',
      'story_caption_2': 'Across valleys and hills, your city awaits its builder, scholars, and harvests.',
      'story_caption_3': 'Recruit heroes and train infantry, cavalry, archers, and siege engines to guard the frontier.',
      'story_caption_4': 'Forge alliances and lead rallies to shape the legacy of Al-Andalus — your reign begins now.',
      'bag_whats_inside': 'What\'s inside?',
      'event_on_the_map': 'On the map',
      'vip_perk_header': 'Perk',
      'vip_auto_help': 'Auto-help',
      'vip_frame': 'Avatar frame',
      'vip_yes': 'Yes',
      'vip_no': 'No',
      'vip_max_reached': 'Max level',
      'vip_daily_chest_title': 'Daily VIP Chest',
      'vip_free_finish': 'Free build finish up to',
      'vip_extra_loadouts': 'Extra loadout slots (comfort)',
      'privacy_policy': 'Privacy Policy',
      'delete_account': 'Delete My Account',
      'delete_account_warn':
          'Your account and city will be permanently deleted. Enter your password to confirm.',
      'cancel': 'Cancel',
      'exit_game_title': 'Exit Game',
      'exit_game_message': 'Leave the game?',
      'exit_game_confirm': 'Exit',
      'leave_confirm':
          "You leave [{tag}] {name} and lose your honor points ({honor}). You can't join any alliance, or come back, for {hours} hours.",
      'leave_confirm_leader':
          'You are the leader: leadership passes to the highest-ranked member.',
      'disband_alliance': 'Disband alliance',
      'disband_confirm':
          "You are the last member: leaving disbands [{tag}] {name} for good, with its research and your honor points ({honor}). You can't join or found an alliance for {hours} hours.",
      'kick_confirm':
          "{name} is removed and loses their honor points. They can't join any alliance for {hours} hours.",
      'transfer_confirm':
          '{name} becomes the leader (R5) and you become R4. Only they can hand it back.',
      'dismantle_confirm':
          '"{name}" is gone for good. You get back {percent}% of its materials and all its gems.',
      'merge': 'Merge',
      'split': 'Split',
      'merge_confirm': '{count} × {from} become 1 × {to}.',
      'merge_material_note': 'Splitting it later gives back only {n}.',
      'merge_gem_note': "Merged gems can't be taken apart.",
      'split_confirm':
          '1 × {from} becomes {count} × {to}. Merging back takes {n}.',
      'upgrade_gear': 'Upgrade gear',
      'upgrade_gear_confirm':
          'Your {from} "{name}" goes into the craft and becomes {to}. Materials and resources are spent now and are not returned.',
      'convert_shards': 'Convert universal shards',
      'convert': 'Convert',
      'convert_confirm':
          "{n} will turn into {name} shards. This can't be undone.",
      'reset_skills': 'Reset skills',
      'reset': 'Reset',
      'reset_confirm':
          'All skills go back to zero and you get the points back to spend again.',
      'reset_confirm_free': 'This uses your free reset.',
      'overwrite_loadout': 'Replace loadout',
      'replace': 'Replace',
      'overwrite_confirm':
          'Your current gear and gems replace what is saved in "{name}".',
      'confirm_delete': 'Confirm Delete',
      'prod_gold_pouch_100': 'Gold Pouch (100 Gold)',
      'prod_gold_chest_500': 'Gold Chest (550 Gold)',
      'prod_monthly_andalus_pass': 'Monthly Andalus Pass (30d)',
      'prod_speedup_bundle_small': 'Speed-Up Bundle (250 Gold)',
      'prod_frame_alhambra_gold': 'Alhambra Gold Frame',
      'prod_castle_skin_zahra': 'Zahra Marble Castle Skin',
      'err_duplicate_receipt': 'This purchase receipt was already processed.',
      'err_invalid_receipt': 'Invalid purchase receipt.',
      'err_monthly_cap_reached': 'Monthly purchase cap reached.',
      'err_google_play_not_configured':
          'Google Play Billing is not enabled on the server yet.',
      'err_device_account_limit': 'Maximum accounts reached on this device.',
      'err_invalid_password': 'Incorrect password.',
      'err_cosmetic_locked': 'This cosmetic is not unlocked yet.',
      'tut_header': 'New Emir Guide',
      'tut_skip': 'Skip',
      'tut_claim': 'Claim Reward',
      'tut_go': 'Go',
      'tut_welcome_palace': 'Upgrade Palace or any building to Level 2',
      'tut_start_first_research': 'Build House of Wisdom or start research',
      'tut_first_world_march': 'Send your first march on the World Map',
      'err_tutorial_step_not_ready': 'Complete this tutorial objective first.',
      'err_tutorial_skipped': 'Tutorial was already skipped.',
      'bonus_breakdown_title': 'Bonus Breakdown',
      'bonus_empty':
          'No active bonuses yet. Upgrade research or equip Emir gear and titles.',
      'bonus_cap_label': 'Cap',
      'src_research': 'Research',
      'src_hero': 'Heroes',
      'src_emir_gear': 'Emir Gear & Gems',
      'src_emir_skills': 'Emir Skills',
      'src_pets': 'Pets',
      'src_titles': 'Titles',
      'src_buffs': 'Active Buffs',
      'src_alliance': 'Alliance Tech',
      'report_attacked': 'Your attack',
      'report_defended': 'You defended your city',
      'loot_gained': 'You looted',
      'loot_lost': 'You lost',
      'troop_mixed': 'All types',
      'heal_all': 'Heal all',
      'heal_all_note': 'Every wounded soldier and engine at once',
      'ready_badge': 'Ready',
      'go_button': 'Go',
      'ready_after': 'Ready in {n}',
      'storage_too_small':
          'The price is above your storage: upgrade the warehouse',
      'no_income': '{n}: never reached at the current income',
      'congrats': 'Congratulations!',
      'you_received': 'You received',
      'chest_contents': 'Inside the chest',
      'show_contents': 'See contents',
      'arrow': '→',
      'materials_count': 'Materials ×{n}',
      'gems_count': 'Gems ×{n}',
      'random_materials': 'Random materials',
      'random_gems': 'Random gems',
      'vip_points': 'VIP points',
      'new_title': 'Title "{n}"',
      'better_gear': 'Better one in bag',
      'upgrade_mark': 'Better than worn',
      'compared_to_worn': 'Compared to worn',
      'compared_to_empty': 'The place is empty',
      'same_stats': 'Same numbers',
      'emir_level_needed': 'You can wear it from Emir level {n}',
      'base_piece_needed': 'You need the same piece in the quality below',
      'materials_missing': 'Materials missing: enemies on the map drop them',
      'settings_title': 'Settings',
      'settings_language': 'Language',
      'march_travel_time': 'Travel time',
      'march_load': 'Loot capacity',
      'march_slots': 'Marches',
      'march_recall': 'Recall',
      'march_recalled': 'March recalled',
      'march_already_arrived': 'This march has already arrived',
      'army_presets_title': 'Army presets',
      'army_preset_slot': 'Preset',
      'army_preset_save': 'Save',
      'army_preset_saved': 'Preset saved',
      'army_preset_shortage': 'Some troops are short — filled what is available',
      'army_preset_empty': 'Empty',
      'map_search': 'Map search',
      'map_search_enemy': 'Enemy',
      'map_search_resource': 'Resource',
      'map_search_all_resources': 'All',
      'map_search_go': 'Search',
      'map_search_next': 'Next',
      'map_search_empty': 'No results found at this level',
      'map_favorites': 'Favorites',
      'map_favorite_save_here': 'Save current coordinates',
      'map_favorite_label_hint': 'Optional label',
      'map_favorite_saved': 'Saved to favorites',
      'map_favorite_full': 'Favorites list is full (max 10)',
      'map_favorite_empty': 'No saved coordinates yet',
      'march_your_power': 'Your power',
      'march_recommended_power': 'Recommended',
      'difficulty_easy': 'Easy',
      'difficulty_even': 'Even',
      'difficulty_hard': 'Hard',
      'bag_title': 'Bag',
      'bag_empty': 'Your bag is currently empty',
      'bag_cat_speedup': 'Speedups',
      'bag_cat_resource_chest': 'Resource Chests',
      'bag_cat_shield': 'Shields',
      'bag_use': 'Use',
      'bag_pick_timer': 'Choose a running timer to speed up',
      'bag_troop_upgrade': 'Upgrade',
      'bag_no_running_timers': 'No running timers right now',
      'bag_confirm_chest': 'Open this chest and add its resources to your city?',
      'bag_confirm_shield': 'Activate this peace shield now?',
      'bag_used_speedup': 'Speedup applied',
      'bag_used_shield': 'Peace shield activated',
      'rankings_title': 'Rankings',
      'rankings_cities': 'Cities',
      'rankings_alliances': 'Alliances',
      'rankings_empty': 'No rankings yet',
      'rankings_your_rank': 'Your rank',
      'rankings_members': 'members',
      'rankings_not_in_alliance': 'You are not in an alliance yet',
      'reinforce_title': 'Reinforce Ally',
      'reinforce_send': 'Send Reinforcement',
      'reinforce_sent': 'Ally reinforcement sent',
      'reinforce_troops_only_note': 'Troops only — no hero and no siege engines.',
      'reinforce_tab_garrisoned': 'Garrisoned',
      'reinforce_tab_incoming': 'Incoming',
      'reinforce_tab_outgoing': 'Outgoing',
      'reinforce_empty_garrisoned': 'No allied troops are garrisoned in your city.',
      'reinforce_empty_incoming': 'No allied reinforcements are on the way.',
      'reinforce_empty_outgoing': 'You have no active ally reinforcements sent.',
      'reinforce_withdraw': 'Withdraw',
      'reinforce_withdraw_confirm': 'Withdraw your troops back to your city?',
      'reinforce_withdrawn': 'Your troops are returning home',
      'reinforce_send_back': 'Send Back',
      'reinforce_send_back_confirm': 'Send these allied troops back to their city?',
      'reinforce_sent_back': 'Allied troops sent back',
      'reinforce_build_embassy_hint': 'Build an Embassy to receive ally reinforcements.',
      'reinforce_ally_battle_losses': 'Your reinforcement losses defending',
      'scout_reinforcement_troops': 'Ally Reinforcement Troops',
      'alliance_leader_label': 'Leader',
      'alliance_joined_success': 'Joined alliance',
      // Batch 20b: Rallies, War screen, Defense Line, Big Raider Camp
      'err_too_far_for_rally': 'Your troops cannot reach the rally before launch.',
      'err_target_palace_too_low': 'Target Palace is 5 or more levels below yours.',
      'err_march_cap_exceeded': 'Selected troops exceed your march cap.',
      'err_rally_full': 'This rally is already full.',
      'err_rally_capacity_exceeded': 'Remaining rally capacity is not enough.',
      'err_rally_already_launched': 'Cannot do this after the rally has launched.',
      'err_rally_not_gathering': 'This rally is no longer accepting participants.',
      'err_kicked_from_rally':
          'The leader removed you from this rally. You cannot rejoin it.',
      'formation': 'Formation',
      'rally_min_participants':
          'At least {n} players must be in at launch, or the rally is cancelled.',
      'err_already_joined': 'You have already joined this rally.',
      'err_not_same_alliance': 'Only members of the same alliance can do this.',
      'err_not_rally_leader': 'Only the rally leader can perform this action.',
      'err_not_rally_participant': 'You are not an active participant in this rally.',
      'err_leader_must_cancel': 'The rally leader must cancel instead of withdrawing.',
      'err_invalid_rally_duration': 'Invalid rally duration.',
      'err_rally_only_target': 'Big Raider Camps can only be attacked via a rally.',
      'err_rally_march_cannot_recall': 'Withdraw from or cancel the rally before launch.',
      'war_screen_title': 'War & Rallies',
      'war_tab_rallies': 'Rallies',
      'war_tab_defense': 'Defense',
      'war_tab_history': 'History',
      'war_empty_rallies': 'No active rallies right now.',
      'war_empty_defense': 'No incoming attacks on alliance cities.',
      'war_updating': 'Updating…',
      'incoming_attack_banner_one': 'Incoming attack on your city · {t}',
      'incoming_attack_banner_many': '{n} incoming attacks on your city · {t}',
      'incoming_attacks_sheet_title': 'Incoming Attacks on Your City',
      'incoming_attacks_sheet_empty': 'No incoming attacks on your city right now.',
      'war_empty_history': 'No past rallies in history.',
      'war_no_alliance_msg': 'Join an alliance first to view alliance wars and rallies.',
      'war_join_alliance_btn': 'Join Alliance',
      'war_incoming_rally': 'Incoming Rally',
      'war_incoming_solo': 'Incoming Attack',
      'war_target_label': 'Target',
      'war_view_report_btn': 'View Report',
      'rally_open_title': 'Open Rally',
      'rally_open_btn': 'Open Rally',
      'rally_join_title': 'Join Rally',
      'rally_join_btn': 'Join',
      'rally_withdraw_btn': 'Withdraw',
      'rally_withdraw_confirm': 'Withdraw from this rally and return your troops?',
      'rally_cancel_btn': 'Cancel Rally',
      'rally_cancel_confirm': 'Cancel this rally and return all participants\' troops?',
      'rally_kick_btn': 'Kick',
      'rally_kick_confirm': 'Kick {name} from this rally?',
      'rally_duration_label': 'Gathering Time',
      'rally_minutes': '{m}m',
      'rally_leader_hero_label': 'Leader Hero (Optional)',
      'rally_march_cap_label': 'March Cap',
      'rally_remaining_cap_label': 'Remaining Cap',
      'rally_travel_time_label': 'Arrival Time',
      'rally_participants_label': 'Participants',
      'rally_status_gathering': 'Gathering',
      'rally_status_marching': 'Marching',
      'rally_status_resolved': 'Resolved',
      'rally_status_cancelled': 'Cancelled',
      'rally_winner_attacker': 'Rally Victory',
      'rally_winner_defender': 'Rally Defeat',
      'rally_winner_draw': 'Draw',
      'rally_cancel_leader_cancelled': 'Cancelled by leader',
      'rally_cancel_not_enough_participants': 'Cancelled (not enough participants)',
      'rally_cancel_leader_left_alliance': 'Cancelled (leader left)',
      'rally_cancel_target_disappeared': 'Target disappeared',
      'rally_cancel_no_participants_remaining': 'Ended without participants',
      'rally_shield_warning_title': 'Warning: Shield Will Drop',
      'rally_shield_warning_body': 'Rallying a player city ends your city shield immediately and it will not be restored if cancelled. Continue?',
      'big_raider_camp_name': 'Big Raider Camp',
      'map_search_big_raider_camp': 'Big Raider Camp',
      'map_action_rally': 'Rally',
      'defense_line_cap_label': 'Defense Line Cap',
      'defense_line_fighting': 'Defense Line Fighters',
      'defense_line_reserve': 'Saved Reserve',
      'rally_participant_report_title': 'Your Army in the Rally',
      'rally_your_share': 'Your share',
      'rally_total_loot': 'Total rally loot',
      'rally_reward_capped': 'You reached the daily limit of camp rewards',
      'rally_no_longer_available': 'This rally is no longer available',
      'war_refresh_failed': 'The list could not be refreshed. Tap refresh to try again.',
      'mail_report_gone': 'This report is no longer in your mailbox.',
      'rally_chat_open_war': 'Open War',
      'rally_chat_notice_camp': 'New rally vs Big Raider Camp (Lv\u00A0{level}) ({x}, {y}) — launches in {m}m',
      'rally_chat_notice_city': 'New rally vs {target} ({x}, {y}) — launches in {m}m',
      'err_reinforce_no_hero': 'Reinforcements cannot include a hero.',
      'err_reinforce_no_siege': 'Siege engines cannot be sent as reinforcements.',
      'err_cannot_reinforce_self': 'You cannot reinforce your own city.',
      'err_no_embassy': 'Target ally has no Embassy to receive reinforcements.',
      'err_reinforce_capacity_exceeded': 'Exceeds ally Embassy reinforcement capacity.',
      'err_not_garrisoned': 'This reinforcement is not currently garrisoned.',
      'err_already_returned': 'This reinforcement has already returned.',
      'err_different_kingdom': 'This alliance belongs to another kingdom.',
      'settings_audio_motion': 'Audio & Motion',
      'settings_music': 'Music',
      'settings_sfx': 'Sound Effects',
      'settings_reduced_motion': 'Reduce Motion',
      'settings_reduced_motion_note': 'Turns off city life animations and transitions to save battery.',
      'settings_notifications': 'Notifications',
      'settings_notifications_note':
          'Your choice is saved. Notifications start when we switch them on in a coming version.',
      'settings_blocked': 'Blocked players',
      'settings_messages': 'Who can message me',
      'message_policy_everyone': 'Everyone',
      'message_policy_friends_alliance': 'Friends and my alliance',
      'message_policy_nobody': 'Nobody',
      'settings_blocked_note':
          'You do not see a blocked player\'s chat messages or requests to join your alliance.',
      'settings_no_blocked': 'You have not blocked anyone.',
      'settings_help': 'Help',
      'settings_account': 'Account and privacy',
      'settings_load_error': 'Your settings could not be loaded.',
      'copy_link': 'Copy link',
      'link_copied': 'Link copied',
      'block_player': 'Block',
      'unblock_player': 'Unblock',
      'block_player_ask':
          'Block "{n}"? You will not see their chat messages or their requests to join your alliance.',
      'player_blocked': '"{n}" is blocked',
      'notify_timers': 'Building, training or research done',
      'notify_attacks': 'An attack on your city',
      'notify_gifts': 'Gifts and chests ready',
      'notify_alliance': 'Alliance news and help requests',
      'help_city_title': 'Building and resources',
      'help_city_body':
          'Farms, sawmills and quarries produce every hour on their own, and the warehouse limits how much you can keep. Upgrade the palace to open buildings and plots: nothing goes above its level.',
      'help_army_title': 'Army and wounded',
      'help_army_body':
          'Infantry beats cavalry, cavalry beats archers, archers beat infantry. The hospital heals the wounded, all at once if you like. Every soldier eats wheat, and an army without wheat gets weaker.',
      'help_heroes_title': 'Heroes',
      'help_heroes_body':
          'Summon heroes with seals you earn by playing, or with the free summon. Shards raise a hero\'s stars, dinar raises the level.',
      'help_gear_title': 'The Emir\'s gear',
      'help_gear_body':
          'Materials come from your daily chest and from enemies on the map. Craft a grey piece at the forge, then raise it one quality at a time. Pieces of the same set give an extra bonus.',
      'help_map_title': 'Map and alliance',
      'help_map_body':
          'Send your army to gather or to fight bandits: each attack on them takes 10 energy. Allies shorten your timers, and a shield keeps your city safe from attacks.',
      'err_unknown_player': 'Player not found.',
      'err_cannot_block_self': 'You cannot block yourself.',
      'err_block_list_full': 'Your block list is full. Remove someone first.',
      // Alliance chat (Batch 15a)
      'alliance_chat_title': 'Alliance Chat',
      'alliance_chat_empty': 'No messages yet. Start the conversation with your allies!',
      'alliance_chat_load_error': 'Could not load chat.',
      'alliance_chat_retry': 'Retry',
      'alliance_chat_edit': 'Edit',
      'alliance_chat_delete': 'Delete',
      'alliance_chat_new_messages': 'New messages',
      'alliance_chat_load_older': 'Load older messages',
      'alliance_chat_hint': 'Write a message to your allies...',
      'alliance_chat_send': 'Send',
      'alliance_chat_sending': 'Sending...',
      'alliance_chat_send_failed': 'Failed to send',
      'alliance_chat_report': 'Report message',
      'alliance_chat_report_ask': 'Report message from "{n}" for review?',
      'alliance_chat_reported': 'Report submitted for review.',
      'alliance_chat_kicked': 'You are no longer in this alliance.',
      'player_profile': 'Profile',
      'profile_emir_level': 'Emir level',
      'profile_no_alliance': 'No alliance',
      'player_unblocked': '"{n}" is unblocked.',
      'report_player': 'Report player',
      'report_player_why': 'Why are you reporting "{n}"?',
      'report_reason_offensive_name': 'Offensive name',
      'report_reason_harassment': 'Abuse or harassment',
      'report_reason_impersonation': 'Impersonation',
      'report_reason_other': 'Another reason',
      'close': 'Close',
      'err_chat_rate_limited': 'You are sending messages too quickly. Please wait.',
      'err_message_too_long': 'Message exceeds the character limit.',
      'err_empty_message': 'Cannot send an empty message.',
      'err_invalid_client_message_id': 'Could not send message, please try again.',
      'err_duplicate_client_message_id': 'This message was already sent.',
      // Mail & world map coordinates (Batch 10)
      'report_title': 'Battle Report',
      'report_tab_summary': 'Summary',
      'report_tab_armies': 'Armies',
      'report_tab_rounds': 'Rounds',
      'report_won': 'Victory',
      'report_held': 'Held',
      'report_rally_won': 'Rally Victory',
      'report_vs': 'VS',
      'report_attack_on': 'Attack on {n}',
      'report_defend_from': 'Defending the city against {n}',
      'report_lost_power': 'Power lost',
      'report_army': 'Army',
      'report_killed': 'Enemies killed',
      'report_survivors': 'Survivors',
      'report_loot': 'Loot',
      'report_why_won': 'Why did you win?',
      'report_why_lost': 'Why did you lose?',
      'report_defense': 'Defense',
      'report_won_res': '+{n} resources',
      'report_lost_res': 'Lost {n} resources',
      'report_killed_n': 'Killed {n}',
      'report_left': 'Left',
      'report_hurt': 'Hurt',
      'report_dead': 'Dead',
      'report_no_details': 'No details for this battle.',
      'log_title': 'Battle Log',
      'log_select_all': 'Select all',
      'log_unselect': 'Clear selection',
      'log_mark_read': 'Mark read',
      'log_delete_many_title': 'Delete letters',
      'log_delete_many_body': 'Delete the selected letters ({n})?',
      'log_delete_unclaimed_many': 'Some selected letters ({n}) hold rewards you have not claimed. Deleting loses them.',
      'log_deleting_progress': 'Deleting letters: {done} of {total}',
      'log_reading_progress': 'Marking read: {done} of {total}',
      'scout_report_title': 'Scout Report',
      'scout_success': 'Scouting succeeded',
      'scout_word': 'Scouting',
      'scout_army': 'Defending army',
      'scout_no_shield': 'No shield',
      'today_at': 'Today {n}',
      'yesterday_at': 'Yesterday {n}',
      'yesterday': 'Yesterday',
      'just_now': 'Just now',
      'time_ago': '{n} ago',
      'bag_tab_all': 'All',
      'bag_tab_resource_chest': 'Resources',
      'bag_tab_speedup': 'Speedups',
      'bag_tab_shield': 'Shields',
      'bag_owned': 'You own {n}',
      'bag_about_speedup': 'Takes {n} off a running building, research, training or healing timer.',
      'bag_about_chest': 'Open it to add its resources to your city.',
      'bag_about_shield': 'Protects your city from attacks and scouts for {n}. It breaks if you attack or scout.',
      'mail_title': 'Mail',
      'mail_tab_battle': 'Battles',
      'mail_tab_scout': 'Scouting',
      'mail_tab_system': 'System',
      'mail_tab_starred': 'Favourites',
      'mail_star': 'Star',
      'mail_unstar': 'Remove star',
      'mail_expired': 'Expired',
      'mail_share': 'Share with alliance',
      'mail_shared': 'The report is now in the alliance chat.',
      'mail_open_report': 'View report',
      'smart_speedup': 'Smart speed up',
      'smart_speedup_spends': 'Spends: {item}',
      'smart_speedup_after': 'Timer left after: {t}',
      'smart_speedup_left': 'Left in the bag: {n}',
      'smart_speedup_none': 'No speedup in the bag. Use gold or wait.',
      'smart_speedup_use': 'Use it',
      'speedup_minutes': '{n}-minute speedup',
      'cancel_action': 'Cancel',
      'cancel_timer_button': 'Cancel timer',
      'cancel_confirm_title': 'Cancel this timer?',
      'cancel_refund': 'You get back: {r}',
      'cancel_no_speedup_refund': 'Speedups already spent on it do not come back.',
      'cancel_confirm_yes': 'Cancel it',
      'cancel_keep': 'Keep it',
      'cancel_refund_full': 'Everything you paid for this timer comes back.',
      'alliance_needs_palace': 'Palace {n}+',
      'alliance_needs_power': 'Power {n}+',
      'alliance_lacks': 'You still need: {x}',
      'alliance_lacks_palace': '{n} palace levels',
      'alliance_lacks_power': '{n} power',
      'week_day_1': 'Monday',
      'week_day_2': 'Tuesday',
      'week_day_3': 'Wednesday',
      'week_day_4': 'Thursday',
      'week_day_5': 'Friday',
      'week_day_6': 'Saturday',
      'week_day_7': 'Sunday',
      'week_empty': 'Nothing scheduled right now.',
      'events_tab_week': 'Week schedule',
      'week_today': 'Today',
      'week_tip': 'Tomorrow {day}: {tip}',
      'week_tip_upgrade_building': 'building day, save your speedups',
      'week_tip_start_research': 'research day, keep the House of Wisdom free',
      'week_tip_hero_action': 'hero day, get your hero experience ready',
      'week_tip_train_troops': 'training day, keep a camp free',
      'week_tip_alliance_action': 'alliance day, help your mates',
      'week_tip_map_march': 'march day, get your army ready',
      'week_tip_any': 'open day, do as you like',
      'week_event_starts': 'Starts: {name}',
      'week_event_ends': 'Ends: {name}',
      'week_event_running': 'Running: {name}',
      'alliance_settings': 'Alliance settings',
      'alliance_settings_desc': 'Description',
      'alliance_settings_mode': 'Join mode',
      'alliance_settings_palace': 'Lowest Palace to join',
      'alliance_settings_power': 'Lowest power to join',
      'alliance_settings_none': 'No condition',
      'alliance_settings_save': 'Save',
      'alliance_settings_saved': 'Alliance settings saved.',
      'alliance_donations_card': 'Donation ranking',
      'alliance_donations_sub': 'This week and all time',
      'alliance_donations_week': 'This week',
      'alliance_donations_total': 'All time',
      'alliance_donations_since': 'Recording since {d}',
      'alliance_donations_none': 'No donations recorded yet.',
      'alliance_donations_me': 'Me',
      'alliance_donations_all': 'Alliance total',
      'err_alliance_palace_too_low': 'Your Palace is below what this alliance asks for.',
      'err_alliance_power_too_low': 'Your power is below what this alliance asks for.',
      'err_invalid_min_palace': 'That palace level is not valid.',
      'err_gift_code_invalid': 'That code is wrong or has ended.',
      'err_gift_code_used': 'You already used this code.',
      'err_gift_code_gold_too_high': 'This code carries more gold than allowed.',
      'err_gift_code_reward_forbidden': 'This code carries something a code may not give.',
      'err_gift_code_reward_invalid': 'The gift in this code is not valid.',
      'err_gift_code_max_uses_invalid': 'The number of uses for this code is not valid.',
      'err_code_taken': 'That code already exists.',
      'gift_code': 'Gift code',
      'gift_code_hint': 'Type the code here',
      'gift_code_redeem': 'Redeem',
      'gift_code_invalid': 'That code is wrong or has ended.',
      'gift_code_used': 'You already used this code.',
      'gift_code_too_many': 'Too many tries. Wait a little.',
      'next_steps_title': 'What now?',
      'next_steps_empty': 'Nothing urgent right now. Take a breath.',
      'next_steps_go': 'Go',
      'next_steps_failed': 'Could not load the suggestions.',
      'ns_claim_reward': 'You have {n} reward(s) ready to claim.',
      'ns_upgrade_building': 'A builder is free: upgrade {b} to level {n}.',
      'ns_upgrade_for_palace': 'The next Palace needs {b} at level {n}.',
      'ns_free_builder': 'A builder is free and a building is ready to go up.',
      'ns_start_research': 'The House of Wisdom is free: start a research.',
      'ns_train_troops': 'Your camp is free: train soldiers.',
      'ns_heal_wounded': 'You have {n} wounded in the hospital.',
      'ns_level_up_hero': 'A hero has the experience: raise a level.',
      'ns_palace_requirement': 'Before the Palace goes up: {b} must reach level {n}.',
      'exposed_line': 'Your city is exposed: no shield and no soldier at home.',
      'exposed_shield': 'Shield',
      'exposed_recall': 'Recall army',
      'revenge_title': 'Who attacked me',
      'revenge_empty': 'Nobody attacked you in the last 3 days.',
      'revenge_attacks': 'Attacks: {n}',
      'revenge_took': 'Took from you',
      'revenge_show_on_map': 'Show on map',
      'revenge_shielded': 'They are shielded.',
      'revenge_palace_gap': 'The palace gap blocks an attack.',
      'revenge_same_alliance': 'They are in your alliance now.',
      'revenge_blocked': 'You cannot attack them right now.',
      'social_title': 'Friends and messages',
      'social_friends': 'Friends',
      'social_messages': 'Messages',
      'social_search_hint': 'Search by city name',
      'social_search_results': 'Search results',
      'social_add': 'Add',
      'social_requests': 'Friend requests',
      'social_accept': 'Accept',
      'social_decline': 'Decline',
      'social_my_friends': 'My friends',
      'social_no_friends': 'No friends yet. Search for a city name and add it.',
      'social_message': 'Message',
      'social_remove': 'Remove',
      'social_no_messages': 'No messages.',
      'social_message_hint': 'Write a message',
      'social_seen_today': 'Today',
      'social_seen_days': '1-3 days',
      'social_seen_week': '3-7 days',
      'social_seen_long': 'A while ago',
      'mail_empty': 'No messages in this tab yet.',
      'mail_claim_all': 'Claim all',
      'mail_mark_all_read': 'Read all',
      'mail_claim': 'Claim attachments',
      'mail_claimed': 'Claimed',
      'mail_delete': 'Delete',
      'mail_delete_unclaimed_title': 'Delete unclaimed mail',
      'mail_delete_unclaimed_body':
          'This letter still has unclaimed attachments. Deleting it forfeits them.',
      'mail_welcome_title': 'Welcome to Fajr al-Andalus',
      'mail_welcome_body':
          'Emir, here is a starter gift to help build your city and train your army. Check your mailbox for battle reports, scout intel, and system notices.',
      'mail_battle_victory': 'Victory vs {n}',
      'mail_battle_defeat': 'Defeat vs {n}',
      'mail_battle_draw': 'Draw vs {n}',
      'mail_scout_title': 'Scout: {n}',
      'mail_unread_tag': 'New',
      'mail_attachments_tag': 'Gift',
      'mail_battle_reasons': 'Why this happened',
      'mail_reason_type_counter_win': 'Troop counter edge',
      'mail_reason_type_counter_lose': 'Enemy troop counter',
      'mail_reason_formation_win': 'Formation advantage',
      'mail_reason_formation_lose': 'Enemy formation advantage',
      'mail_reason_heroes_win': 'Hero advantage',
      'mail_reason_heroes_lose': 'Enemy hero advantage',
      'mail_reason_wall_win': 'City wall defense',
      'mail_reason_wall_lose': 'Enemy city wall',
      'mail_reason_siege_wall_win': 'Siege weakened the wall',
      'mail_reason_siege_wall_lose': 'Enemy siege weakened the wall',
      'mail_reason_army_size_win': 'Larger army power',
      'mail_reason_pursuit_win': 'We chased their broken army',
      'mail_reason_pursuit_lose': 'Our broken army was chased',
      'mail_reason_army_size_lose': 'Larger enemy army',
      'mail_reason_hungry_win': 'Enemy suffered hunger',
      'mail_reason_hungry_lose': 'Hunger weakened your army',
      'mail_reason_even_match': 'Closely matched fight',
      'mail_armies_and_losses': 'Armies & losses',
      'mail_attacker_side': 'Attacker',
      'mail_defender_side': 'Defender',
      'mail_initial': 'Start',
      'mail_remaining': 'Left',
      'hero': 'Hero',
      'mail_replay_rounds': 'Replay rounds',
      'mail_scout_resources': 'Resources',
      'mail_scout_troops': 'Troop breakdown',
      'mail_scout_watchtower_hint':
          'Upgrade Watchtower to level 3 to reveal detailed troop types.',
      'mail_view_on_map': 'View on map',
      'mail_expires_in_days': 'Expires in {n}d',
      'mail_expires_today': 'Expires today',
      'err_mail_not_found': 'Message not found.',
      'err_mail_expired': 'This message has expired.',
      'err_no_attachments': 'This message has no attachments.',
      'map_jump_coords': 'Coords',
      'map_jump_title': 'Jump to coordinates',
      'map_jump_go': 'Go',
      'map_jump_invalid': 'Enter valid coordinates between 0 and {n}.',
      'map_my_city': 'My city',
      'map_rallies': 'Rallies',
      'map_reports': 'Reports',
      'map_skills': 'Skills',
      'map_search_short': 'Search',
      'map_to_city': 'City',
      'map_distance': 'Distance: {n}',
      'map_palace_of': 'Palace {n}',
      'march_more': 'Other marches: {n}',
      'march_less': 'Show less',
      'march_news_arrived': 'Your army has arrived',
      'march_news_home': 'Your army is back',
      'march_news_victory': 'Your army won',
      'march_news_defeat': 'Your army lost',
      'march_news_draw': 'The battle was a draw',
      'march_news_gathered': 'Your army gathered and is on its way back',
      'target_rewards': 'You may get',
      'target_power': 'Recommended power',
      'target_my_power': 'Your whole army',
      'win_chance_easy': 'High chance to win',
      'win_chance_even': 'Even chance to win',
      'win_chance_hard': 'Low chance to win',
      'march_prepare': 'Prepare march',
      'march_go': 'Go',
      'march_total': 'Total',
      'march_arrival': 'Arrives in',
      'march_pick_hero': 'Choose a hero',
      'march_troops': 'Troops',
      // Batch 11 — New-player onboarding & 3-day starter quests
      'tut_upgrade_palace_2':
          'Upgrade the Palace to Lv 2 to unlock new buildings.',
      'tut_build_warehouse': 'Build the Warehouse to protect your resources.',
      'tut_train_first_troops':
          'Train 200 troops at the Barracks to form your army.',
      'tut_build_hero_hall': 'Build the Hero Hall to summon commanders.',
      'tut_recruit_first_hero':
          'Summon your first free combat hero (guaranteed Rare).',
      'tut_upgrade_palace_3':
          'Upgrade the Palace to Lv 3 to unlock the House of Wisdom.',
      'tut_first_research':
          'Build the House of Wisdom and start your first research.',
      'tut_first_bandit_battle':
          'Attack the nearby Bandit Camp on the World Map.',
      'tut_open_mail':
          'Open Mail and read your battle report or welcome letter.',
      'tut_claim_daily_quest':
          'Open Daily Quests and claim your first reward chest.',
      'tut_skip_confirm_title': 'Skip starter guide?',
      'tut_skip_confirm_body':
          'You can resume the starter guide anytime from Settings without losing claimed steps.',
      'tut_resume': 'Restart starter guide',
      'tut_resumed': 'Starter guide resumed',
      'speedup_free_mark': 'Free',
      'beginner_speedup': 'Free speed-up ({n} left)',
      'err_no_beginner_speedups': 'No beginner free speed-ups remaining.',
      'err_beginner_speedups_expired':
          'Beginner free speed-ups expired (7 days).',
      'err_timer_too_long':
          'Beginner free speed-ups apply to timers up to 15 minutes.',
      'err_starter_day_locked': 'This quest unlocks on its scheduled day.',
      'err_starter_expired': 'Starter quest window has expired.',
      'err_starter_quest_not_ready': 'Complete the quest objective first.',
      'tab_starter': 'Starter',
      'starter_title': 'Starter Quests (First 3 Days)',
      'starter_day_n': 'Day {n}',
      'starter_locked_day': 'Unlocks on Day {n}',
      'sq_d1_palace_3': 'Upgrade Palace to Lv 3',
      'sq_d1_train_30': 'Train 300 troops',
      'sq_d1_gather_once': 'Send a gather march on the map',
      'sq_d1_heroes_2': 'Recruit 2 heroes',
      'sq_d2_palace_4': 'Upgrade Palace to Lv 4',
      'sq_d2_build_hospital': 'Build the Hospital',
      'sq_d2_join_or_create_alliance': 'Join or create an alliance',
      'sq_d2_research_2': 'Complete 2 research levels',
      'sq_d3_palace_5': 'Upgrade Palace to Lv 5',
      'sq_d3_hero_level_5': 'Reach Hero level 5',
      'sq_d3_win_pve_3': 'Win 3 PvE battles on the map',
      'sq_d3_power_1500': 'Reach 1,500 city power',
    },
  };

  String get(String key) =>
      _values[locale.languageCode]?[key] ?? _values['ar']![key] ?? key;

  String get appTitle => get('app_title');
  String get tagline => get('tagline');
  String get login => get('login');
  String get register => get('register');
  String get logout => get('logout');
  String get logoutConfirm => get('logout_confirm');
  String get email => get('email');
  String get password => get('password');
  String get playerName => get('player_name');
  String get cityName => get('city_name');
  String get haveAccount => get('have_account');
  String get noAccount => get('no_account');
  String get required => get('required');
  String get invalidEmail => get('invalid_email');
  String get passwordShort => get('password_short');
  String get nameLength => get('name_length');
  String get retry => get('retry');
  String get myCity => get('my_city');
  String get power => get('power');
  String get powerBreakdown => get('power_breakdown');
  String get powerBreakdownNote => get('power_breakdown_note');
  String powerPart(String key) => get('power_part_$key');
  String get buildingLevels => get('building_levels');
  String get palaceMilestones => get('palace_milestones');
  String get emirInfo => get('emir_info');
  String get heroBooks => get('hero_books');
  String get heroBooksHint => get('hero_books_hint');
  String get heroBooksMax => get('hero_books_max');
  String get heroBooksUse => get('hero_books_use');
  String get heroXp => get('hero_xp');
  String heroBooksResult(int from, int to) =>
      fillAll('hero_books_result', {'from': exactAmount(from), 'to': exactAmount(to)});
  String heroBooksPower(int from, int to) =>
      fillAll('hero_books_power', {'from': exactAmount(from), 'to': exactAmount(to)});
  String get emirInfoPower => get('emir_info_power');
  String get emirInfoRecord => get('emir_info_record');
  String get emirInfoEconomy => get('emir_info_economy');
  String get emirInfoMilitary => get('emir_info_military');
  String get emirNoBattles => get('emir_no_battles');
  String get emirOpenPower => get('emir_open_power');
  String get emirOpenBonuses => get('emir_open_bonuses');
  String get recordAttackWins => get('record_attack_wins');
  String get recordAttackLosses => get('record_attack_losses');
  String get recordDefenseWins => get('record_defense_wins');
  String get recordDefenseLosses => get('record_defense_losses');
  String get recordPveWins => get('record_pve_wins');
  String get recordPveLosses => get('record_pve_losses');
  String get recordWinRate => get('record_win_rate');
  String get milestoneKindBuilding => get('milestone_kind_building');
  String get milestoneKindPlot => get('milestone_kind_plot');
  String get milestoneKindBuilder => get('milestone_kind_builder');
  String get milestoneKindRequires => get('milestone_kind_requires');
  String get milestoneReached => get('milestone_reached');
  String get milestoneAnyCamp => get('milestone_any_camp');
  String milestoneLevelsLeft(int n) => fill('milestone_levels_left', n);
  String get levelsMyLevel => get('levels_my_level');
  String get levelsCost => get('levels_cost');
  String effectLabel(String key) => get('eff_$key');
  String get palaceLevel => get('palace_level');
  String get kingdom => get('kingdom');
  String get coordinates => get('coordinates');
  String get buildings => get('buildings');
  String get level => get('level');
  String get sortByLevel => get('sort_by_level');
  String get sortByStars => get('sort_by_stars');
  String get sortByRarity => get('sort_by_rarity');
  String get levelShort => get('level_short');
  String get perHour => get('per_hour');
  String get plot => get('plot');
  String get gold => get('gold');
  String get comingSoon => get('coming_soon');
  String get armyOverview => get('army_overview');
  String get tabTrain => get('tab_train');
  String get tabHeal => get('tab_heal');
  String get trainTroops => get('train_troops');
  String get healTroops => get('heal_troops');
  String get siegeTab => get('siege_tab');
  String get upgradeRequired => get('upgrade_required');
  String youOwnShort(String count) => fill('you_own_short', count);
  String get repairSiege => get('repair_siege');
  String get repairingInProgress => get('repairing_in_progress');
  String get damagedSiege => get('damaged_siege');
  String get needsSiegeResearch => get('needs_siege_research');
  String get siegeOutsideTriangle => get('siege_outside_triangle');
  String get siegeOptimalHint => get('siege_optimal_hint');
  String siegeRatioLabel(int pct) => fill('siege_ratio_label', pct);
  String siegeTierName(int tier) => get('siege_t$tier');
  String get totalTroops => get('total_troops');
  String get woundedTroops => get('wounded_troops');
  String get upkeep => get('upkeep');
  String get hungryBadge => get('hungry_badge');
  String get hungryWarning => get('hungry_warning');
  String get tier => get('tier');
  String get count => get('count');
  String get max => get('max');
  String get enterCount => get('enter_count');
  String get perSoldier => get('per_soldier');
  String get perMachine => get('per_machine');
  String secondsShort(String value) => fill('seconds_short', value);
  String get trainingInProgress => get('training_in_progress');
  String get healingInProgress => get('healing_in_progress');
  String get noTroopsYet => get('no_troops_yet');
  String get noWounded => get('no_wounded');
  String get beats => get('beats');
  String get weakTo => get('weak_to');
  String get needsHospital => get('needs_hospital');
  String get hospitalCapacity => get('hospital_capacity');
  String get batchCap => get('batch_cap');
  String get researchTree => get('research_tree');
  String get startResearch => get('start_research');
  String get researching => get('researching');
  String get researchBusy => get('research_busy');
  String get requiresTech => get('requires_tech');
  String get researchMax => get('research_max');
  String get heroesTab => get('heroes_tab');
  String get recruitTab => get('recruit_tab');
  String get unrecruitedHeroes => get('unrecruited_heroes');
  String get heroStatsTab => get('hero_stats_tab');
  String get heroAttack => get('hero_attack');
  String get heroDefense => get('hero_defense');
  String get heroLeadership => get('hero_leadership');
  String get heroSkills => get('hero_skills');
  String get heroShards => get('hero_shards');
  String get heroSummon => get('hero_summon');
  String get heroLevelUp => get('hero_level_up');
  String get heroStarUp => get('hero_star_up');
  String get heroMaxStars => get('hero_max_stars');
  String get freePull => get('free_pull');
  String get pityLabel => get('pity_label');
  String get oddsLabel => get('odds_label');
  String get newHeroTitle => get('new_hero_title');
  String get duplicateHeroTitle => get('duplicate_hero_title');
  String get universalShards => get('universal_shards');
  String get convertUniversal => get('convert_universal');
  String get heroOfTheMonth => get('hero_of_the_month');
  String get all => get('all');
  String get emirTab => get('emir_tab');
  String get forgeTab => get('forge_tab');
  String get inventoryTab => get('inventory_tab');
  String get materialsTab => get('materials_tab');
  String get gearTab => get('gear_tab');
  String get emirEnergy => get('emir_energy');
  String get emirStamina => get('emir_stamina');
  String get equip => get('equip');
  String get unequip => get('unequip');
  String get equipped => get('equipped');
  String get craft => get('craft');
  String get canCraftOnly => get('can_craft_only');
  String get forgeMissing => get('forge_missing');
  String get crafting => get('crafting');
  String get dismantle => get('dismantle');
  String get merge4 => get('merge_4');
  String get split3 => get('split_3');
  String get starterChest => get('starter_chest');
  String get dailyChest => get('daily_chest');
  String get claim => get('claim');
  String get claimed => get('claimed');
  String get setBonuses => get('set_bonuses');
  String get setBonusTotal => get('set_bonus_total');
  String get selectBaseItem => get('select_base_item');
  String get noBaseItem => get('no_base_item');
  String get noItemsYet => get('no_items_yet');
  String get noMaterialsYet => get('no_materials_yet');
  String get phase2Locked => get('phase_2_locked');
  String get skillsTab => get('skills_tab');
  String get gemsTab => get('gems_tab');
  String get loadoutsTitle => get('loadouts_title');
  String get saveLoadout => get('save_loadout');
  String get applyLoadout => get('apply_loadout');
  String get merge3 => get('merge_3');
  String get removeGem => get('remove_gem');
  String get noGemsYet => get('no_gems_yet');
  String get resetFree => get('reset_free');
  String get activateSkill => get('activate_skill');
  String get activeNow => get('active_now');
  String get battleSim => get('battle_sim');
  String get battleReports => get('battle_reports');
  String get runSimulation => get('run_simulation');
  String get runPractice => get('run_practice');
  String get victory => get('victory');
  String get defeat => get('defeat');
  String get draw => get('draw');
  String get enemySide => get('enemy_side');
  String get ok => get('ok');
  String get summonSealsName => get('summon_seals_name');
  String emblemName(String key) => get('emblem_$key');
  String get woundedLabel => get('wounded_label');
  String get deadLabel => get('dead_label');
  String get noReportsYet => get('no_reports_yet');
  String get noHeroSelected => get('no_hero_selected');
  String get worldMap => get('world_map');
  String get backToCity => get('back_to_city');
  String get shield => get('shield');
  String get shieldActive => get('shield_active');
  String get shieldLossBody => get('shield_loss_body');
  String get scout => get('scout');
  String get scoutReport => get('scout_report');
  String get dispatchMarch => get('dispatch_march');
  String get activeMarches => get('active_marches');
  String regionName(String key) => get('region_$key');
  String marchPurpose(String key) => get('march_$key');
  String marchStatus(String key) => get('status_$key');
  String shieldTier(String key) => get('shield_$key');
  String get shieldUse => get('shield_use');
  String get shieldRules => get('shield_rules');
  String shieldNextPurchase(String time) =>
      get('shield_next_purchase').replaceAll('{time}', time);
  String get shopClosed => get('shop_closed');

  /// Items in the bag; shields are the only ones for now.
  String itemName(String key) => get(key);
  String get allianceTitle => get('alliance_title');
  String get allianceBrowse => get('alliance_browse');
  String get searchBtn => get('search_btn');
  String get allianceSearchHint => get('alliance_search_hint');
  String get allianceCreate => get('alliance_create');
  String get allianceName => get('alliance_name');
  String get allianceTag => get('alliance_tag');
  String get allianceEmblem => get('alliance_emblem');
  String get allianceJoinMode => get('alliance_join_mode');
  String get joinOpen => get('join_open');
  String get joinApproval => get('join_approval');
  String get joinNow => get('join_now');
  String get requestJoin => get('request_join');
  String get requestSent => get('request_sent');
  String get leaveAlliance => get('leave_alliance');
  String get allianceManage => get('alliance_manage');
  String get allianceChatShort => get('alliance_chat_short');
  String get allianceTechCard => get('alliance_tech_card');
  String get allianceHelpCard => get('alliance_help_card');
  String get allianceShopCard => get('alliance_shop_card');
  String get allianceWarCardSub => get('alliance_war_card_sub');
  String get allianceReinfCardSub => get('alliance_reinf_card_sub');
  String allianceDonationsLeft(int n) =>
      fill('alliance_donations_left', _counted('times', n));
  String allianceHelpsWaiting(int n) =>
      _counted('help_requests', n);
  String allianceMembersRatio(int count, int max) =>
      fill('alliance_members_ratio', AppStrings.ltr('$count / $max'));
  String get allianceNoEvents => get('alliance_no_events');
  String get allianceNoRequests => get('alliance_no_requests');
  String get allianceByRank => get('alliance_by_rank');
  String get allianceByPower => get('alliance_by_power');
  String allianceDonatedToday(int used, int cap) => get('alliance_donated_today')
      .replaceAll('{used}', '$used')
      .replaceAll('{cap}', '$cap');
  String get allianceChooseResource => get('alliance_choose_resource');
  String allianceRankTitle(int rank) => get('alliance_rank_r$rank');
  String allianceWeeklyCap(int bought, int cap) =>
      fill('alliance_weekly_cap', AppStrings.ltr('$bought/$cap'));
  String get allianceOpenProfile => get('alliance_open_profile');
  String allianceLastSeen(String ago) => fill('alliance_last_seen', ago);
  String get youLabel => get('you_label');
  String get allianceAllResourcesProd => get('alliance_all_resources_prod');
  String get exitGameTitle => get('exit_game_title');
  String get exitGameMessage => get('exit_game_message');
  String get exitGameConfirm => get('exit_game_confirm');
  String get tabMembers => get('tab_members');
  String get tabHelp => get('tab_help');
  String get tabAllianceTech => get('tab_alliance_tech');
  String get tabAllianceShop => get('tab_alliance_shop');
  String get honorPoints => get('honor_points');
  String get helpAll => get('help_all');
  String get helpOne => get('help_one');
  String get noHelpsNow => get('no_helps_now');
  String get pendingRequests => get('pending_requests');
  String get approve => get('approve');
  String get reject => get('reject');
  String get changeRank => get('change_rank');
  String get kick => get('kick');
  String get transferLeader => get('transfer_leader');
  String get recentEvents => get('recent_events');
  String get donate => get('donate');
  String get buy => get('buy');
  String get noAlliancesFound => get('no_alliances_found');
  String allianceTechName(String key) => get('at_$key');
  String allianceShopName(String key) => get('ashop_$key');
  String allianceEventLabel(String key) => get('aev_$key');
  String donationsTodayLabel(int used, int cap) => get('donations_today_label')
      .replaceAll('{used}', '$used')
      .replaceAll('{cap}', '$cap');
  String get eventsTitle => get('events_title');
  String get eventsScreenTitle => get('events_screen_title');
  String get tasksScreenTitle => get('tasks_screen_title');
  String get eventsTabRunning => get('events_tab_running');
  String get eventsTabUpcoming => get('events_tab_upcoming');
  String get eventTabDetails => get('event_tab_details');
  String get eventTabMilestones => get('event_tab_milestones');
  String get eventTabRanking => get('event_tab_ranking');
  String get eventHowToEarn => get('event_how_to_earn');
  String eventMyPoints(int n) => fill('event_my_points', exactAmount(n));
  String eventResetsIn(Duration d) =>
      get('event_resets_in').replaceAll('{t}', formatClock(d));
  String get eventBigRaiderTitle => get('event_big_raider_title');
  String get eventBigRaiderSub => get('event_big_raider_sub');
  String get eventBigRaiderHow => get('event_big_raider_how');
  String get eventRaceHow1 => get('event_race_how_1');
  String get eventRaceHow2 => get('event_race_how_2');
  String get eventSeasonalHow => get('event_seasonal_how');
  String get eventLiveNow => get('event_live_now');
  String get eventNoUpcoming => get('event_no_upcoming');
  String get eventDailyGift => get('event_daily_gift');
  String get tabDaily => get('tab_daily');
  String get tabSignIn => get('tab_sign_in');
  String get tabTitles => get('tab_titles');
  String get tabCalendar => get('tab_calendar');
  String get raceTitle => get('race_title');
  String get seasonalTitle => get('seasonal_title');
  String get activeBadge => get('active_badge');
  String get upcomingBadge => get('upcoming_badge');
  String dailyQuestName(String key) => get('dq_$key');
  String achievementName(String key) => get('ach_$key');
  String titleName(String key) => get('title_$key');
  String raceDayName(String key) => get('race_$key');
  String seasonalName(String key) => get('seas_$key');
  String dayLabel(int n) => fill('day_n', n);
  String pointsLabel(int n) => _counted('points', n);
  String get petsHuntTitle => get('pets_hunt_title');
  String get tabHunt => get('tab_hunt');
  String get tabPets => get('tab_pets');
  String get tabHuntShop => get('tab_hunt_shop');
  String get goToHunt => get('go_to_hunt');
  String get dailyArrowsLabel => get('daily_arrows_label');
  String get petFoodLabel => get('pet_food_label');
  String get huntTokensLabel => get('hunt_tokens_label');
  String get weeklyHuntPoints => get('weekly_hunt_points');
  String get startHunt => get('start_hunt');
  String get tapToShoot => get('tap_to_shoot');
  String get huntSummary => get('hunt_summary');
  String get bullseyeLabel => get('bullseye_label');
  String get hitLabel => get('hit_label');
  String get missLabel => get('miss_label');
  String get activatePetLabel => get('activate_pet');
  String get activePetBadge => get('active_pet_badge');
  String feedPetLabel(int cost) => fill('feed_pet', cost);
  String unlockPetLabel(int shards) => fill('unlock_pet', _counted('pet_shards', shards));
  String petName(String key) => get('pet_$key');
  String animalName(String key) => get('animal_$key');
  String huntShopName(String key) => get('hshop_$key');
  String get shopVipTitle => get('shop_vip_title');
  String get tabShop => get('tab_shop');
  String get tabVip => get('tab_vip');
  String get tabAccount => get('tab_account');
  String get billingFakeBanner => get('billing_fake_banner');
  String get buyTestButton => get('buy_test_button');
  String get buyButton => get('buy_button');
  String get vipDailyClaim => get('vip_daily_claim');
  String get vipComfortNote => get('vip_comfort_note');
  String get shopFairPlay => get('shop_fair_play');
  String get loadingLabel => get('loading_label');
  String get loadingTipPrefix => get('loading_tip_prefix');
  List<String> get loadingTips => [
        get('loading_tip_1'),
        get('loading_tip_2'),
        get('loading_tip_3'),
        get('loading_tip_4'),
        get('loading_tip_5'),
        get('loading_tip_6'),
      ];
  String get storySkip => get('story_skip');
  String get storyNext => get('story_next');
  String get storyStart => get('story_start');
  String storyCaption(int step) => get('story_caption_${step.clamp(1, 4)}');
  String get bagWhatsInside => get('bag_whats_inside');
  String get eventOnTheMap => get('event_on_the_map');
  String get vipPerkHeader => get('vip_perk_header');
  String get vipAutoHelp => get('vip_auto_help');
  String get vipFrame => get('vip_frame');
  String get vipYes => get('vip_yes');
  String get vipNo => get('vip_no');
  String get vipMaxReached => get('vip_max_reached');
  String get vipDailyChestTitle => get('vip_daily_chest_title');
  String shopDays(int days) => span(Duration(days: days));
  String get vipFreeFinish => get('vip_free_finish');
  String get vipExtraLoadouts => get('vip_extra_loadouts');
  String get privacyPolicy => get('privacy_policy');
  String get deleteAccount => get('delete_account');
  String get deleteAccountWarn => get('delete_account_warn');
  String get confirmDelete => get('confirm_delete');
  String get cancel => get('cancel');
  String productName(String id) => get('prod_$id');
  String get tutHeader => get('tut_header');
  String get tutSkip => get('tut_skip');
  String get tutClaim => get('tut_claim');
  String get tutGo => get('tut_go');
  String get tutSkipConfirmTitle => get('tut_skip_confirm_title');
  String get tutSkipConfirmBody => get('tut_skip_confirm_body');
  String get tutResume => get('tut_resume');
  String get tutResumed => get('tut_resumed');
  String beginnerSpeedup(int left) => fill('beginner_speedup', left);
  String get tabStarter => get('tab_starter');
  String get starterTitle => get('starter_title');
  String starterDay(int day) => fill('starter_day_n', day);
  String starterLockedDay(int day) => fill('starter_locked_day', day);
  String starterQuestTitle(String key) => get('sq_$key');
  String tutorialStepTitle(String key) => get('tut_$key');
  String get bonusBreakdownTitle => get('bonus_breakdown_title');
  String get bonusEmpty => get('bonus_empty');
  String get bonusCapLabel => get('bonus_cap_label');
  String bonusSourceName(String key) => get('src_$key');

  String get upgrade => get('upgrade');
  String get build => get('build');
  String get cost => get('cost');
  String get duration => get('duration');
  String get powerGain => get('power_gain');
  String get production => get('production');
  String get maxLevel => get('max_level');
  String get buildersBusy => get('builders_busy');
  String get buildersIdle => get('builders_idle');
  String get builders => get('builders');
  String builderSlot(int n) => fill('builder_slot_n', n);
  String get builderIdleShort => get('builder_idle_short');
  String secondBuilderLocked(int palace) =>
      fill('second_builder_locked', palace);
  String get secondBuilderUnlocked => get('second_builder_unlocked');
  String get speedupShort => get('speedup_short');
  String get detailsShort => get('details_short');
  String get radialTrain => get('radial_train');
  String get radialHeal => get('radial_heal');
  String get radialForge => get('radial_forge');
  String get radialHunt => get('radial_hunt');
  String get radialReinforce => get('radial_reinforce');
  String get finishFree => get('finish_free');
  String get underConstruction => get('under_construction');
  String get upgrading => get('upgrading');
  String get locked => get('locked');
  String get emptyPlot => get('empty_plot');
  String get emptySlot => get('empty_slot');
  String get chooseBuilding => get('choose_building');
  String get notEnough => get('not_enough');
  String get cityInfo => get('city_info');
  String get tapHint => get('tap_hint');

  /// A text with `{n}` filled in.
  String fill(String key, Object n) =>
      get(key).replaceAll('{n}', n is int ? exactAmount(n) : '$n');

  /// Fills several named places: `{name}`, `{hours}`...
  String fillAll(String key, Map<String, Object> values) => values.entries
      .fold(get(key), (text, e) => text.replaceAll('{${e.key}}', '${e.value}'));

  String upgradeTo(int level) => fill('upgrade_to', level);
  String buildTitle(String type) => fill('build_title', building(type));
  String needsPalace(int level) => fill('needs_palace', level);

  String needsBuilding(String buildingType, int level) =>
      get('needs_building')
          .replaceAll('{b}', building(buildingType))
          .replaceAll('{n}', '$level');

  String get warehouseCapacity => get('warehouse_capacity');
  String get warehouseProtected => get('warehouse_protected');
  String get warehouseWheatNote => get('warehouse_wheat_note');
  String get warehouseAfterUpgrade => get('warehouse_after_upgrade');
  String get productionPausedOverCapacity =>
      get('production_paused_over_capacity');
  String get exactBalance => get('exact_balance');
  String get exactCost => get('exact_cost');

  /// Exact integer with thousands commas (e.g. `3,480,000`).
  String exactAmount(num value) {
    final sign = value < 0 ? '-' : '';
    final digits = value.abs().floor().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return '$sign$buf';
  }

  /// Compact localized resource/power display with directional rounding:
  /// - [CompactRounding.floor] for balances (e.g. `3,480,000` → `3.4 مليون` / `3.4M`).
  /// - [CompactRounding.ceil] for costs (e.g. `3,520,000` → `3.6 مليون` / `3.6M`).
  /// Ensures a short balance never displays equal to a higher cost.
  String compactAmount(
    num value, {
    CompactRounding rounding = CompactRounding.floor,
  }) {
    final abs = value.abs().toDouble();
    final sign = value < 0 ? '-' : '';

    String fmtTenths(int tenths) {
      final whole = tenths ~/ 10;
      final dec = tenths % 10;
      return dec == 0 ? '$whole' : '$whole.$dec';
    }

    String fmtUnit(int tenths, String key) {
      final numStr = '$sign${fmtTenths(tenths)}';
      return locale.languageCode == 'ar'
          ? '$numStr ${get(key)}'
          : '$numStr${get(key)}';
    }

    if (abs >= 1000000000) {
      final tenths = rounding == CompactRounding.ceil
          ? (abs / 100000000.0).ceil()
          : (abs / 100000000.0).floor();
      return fmtUnit(tenths, 'billion_short');
    }
    if (abs >= 1000000) {
      final tenths = rounding == CompactRounding.ceil
          ? (abs / 100000.0).ceil()
          : (abs / 100000.0).floor();
      if (tenths >= 10000) {
        return fmtUnit(10, 'billion_short');
      }
      return fmtUnit(tenths, 'million_short');
    }
    if (abs >= 100000) {
      final k = rounding == CompactRounding.ceil
          ? (abs / 1000.0).ceil()
          : (abs / 1000.0).floor();
      if (k >= 1000) {
        return fmtUnit(10, 'million_short');
      }
      return fmtUnit(k * 10, 'thousand_short');
    }
    final exact = rounding == CompactRounding.ceil ? abs.ceil() : abs.floor();
    if (exact >= 100000) {
      return fmtUnit(1000, 'thousand_short');
    }
    return exactAmount(value < 0 ? -exact : exact);
  }
  String needsBarracks(int level) => fill('needs_barracks', level);
  String needsCamp(String campType, int level) => get('needs_camp')
      .replaceAll('{b}', building(campType))
      .replaceAll('{n}', '$level');
  String get campSpeedBonus => get('camp_speed_bonus');
  String get troopModeTrain => get('troop_mode_train');
  String get troopModeUpgrade => get('troop_mode_upgrade');
  String get upgradeTroopsBtn => get('upgrade_troops_btn');
  String get upgradingTroops => get('upgrading_troops');
  String get upgradeFromTier => get('upgrade_from_tier');
  String get upgradeCostDiffHint => get('upgrade_cost_diff_hint');
  String get noLowerTierTroops => get('no_lower_tier_troops');
  String get statAttack => get('stat_attack');
  String get statDefense => get('stat_defense');
  String get statHp => get('stat_hp');
  String get statLoad => get('stat_load');
  String get statPower => get('stat_power');
  String get demolish => get('demolish');
  String get demolishing => get('demolishing');
  String get demolishConfirmTitle => get('demolish_confirm_title');
  String demolishConfirmLevel(String buildingType, int toLevel, String time) =>
      get('demolish_confirm_level')
          .replaceAll('{b}', building(buildingType))
          .replaceAll('{n}', '$toLevel')
          .replaceAll('{t}', time);
  String demolishConfirmRemove(String buildingType, String time) =>
      get('demolish_confirm_remove')
          .replaceAll('{b}', building(buildingType))
          .replaceAll('{t}', time);
  String get demolishRefundLabel => get('demolish_refund_label');
  String get demolishNoRefund => get('demolish_no_refund');
  String needsHouse(int level) => fill('needs_house', level);
  String opensAtPalace(int level) => fill('opens_at_palace', level);
  String finishGold(int gold) => fill('finish_gold', gold);
  String description(String type) => get('desc_$type');
  String troop(String type) => get('troop_$type');
  String branch(String key) => get('branch_$key');
  String tech(String key) => get('tech_$key');
  String stat(String key) => get('stat_$key');
  String hero(String key) => get('hero_$key');
  String heroSkill(String key) => get('skill_$key');
  String rarity(String key) => get('rarity_$key');
  String heroScope(String scope) => get('hero_scope_$scope');
  String bannerName(String key) => get('banner_$key');
  String heroLevelCap(int cap) => fill('hero_level_cap', cap);
  String pullSeals(int seals) => fill('pull_seals', _counted('seals', seals));
  String shardsGained(int count) => _counted('shards', count);
  String slotName(String key) => get('slot_$key');
  String qualityName(String key) => get('q_$key');
  String materialName(String key) => get('mat_$key');
  String setName(String key) => get('set_$key');
  String enemyName(String key) => get('enemy_$key');
  String piecesCount(int count) => _counted('pieces', count);

  /// Arabic changes the noun with its number: one, two, 3–10, then 11 and up.
  String _counted(String key, int n) => switch (n) {
        1 => get('${key}_one'),
        2 => get('${key}_two'),
        // 103 to 110 read like 3 to 10.
        _ when n % 100 >= 3 && n % 100 <= 10 => fill('${key}_few', n),
        _ => fill('${key}_many', n),
      };

  String sealsReward(int n) => _counted('seal_reward', n);
  String universalShardsReward(int n) => _counted('universal_reward', n);

  /// `50,000 قمح`: a resource or gold, which has no plural.
  String amountOf(num n, String name) => '${exactAmount(n)} $name';

  /// `تسريع 15 دقيقة ×2`: a named thing, so its name never has to follow the number.
  String timesItem(String name, int n) => '$name ${ltr('×${exactAmount(n)}')}';
  String unlockLoadout(int gold) => fill('unlock_loadout', gold);
  String gemGrade(int grade) => fill('gem_grade', grade);
  String gemName(String key) => get('gem_$key');
  String skillPointsLeft(int n) => fill('skill_points_left', n);
  String stageLabel(int stage) => fill('stage_n', stage);
  String emirSkillName(String key) => get('es_$key');
  String activeSkillName(String key) => get('as_$key');
  String formationName(String key) => get('formation_$key');
  String presetName(String key) => get('preset_$key');
  String roundLabel(int round) => fill('round_n', round);
  String summonSealsBalance(int count) => fill('summon_seals_balance', count);

  /// 1:05:09 or 4:07 under 24h; `119d 18h` from 24h up (use [formatClock] for localized AR/EN).
  static String clock(Duration d) {
    final total = d.isNegative ? 0 : d.inSeconds;
    if (total >= 86400) {
      final days = total ~/ 86400;
      final hours = (total % 86400) ~/ 3600;
      return hours > 0 ? '${days}d ${hours}h' : '${days}d';
    }
    final h = total ~/ 3600;
    final m = ((total % 3600) ~/ 60).toString().padLeft(2, '0');
    final sec = (total % 60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$sec' : '${total ~/ 60}:$sec';
  }

  String _daysAndHours(int totalSeconds) {
    final days = totalSeconds ~/ 86400;
    final hours = (totalSeconds % 86400) ~/ 3600;
    if (locale.languageCode == 'ar') {
      final d = _arabicCount(days, 'يوم', 'يومان', 'أيام');
      if (hours == 0) return d;
      final h = _arabicCount(hours, 'ساعة', 'ساعتان', 'ساعات');
      // `5 أيام وساعة`: without a digit the two words need a joining `و`.
      return hours <= 2 ? '$d و$h' : '$d $h';
    }
    return hours > 0 ? '${days}d ${hours}h' : '${days}d';
  }

  /// `يوم` / `يومان` / `4 أيام` / `119 يوم`: the noun follows the Arabic count.
  static String _arabicCount(int n, String one, String two, String few) {
    if (n == 1) return one;
    if (n == 2) return two;
    final tail = n % 100;
    return tail >= 3 && tail <= 10 ? '$n $few' : '$n $one';
  }

  /// A length of time in its largest unit, as it is said after "for" or "before".
  String span(Duration d) {
    final (n, unit) = d.inDays > 0
        ? (d.inDays, 'day')
        : d.inHours > 0
            ? (d.inHours, 'hour')
            : (d.inMinutes, 'minute');
    if (locale.languageCode != 'ar') return '$n $unit${n == 1 ? '' : 's'}';
    return switch (unit) {
      'day' => _arabicCount(n, 'يوم', 'يومين', 'أيام'),
      'hour' => _arabicCount(n, 'ساعة', 'ساعتين', 'ساعات'),
      _ => _arabicCount(n, 'دقيقة', 'دقيقتين', 'دقائق'),
    };
  }

  /// "2 minutes ago".
  String ago(Duration d) =>
      d.inMinutes < 1 ? get('just_now') : fill('time_ago', span(d));

  static int _daysBetween(DateTime at, DateTime now) =>
      DateTime.utc(now.year, now.month, now.day)
          .difference(DateTime.utc(at.year, at.month, at.day))
          .inDays;

  static String _hourOf(DateTime at) => ltr(
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}');

  /// Short mark of a list: the hour today, then "yesterday", then days ago.
  String dayMark(DateTime at, DateTime now) {
    final local = at.toLocal();
    return switch (_daysBetween(local, now.toLocal())) {
      <= 0 => _hourOf(local),
      1 => get('yesterday'),
      final days => fill('time_ago', span(Duration(days: days))),
    };
  }

  /// "Today 10:42", "Yesterday 10:42", or the date.
  String dayAndTime(DateTime at, DateTime now) {
    final local = at.toLocal();
    return switch (_daysBetween(local, now.toLocal())) {
      <= 0 => fill('today_at', _hourOf(local)),
      1 => fill('yesterday_at', _hourOf(local)),
      _ => ltr('${local.day}/${local.month}/${local.year}'),
    };
  }

  /// Localized duration: `119 يوم 18 ساعة` / `119d 18h` from 24h up; `H:MM:SS` / `M:SS` below.
  ///
  /// In Arabic it carries its own direction, so it reads right wherever it is shown:
  /// alone, inside a sentence, or over the city, which is drawn left-to-right.
  String formatClock(Duration d) {
    final total = d.isNegative ? 0 : d.inSeconds;
    final text = total >= 86400
        ? _daysAndHours(total)
        : clock(Duration(seconds: total));
    if (locale.languageCode != 'ar') return text;
    return total >= 86400 ? '\u2067$text\u2069' : '\u2066$text\u2069';
  }

  /// `before → after` in the reading direction of the screen.
  String clockChange(int baseSeconds, int seconds) => baseSeconds > seconds
      ? '${formatClock(Duration(seconds: baseSeconds))} $arrow '
          '${formatClock(Duration(seconds: seconds))}'
      : formatClock(Duration(seconds: seconds));

  String menu(String key) => get('menu_$key');

  String resource(String type) => get('res_$type');
  String building(String type) => get('b_$type');

  String get reportAttacked => get('report_attacked');
  String get reportDefended => get('report_defended');
  String get lootGained => get('loot_gained');
  String get lootLost => get('loot_lost');
  String get healAll => get('heal_all');
  String get healAllNote => get('heal_all_note');
  String get readyBadge => get('ready_badge');
  String get goButton => get('go_button');
  String get storageTooSmall => get('storage_too_small');
  String get congrats => get('congrats');
  String get youReceived => get('you_received');
  String get chestContents => get('chest_contents');
  String get showContents => get('show_contents');
  String materialsCount(int n) => fill('materials_count', n);
  String gemsCount(int n) => fill('gems_count', n);
  String get randomMaterials => get('random_materials');
  String get randomGems => get('random_gems');
  String get vipPointsName => get('vip_points');
  String get betterGear => get('better_gear');
  String get upgradeMark => get('upgrade_mark');
  String get comparedToWorn => get('compared_to_worn');
  String get comparedToEmpty => get('compared_to_empty');
  String get sameStats => get('same_stats');
  String get basePieceNeeded => get('base_piece_needed');
  String get materialsMissing => get('materials_missing');
  String get settingsTitle => get('settings_title');
  String get settingsLanguage => get('settings_language');
  String get marchTravelTime => get('march_travel_time');
  String get marchLoad => get('march_load');
  String get marchSlots => get('march_slots');
  String get marchRecall => get('march_recall');
  String get marchRecalled => get('march_recalled');
  String get marchAlreadyArrived => get('march_already_arrived');
  String get armyPresetsTitle => get('army_presets_title');
  String get armyPresetSlot => get('army_preset_slot');
  String get armyPresetSave => get('army_preset_save');
  String get armyPresetSaved => get('army_preset_saved');
  String get armyPresetShortage => get('army_preset_shortage');
  String get armyPresetEmpty => get('army_preset_empty');
  String get mapSearch => get('map_search');
  String get mapSearchEnemy => get('map_search_enemy');
  String get mapSearchResource => get('map_search_resource');
  String get mapSearchAllResources => get('map_search_all_resources');
  String get mapSearchGo => get('map_search_go');
  String get mapSearchNext => get('map_search_next');
  String get mapSearchEmpty => get('map_search_empty');
  String get mapFavorites => get('map_favorites');
  String get mapFavoriteSaveHere => get('map_favorite_save_here');
  String get mapFavoriteLabelHint => get('map_favorite_label_hint');
  String get mapFavoriteSaved => get('map_favorite_saved');
  String get mapFavoriteFull => get('map_favorite_full');
  String get mapFavoriteEmpty => get('map_favorite_empty');
  String get marchYourPower => get('march_your_power');
  String get marchRecommendedPower => get('march_recommended_power');
  String difficultyLabel(String code) => switch (code) {
        'easy' => get('difficulty_easy'),
        'even' => get('difficulty_even'),
        _ => get('difficulty_hard'),
      };
  String get bagTitle => get('bag_title');
  String get bagEmpty => get('bag_empty');
  String bagCategory(String cat) => get('bag_cat_$cat');
  String get bagUse => get('bag_use');
  String get bagPickTimer => get('bag_pick_timer');
  String get bagTroopUpgrade => get('bag_troop_upgrade');
  String get bagNoRunningTimers => get('bag_no_running_timers');
  String get bagConfirmChest => get('bag_confirm_chest');
  String get bagConfirmShield => get('bag_confirm_shield');
  String get bagUsedSpeedup => get('bag_used_speedup');
  String get bagUsedShield => get('bag_used_shield');
  String get rankingsTitle => get('rankings_title');
  String get rankingsCities => get('rankings_cities');
  String get rankingsAlliances => get('rankings_alliances');
  String get rankingsEmpty => get('rankings_empty');
  String get rankingsYourRank => get('rankings_your_rank');
  String get rankingsMembers => get('rankings_members');
  String get rankingsNotInAlliance => get('rankings_not_in_alliance');
  String get reinforceTitle => get('reinforce_title');
  String get reinforceSend => get('reinforce_send');
  String get reinforceSent => get('reinforce_sent');
  String get reinforceTroopsOnlyNote => get('reinforce_troops_only_note');
  String get reinforceTabGarrisoned => get('reinforce_tab_garrisoned');
  String get reinforceTabIncoming => get('reinforce_tab_incoming');
  String get reinforceTabOutgoing => get('reinforce_tab_outgoing');
  String get reinforceEmptyGarrisoned => get('reinforce_empty_garrisoned');
  String get reinforceEmptyIncoming => get('reinforce_empty_incoming');
  String get reinforceEmptyOutgoing => get('reinforce_empty_outgoing');
  String get reinforceWithdraw => get('reinforce_withdraw');
  String get reinforceWithdrawConfirm => get('reinforce_withdraw_confirm');
  String get reinforceWithdrawn => get('reinforce_withdrawn');
  String get reinforceSendBack => get('reinforce_send_back');
  String get reinforceSendBackConfirm => get('reinforce_send_back_confirm');
  String get reinforceSentBack => get('reinforce_sent_back');
  String get reinforceBuildEmbassyHint => get('reinforce_build_embassy_hint');
  String get reinforceAllyBattleLosses => get('reinforce_ally_battle_losses');
  String get scoutReinforcementTroops => get('scout_reinforcement_troops');
  String get allianceLeaderLabel => get('alliance_leader_label');
  String get allianceJoinedSuccess => get('alliance_joined_success');

  // Batch 20b: Rallies, War, Defense Line, Big Raider Camp
  String get warScreenTitle => get('war_screen_title');
  String get warTabRallies => get('war_tab_rallies');
  String get warTabDefense => get('war_tab_defense');
  String get warTabHistory => get('war_tab_history');
  String get warEmptyRallies => get('war_empty_rallies');
  String get warEmptyDefense => get('war_empty_defense');
  String get warUpdating => get('war_updating');
  String get incomingAttacksSheetTitle => get('incoming_attacks_sheet_title');
  String get incomingAttacksSheetEmpty => get('incoming_attacks_sheet_empty');
  String incomingAttackBanner(int count, String remaining) {
    final t = ltr(remaining);
    if (locale.languageCode == 'ar') {
      if (count <= 1) {
        return get('incoming_attack_banner_one').replaceAll('{t}', t);
      }
      if (count == 2) {
        return get('incoming_attack_banner_two').replaceAll('{t}', t);
      }
      final key = count <= 10
          ? 'incoming_attack_banner_few'
          : 'incoming_attack_banner_many';
      return get(key).replaceAll('{n}', '$count').replaceAll('{t}', t);
    }
    if (count <= 1) {
      return get('incoming_attack_banner_one').replaceAll('{t}', t);
    }
    return get('incoming_attack_banner_many')
        .replaceAll('{n}', '$count')
        .replaceAll('{t}', t);
  }
  String get warEmptyHistory => get('war_empty_history');
  String get warNoAllianceMessage => get('war_no_alliance_msg');
  String get warJoinAllianceButton => get('war_join_alliance_btn');
  String get warIncomingRally => get('war_incoming_rally');
  String get warIncomingSolo => get('war_incoming_solo');
  String get warTargetLabel => get('war_target_label');
  String get warViewReportButton => get('war_view_report_btn');
  String get rallyOpenTitle => get('rally_open_title');
  String get rallyOpenButton => get('rally_open_btn');
  String get rallyJoinTitle => get('rally_join_title');
  String get rallyJoinButton => get('rally_join_btn');
  String get rallyWithdrawButton => get('rally_withdraw_btn');
  String get rallyWithdrawConfirm => get('rally_withdraw_confirm');
  String get rallyCancelButton => get('rally_cancel_btn');
  String get rallyCancelConfirm => get('rally_cancel_confirm');
  String get rallyKickButton => get('rally_kick_btn');
  String get rallyDurationLabel => get('rally_duration_label');
  String get rallyLeaderHeroLabel => get('rally_leader_hero_label');
  String get rallyMarchCapLabel => get('rally_march_cap_label');
  String get rallyRemainingCapLabel => get('rally_remaining_cap_label');
  String get rallyTravelTimeLabel => get('rally_travel_time_label');
  String get rallyParticipantsLabel => get('rally_participants_label');
  String get rallyShieldWarningTitle => get('rally_shield_warning_title');
  String get rallyShieldWarningBody => get('rally_shield_warning_body');
  String get bigRaiderCampName => get('big_raider_camp_name');
  String get mapSearchBigRaiderCamp => get('map_search_big_raider_camp');
  String get mapActionRally => get('map_action_rally');
  String get defenseLineCapLabel => get('defense_line_cap_label');
  String get defenseLineFighting => get('defense_line_fighting');
  String get defenseLineReserve => get('defense_line_reserve');
  String get rallyParticipantReportTitle => get('rally_participant_report_title');
  String get rallyChatOpenWar => get('rally_chat_open_war');
  String get rallyYourShare => get('rally_your_share');
  String get rallyTotalLoot => get('rally_total_loot');
  String get rallyRewardCapped => get('rally_reward_capped');
  String get rallyNoLongerAvailable => get('rally_no_longer_available');
  String get warRefreshFailed => get('war_refresh_failed');
  String get mailReportGone => get('mail_report_gone');
  String get reinforceSendButton => get('reinforce_send');
  String get noHero => get('no_hero_selected');
  String get noTroopsAvailable => get('no_troops_yet');
  String get energy => get('emir_energy');
  String rallyMinParticipants(int n) =>
      get('rally_min_participants').replaceAll('{n}', ltr('$n'));
  String get formation => get('formation');

  String rallyMinutes(int minutes) =>
      get('rally_minutes').replaceAll('{m}', '$minutes');

  String rallyKickConfirm(String name) =>
      get('rally_kick_confirm').replaceAll('{name}', name);

  String rallyStatusLabel(String status) => switch (status) {
        'gathering' => get('rally_status_gathering'),
        'marching' => get('rally_status_marching'),
        'resolved' => get('rally_status_resolved'),
        'cancelled' => get('rally_status_cancelled'),
        _ => status,
      };

  String rallyWinnerLabel(String winner) => switch (winner) {
        'attacker' => get('rally_winner_attacker'),
        'defender' => get('rally_winner_defender'),
        'draw' => get('rally_winner_draw'),
        _ => winner,
      };

  String rallyCancelReasonLabel(String? reason) => switch (reason) {
        'leader_cancelled' => get('rally_cancel_leader_cancelled'),
        'not_enough_participants' =>
          get('rally_cancel_not_enough_participants'),
        'leader_left_alliance' => get('rally_cancel_leader_left_alliance'),
        'target_disappeared' => get('rally_cancel_target_disappeared'),
        'no_participants_remaining' =>
          get('rally_cancel_no_participants_remaining'),
        _ => get('rally_status_cancelled'),
      };

  String rallyChatNoticeText(Map<String, dynamic> meta) {
    final targetType = (meta['target_type'] as String?) ?? 'city';
    final x = (meta['target_x'] as num?)?.toInt() ?? 0;
    final y = (meta['target_y'] as num?)?.toInt() ?? 0;
    final mins = (meta['duration_minutes'] as num?)?.toInt() ?? 5;
    final xy = coords(x, y);
    if (targetType == 'big_raider_camp') {
      final level = (meta['target_level'] as num?)?.toInt() ?? 1;
      return get('rally_chat_notice_camp')
          .replaceAll('{level}', '$level')
          .replaceAll('({x}, {y})', xy)
          .replaceAll('{x}', '$x')
          .replaceAll('{y}', '$y')
          .replaceAll('{m}', '$mins');
    }
    final target = (meta['target_city_name'] as String?) ?? '';
    return get('rally_chat_notice_city')
        .replaceAll('{target}', target)
        .replaceAll('({x}, {y})', xy)
        .replaceAll('{x}', '$x')
        .replaceAll('{y}', '$y')
        .replaceAll('{m}', '$mins');
  }

  String get settingsAudioMotion => get('settings_audio_motion');
  String get settingsMusic => get('settings_music');
  String get settingsSfx => get('settings_sfx');
  String get settingsReducedMotion => get('settings_reduced_motion');
  String get settingsReducedMotionNote => get('settings_reduced_motion_note');
  String get settingsNotifications => get('settings_notifications');
  String get settingsNotificationsNote => get('settings_notifications_note');
  String get settingsMessages => get('settings_messages');
  String messagePolicy(String policy) => get('message_policy_$policy');
  String get settingsBlocked => get('settings_blocked');
  String get settingsBlockedNote => get('settings_blocked_note');
  String get settingsNoBlocked => get('settings_no_blocked');
  String get settingsHelp => get('settings_help');
  String get settingsAccount => get('settings_account');
  String get settingsLoadError => get('settings_load_error');
  String get copyLink => get('copy_link');
  String get linkCopied => get('link_copied');
  String get blockPlayer => get('block_player');
  String get unblockPlayer => get('unblock_player');
  String get mailTitle => get('mail_title');
  String get mailTabBattle => get('mail_tab_battle');
  String get mailTabScout => get('mail_tab_scout');
  String get mailTabSystem => get('mail_tab_system');
  String get mailTabStarred => get('mail_tab_starred');
  String get mailUnstar => get('mail_unstar');
  String get mailExpired => get('mail_expired');
  String get mailStar => get('mail_star');
  String get mailShare => get('mail_share');
  String get mailShared => get('mail_shared');
  String get mailOpenReport => get('mail_open_report');
  String get socialTitle => get('social_title');
  String get smartSpeedup => get('smart_speedup');
  String get smartSpeedupNone => get('smart_speedup_none');
  String get smartSpeedupUse => get('smart_speedup_use');
  String get cancelAction => get('cancel_action');
  String get cancelTimerButton => get('cancel_timer_button');
  String get cancelConfirmTitle => get('cancel_confirm_title');
  String get cancelNoSpeedupRefund => get('cancel_no_speedup_refund');
  String get cancelConfirmYes => get('cancel_confirm_yes');
  String get cancelKeep => get('cancel_keep');
  String get cancelRefundFull => get('cancel_refund_full');

  String speedupMinutes(int minutes) =>
      get('speedup_minutes').replaceAll('{n}', '$minutes');

  String smartSpeedupSpends(String item) =>
      get('smart_speedup_spends').replaceAll('{item}', item);

  String smartSpeedupAfter(String left) =>
      get('smart_speedup_after').replaceAll('{t}', left);

  String smartSpeedupLeft(int count) =>
      get('smart_speedup_left').replaceAll('{n}', '$count');

  String cancelRefund(String refund) =>
      get('cancel_refund').replaceAll('{r}', refund);

  String get eventsTabWeek => get('events_tab_week');

  /// ISO weekday: 1 is Monday.
  String weekDay(int iso) => get('week_day_${iso.clamp(1, 7)}');

  String get weekEmpty => get('week_empty');
  String get weekToday => get('week_today');

  /// The one-line tip under the week, from tomorrow's race target.
  String weekTip(String quest, String dayName) => get('week_tip')
      .replaceAll('{day}', dayName)
      .replaceAll('{tip}', get('week_tip_$quest'));

  String weekEventLine(String state, String name) => get(switch (state) {
        'starts' => 'week_event_starts',
        'ends' => 'week_event_ends',
        _ => 'week_event_running',
      }).replaceAll('{name}', name);

  String get allianceSettings => get('alliance_settings');
  String get allianceSettingsDesc => get('alliance_settings_desc');
  String get allianceSettingsMode => get('alliance_settings_mode');
  String get allianceSettingsPalace => get('alliance_settings_palace');
  String get allianceSettingsPower => get('alliance_settings_power');
  String get allianceSettingsNone => get('alliance_settings_none');
  String get allianceSettingsSave => get('alliance_settings_save');
  String get allianceSettingsSaved => get('alliance_settings_saved');

  String get allianceDonationsCard => get('alliance_donations_card');
  String get allianceDonationsSub => get('alliance_donations_sub');
  String get allianceDonationsWeek => get('alliance_donations_week');
  String get allianceDonationsTotal => get('alliance_donations_total');
  String get allianceDonationsNone => get('alliance_donations_none');
  String get allianceDonationsMe => get('alliance_donations_me');
  String get allianceDonationsAll => get('alliance_donations_all');

  String allianceNeedsPalace(int level) =>
      get('alliance_needs_palace').replaceAll('{n}', '$level');

  String allianceNeedsPower(String power) =>
      get('alliance_needs_power').replaceAll('{n}', power);

  String allianceLacks(String what) =>
      get('alliance_lacks').replaceAll('{x}', what);

  String allianceLacksPalace(int levels) =>
      get('alliance_lacks_palace').replaceAll('{n}', '$levels');

  String allianceLacksPower(String power) =>
      get('alliance_lacks_power').replaceAll('{n}', power);

  String allianceDonationsSince(String date) =>
      get('alliance_donations_since').replaceAll('{d}', date);

  String get giftCode => get('gift_code');
  String get giftCodeHint => get('gift_code_hint');
  String get giftCodeRedeem => get('gift_code_redeem');
  String get giftCodeInvalid => get('gift_code_invalid');
  String get giftCodeUsed => get('gift_code_used');
  String get giftCodeTooMany => get('gift_code_too_many');

  String get nextStepsTitle => get('next_steps_title');
  String get nextStepsEmpty => get('next_steps_empty');
  String get nextStepsGo => get('next_steps_go');
  String get nextStepsFailed => get('next_steps_failed');

  /// One sentence for a next-steps suggestion, built from its kind and numbers.
  String nextStepSentence(String kind, {String? building, int number = 0}) {
    final key = switch (kind) {
      'claim_reward' => 'ns_claim_reward',
      'upgrade_building' => 'ns_upgrade_building',
      'free_builder' => 'ns_free_builder',
      'start_research' => 'ns_start_research',
      'train_troops' => 'ns_train_troops',
      'heal_wounded' => 'ns_heal_wounded',
      'level_up_hero' => 'ns_level_up_hero',
      'palace_requirement' => 'ns_palace_requirement',
      _ => 'ns_free_builder',
    };
    return get(key)
        .replaceAll('{n}', '$number')
        .replaceAll('{b}', building ?? '');
  }

  String nextStepPalaceSentence(String building, int level) =>
      get('ns_upgrade_for_palace')
          .replaceAll('{b}', building)
          .replaceAll('{n}', '$level');

  String get exposedLine => get('exposed_line');
  String get exposedShield => get('exposed_shield');
  String get exposedRecall => get('exposed_recall');
  String get revengeTitle => get('revenge_title');
  String get revengeEmpty => get('revenge_empty');
  String get revengeTook => get('revenge_took');
  String get revengeShowOnMap => get('revenge_show_on_map');
  String get revengeShielded => get('revenge_shielded');
  String get revengePalaceGap => get('revenge_palace_gap');
  String get revengeSameAlliance => get('revenge_same_alliance');
  String get revengeBlocked => get('revenge_blocked');
  String revengeAttacks(int n) => fillAll('revenge_attacks', {'n': exactAmount(n)});
  String get socialFriends => get('social_friends');
  String get socialMessages => get('social_messages');
  String get socialSearchHint => get('social_search_hint');
  String get socialSearchResults => get('social_search_results');
  String get socialAdd => get('social_add');
  String get socialRequests => get('social_requests');
  String get socialAccept => get('social_accept');
  String get socialDecline => get('social_decline');
  String get socialMyFriends => get('social_my_friends');
  String get socialNoFriends => get('social_no_friends');
  String get socialMessage => get('social_message');
  String get socialRemove => get('social_remove');
  String get socialNoMessages => get('social_no_messages');
  String get socialMessageHint => get('social_message_hint');
  String get socialSeenToday => get('social_seen_today');
  String get socialSeenDays => get('social_seen_days');
  String get socialSeenWeek => get('social_seen_week');
  String get socialSeenLong => get('social_seen_long');
  String get mailEmpty => get('mail_empty');
  String get mailClaimAll => get('mail_claim_all');
  String get mailMarkAllRead => get('mail_mark_all_read');
  String get mailClaim => get('mail_claim');
  String get mailClaimed => get('mail_claimed');
  String get mailDelete => get('mail_delete');
  String get mailDeleteUnclaimedTitle => get('mail_delete_unclaimed_title');
  String get mailDeleteUnclaimedBody => get('mail_delete_unclaimed_body');
  String get mailUnreadTag => get('mail_unread_tag');
  String get mailAttachmentsTag => get('mail_attachments_tag');
  String get mailBattleReasons => get('mail_battle_reasons');
  String get mailArmiesAndLosses => get('mail_armies_and_losses');
  String get mailAttackerSide => get('mail_attacker_side');
  String get mailDefenderSide => get('mail_defender_side');
  String get mailInitial => get('mail_initial');
  String get mailRemaining => get('mail_remaining');
  String get mailReplayRounds => get('mail_replay_rounds');
  String get mailScoutResources => get('mail_scout_resources');
  String get mailScoutTroops => get('mail_scout_troops');
  String get mailScoutWatchtowerHint => get('mail_scout_watchtower_hint');
  String get mailViewOnMap => get('mail_view_on_map');
  String get mailExpiresToday => get('mail_expires_today');
  String mailExpiresInDays(int days) => fill('mail_expires_in_days', span(Duration(days: days)));
  String mapDistance(int tiles) => fill('map_distance', ltr('$tiles'));
  String mapPalaceOf(int level) => fill('map_palace_of', ltr('$level'));
  String winChance(String difficulty) => get('win_chance_$difficulty');
  String get mapJumpCoords => get('map_jump_coords');
  String get mapJumpTitle => get('map_jump_title');
  String get mapJumpGo => get('map_jump_go');
  String mapJumpInvalid(int max) => fill('map_jump_invalid', max);
  String get mapMyCity => get('map_my_city');

  String battleReasonText(Map<String, dynamic> reason, String mySide) {
    final code = (reason['code'] as String?) ?? 'even_match';
    if (code == 'even_match') return get('mail_reason_even_match');
    final favored = (reason['favored'] as String?) ?? 'attacker';
    final inMyFavor = favored == mySide;
    final key = 'mail_reason_${code}_${inMyFavor ? 'win' : 'lose'}';
    final base = get(key);
    final heroKey = reason['hero_key'];
    if (code == 'heroes' && heroKey is String && heroKey.isNotEmpty) {
      return '$base (${hero(heroKey)})';
    }
    final form = reason['formation'];
    if (code == 'formation' && form is String && form.isNotEmpty) {
      return '$base (${formationName(form)})';
    }
    final dom = reason['dominant_type'];
    if (code == 'type_counter' && dom is String && dom.isNotEmpty) {
      return '$base (${troop(dom)})';
    }
    return base;
  }

  /// Keeps a signed number or a "from → to" pair readable inside a
  /// right-to-left sentence.
  ///
  /// With a word in it (`+3.4 مليون`) only the number is kept left-to-right and the
  /// word follows it in the reading direction.
  static String ltr(String text) {
    final word = _arabicLetter.firstMatch(text);
    if (word == null) return '\u2066$text\u2069';
    final number = text.substring(0, word.start).trimRight();
    return number.isEmpty
        ? text
        : '\u2067\u2066$number\u2069 ${text.substring(word.start)}\u2069';
  }

  /// Formats map coordinates `(x, y)` left-to-right without line breaking inside.
  static String coords(int x, int y) => ltr('\u200E($x,\u00A0\u200E$y)\u200E');

  /// Size mark on an item's picture (`50K`, `60m`, `3d`) in the language of the screen.
  String itemBadge(String badge) {
    if (locale.languageCode != 'ar' || badge.isEmpty) return badge;
    final amount = badge.substring(0, badge.length - 1);
    final number = num.tryParse(amount);
    if (number == null) return badge;
    final text = switch (badge[badge.length - 1]) {
      'K' => '$number ألف',
      'M' => '$number مليون',
      'm' => '$number د',
      'h' => '$number س',
      'd' => _arabicCount(number.toInt(), 'يوم', 'يومان', 'أيام'),
      _ => null,
    };
    return text == null ? badge : '\u2067$text\u2069';
  }

  static final _arabicLetter = RegExp('[\u0600-\u06FF]');

  /// Points from the first word to the second in the reading direction.
  String get arrow => get('arrow');

  /// Keeps a clock readable inside a right-to-left sentence.
  String readyAfter(Duration wait) =>
      fill('ready_after', formatClock(wait));
  String noIncome(String type) => fill('no_income', resource(type));
  String newTitle(String key) => fill('new_title', titleName(key));
  String emirLevelNeeded(int level) => fill('emir_level_needed', level);
  String blockPlayerAsk(String name) => fill('block_player_ask', name);
  String playerBlocked(String name) => fill('player_blocked', name);
  String notificationName(String type) => get('notify_$type');
  String helpTitle(String topic) => get('help_${topic}_title');
  String helpBody(String topic) => get('help_${topic}_body');

  /// Who the battle was against: practice preset or map enemy.
  String battleTarget(String key) {
    if (key == 'big_raider_camp') return bigRaiderCampName;
    for (final name in ['preset_$key', 'enemy_$key']) {
      if (_values['ar']!.containsKey(name)) return get(name);
    }
    return key;
  }

  /// Turns a server/network error code into a sentence for the player.
  String error(String? code, {bool network = false}) {
    if (network) return get('error_network');
    if (code == 'no_kingdom') return get('error_no_kingdom');
    if (code != null && _values['ar']!.containsKey('err_$code')) {
      return get('err_$code');
    }
    return get('error_unknown');
  }
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate();

  @override
  bool isSupported(Locale locale) => AppStrings.supportedLocales
      .any((l) => l.languageCode == locale.languageCode);

  @override
  Future<AppStrings> load(Locale locale) async => AppStrings(locale);

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}
