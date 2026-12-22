import 'package:fajr_andalus/features/city/data/city.dart';
import 'package:flutter_test/flutter_test.dart';

/// The shape of GET /api/v1/city in milestone 2 (server/app/Http/Resources/CityResource.php).
void main() {
  final json = <String, dynamic>{
    'id': 1,
    'name': 'مدينة ثائر',
    'x': 129,
    'y': 52,
    'palace_level': 1,
    'power': 70,
    'hungry': false,
    'shield_until': null,
    'kingdom': {'id': 1, 'name': 'قرطبة', 'timezone': 'Asia/Riyadh'},
    'resources': [
      {'type': 'wheat', 'amount': 4190, 'rate_per_hour': 100, 'capacity': 100000},
    ],
    'buildings': [
      {
        'id': 1,
        'type': 'palace',
        'plot': null,
        'level': 1,
        'max_level': 25,
        'production_per_hour': 0,
        'next': {
          'level': 2,
          'cost': {'wheat': 810, 'wood': 810, 'stone': 405, 'dinar': 0},
          'seconds': 174,
          'power_gain': 150,
          'requires_palace': null,
        },
      },
      {'id': 3, 'type': 'farm', 'plot': 1, 'level': 1, 'max_level': 25, 'production_per_hour': 100, 'next': null},
    ],
    'actions': [
      {
        'id': 9,
        'type': 'building_upgrade',
        'building_id': 1,
        'building_type': 'palace',
        'to_level': 2,
        'started_at': '2026-12-13T10:00:00+00:00',
        'finishes_at': '2026-12-13T10:02:54+00:00',
      },
    ],
    'plots': [
      {'plot': 1, 'opens_at_palace': 1, 'building_id': 3},
      {'plot': 5, 'opens_at_palace': 5, 'building_id': null},
    ],
    'catalog': [
      {
        'type': 'quarry',
        'max_level': 25,
        'unlock_palace': 3,
        'on_plot': true,
        'build_cost': {'wheat': 120, 'wood': 120, 'stone': 0, 'dinar': 0},
        'build_seconds': 30,
      },
    ],
    'gold': 500,
    'rules': {'builder_queues': 1, 'free_finish_seconds': 180, 'speedup_gold_per_minute': 1},
    'server_time': '2026-12-13T10:00:00+00:00',
  };

  test('parses buildings, next level, timers, plots and catalog', () {
    final city = City.fromJson(json);

    expect(city.buildingOfType('palace')!.next!.cost['stone'], 405);
    expect(city.buildingOnPlot(1)!.type, 'farm');
    expect(city.buildingOnPlot(1)!.next, isNull);
    expect(city.actionFor(1)!.toLevel, 2);
    expect(city.builderBusy, isTrue);
    expect(city.plots.last.buildingId, isNull);
    expect(city.entry('quarry')!.onPlot, isTrue);
    expect(city.gold, 500);
  });

  test('timer progress and time left', () {
    final action = City.fromJson(json).actions.single;
    final half = DateTime.utc(2026, 12, 13, 10, 1, 27);

    expect(action.progressAt(half), closeTo(.5, .001));
    expect(action.leftAt(half), const Duration(seconds: 87));
    expect(action.leftAt(DateTime.utc(2026, 12, 13, 11)), Duration.zero);
  });

  test('speed-up price matches the server: free in the last 3 minutes, then 1 gold per started minute', () {
    const rules = GameRules();

    expect(rules.speedupPrice(const Duration(seconds: 180)), 0);
    expect(rules.speedupPrice(const Duration(seconds: 181)), 4);
    expect(rules.speedupPrice(const Duration(minutes: 10)), 10);
  });

  test('an older server payload without milestone 2 fields still parses', () {
    final old = Map<String, dynamic>.of(json)
      ..remove('actions')
      ..remove('plots')
      ..remove('catalog')
      ..remove('gold')
      ..remove('rules');

    final city = City.fromJson(old);
    expect(city.actions, isEmpty);
    expect(city.rules.builderQueues, 1);
    expect(city.troops, isEmpty);
    expect(city.army.trainActions, isEmpty);
  });

  test('parses troops, army rules, train/heal timers, and cost formulas', () {
    final withArmy = Map<String, dynamic>.of(json)
      ..['hungry'] = true
      ..['troops'] = [
        {'type': 'infantry', 'tier': 1, 'count': 25, 'wounded': 4},
        {'type': 'archer', 'tier': 1, 'count': 10, 'wounded': 0},
      ]
      ..['army'] = {
        'upkeep_per_hour': 7.0,
        'batch_cap': 140,
        'hospital_cap': 3500,
        'hospital_level': 1,
        'barracks_level': 1,
        'train_actions': [
          {
            'id': 20,
            'type': 'troop_train',
            'troop_type': 'infantry',
            'tier': 1,
            'count': 10,
            'started_at': '2026-12-13T10:00:00+00:00',
            'finishes_at': '2026-12-13T10:02:00+00:00',
          },
        ],
        'heal_actions': const [],
        'types': [
          {
            'type': 'infantry',
            'beats': 'cavalry',
            'weak_to': 'archer',
            'base_cost': {'wheat': 50, 'wood': 40, 'stone': 0, 'dinar': 0},
          },
        ],
        'tiers': [
          {
            'tier': 1,
            'barracks': 1,
            'cost_mult': 1.0,
            'seconds': 12,
            'power': 1,
            'upkeep': 0.2,
          },
        ],
        'heal_cost_factor': 0.3,
        'heal_time_factor': 0.2,
      };

    final city = City.fromJson(withArmy);
    expect(city.hungry, isTrue);
    expect(city.totalTroops, 35);
    expect(city.totalWounded, 4);
    expect(city.troopCount('infantry', 1), 25);
    expect(city.woundedCount('infantry', 1), 4);
    expect(city.army.upkeepPerHour, 7.0);
    expect(city.army.trainingCost('infantry', 1, 10)['wheat'], 500);
    expect(city.army.trainingSeconds(1, 10), 120);
    expect(city.army.healingCost('infantry', 1, 10)['wheat'], 150);
    expect(city.army.healingSeconds(1, 10), 24);
    expect(city.hasDueTimer(DateTime.utc(2026, 12, 13, 10, 2, 0)), isTrue);
  });

  test('parses research tree, active research timer, and bonuses', () {
    final withResearch = Map<String, dynamic>.of(json)
      ..['bonuses'] = {'construction_speed': 0.15, 'wheat_production': 0.1}
      ..['research'] = {
        'house_level': 2,
        'queues': 1,
        'actions': [
          {
            'id': 31,
            'type': 'research',
            'tech_key': 'architecture',
            'to_level': 2,
            'started_at': '2026-12-13T10:00:00+00:00',
            'finishes_at': '2026-12-13T10:01:30+00:00',
          },
        ],
        'techs': [
          {
            'key': 'architecture',
            'branch': 'city',
            'level': 1,
            'max_level': 6,
            'house_level': 1,
            'requires': const <String, int>{},
            'effects': {'construction_speed': 0.05},
            'x': 0,
            'y': 0,
            'next': {
              'level': 2,
              'cost': {'wheat': 420, 'wood': 560, 'stone': 350, 'dinar': 210},
              'seconds': 113,
              'power_gain': 40,
              'requires_house': 2,
              'missing_prereqs': const <String, int>{},
            },
          },
        ],
      };

    final city = City.fromJson(withResearch);
    expect(city.bonuses['construction_speed'], 0.15);
    expect(city.research.houseLevel, 2);
    expect(city.research.busy, isTrue);
    expect(city.research.techsInBranch('city').single.next!.requiresHouse, 2);
    expect(city.hasDueTimer(DateTime.utc(2026, 12, 13, 10, 1, 30)), isTrue);
  });

  test('handles empty JSON arrays from PHP for map fields gracefully', () {
    final withLists = Map<String, dynamic>.of(json)
      ..['bonuses'] = const <dynamic>[]
      ..['research'] = {
        'house_level': 1,
        'queues': 1,
        'actions': const <dynamic>[],
        'techs': [
          {
            'key': 'agriculture',
            'branch': 'economy',
            'level': 0,
            'max_level': 5,
            'house_level': 1,
            'requires': const <dynamic>[],
            'effects': const <dynamic>[],
            'x': 0,
            'y': 0,
            'next': {
              'level': 1,
              'cost': const <dynamic>[],
              'seconds': 60,
              'power_gain': 25,
              'requires_house': 1,
              'missing_prereqs': const <dynamic>[],
            },
          },
        ],
      };

    final city = City.fromJson(withLists);
    expect(city.bonuses, isEmpty);
    expect(city.research.techs.single.next!.missingPrereqs, isEmpty);
  });

  test('parses heroes roster, recruit banners, pity, and skills', () {
    final withHeroes = Map<String, dynamic>.of(json)
      ..['heroes'] = {
        'hall_level': 3,
        'level_cap': 6,
        'recruit': {
          'advanced_pity': 12,
          'pity_threshold': 40,
          'summon_seals': 8,
          'universal_shards': 10,
          'hero_of_the_month': 'tariq_ibn_ziyad',
          'free_basic_at': null,
          'free_advanced_at': '2026-12-16T10:00:00+00:00',
          'banners': [
            {
              'key': 'advanced',
              'seal_cost': 5,
              'free_cooldown_hours': 72,
              'odds': {'common': 45, 'rare': 45, 'legendary': 10},
            },
          ],
        },
        'roster': [
          {
            'key': 'tariq_ibn_ziyad',
            'rarity': 'legendary',
            'specialty': 'infantry_attack',
            'scope': 'march',
            'recruited': true,
            'level': 4,
            'stars': 2,
            'shards': 15,
            'recruit_shards': 10,
            'next_star_shards': 40,
            'level_up_dinar': 272,
            'stats': {
              'attack': 250,
              'defense': 200,
              'leadership': 230,
              'power': 340,
            },
            'skills': [
              {
                'unlock_star': 1,
                'key': 'burn_the_ships',
                'stat': 'infantry_attack',
                'value': 0.12,
                'unlocked': true,
              },
            ],
          },
        ],
      };

    final city = City.fromJson(withHeroes);
    expect(city.heroes.hallLevel, 3);
    expect(city.heroes.levelCap, 6);
    expect(city.heroes.recruit.advancedPity, 12);
    expect(city.heroes.recruit.summonSeals, 8);
    expect(city.heroes.recruit.banners.single.sealCost, 5);
    expect(city.heroes.recruit.universalShards, 10);
    expect(city.heroes.recruit.heroOfTheMonth, 'tariq_ibn_ziyad');
    final tariq = city.heroes.byKey('tariq_ibn_ziyad')!;
    expect(tariq.recruited, isTrue);
    expect(tariq.stars, 2);
    expect(tariq.skills.single.value, 0.12);
  });

  test('parses emir profile, equipment, materials, and forge timers', () {
    final withEmir = Map<String, dynamic>.of(json)
      ..['emir'] = {
        'level': 15,
        'max_level': 100,
        'xp': 45,
        'xp_next': 1015,
        'energy': 100,
        'stamina': 100,
        'daily_chest_at': null,
        'starter_chest_claimed': true,
        'set_counts': {'zahra_builders': 2},
        'items': [
          {
            'id': 7,
            'set_key': 'zahra_builders',
            'slot_type': 'head',
            'quality': 'green',
            'equipped_slot': 'head',
            'crafting_locked': false,
            'stats': {'construction_speed': 0.024},
            'power': 60,
          },
        ],
        'materials': [
          {'material_key': 'hilt', 'quality': 'grey', 'quantity': 4},
        ],
        'gems': [
          {
            'gem_key': 'topaz_builder',
            'grade': 2,
            'quantity': 1,
            'stat': 'construction_speed',
            'bonus': 0.018,
          },
        ],
        'loadout_slots': 2,
        'loadout_max_slots': 4,
        'loadout_unlock_gold': 500,
        'loadouts': [
          {
            'slot_index': 1,
            'name': 'البناء',
            'slots': {'head': 7},
          },
        ],
        'skills': {
          'available_points': 5,
          'spent_points': 10,
          'reset_at': null,
          'early_reset_gold': 200,
          'stage_requirements': {'1': 0, '2': 5, '3': 10},
          'nodes': [
            {
              'key': 'emir_construction',
              'stage': 1,
              'level': 5,
              'max_level': 5,
              'stat': 'construction_speed',
              'per_level': 0.02,
            },
          ],
          'active': [
            {
              'key': 'al_nafir',
              'stage': 1,
              'cooldown_hours': 24,
              'active_until': null,
              'ready_at': null,
            },
          ],
        },
      }
      ..['forge'] = {
        'level': 1,
        'queues': 1,
        'merge_ratio': 4,
        'split_ratio': 3,
        'actions': [
          {
            'id': 50,
            'type': 'forge_craft',
            'set_key': 'zahra_builders',
            'slot_type': 'chest',
            'quality': 'grey',
            'started_at': '2026-12-13T10:00:00+00:00',
            'finishes_at': '2026-12-13T10:02:00+00:00',
          },
        ],
        'qualities': [
          {
            'key': 'grey',
            'rank': 1,
            'emir_level': 1,
            'enabled': true,
            'craft_seconds': 120,
            'stone': 150,
            'dinar': 100,
          },
          {
            'key': 'red',
            'rank': 6,
            'emir_level': 80,
            'enabled': false,
            'craft_seconds': 86400,
            'stone': 16000,
            'dinar': 11000,
          },
        ],
        'sets': [
          {
            'key': 'zahra_builders',
            'enemy': 'ruins_exploration',
            'recipe_materials': {'manuscript': 1, 'lantern': 1, 'bone': 1, 'map_scroll': 1},
            'set_bonuses': {
              '2': {'construction_speed': 0.04},
            },
          },
        ],
      };

    final city = City.fromJson(withEmir);
    expect(city.emir.level, 15);
    expect(city.emir.equippedIn('head')!.quality, 'green');
    expect(city.emir.materialQty('hilt', 'grey'), 4);
    expect(city.emir.gems.single.grade, 2);
    expect(city.emir.loadoutAt(1)!.name, 'البناء');
    expect(city.emir.skills.availablePoints, 5);
    expect(city.emir.skills.stageUnlocked(2), isTrue);
    expect(city.forge.busy, isTrue);
    expect(city.forge.qualityInfo('red')!.enabled, isFalse);
    expect(city.hasDueTimer(DateTime.utc(2026, 12, 13, 10, 2, 0)), isTrue);
  });

  test('parses active marches, shield, and triggers hasDueTimer on march arrival', () {
    final withMarches = Map<String, dynamic>.of(json)
      ..['shield_until'] = '2026-12-13T18:00:00+00:00'
      ..['max_marches'] = 2
      ..['marches'] = [
        {
          'id': 88,
          'purpose': 'gather',
          'status': 'marching',
          'from_x': 250,
          'from_y': 250,
          'to_x': 252,
          'to_y': 251,
          'departs_at': '2026-12-13T10:00:00+00:00',
          'arrives_at': '2026-12-13T10:00:15+00:00',
          'returns_at': null,
          'battle_report_id': null,
        },
      ];

    final city = City.fromJson(withMarches);
    expect(city.maxMarches, 2);
    expect(city.hasShieldAt(DateTime.utc(2026, 12, 13, 12, 0, 0)), isTrue);
    expect(city.marches.single.purpose, 'gather');
    expect(city.hasDueTimer(DateTime.utc(2026, 12, 13, 10, 0, 10)), isFalse);
    expect(city.hasDueTimer(DateTime.utc(2026, 12, 13, 10, 0, 15)), isTrue);
  });

  test('parses alliance summary on city payload', () {
    final withAlliance = Map<String, dynamic>.of(json)
      ..['alliance'] = {
        'id': 7,
        'name': 'صقور الأندلس',
        'tag': 'AND',
        'emblem': 'falcon',
        'rank': 5,
        'honor_points': 420,
      };

    final city = City.fromJson(withAlliance);
    expect(city.alliance, isNotNull);
    expect(city.alliance!.tag, 'AND');
    expect(city.alliance!.rank, 5);
    expect(city.alliance!.honorPoints, 420);
  });

  test('parses siege engine type with null triangle, wood/stone repair cost, and tier names', () {
    final withSiege = Map<String, dynamic>.of(json)
      ..['army'] = {
        'upkeep_per_hour': 0,
        'batch_cap': 140,
        'hospital_cap': 3500,
        'hospital_level': 1,
        'barracks_level': 5,
        'train_actions': const <dynamic>[],
        'heal_actions': const <dynamic>[],
        'types': [
          {
            'type': 'siege',
            'beats': null,
            'weak_to': null,
            'is_machine': true,
            'base_cost': {'wheat': 0, 'wood': 85, 'stone': 75, 'dinar': 35},
            'repair_cost_base': {'wheat': 0, 'wood': 85, 'stone': 75, 'dinar': 0},
            'requires_research': {'siege_engineering': 1},
            'tier_names': {'1': 'battering_ram', '5': 'siege_tower'},
          },
        ],
        'tiers': [
          {
            'tier': 1,
            'barracks': 1,
            'cost_mult': 1.0,
            'seconds': 12,
            'power': 1,
            'upkeep': 0.2,
          },
        ],
        'heal_cost_factor': 0.3,
        'heal_time_factor': 0.2,
      };

    final city = City.fromJson(withSiege);
    final siege = city.army.typeInfo('siege')!;
    expect(siege.isMachine, isTrue);
    expect(siege.beats, isNull);
    expect(siege.weakTo, isNull);
    expect(siege.requiresResearch, {'siege_engineering': 1});
    expect(siege.tierNames[1], 'battering_ram');
    expect(siege.tierNames[5], 'siege_tower');
    final repair = city.army.healingCost('siege', 1, 10);
    expect(repair['wheat'], 0);
    expect(repair['dinar'], 0);
    expect(repair['wood'], 255);
    expect(repair['stone'], 225);
  });

  test('parses HeroInfo troop_type for siege army heroes and city heroes', () {
    final siegeHero = HeroInfo.fromJson({
      'key': 'abd_al_mumin_ibn_ali',
      'rarity': 'legendary',
      'troop_type': 'siege',
      'specialty': 'siege_attack',
      'scope': 'march',
      'recruited': true,
      'level': 10,
      'stars': 3,
      'shards': 12,
      'recruit_shards': 10,
      'stats': {'attack': 300, 'defense': 240, 'leadership': 270, 'power': 405},
      'skills': const [],
    });
    expect(siegeHero.troopType, 'siege');
    expect(siegeHero.scope, 'march');

    final cityHero = HeroInfo.fromJson({
      'key': 'abd_al_rahman_i',
      'rarity': 'legendary',
      'specialty': 'all_command',
      'scope': 'city',
      'recruited': false,
      'level': 1,
      'stars': 1,
      'shards': 0,
      'recruit_shards': 10,
      'stats': {'attack': 170, 'defense': 170, 'leadership': 195, 'power': 268},
      'skills': const [],
    });
    expect(cityHero.troopType, 'city');
    expect(cityHero.scope, 'city');

    final recruit = HeroRecruitInfo.fromJson({
      'advanced_pity': 12,
      'pity_threshold': 40,
      'summon_seals': 7,
      'universal_shards': 15,
      'legendary_universal_weekly_cap': 10,
      'legendary_universal_weekly_used': 6,
      'hero_of_the_month': 'tariq_ibn_ziyad',
      'banners': const [],
    });
    expect(recruit.legendaryUniversalWeeklyCap, 10);
    expect(recruit.legendaryUniversalWeeklyUsed, 6);
    expect(recruit.legendaryUniversalWeeklyRemaining, 4);
  });
}
