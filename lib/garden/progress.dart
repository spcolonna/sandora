import 'dart:math';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../balance/balance.dart';
import '../minigames/sand/sand_shapes.dart';
import '../settings.dart';
import 'care.dart';
import 'daily_goals.dart';
import 'day_cycle.dart';
import 'decor.dart';
import 'economy.dart';
import 'levels.dart';
import 'meditation_rules.dart';
import 'shop.dart';
import 'tea_visits.dart';
import 'upgrades.dart';
import 'visitors.dart';
import 'weather.dart';

/// Una piedra de la torre guardada en el jardín (unidades del mundo del
/// minijuego: centro x relativo a la base, ancho y alto).
/// Una piedra de la torre: centro, tamaño y cómo se ve (tipo, tono y semilla
/// de `StoneShape`).
typedef TowerStone = ({double x, double w, double h, int kind, int tone, int seed});

/// Progreso del jugador: monedas, serenidad y lo que quedó en el jardín.
/// Singleton sobre SharedPreferences; todo se guarda al momento, así cerrar
/// la app nunca hace perder lo ganado.
class Progress extends ChangeNotifier {
  Progress._();
  static final instance = Progress._();

  late SharedPreferences _prefs;
  late Economy economy;
  late LevelRules levels;
  late MeditationRules meditationRules;
  late ShopRules shop;
  late DayCycle dayCycle;
  late DailyGoals dailyGoals;
  late TeaVisits teaVisits;
  late DecorRules decorRules;
  late ModelRules modelRules;
  late CareRules careRules;
  late UpgradeRules upgradeRules;
  late VisitorRules visitorRules;

  /// El visitante de ahora (quién y qué pide), el día en que llegó o se
  /// aceptó, y en qué está. Son de la cuenta.
  String? visitorWho, _visitorReq;
  int _visitorDay = -1, _visitorLastDay = -1;
  bool _visitorAccepted = false, _visitorDone = false;
  String? _visitorLastReq;

  /// Mejoras compradas de cada lugar de este jardín (id del minijuego → nivel).
  Map<String, int> upgrades = {};

  /// Cuidados pendientes de este jardín (maleza, hojas, lo que tiró el clima).
  List<CareTask> care = [];

  /// Hasta cuándo ya se miró el clima y desde cuándo crece la maleza.
  DateTime? _careAt, _weedAt;

  /// Cuidados que ya pagaron Piedritas hoy (hay un tope por día).
  int _careDay = -1, _carePaid = 0;

  int pebbles = 0;
  final essences = {for (final e in Essence.values) e: 0};
  int serenity = 0;

  /// Lotos: moneda escasa que se gana por constancia y se usa en el Mercado.
  int lotus = 0;
  int _lotusDay = -1;

  /// Trueques del Mercado hechos hoy, por oferta (para el límite diario).
  int _shopDay = 0;
  Map<String, int> _shopBought = {};
  int _dealDay = -1, _dealSeen = -1;
  String? _dealId;
  bool _dealTaken = false;

  /// Regalos del momento del día juntados hoy (día del jardín), por id.
  int _giftDay = 0;
  Map<String, int> _giftsTaken = {};

  /// El té servido (día del jardín, estrellas y a qué hora) y el último día
  /// en que se juntó la ofrenda de la visita.
  int _teaDay = -1, _teaStars = 0, _teaAt = 0, _teaTakenDay = -1;

  /// Lo descubierto para el álbum (`shape.<figura>`, `gift.<regalo>`,
  /// `visitor.<visita>`) y cuánto había la última vez que se miró.
  Set<String> found = {};
  int _albumSeen = 0;

  /// Si la última partida de matcha dejó el té servido para una visita.
  bool lastRunTea = false;

  /// Metas del día (día del jardín): cuánto se juntó de cada [DailyKind], qué
  /// juegos se jugaron (para la variedad) y qué metas ya se pagaron.
  int _goalsDay = -1;
  Map<String, int> _goalCounts = {};
  Set<String> _goalGames = {};
  Set<String> _goalsPaid = {};
  int _goalListDay = -1;
  List<String> _goalList = [];

  /// Días completos (las tres metas) hacia el próximo cofre del jardín.
  int goalSeals = 0;
  int _goalsSeenDay = -1;

  /// Metas cumplidas en la última partida, para festejarlas en el resultado.
  List<GoalDef> lastRunGoals = [];

  /// Metas cumplidas fuera de una partida (meditar, el Mercado, un regalo):
  /// el jardín las anuncia con [takePendingGoals].
  final _pendingGoals = <GoalDef>[];

  List<TowerStone> tower = [];
  int bestTower = 0;
  DateTime? towerCollectedAt;

  /// Último dibujo del arenero: puntos normalizados 0..1, x e y alternados.
  List<double> sandDrawing = [];
  int sandFigures = 0;
  SandShape? sandLastShape;
  int rainBest = 0;

  /// Lo hecho desde siempre, para los logros: partidas, partidas de tres
  /// estrellas y juegos que se probaron.
  int runsTotal = 0, threeTotal = 0;
  Set<String> gamesPlayed = {};

  /// Lugares a los que ya se llegó caminando por el Sendero.
  Set<String> senderoSeen = {};

  /// Logros conseguidos y cuántos se vieron (para el punto de "hay nuevo").
  Set<String> achievements = {};
  int _achievementsSeen = 0;
  bool get achievementsNew => achievements.length > _achievementsSeen;

  /// Si ya se miraron los logros alguna vez en esta partida.
  bool get achievementsStarted => _prefs.containsKey('achievements');

  /// Nombre que el jugador le puso a su jardín; null hasta que lo elige.
  String? gardenName;

  /// Si ya se le ofreció ponerle nombre (se ofrece una sola vez al empezar).
  bool gardenNameOffered = false;

  /// Calma acumulada (experiencia): define el nivel del jardín.
  int calm = 0;
  Set<String> expansions = {};

  /// Decoraciones de este jardín: puestas en alguna vista o en la caja.
  List<PlacedDecor> decor = [];

  /// Sesión de meditación en curso (reloj real), o null.
  DateTime? meditationStartedAt;
  int meditationChosen = 0;
  int meditationStreak = 0;

  /// La meditación guiada (frases sobre el anillo) ya se compró.
  bool guidedUnlocked = false;

  /// La guía está prendida (se recuerda la última elección).
  bool get guidedOn => guidedUnlocked && (_prefs.getBool('meditation.guidedOn') ?? true);
  set guidedOn(bool v) => _prefs.setBool('meditation.guidedOn', v);
  int? _meditationLastDay, _meditationGraceDay;
  int _meditationDay = 0, _meditationMinutesToday = 0;

  /// Objetos ganados con la racha de meditación, en el orden en que llegan
  /// (cuenco, cojín, farol). Son de la cuenta: se ven en todos los jardines.
  List<String> streakObjects = [];

  String _playsDay = '';
  Map<String, int> _plays = {};

  /// Hasta cuándo descansa cada lugar (epoch ms), después de jugarlo.
  Map<String, int> _restUntil = {};

  /// Días distintos en que se abrió el jardín: destraban minijuegos (GDD).
  int daysPlayed = 0;
  int _lastDay = -1;

  /// Días seguidos entrando al jardín (faltar `streak.graceDays` no la corta).
  int loginStreak = 0;
  int _streakLast = -1, _streakGiftDay = -1;
  late Map<String, num> _unlockDays, _unlockLevels;

  /// Minijuegos que abre una zona con otro id (Ensō abre la caligrafía).
  Map<String, String> _zoneOf = {};

  /// Minijuegos destrabados que ya se anunciaron en el jardín.
  Set<String> unlocksSeen = {};

  /// En qué paso de la guía del comienzo está ([Guide]).
  int guideStep = Guide.play;

  /// Avisos grandes que esperan mostrarse en el jardín ('level:3',
  /// 'exp:patio1', 'up:sand:2', 'decor:first'), en orden.
  List<String> milestones = [];

  /// Si ya se compró la decoración del tutorial (una sola vez).
  bool _tutorialDecor = false;

  /// Si ya se regaló la decoración de bienvenida (al llegar al nivel de decorar).
  bool _decorGift = false;

  /// Minijuegos cuya tarjeta de cómo se juega ya se vio.
  Set<String> introSeen = {};

  late Balance _balance;

  // --- Varios jardines -------------------------------------------------
  //
  // El jardín actual vive en las claves de siempre; los demás, guardados
  // aparte como una foto de esas claves. Cambiar de jardín guarda la foto del
  // actual y pone la del elegido. Monedas, nivel, meditación y récords son de
  // la cuenta y no cambian.

  static const _gardenKeys = [
    'tower',
    'towerCollectedAt',
    'sandDrawing',
    'sandLastShape',
    'gardenName',
    'gardenNameOffered',
    'expansions',
    'serenity',
    'serenityAt',
    'decor',
    'model.cells',
    'care',
    'care.at',
    'care.weedAt',
    'upgrades',
    'rest',
  ];

  /// Fotos de cada jardín (la del actual puede estar vieja: manda lo vivo).
  List<Map<String, dynamic>> _gardens = [{}];
  int currentGarden = 0;

  int get gardenCount => _gardens.length;

  /// Nombre de cada jardín, para elegir entre ellos.
  String? gardenNameAt(int i) => i == currentGarden ? gardenName : _gardens[i]['gardenName'] as String?;

  int get gardenCost => _balance.section('gardens').i('lotus');
  int get gardenMinLevel => _balance.section('gardens').i('minLevel');
  int get gardenMax => _balance.section('gardens').i('max');
  bool get canBuyGarden => level >= gardenMinLevel && lotus >= gardenCost && gardenCount < gardenMax;

  Map<String, dynamic> _snapshot() => {for (final k in _gardenKeys) k: ?_prefs.get(k)};

  Future<void> _restore(Map<String, dynamic> snap) async {
    for (final k in _gardenKeys) {
      final v = snap[k];
      switch (v) {
        case null:
          await _prefs.remove(k);
        case int():
          await _prefs.setInt(k, v);
        case double():
          await _prefs.setDouble(k, v);
        case bool():
          await _prefs.setBool(k, v);
        case String():
          await _prefs.setString(k, v);
        case List():
          await _prefs.setStringList(k, [for (final e in v) e as String]);
      }
    }
  }

  Future<void> _saveGardens() async {
    await _prefs.setString('gardens', jsonEncode(_gardens));
    await _prefs.setInt('garden.current', currentGarden);
  }

  /// Pasa al jardín [i]: guarda el actual y carga el elegido.
  Future<void> switchGarden(int i, {DateTime? now}) async {
    if (i == currentGarden || i < 0 || i >= _gardens.length) return;
    _gardens[currentGarden] = _snapshot();
    await _restore(_gardens[i]);
    currentGarden = i;
    await _saveGardens();
    await load(_balance, now: now);
    notifyListeners();
  }

  /// Compra un jardín nuevo con lotos y pasa a él (empieza vacío).
  Future<bool> buyGarden({DateTime? now}) async {
    if (!canBuyGarden) return false;
    lotus -= gardenCost;
    _saveWallet();
    _gardens[currentGarden] = _snapshot();
    _gardens.add({});
    await _saveGardens();
    await switchGarden(_gardens.length - 1, now: now);
    return true;
  }

  /// Lo que no es de la partida: los ajustes, si ya se pidió permiso para
  /// los recordatorios, si el clima es el real y las compras ya entregadas.
  static const keepOnReset = {
    'sound',
    'music',
    'haptics',
    'language',
    'reminders',
    'reminderMinutes',
    'reminders.asked',
    'weather.real',
    'lotus.delivered',
  };

  /// Borra toda la partida y la vuelve a cargar como el primer día.
  Future<void> reset(Balance balance) async {
    for (final k in _prefs.getKeys().toList()) {
      if (!keepOnReset.contains(k)) await _prefs.remove(k);
    }
    await load(balance);
    notifyListeners();
  }

  /// Vuelve a leer la partida guardada (la que trajo la nube) y lo avisa.
  Future<void> reload(Balance balance) async {
    await load(balance);
    notifyListeners();
  }

  Future<void> load(Balance balance, {DateTime? now}) async {
    _balance = balance;
    economy = Economy(balance);
    levels = LevelRules(balance);
    meditationRules = MeditationRules(balance);
    shop = ShopRules(balance);
    dayCycle = DayCycle(balance);
    dailyGoals = DailyGoals(balance);
    teaVisits = TeaVisits(balance);
    decorRules = DecorRules(balance);
    modelRules = ModelRules(balance);
    careRules = CareRules(balance);
    upgradeRules = UpgradeRules(balance);
    visitorRules = VisitorRules(balance);
    _unlockDays = balance.section('unlocks').nums('days');
    final unlocks = balance.section('unlocks');
    _unlockLevels = unlocks.has('levels') ? unlocks.nums('levels') : {};
    _zoneOf = unlocks.has('zones') ? unlocks.sub('zones').stringMap() : {};
    _prefs = await SharedPreferences.getInstance();
    now ??= DateTime.now();
    // Si nunca hubo varios jardines, el de siempre es el primero.
    _gardens = [
      for (final g in jsonDecode(_prefs.getString('gardens') ?? '[{}]') as List) (g as Map).cast<String, dynamic>(),
    ];
    currentGarden = (_prefs.getInt('garden.current') ?? 0).clamp(0, _gardens.length - 1);
    pebbles = _prefs.getInt('pebbles') ?? 0;
    for (final e in Essence.values) {
      essences[e] = _prefs.getInt('essence.${e.name}') ?? 0;
    }
    care = [for (final t in jsonDecode(_prefs.getString('care') ?? '[]') as List) CareTask.fromJson(t as List)];
    final careAt = _prefs.getInt('care.at'), weedAt = _prefs.getInt('care.weedAt');
    _careAt = careAt == null ? null : DateTime.fromMillisecondsSinceEpoch(careAt);
    _weedAt = weedAt == null ? null : DateTime.fromMillisecondsSinceEpoch(weedAt);
    upgrades = (jsonDecode(_prefs.getString('upgrades') ?? '{}') as Map).map((k, v) => MapEntry(k as String, v as int));
    final v = jsonDecode(_prefs.getString('visitor') ?? 'null') as Map<String, dynamic>?;
    visitorWho = v?['who'] as String?;
    _visitorReq = v?['req'] as String?;
    _visitorDay = v?['day'] as int? ?? -1;
    _visitorAccepted = v?['accepted'] as bool? ?? false;
    _visitorDone = v?['done'] as bool? ?? false;
    _visitorLastDay = _prefs.getInt('visitor.lastDay') ?? -1;
    _visitorLastReq = _prefs.getString('visitor.lastReq');
    _careDay = _prefs.getInt('care.day') ?? -1;
    _carePaid = _prefs.getInt('care.paid') ?? 0;
    final start = balance.serenity.i('start');
    final savedAt = _prefs.getInt('serenityAt');
    serenity = _prefs.getInt('serenity') ?? start;
    if (savedAt != null) {
      final days = now.difference(DateTime.fromMillisecondsSinceEpoch(savedAt)).inMinutes / (60 * 24);
      // Con cuidados pendientes, la serenidad baja más rápido.
      serenity = economy.decayedSerenity(serenity, days, extra: care.length * careRules.decayPerTask);
    }
    final saved = jsonDecode(_prefs.getString('tower') ?? '[]') as List;
    tower = [
      for (var i = 0; i < saved.length; i++)
        (
          x: (saved[i][0] as num).toDouble(),
          w: (saved[i][1] as num).toDouble(),
          h: (saved[i][2] as num).toDouble(),
          // Las torres guardadas antes de los tipos de piedra solo tenían x, w y h.
          kind: saved[i].length > 3 ? saved[i][3] as int : 0,
          tone: saved[i].length > 3 ? saved[i][4] as int : i % 3,
          seed: saved[i].length > 3 ? saved[i][5] as int : i * 7919,
        ),
    ];
    bestTower = _prefs.getInt('bestTower') ?? 0;
    final collected = _prefs.getInt('towerCollectedAt');
    towerCollectedAt = collected == null ? null : DateTime.fromMillisecondsSinceEpoch(collected);
    sandDrawing = [for (final v in jsonDecode(_prefs.getString('sandDrawing') ?? '[]') as List) (v as num).toDouble()];
    sandFigures = _prefs.getInt('sandFigures') ?? 0;
    final lastShape = _prefs.getInt('sandLastShape');
    sandLastShape = lastShape == null ? null : SandShape.values[lastShape];
    rainBest = _prefs.getInt('rainBest') ?? 0;
    runsTotal = _prefs.getInt('stats.runs') ?? 0;
    threeTotal = _prefs.getInt('stats.three') ?? 0;
    gamesPlayed = (_prefs.getStringList('stats.games') ?? []).toSet();
    senderoSeen = (_prefs.getStringList('sendero.seen') ?? []).toSet();
    // De antes de los logros: los juegos con récord ya se habían probado.
    if (!_prefs.containsKey('stats.games')) {
      gamesPlayed = {
        for (final k in _prefs.getKeys())
          if (k.startsWith('best.') && (_prefs.get(k) as num? ?? 0) > 0) k.substring(5),
        if (sandFigures > 0) 'sand',
        if (bestTower > 0) 'stack',
        if (rainBest > 0) 'rain',
      };
      // Y se jugó por lo menos una partida de cada uno.
      if (runsTotal < gamesPlayed.length) runsTotal = gamesPlayed.length;
    }
    achievements = (_prefs.getStringList('achievements') ?? []).toSet();
    _achievementsSeen = _prefs.getInt('achievements.seen') ?? 0;
    _playsDay = _prefs.getString('playsDay') ?? '';
    _plays = (jsonDecode(_prefs.getString('plays') ?? '{}') as Map).map((k, v) => MapEntry(k as String, v as int));
    _restUntil = (jsonDecode(_prefs.getString('rest') ?? '{}') as Map).map((k, v) => MapEntry(k as String, v as int));
    gardenName = _prefs.getString('gardenName');
    gardenNameOffered = _prefs.getBool('gardenNameOffered') ?? false;
    introSeen = (_prefs.getStringList('intro.seen') ?? []).toSet();
    calm = _prefs.getInt('calm') ?? 0;
    expansions = (_prefs.getStringList('expansions') ?? []).toSet();
    guideStep = _prefs.getInt('guide.v2') ?? _guideFromOld(_prefs.getInt('guide.step'));
    milestones = _prefs.getStringList('milestones') ?? [];
    _tutorialDecor = _prefs.getBool('decor.tutorial') ?? false;
    decor = [
      for (final d in jsonDecode(_prefs.getString('decor') ?? '[]') as List)
        if (decorRules.byId((d as List)[0] as String) != null) PlacedDecor.fromJson(d),
    ];
    _loadParcels();
    _decorGift = _prefs.getBool('decor.gift') ?? false;
    _decorWelcome();
    _syncGuide();
    lotus = _prefs.getInt('lotus') ?? 0;
    _lotusDay = _prefs.getInt('lotus.day') ?? -1;
    _shopDay = _prefs.getInt('shop.day') ?? 0;
    _shopBought = (jsonDecode(_prefs.getString('shop.bought') ?? '{}') as Map).map(
      (k, v) => MapEntry(k as String, v as int),
    );
    _dealDay = _prefs.getInt('deal.day') ?? -1;
    _dealId = _prefs.getString('deal.id');
    _dealTaken = _prefs.getBool('deal.taken') ?? false;
    _dealSeen = _prefs.getInt('deal.seen') ?? -1;
    _giftDay = _prefs.getInt('gift.day') ?? 0;
    _giftsTaken = (jsonDecode(_prefs.getString('gift.taken') ?? '{}') as Map).map(
      (k, v) => MapEntry(k as String, v as int),
    );
    _goalsDay = _prefs.getInt('goals.day') ?? -1;
    _teaDay = _prefs.getInt('tea.day') ?? -1;
    found = (_prefs.getStringList('album.found') ?? []).toSet();
    _albumSeen = _prefs.getInt('album.seen') ?? 0;
    // Lo que ya se había hecho antes de que existiera el álbum: la primera
    // figura siempre es el círculo, la última figura y los regalos de hoy.
    if (!_prefs.containsKey('album.found')) {
      if (sandFigures > 0) found.add('shape.${SandShape.circle.name}');
      if (sandLastShape case final s?) found.add('shape.${s.name}');
      if (_giftDay == dayCycle.gardenDay(now)) found.addAll(_giftsTaken.keys.map((g) => 'gift.$g'));
    }
    _teaStars = _prefs.getInt('tea.stars') ?? 0;
    _teaAt = _prefs.getInt('tea.at') ?? 0;
    _teaTakenDay = _prefs.getInt('tea.taken') ?? -1;
    _goalCounts = (jsonDecode(_prefs.getString('goals.counts') ?? '{}') as Map).map(
      (k, v) => MapEntry(k as String, v as int),
    );
    _goalGames = (_prefs.getStringList('goals.games') ?? []).toSet();
    _goalsPaid = (_prefs.getStringList('goals.paid') ?? []).toSet();
    _goalListDay = _prefs.getInt('goals.listDay') ?? -1;
    _goalList = _prefs.getStringList('goals.list') ?? [];
    goalSeals = _prefs.getInt('goals.seals') ?? 0;
    _goalsSeenDay = _prefs.getInt('goals.seen') ?? -1;
    // Para ver el cofre: `--dart-define=SANDORA_SEALS=6` deja un día para abrirlo.
    if (_sealsOverride > 0 && kDebugMode) goalSeals = _sealsOverride;
    final medAt = _prefs.getInt('meditation.startedAt');
    meditationStartedAt = medAt == null ? null : DateTime.fromMillisecondsSinceEpoch(medAt);
    meditationChosen = _prefs.getInt('meditation.chosen') ?? 0;
    meditationStreak = _prefs.getInt('meditation.streak') ?? 0;
    guidedUnlocked = _prefs.getBool('meditation.guided') ?? false;
    _meditationLastDay = _prefs.getInt('meditation.lastDay');
    _meditationGraceDay = _prefs.getInt('meditation.graceDay');
    _meditationDay = _prefs.getInt('meditation.day') ?? 0;
    _meditationMinutesToday = _prefs.getInt('meditation.minutesToday') ?? 0;
    streakObjects = _prefs.getStringList('meditation.objects') ?? [];
    // Para ver los premios de la racha: `--dart-define=SANDORA_STREAK=3` da los
    // primeros N (no se guardan).
    if (_streakOverride > 0 && kDebugMode) {
      streakObjects = economy.balance.meditation.strings('streakObjects').take(_streakOverride).toList();
    }
    final ink = _prefs.getString('enso.ink');
    ensoInk = ink == null ? null : [for (final v in jsonDecode(ink) as List) (v as num).toDouble()];
    daysPlayed = _prefs.getInt('days.played') ?? 0;
    _lastDay = _prefs.getInt('days.last') ?? -1;
    loginStreak = _prefs.getInt('login.streak') ?? 0;
    _streakLast = _prefs.getInt('login.last') ?? -1;
    _streakGiftDay = _prefs.getInt('login.gift') ?? -1;
    unlocksSeen = (_prefs.getStringList('unlocks.seen') ?? []).toSet();
    countDay(now);
    // Una sesión que ya cumplió su tiempo con la app cerrada se cobra al abrir;
    // si todavía no terminó, el jardín la retoma.
    if (meditationStartedAt != null && meditationElapsed(now: now).inMinutes >= meditationChosen) {
      finishMeditation(now: now);
    }
    _saveSerenity(now);
    // Para probar la Maqueta y el paseo: `--dart-define=SANDORA_DEMO=true`
    // arma, una sola vez, un jardín avanzado con decoraciones en las tres vistas.
    if (_demo && kDebugMode && !_prefs.containsKey('demo.seeded')) _seedDemo();
  }

  static const _demo = bool.fromEnvironment('SANDORA_DEMO');

  void _seedDemo() {
    _prefs.setBool('demo.seeded', true);
    markGardenNameOffered();
    calm = levels.calmToReach(17);
    advanceGuide(Guide.done);
    pebbles = 5000;
    lotus = 20;
    expansions.addAll(modelRules.patios.keys);
    _prefs.setStringList('expansions', expansions.toList());
    for (final e in essences.keys) {
      essences[e] = 500;
    }
    final items = decorRules.items.where((d) => !d.big).toList();
    final bigs = decorRules.items.where((d) => d.big).toList();
    for (var side = 0; side < ModelRules.sides; side++) {
      // Una grande por vista, en el rincón de atrás, para ver las de 2×2.
      if (bigs.isNotEmpty && buyDecor(bigs[side % bigs.length])) placeDecor(bigs[side % bigs.length].id, side, 0);
      for (final (k, cell) in modelRules.start.indexed) {
        final item = items[(side * 4 + k) % items.length];
        if (buyDecor(item)) placeDecor(item.id, side, cell);
      }
    }
    pebbles = 5000;
    _prefs.setInt('calm', calm);
    markUnlocksSeen([for (var n = 1; n <= level; n++) ...gamesAtLevel(n)]);
    _saveWallet();
  }

  static const gardenNameMax = 24;

  /// Avanza la guía hasta [step] (nunca vuelve atrás).
  void advanceGuide(int step) {
    if (step <= guideStep) return;
    _setGuide(step);
    _syncGuide();
    notifyListeners();
  }

  void _setGuide(int step) {
    guideStep = step;
    _prefs.setInt('guide.v2', step);
  }

  /// Los pasos que esperan un nivel se saltean si ya se llegó.
  void _syncGuide() {
    var step = guideStep;
    if (step == Guide.level2 && level >= 2) step = Guide.tryRain;
    if ((step == Guide.tryRain || step == Guide.level3) && decorOpen) step = Guide.decor;
    if (step != guideStep) _setGuide(step);
  }

  /// La guía de antes tenía 4 pasos (jugar, Mercado, decorar, terminada):
  /// quien ya jugaba sigue desde donde corresponde, sin repetir el comienzo.
  int _guideFromOld(int? old) => switch (old) {
    null when calm == 0 => Guide.play,
    0 => Guide.play,
    1 => Guide.market,
    null || 2 => decorOpen ? Guide.decor : Guide.level3,
    _ => Guide.done,
  };

  void queueMilestone(String m) {
    milestones = [...milestones, m];
    _prefs.setStringList('milestones', milestones);
  }

  /// Saca el próximo aviso grande para mostrar (null si no hay).
  String? takeMilestone() {
    if (milestones.isEmpty) return null;
    final m = milestones.first;
    milestones = milestones.sublist(1);
    _prefs.setStringList('milestones', milestones);
    return m;
  }

  /// Guarda logros conseguidos; si [announce], cada uno espera su aviso
  /// grande. Si no (los que ya estaban hechos), quedan como vistos.
  void addAchievements(Iterable<String> ids, {bool announce = true}) {
    final fresh = ids.where((id) => !achievements.contains(id)).toList();
    if (fresh.isEmpty && achievementsStarted) return;
    achievements = {...achievements, ...fresh};
    _prefs.setStringList('achievements', achievements.toList());
    if (announce) {
      for (final id in fresh) {
        queueMilestone('ach:$id');
      }
    } else {
      markAchievementsSeen();
    }
    notifyListeners();
  }

  void markAchievementsSeen() {
    _achievementsSeen = achievements.length;
    _prefs.setInt('achievements.seen', _achievementsSeen);
  }

  void markIntroSeen(String game) {
    if (!introSeen.add(game)) return;
    _prefs.setStringList('intro.seen', introSeen.toList());
  }

  void markGardenNameOffered() {
    gardenNameOffered = true;
    _prefs.setBool('gardenNameOffered', true);
  }

  /// Guarda el nombre del jardín (recortado); vacío vuelve a no tener nombre.
  void renameGarden(String name) {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    gardenName = clean.isEmpty ? null : String.fromCharCodes(clean.runes.take(gardenNameMax));
    if (gardenName == null) {
      _prefs.remove('gardenName');
    } else {
      _prefs.setString('gardenName', gardenName!);
    }
    notifyListeners();
  }

  /// Suma el día de hoy a los días de juego, una sola vez por día.
  void countDay(DateTime now) {
    final today = _dayIndex(now);
    if (today != _streakLast) {
      final gap = today - _streakLast;
      loginStreak = _streakLast >= 0 && gap > 0 && gap <= 1 + _streakRules.i('graceDays') ? loginStreak + 1 : 1;
      _streakLast = today;
      _prefs.setInt('login.streak', loginStreak);
      _prefs.setInt('login.last', today);
      notifyListeners();
    }
    if (today == _lastDay) return;
    _lastDay = today;
    daysPlayed++;
    _prefs.setInt('days.last', today);
    _prefs.setInt('days.played', daysPlayed);
  }

  BalanceSection get _streakRules => economy.balance.section('streak');

  /// Los regalos de la racha, en ciclo (el día n de la racha da el n-ésimo).
  List<Map<String, int>> get streakGifts => [
    for (final g in _streakRules.raw('gifts') as List)
      {for (final e in (g as Map).entries) e.key as String: (e.value as num).round()},
  ];

  /// El regalo del día de la racha [day] (1, 2, ...).
  Map<String, int> streakGiftFor(int day) => streakGifts[(day - 1) % streakGifts.length];

  /// Si el regalo de hoy de la racha espera que se lo reciba.
  bool get streakGiftReady => loginStreak > 0 && _streakGiftDay != _streakLast;

  /// Recibe el regalo de hoy de la racha; devuelve qué dio (null si ya se recibió).
  Map<String, int>? claimStreakGift() {
    if (!streakGiftReady) return null;
    final gift = streakGiftFor(loginStreak);
    for (final e in gift.entries) {
      _addTo(e.key, e.value);
    }
    _streakGiftDay = _streakLast;
    _prefs.setInt('login.gift', _streakGiftDay);
    _saveWallet();
    notifyListeners();
    return gift;
  }

  /// Para probar: `--dart-define=SANDORA_DAY=5` juega como si fuera el día 5
  /// (y abre las zonas cuyo nivel no supere ese número).
  static const _dayOverride = int.fromEnvironment('SANDORA_DAY');
  static const _streakOverride = int.fromEnvironment('SANDORA_STREAK');
  static const _sealsOverride = int.fromEnvironment('SANDORA_SEALS');
  int get playDay => _dayOverride > 0 ? _dayOverride : daysPlayed;

  /// Día de juego en que se abre [game] (1: desde el principio).
  int unlockDay(String game) => (_unlockDays[game] ?? 1).toInt();

  /// La zona que destraba [game], si tiene una con su mismo id (el Estanque
  /// de lotos se abre al comprar el Estanque).
  Expansion? unlockZone(String game) {
    final id = _zoneOf[game] ?? game;
    return levels.expansions.where((e) => e.zone && e.id == id).firstOrNull;
  }

  /// Nivel en que se abre [game] (1: desde el principio). Los del comienzo
  /// se abren por nivel, de a uno, para aprenderlos con calma.
  int unlockLevel(String game) => (_unlockLevels[game] ?? 1).toInt();

  /// Si [game] está cerrado solo por el nivel (abre el día que toca).
  bool lockedByLevel(String game) => unlockZone(game) == null && playDay >= unlockDay(game) && !gameUnlocked(game);

  bool gameUnlocked(String game) {
    final zone = unlockZone(game);
    if (zone != null) return expansions.contains(zone.id) || _dayOverride >= zone.level;
    if (playDay < unlockDay(game)) return false;
    // Un juego que ya se jugó no se vuelve a cerrar.
    final need = unlockLevel(game);
    return level >= need || _dayOverride >= need || best(game) > 0;
  }

  /// Minijuegos que se abrieron y todavía no se anunciaron (los del primer
  /// día no se anuncian; los que abre un nivel se anuncian con el nivel).
  List<String> newUnlocks(Iterable<String> games) => [
    for (final g in games)
      if (gameUnlocked(g) &&
          !unlocksSeen.contains(g) &&
          (unlockDay(g) > 1 || unlockZone(g) != null || unlockLevel(g) > 1))
        g,
  ];

  /// Minijuegos que se abren justo en el nivel [n].
  List<String> gamesAtLevel(int n) => [
    for (final e in _unlockLevels.entries)
      if (e.value.toInt() == n && playDay >= unlockDay(e.key)) e.key,
  ];

  void markUnlocksSeen(Iterable<String> games) {
    unlocksSeen.addAll(games);
    _prefs.setStringList('unlocks.seen', unlocksSeen.toList());
  }

  int get level => levels.levelFor(calm);
  bool get meditationUnlocked => level >= levels.meditationLevel;

  /// Cuántas ampliaciones de patio tiene (0, 1 o 2): el jardín se dibuja más grande.
  int get patioSize => levels.expansions.where((e) => !e.zone && expansions.contains(e.id)).length;

  /// Suma Calma y devuelve el nivel nuevo si subió.
  int? _addCalm(int amount) {
    final before = level;
    calm += amount;
    _prefs.setInt('calm', calm);
    _decorWelcome();
    if (level <= before) return null;
    // Lo que abre el nivel se anuncia en su aviso grande, no aparte.
    markUnlocksSeen([for (var n = before + 1; n <= level; n++) ...gamesAtLevel(n)]);
    queueMilestone('level:$level');
    _syncGuide();
    return level;
  }

  bool canAfford(Expansion e) => pebbles >= e.pebbles && e.essences.entries.every((c) => essences[c.key]! >= c.value);

  bool canBuy(Expansion e) => e.ready && level >= e.level && !expansions.contains(e.id) && canAfford(e);

  /// Ampliaciones que ya se pueden comprar (para avisar en el jardín).
  bool get expansionAvailable => levels.expansions.any(canBuy);

  /// Lo próximo para conseguir, para mostrarlo siempre arriba del jardín.
  Goal? get nextGoal => levels.nextGoal(calm, expansions, canAfford);

  /// Cuánto falta de cada moneda ('pebbles' o una esencia) para pagar [e].
  Map<String, int> missingFor(Expansion e) => {
    if (pebbles < e.pebbles) 'pebbles': e.pebbles - pebbles,
    for (final c in e.essences.entries)
      if (essences[c.key]! < c.value) c.key.name: c.value - essences[c.key]!,
  };

  bool buyExpansion(Expansion e) {
    if (!canBuy(e)) return false;
    pebbles -= e.pebbles;
    for (final c in e.essences.entries) {
      essences[c.key] = essences[c.key]! - c.value;
    }
    expansions.add(e.id);
    _prefs.setStringList('expansions', expansions.toList());
    queueMilestone('exp:${e.id}');
    _saveWallet();
    notifyListeners();
    return true;
  }

  /// Si el catálogo de decoraciones está abierto (desde [DecorRules.minLevel]).
  bool get decorOpen => level >= decorRules.minLevel;

  /// Si se ve la mesa de la Maqueta: con el catálogo abierto o con alguna
  /// decoración (la del tutorial) para poner.
  bool get decorUnlocked => decorOpen || decor.isNotEmpty;

  /// Si ya se encontró el lugar [place] (se llegó caminando o se jugó): sale
  /// en el acceso rápido.
  bool discovered(String place) => senderoSeen.contains(place) || gamesPlayed.contains(place);

  void seePlace(String place) {
    if (!senderoSeen.add(place)) return;
    _prefs.setStringList('sendero.seen', senderoSeen.toList());
    notifyListeners();
  }

  /// Si la decoración también se ve en las vistas pintadas: siempre en la
  /// vista Clásica; con el Sendero, según el balance.
  bool get decorInViews => modelRules.inViews || AppSettings.instance.classicView;

  /// La decoración que el tutorial ofrece en el Mercado antes del nivel de
  /// decorar, a precio de comienzo y una sola vez.
  DecorItem? get tutorialDecor =>
      _tutorialDecor || decorOpen ? null : decorRules.byId(economy.balance.section('tutorial').s('decor'));

  Map<String, int> get tutorialCost =>
      economy.balance.section('tutorial').nums('cost').map((k, v) => MapEntry(k, v.round()));

  bool get canBuyTutorial => tutorialDecor != null && tutorialCost.entries.every((c) => walletOf(c.key) >= c.value);

  bool buyTutorialDecor() {
    if (!canBuyTutorial) return false;
    final d = tutorialDecor!;
    for (final c in tutorialCost.entries) {
      _addTo(c.key, -c.value);
    }
    decor.add(PlacedDecor(d.id));
    _discover('decor.${d.id}');
    _tutorialDecor = true;
    _prefs.setBool('decor.tutorial', true);
    _saveDecor();
    _saveWallet();
    advanceGuide(Guide.place);
    notifyListeners();
    return true;
  }

  /// Al llegar al nivel de decorar se regala una decoración, que queda en la
  /// caja: así la Maqueta se estrena sin gastar.
  void _decorWelcome() {
    if (_decorGift || !decorOpen) return;
    final d = decorRules.byId(decorRules.welcomeGift);
    if (d == null) return;
    _decorGift = true;
    _prefs.setBool('decor.gift', true);
    decor.add(PlacedDecor(d.id));
    _discover('decor.${d.id}');
    _saveDecor();
  }

  /// Las decoraciones del Mercado de hoy: algunas de las ya destrabadas, sin
  /// la oferta. Cambian cada día del jardín.
  List<DecorItem> marketDecor({DateTime? now}) {
    if (!decorOpen) return const [];
    final deal = dealToday(now: now);
    final day = dayCycle.gardenDay(now ?? gardenNow());
    final pool = decorRules.items.where((d) => d.level <= level && d != deal).toList()
      ..shuffle(Random(day * 7919 + 11));
    return pool.take(decorRules.marketCount).toList();
  }

  /// Hay algo para hacer en la Maqueta: una decoración en la caja o una
  /// que todavía no se tiene y ya se puede comprar.
  bool get decorNew =>
      decor.any((d) => !d.placed) || decorRules.items.any((d) => decorCount(d.id) == 0 && canBuyDecor(d));

  /// Cuántas copias de [id] hay en este jardín y cuántas en la caja.
  int decorCount(String id) => decor.where((d) => d.id == id).length;
  int decorStored(String id) => decor.where((d) => d.id == id && !d.placed).length;

  /// Cuántas decoraciones hay puestas en la vista [side].
  int decorOn(int side) => decor.where((d) => d.side == side).length;

  Map<String, int> decorCost(DecorItem d) => decorRules.cost(d, decorCount(d.id));

  bool canAffordDecor(DecorItem d) => decorCost(d).entries.every((c) => walletOf(c.key) >= c.value);

  bool canBuyDecor(DecorItem d) => level >= d.level && canAffordDecor(d);

  /// Compra una copia de [d]: queda en la caja, lista para ponerla.
  bool buyDecor(DecorItem d) {
    if (!canBuyDecor(d)) return false;
    for (final c in decorCost(d).entries) {
      _addTo(c.key, -c.value);
    }
    decor.add(PlacedDecor(d.id));
    _discover('decor.${d.id}');
    _saveDecor();
    _saveWallet();
    notifyListeners();
    return true;
  }

  /// La oferta del día del Mercado: una decoración ya desbloqueada, con
  /// descuento y una sola vez. Se elige al mirarla por primera vez en el día y
  /// queda fija aunque se suba de nivel.
  DecorItem? dealToday({DateTime? now}) {
    if (!decorOpen) return null;
    final today = dayCycle.gardenDay(now ?? gardenNow());
    if (_dealDay != today || decorRules.byId(_dealId ?? '') == null) {
      final pool = decorRules.items.where((d) => d.level <= level).toList();
      _dealDay = today;
      _dealId = pool[Random(today * 104729 + 3).nextInt(pool.length)].id;
      _dealTaken = false;
      _prefs.setInt('deal.day', _dealDay);
      _prefs.setString('deal.id', _dealId!);
      _prefs.setBool('deal.taken', false);
    }
    return decorRules.byId(_dealId!);
  }

  /// Si la oferta de hoy ya se compró.
  bool dealTaken({DateTime? now}) => dealToday(now: now) != null && _dealTaken;

  /// Precio de la oferta: el de la próxima copia, con el descuento.
  Map<String, int> dealCost(DecorItem d) {
    final k = 1 - shop.dealDiscount;
    return {
      for (final c in decorCost(d).entries)
        c.key: c.key == 'pebbles' ? ((c.value * k) / 5).round() * 5 : max(1, (c.value * k).round()),
    };
  }

  bool canBuyDeal({DateTime? now}) {
    final d = dealToday(now: now);
    return d != null && !_dealTaken && dealCost(d).entries.every((c) => walletOf(c.key) >= c.value);
  }

  /// Compra la oferta del día: queda en la caja del jardín actual.
  bool buyDeal({DateTime? now}) {
    now ??= gardenNow();
    if (!canBuyDeal(now: now)) return false;
    final d = dealToday(now: now)!;
    for (final c in dealCost(d).entries) {
      _addTo(c.key, -c.value);
    }
    decor.add(PlacedDecor(d.id));
    _discover('decor.${d.id}');
    _dealTaken = true;
    _prefs.setBool('deal.taken', true);
    _pendingGoals.addAll(_goalEvent(now, {DailyKind.trade: 1}));
    _saveDecor();
    _saveWallet();
    notifyListeners();
    return true;
  }

  /// Hay una oferta nueva que todavía no se miró hoy (punto en el Mercado).
  bool get dealNew {
    if (dealToday() == null || _dealTaken) return false;
    return _dealSeen != _dealDay;
  }

  void markDealSeen() {
    if (dealToday() == null || _dealSeen == _dealDay) return;
    _dealSeen = _dealDay;
    _prefs.setInt('deal.seen', _dealSeen);
    notifyListeners();
  }

  // --- La Maqueta: parcelas de cada vista ---------------------------------

  /// Las parcelas abiertas de cada vista, en este jardín.
  List<Set<int>> parcels = [];

  void _loadParcels() {
    final saved = jsonDecode(_prefs.getString('model.cells') ?? 'null');
    parcels = [
      for (var side = 0; side < ModelRules.sides; side++)
        saved is List && side < saved.length
            ? {for (final c in saved[side] as List) c as int}
            : modelRules.start.toSet(),
    ];
    // Lo puesto antes de la Maqueta va a la parcela libre más cercana; si no
    // queda ninguna abierta, se abre la más cercana sin cobrar (lo ya armado
    // no se pierde).
    var moved = false;
    Set<int> openIn(int side) => {
      for (var c = 0; c < modelRules.cells; c++)
        if (parcelOpen(side, c)) c,
    };
    for (final d in decor) {
      if (!d.placed || (d.cell != null && decorAt(d.side!, d.cell!) == decor.indexOf(d))) continue;
      final side = d.side!.clamp(0, ModelRules.sides - 1);
      final taken = {
        for (final o in decor)
          if (o != d && o.side == side) ...cellsOf(o),
      };
      final open = openIn(side).difference(taken);
      final free = open.isNotEmpty ? open : {for (var c = 0; c < modelRules.cells; c++) c}.difference(taken);
      if (free.isEmpty) {
        d.side = d.cell = null;
      } else {
        final c = modelRules.nearest(side, d.x, d.y, free);
        parcels[side].add(c);
        _setCell(d, side, c);
      }
      moved = true;
    }
    // Lo que ya estaba puesto en una parcela que ahora se abre con un patio
    // (de cuando estaban todas abiertas) se queda ahí: esa parcela se abre.
    for (final d in decor) {
      if (!d.placed) continue;
      for (final c in cellsOf(d)) {
        if (!parcelOpen(d.side!, c)) {
          parcels[d.side!].add(c);
          moved = true;
        }
      }
    }
    // Las piezas grandes toman 2×2: si su bloque no entra o pisa a otra, se
    // corren al bloque libre más cercano; si no hay, vuelven a la caja.
    for (final d in decor) {
      final span = spanOf(d);
      if (!d.placed || span == 1) continue;
      final side = d.side!, at = d.cell ?? 0;
      bool free(int a) {
        final b = modelRules.block(a, span);
        return b.isNotEmpty && b.every((c) => !decor.any((o) => o != d && o.side == side && cellsOf(o).contains(c)));
      }

      bool open(int a) => modelRules.block(a, span).every((c) => parcelOpen(side, c));
      int dist(int a) =>
          (modelRules.col(a) - modelRules.col(at)).abs() + (modelRules.row(a) - modelRules.row(at)).abs();
      final first = modelRules.anchorFor(at, span);
      if (d.cell == first && free(first) && open(first)) continue;
      // Primero un bloque libre y abierto; si no hay, el libre más cercano, que
      // se abre (lo ya armado no se pierde).
      final options = [first, ...List.generate(modelRules.cells, (c) => c)..sort((a, b) => dist(a) - dist(b))];
      final to = options.where((a) => free(a) && open(a)).firstOrNull ?? options.where(free).firstOrNull;
      if (to == null) {
        d.side = d.cell = null;
      } else {
        parcels[side].addAll(modelRules.block(to, span));
        _setCell(d, side, to);
      }
      moved = true;
    }
    if (moved) {
      _saveDecor();
      _saveParcels();
    }
  }

  void _saveParcels() => _prefs.setString('model.cells', jsonEncode([for (final s in parcels) s.toList()..sort()]));

  void _setCell(PlacedDecor d, int side, int cell) {
    final (x, y) = modelRules.foot(side, cell);
    d
      ..side = side
      ..cell = cell
      ..x = x
      ..y = y;
  }

  /// Abierta si viene abierta, si la abrió una ampliación de patio o si se
  /// abrió para no perder algo ya puesto.
  bool parcelOpen(int side, int cell) =>
      modelRules.openAll || parcels[side].contains(cell) || parcelPatio(cell) == null;

  /// La ampliación de patio que falta para abrir [cell] (null si ya está abierta
  /// por patio o viene abierta).
  String? parcelPatio(int cell) {
    final id = modelRules.patioFor(cell);
    return id == null || expansions.contains(id) ? null : id;
  }

  /// Lado del bloque que ocupa la decoración [d] (2 para las piezas grandes).
  int spanOf(PlacedDecor d) => decorRules.byId(d.id)?.span ?? 1;

  /// Las parcelas que ocupa [d]: la suya, o las cuatro de una pieza grande
  /// ([PlacedDecor.cell] es la de arriba a la izquierda del bloque).
  List<int> cellsOf(PlacedDecor d) {
    if (d.cell == null) return const [];
    final b = modelRules.block(d.cell!, spanOf(d));
    return b.isEmpty ? [d.cell!] : b;
  }

  /// La decoración que ocupa [cell] de [side] (su índice), o null si está libre.
  int? decorAt(int side, int cell) {
    final i = decor.indexWhere((d) => d.side == side && cellsOf(d).contains(cell));
    return i < 0 ? null : i;
  }

  /// Si una pieza de lado [span] soltada en [cell] de [side] entra: su bloque
  /// abierto y libre (o tomado solo por [except], la que se está moviendo).
  bool fitsAt(int span, int side, int cell, {int? except}) {
    final b = modelRules.block(modelRules.anchorFor(cell, span), span);
    return b.isNotEmpty &&
        b.every((c) {
          final o = decorAt(side, c);
          return parcelOpen(side, c) && (o == null || o == except);
        });
  }

  /// Saca de la caja una copia de [id] y la pone en la parcela [cell] de la
  /// vista [side]. Devuelve su índice, o null si no hay en la caja o la
  /// parcela está cerrada u ocupada.
  int? placeDecor(String id, int side, int cell) {
    final i = decor.indexWhere((d) => d.id == id && !d.placed);
    if (i < 0) return null;
    final span = spanOf(decor[i]);
    if (!fitsAt(span, side, cell)) return null;
    _setCell(decor[i], side, modelRules.anchorFor(cell, span));
    // La primera que se pone en el tutorial se celebra al terminar de decorar.
    if (guideStep == Guide.place && !milestones.contains('decor:first')) queueMilestone('decor:first');
    _saveDecor();
    notifyListeners();
    return i;
  }

  /// Mueve la decoración [i] (ya puesta) a la parcela [cell] de su vista; las
  /// chicas que estaban ahí pasan a lo que deja libre. Con una pieza grande
  /// en el medio (que no sea la que se mueve) no se puede.
  bool canMove(int i, int cell) {
    final d = decor[i];
    if (!d.placed) return false;
    final side = d.side!, span = spanOf(d), to = modelRules.anchorFor(cell, span);
    final target = modelRules.block(to, span);
    if (d.cell == to || target.isEmpty || !target.every((c) => parcelOpen(side, c))) return false;
    return target.every((c) {
      final o = decorAt(side, c);
      return o == null || o == i || spanOf(decor[o]) == 1;
    });
  }

  bool moveDecor(int i, int cell) {
    if (!canMove(i, cell)) return false;
    final d = decor[i];
    final side = d.side!, span = spanOf(d), to = modelRules.anchorFor(cell, span);
    final target = modelRules.block(to, span);
    final others = {for (final c in target) decorAt(side, c)}
      ..remove(null)
      ..remove(i);
    final freed = [
      for (final c in cellsOf(d))
        if (!target.contains(c)) c,
    ];
    for (final (k, o) in others.indexed) {
      _setCell(decor[o!], side, freed[k]);
    }
    _setCell(d, side, to);
    _saveDecor();
    notifyListeners();
    return true;
  }

  /// Vuelve a guardar en la caja la decoración [i].
  /// Espeja la decoración [i] (mira para el otro lado).
  void flipDecor(int i) {
    decor[i].flip = !decor[i].flip;
    _saveDecor();
    notifyListeners();
  }

  void storeDecor(int i) {
    decor[i]
      ..side = null
      ..cell = null;
    // Guardada en la caja, ya no hay nada que levantar.
    if (care.any((t) => t.decor == i)) {
      care.removeWhere((t) => t.decor == i);
      _saveCare();
    }
    _saveDecor();
    notifyListeners();
  }

  void _saveDecor() => _prefs.setString('decor', jsonEncode([for (final d in decor) d.toJson()]));

  /// Lotos ganados ahora: la ofrenda del día (la primera partida o meditación
  /// del día), uno por cada nivel subido y [bonus]. Se guardan con la billetera.
  int _earnLotus(DateTime now, {int levelsUp = 0, int bonus = 0}) {
    var gain = levelsUp * shop.lotusPerLevel + bonus;
    final today = _dayIndex(now);
    if (today != _lotusDay) {
      _lotusDay = today;
      _prefs.setInt('lotus.day', today);
      gain += shop.lotusDaily;
    }
    lotus += gain;
    return gain;
  }

  /// Cuánto tiene de una moneda del Mercado ('pebbles', 'lotus' o una esencia).
  int walletOf(String key) => switch (key) {
    'pebbles' => pebbles,
    'lotus' => lotus,
    _ => essences[Essence.values.byName(key)]!,
  };

  /// Lotos comprados en la tienda de la app.
  void grantLotus(int n) {
    if (n <= 0) return;
    lotus += n;
    _saveWallet();
    notifyListeners();
  }

  void _addTo(String key, int amount) {
    switch (key) {
      case 'pebbles':
        pebbles += amount;
      case 'lotus':
        lotus += amount;
      default:
        final e = Essence.values.byName(key);
        essences[e] = essences[e]! + amount;
    }
  }

  /// Veces que todavía se puede hacer [o] hoy; null si no tiene límite.
  int? shopLeft(ShopOffer o, {DateTime? now}) {
    if (o.daily == null) return null;
    final used = _dayIndex(now ?? DateTime.now()) == _shopDay ? (_shopBought[o.id] ?? 0) : 0;
    return (o.daily! - used).clamp(0, o.daily!);
  }

  bool canPayOffer(ShopOffer o) => o.cost.entries.every((c) => walletOf(c.key) >= c.value);

  bool canTrade(ShopOffer o, {DateTime? now}) => shopLeft(o, now: now) != 0 && canPayOffer(o);

  bool trade(ShopOffer o, {DateTime? now}) {
    now ??= gardenNow();
    if (!canTrade(o, now: now)) return false;
    final today = _dayIndex(now);
    if (today != _shopDay) {
      _shopDay = today;
      _shopBought = {};
    }
    for (final c in o.cost.entries) {
      _addTo(c.key, -c.value);
    }
    for (final g in o.give.entries) {
      _addTo(g.key, g.value);
    }
    _shopBought[o.id] = (_shopBought[o.id] ?? 0) + 1;
    _prefs.setInt('shop.day', _shopDay);
    _prefs.setString('shop.bought', jsonEncode(_shopBought));
    _pendingGoals.addAll(_goalEvent(now, {DailyKind.trade: 1}));
    _saveWallet();
    notifyListeners();
    return true;
  }

  /// Cuántos [g] quedan por juntar ahora: 0 si no es su momento del día o su
  /// clima.
  int giftsLeft(DayGift g, {required Weather weather, bool afterRain = false, DateTime? now}) {
    now ??= gardenNow();
    if (!g.activeAt(dayCycle.phaseAt(now), weather, afterRain: afterRain)) return 0;
    final used = dayCycle.gardenDay(now) == _giftDay ? (_giftsTaken[g.id] ?? 0) : 0;
    return (g.daily - used).clamp(0, g.daily);
  }

  bool takeGift(DayGift g, {required Weather weather, bool afterRain = false, DateTime? now}) {
    now ??= gardenNow();
    if (giftsLeft(g, weather: weather, afterRain: afterRain, now: now) == 0) return false;
    final today = dayCycle.gardenDay(now);
    if (today != _giftDay) {
      _giftDay = today;
      _giftsTaken = {};
    }
    for (final e in g.give.entries) {
      _addTo(e.key, e.value);
    }
    _giftsTaken[g.id] = (_giftsTaken[g.id] ?? 0) + 1;
    _discover('gift.${g.id}');
    _prefs.setInt('gift.day', _giftDay);
    _prefs.setString('gift.taken', jsonEncode(_giftsTaken));
    _pendingGoals.addAll(_goalEvent(now, {DailyKind.gift: 1}));
    _saveWallet();
    notifyListeners();
    return true;
  }

  /// Deja servido un té de [stars] estrellas, si alcanza y hoy todavía no
  /// hubo visita. Servir otro el mismo día mejora el té pero no adelanta la
  /// visita.
  bool _serveTea(int stars, DateTime now) {
    // El té es del día en que llega la visita (servido justo antes del
    // amanecer, la visita es del día nuevo).
    final today = dayCycle.gardenDay(now.add(teaVisits.arrive));
    if (stars < teaVisits.minStars || _teaTakenDay == today) return false;
    if (_teaDay == today && teaArrivesIn(now: now) == Duration.zero) {
      // La visita ya vino y su ofrenda espera: el té mejora, pero no se sirve otro.
      _teaStars = max(_teaStars, stars);
      _prefs.setInt('tea.stars', _teaStars);
      return false;
    }
    if (_teaDay != today) {
      _teaDay = today;
      _teaStars = 0;
      _teaAt = now.millisecondsSinceEpoch;
    }
    _teaStars = max(_teaStars, stars);
    _prefs.setInt('tea.day', _teaDay);
    _prefs.setInt('tea.stars', _teaStars);
    _prefs.setInt('tea.at', _teaAt);
    return true;
  }

  /// Cómo está la casa de té ahora.
  TeaState teaState({DateTime? now}) {
    now ??= gardenNow();
    final today = dayCycle.gardenDay(now);
    if (_teaTakenDay == today) return TeaState.visited;
    // Servido y esperando, aunque la visita caiga después del amanecer.
    if (now.isBefore(teaArrivesAt) && _teaDay == dayCycle.gardenDay(teaArrivesAt)) return TeaState.served;
    return _teaDay == today && !now.isBefore(teaArrivesAt) ? TeaState.visit : TeaState.empty;
  }

  /// A qué hora llega la visita al té servido hoy.
  DateTime get teaArrivesAt => DateTime.fromMillisecondsSinceEpoch(_teaAt).add(teaVisits.arrive);

  /// Cuánto falta para que llegue la visita al té servido.
  Duration teaArrivesIn({DateTime? now}) {
    now ??= gardenNow();
    final left = teaArrivesAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Quien visita hoy la casa de té.
  Visitor teaVisitor({DateTime? now}) => teaVisits.visitorFor(dayCycle.gardenDay(now ?? gardenNow()));

  /// La ofrenda que deja hoy la visita, según el té servido.
  Map<String, int> teaGift({DateTime? now}) => teaVisitor(now: now).gift(max(_teaStars, 1));

  /// Junta la ofrenda de la visita; null si todavía no vino nadie.
  Map<String, int>? takeVisit({DateTime? now}) {
    now ??= gardenNow();
    if (teaState(now: now) != TeaState.visit) return null;
    final gift = teaGift(now: now);
    _discover('visitor.${teaVisitor(now: now).id}');
    for (final e in gift.entries) {
      _addTo(e.key, e.value);
    }
    _teaTakenDay = dayCycle.gardenDay(now);
    _prefs.setInt('tea.taken', _teaTakenDay);
    _pendingGoals.addAll(_goalEvent(now, {DailyKind.gift: 1}));
    _saveWallet();
    notifyListeners();
    return gift;
  }

  /// Suma algo al álbum (sin avisar: quien llama ya avisa).
  void _discover(String id) {
    if (found.add(id)) _prefs.setStringList('album.found', found.toList());
  }

  /// Cuántas cosas hay en el álbum: lo descubierto y los objetos de la racha.
  int get albumCount => found.length + streakObjects.length;

  /// Si hay algo nuevo en el álbum desde la última vez que se abrió.
  bool get albumNew => albumCount > _albumSeen;

  void markAlbumSeen() {
    if (_albumSeen == albumCount) return;
    _albumSeen = albumCount;
    _prefs.setInt('album.seen', _albumSeen);
    notifyListeners();
  }

  /// Para probar: `--dart-define=SANDORA_AWAY_H=30` hace como si la última
  /// visita al jardín hubiera sido hace 30 horas (una vez por sesión).
  static const _awayOverride = int.fromEnvironment('SANDORA_AWAY_H');
  bool _awayUsed = false;

  /// Lo que pasó en el jardín desde la última vez: maleza que creció y lo que
  /// dejó el clima de cada bloque. Se llama al entrar y cada tanto; devuelve
  /// qué avisar. La primera vez solo empieza a contar.
  CareNews refreshCare(
    DateTime now, {
    required Weather Function(DateTime) weatherAt,
    required bool Function(Weather, DateTime) windy,
    required int blockHours,
  }) {
    if (_awayOverride > 0 && !_awayUsed) {
      _awayUsed = true;
      _careAt = _weedAt = now.subtract(const Duration(hours: _awayOverride));
    }
    if (_careAt == null || _weedAt == null) {
      _careAt = _weedAt = now;
      _saveCare();
      return CareNews.none;
    }
    // Hasta una semana para atrás; el clima, de a bloques enteros.
    final week = now.subtract(const Duration(days: 7));
    if (_careAt!.isBefore(week)) _careAt = week;
    if (_weedAt!.isBefore(week)) _weedAt = week;
    final step = Duration(hours: blockHours);
    final blocks = now.difference(_careAt!).inMinutes ~/ step.inMinutes;
    final weeds = careRules.weedsSince(_weedAt!, now);
    if (blocks == 0 && weeds == 0) return CareNews.none;
    final to = _careAt!.add(step * blocks);
    final (fresh, news) = careRules.spawn(
      from: _careAt!,
      to: to,
      have: care,
      weeds: weeds,
      weatherAt: weatherAt,
      windy: windy,
      blockHours: blockHours,
      // Solo se caen las que están a la vista.
      decorPlaced: [
        if (decorInViews)
          for (final (i, d) in decor.indexed)
            if (d.placed) i,
      ],
      hasDrawing: sandDrawing.isNotEmpty,
    );
    _careAt = to;
    _weedAt = _weedAt!.add(Duration(minutes: (weeds * careRules.weedEveryHours * 60).round()));
    care.addAll(fresh);
    _saveCare();
    if (fresh.isNotEmpty) notifyListeners();
    return news;
  }

  /// Nivel de mejora del lugar del minijuego [game] (0 sin mejorar).
  int upgradeTier(String game) => upgrades[game] ?? 0;

  /// Lo que cuesta la próxima mejora de [game] (vacío si ya está al máximo).
  Map<String, int> upgradeCost(String game) {
    final t = upgradeRules.next(upgradeTier(game));
    if (t == null) return const {};
    return {'pebbles': t.pebbles, economy.essenceOf(game).name: t.essence};
  }

  bool canUpgrade(String game) {
    final t = upgradeRules.next(upgradeTier(game));
    return t != null &&
        gameUnlocked(game) &&
        level >= t.level &&
        upgradeCost(game).entries.every((c) => walletOf(c.key) >= c.value);
  }

  /// Hay algún lugar que ya se puede mejorar (para avisarlo en la Maqueta).
  bool get upgradeAvailable => upgradeRules.places.any(canUpgrade);

  bool buyUpgrade(String game) {
    if (!canUpgrade(game)) return false;
    for (final c in upgradeCost(game).entries) {
      _addTo(c.key, -c.value);
    }
    upgrades[game] = upgradeTier(game) + 1;
    queueMilestone('up:$game:${upgrades[game]}');
    if (visitorRequest?.kind == RequestKind.upgrade && _visitorAccepted) _visitorFulfilled();
    _prefs.setString('upgrades', jsonEncode(upgrades));
    _saveWallet();
    notifyListeners();
    return true;
  }

  // --- Visitantes con pedidos ---

  VisitorRequest? get visitorRequest => _visitorReq == null ? null : visitorRules.byId(_visitorReq!);

  VisitorState get visitorState {
    if (visitorRequest == null || visitorWho == null) return VisitorState.none;
    if (!_visitorAccepted) return VisitorState.offering;
    return _visitorDone ? VisitorState.done : VisitorState.waiting;
  }

  GardenFacts get _facts => GardenFacts(
    level: level,
    serenity: serenity,
    decorPlaced: decor.where((d) => d.placed).length,
    pendingCare: care.length,
    decorPlacedIds: {
      for (final d in decor)
        if (d.placed) d.id,
    },
    decorUnlocked: (id) => decorOpen && level >= (decorRules.byId(id)?.level ?? 999),
    gameOpen: gameUnlocked,
    canEverUpgrade: upgradeRules.places.any(
      (g) =>
          gameUnlocked(g) &&
          upgradeRules.next(upgradeTier(g)) != null &&
          level >= upgradeRules.next(upgradeTier(g))!.level,
    ),
  );

  /// Al entrar y cada tanto: llega un visitante nuevo (uno por día desde
  /// cierto día), vence el pedido viejo o se da por cumplido lo que ya se ve.
  void refreshVisitor(DateTime now) {
    final today = _dayIndex(now);
    var changed = false;
    if (visitorState == VisitorState.offering && _visitorDay != today) {
      _clearVisitor();
      changed = true;
    } else if (visitorState == VisitorState.waiting) {
      if (today - _visitorDay > visitorRules.expireDays) {
        _clearVisitor();
        changed = true;
      } else if (visitorRules.satisfied(visitorRequest!, _facts)) {
        _visitorDone = true;
        changed = true;
      }
    }
    if (visitorState == VisitorState.none && playDay >= visitorRules.fromDay && _visitorLastDay != today) {
      // Si hoy no hay nada que pedir, se vuelve a mirar más tarde (el día no
      // se gasta hasta que llega alguien).
      final pick = visitorRules.pick(today, _facts, lastId: _visitorLastReq);
      if (pick != null) {
        _visitorLastDay = today;
        _prefs.setInt('visitor.lastDay', today);
        visitorWho = pick.$1;
        _visitorReq = pick.$2.id;
        _visitorDay = today;
        _visitorAccepted = _visitorDone = false;
        changed = true;
      }
    }
    if (changed) {
      _saveVisitor();
      notifyListeners();
    }
  }

  /// Para los tests: un visitante con el pedido [req] que llegó el día de [now].
  @visibleForTesting
  void debugVisitor(String who, String req, DateTime now) {
    visitorWho = who;
    _visitorReq = req;
    _visitorDay = _dayIndex(now);
    _visitorAccepted = _visitorDone = false;
  }

  /// Se acepta el pedido: el visitante se va y vuelve cuando se cumpla.
  void acceptVisitor({DateTime? now}) {
    if (visitorState != VisitorState.offering) return;
    _visitorAccepted = true;
    _visitorDay = _dayIndex(now ?? gardenNow());
    if (visitorRules.satisfied(visitorRequest!, _facts)) _visitorDone = true;
    _saveVisitor();
    notifyListeners();
  }

  /// Se recibe el regalo del pedido cumplido. Devuelve lo que dejó.
  Map<String, int> claimVisitor() {
    if (visitorState != VisitorState.done) return const {};
    final give = visitorRequest!.give;
    for (final e in give.entries) {
      _addTo(e.key, e.value);
    }
    _discover('visitor.$visitorWho');
    _clearVisitor();
    _saveWallet();
    _saveVisitor();
    notifyListeners();
    return give;
  }

  void _visitorFulfilled() {
    _visitorDone = true;
    _saveVisitor();
  }

  void _clearVisitor() {
    _visitorLastReq = _visitorReq;
    if (_visitorLastReq != null) _prefs.setString('visitor.lastReq', _visitorLastReq!);
    visitorWho = _visitorReq = null;
    _visitorAccepted = _visitorDone = false;
  }

  void _saveVisitor() => _prefs.setString(
    'visitor',
    jsonEncode(
      _visitorReq == null
          ? null
          : {
              'who': visitorWho,
              'req': _visitorReq,
              'day': _visitorDay,
              'accepted': _visitorAccepted,
              'done': _visitorDone,
            },
    ),
  );

  /// Los cuidados de la vista [side] (sin los de decoraciones que ya no están puestas).
  Iterable<CareTask> careOn(int side) =>
      care.where((t) => t.decor == null ? t.side == side : t.decor! < decor.length && decor[t.decor!].side == side);

  /// Arregla el cuidado [id]: suma serenidad y, hasta el tope del día,
  /// Piedritas. Devuelve las Piedritas ganadas.
  int fixCare(int id, {DateTime? now}) {
    final i = care.indexWhere((t) => t.id == id);
    if (i < 0) return 0;
    now ??= gardenNow();
    care.removeAt(i);
    serenity = min(serenity + careRules.serenityPerFix, economy.balance.serenity.i('max'));
    final today = _dayIndex(now);
    if (today != _careDay) {
      _careDay = today;
      _carePaid = 0;
    }
    var gain = 0;
    if (_carePaid < careRules.rewardedPerDay) {
      gain = careRules.pebblesPerFix;
      _carePaid++;
      pebbles += gain;
      _saveWallet();
    }
    _prefs.setInt('care.day', _careDay);
    _prefs.setInt('care.paid', _carePaid);
    _saveCare();
    _saveSerenity(now);
    notifyListeners();
    return gain;
  }

  void _saveCare() {
    _prefs.setString('care', jsonEncode([for (final t in care) t.toJson()]));
    if (_careAt != null) _prefs.setInt('care.at', _careAt!.millisecondsSinceEpoch);
    if (_weedAt != null) _prefs.setInt('care.weedAt', _weedAt!.millisecondsSinceEpoch);
  }

  static int _dayIndex(DateTime t) => DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/ 86400000;

  Duration meditationElapsed({DateTime? now}) {
    final start = meditationStartedAt;
    if (start == null) return Duration.zero;
    final d = (now ?? DateTime.now()).difference(start);
    final max = Duration(minutes: meditationChosen);
    return d.isNegative ? Duration.zero : (d > max ? max : d);
  }

  /// Minutos con recompensa que quedan hoy.
  int meditationMinutesLeft({DateTime? now}) {
    final today = _dayIndex(now ?? DateTime.now());
    final used = today == _meditationDay ? _meditationMinutesToday : 0;
    return (_meditationCap - used).clamp(0, _meditationCap);
  }

  int get _meditationCap => economy.balance.meditation.i('dailyCapMinutes');

  void startMeditation(int minutes, {DateTime? now}) {
    meditationStartedAt = now ?? DateTime.now();
    meditationChosen = minutes;
    _prefs.setInt('meditation.startedAt', meditationStartedAt!.millisecondsSinceEpoch);
    _prefs.setInt('meditation.chosen', minutes);
  }

  int get guidedCost => economy.balance.meditation.sub('guided').i('lotus');
  bool get canUnlockGuided => !guidedUnlocked && lotus >= guidedCost;

  /// Compra la meditación guiada con lotos (una sola vez).
  bool unlockGuided() {
    if (!canUnlockGuided) return false;
    lotus -= guidedCost;
    guidedUnlocked = true;
    _prefs.setBool('meditation.guided', true);
    _saveWallet();
    notifyListeners();
    return true;
  }

  /// Termina la sesión (completa o cortada) y paga con el reloj real.
  ({MeditationReward reward, int? newLevel, int lotus, String? object}) finishMeditation({DateTime? now}) {
    now ??= DateTime.now();
    if (meditationStartedAt == null) return (reward: MeditationReward.none, newLevel: null, lotus: 0, object: null);
    final minutes = meditationElapsed(now: now).inMinutes;
    final today = _dayIndex(now);
    if (today != _meditationDay) {
      _meditationDay = today;
      _meditationMinutesToday = 0;
    }
    final reward = meditationRules.reward(minutes, meditationChosen, _meditationMinutesToday);
    _meditationMinutesToday += reward.minutes;
    pebbles += reward.pebbles;
    essences[Essence.light] = essences[Essence.light]! + reward.light;
    serenity = (serenity + reward.serenity).clamp(0, economy.balance.serenity.i('max'));
    var streakBonus = 0;
    String? object;
    if (minutes >= economy.balance.meditation.i('streakMinMinutes')) {
      final next = meditationRules.nextStreak(
        today: today,
        lastDay: _meditationLastDay,
        streak: meditationStreak,
        graceDay: _meditationGraceDay,
      );
      if (next.streak != meditationStreak && next.streak % shop.lotusStreakEvery == 0) {
        streakBonus = shop.lotusStreakBonus;
      }
      if (next.streak != meditationStreak) object = _streakObject(next.streak);
      meditationStreak = next.streak;
      _meditationGraceDay = next.graceDay;
      _meditationLastDay = today;
      _prefs.setInt('meditation.streak', meditationStreak);
      _prefs.setInt('meditation.lastDay', today);
      if (next.graceDay != null) _prefs.setInt('meditation.graceDay', next.graceDay!);
    }
    final before = level;
    final newLevel = _addCalm(reward.calm);
    final lotusGain = reward.minutes > 0
        ? _earnLotus(now, levelsUp: newLevel == null ? 0 : newLevel - before, bonus: streakBonus)
        : 0;
    meditationStartedAt = null;
    _prefs.remove('meditation.startedAt');
    _prefs.setInt('meditation.day', _meditationDay);
    _prefs.setInt('meditation.minutesToday', _meditationMinutesToday);
    if (reward.minutes > 0) _pendingGoals.addAll(_goalEvent(now, {DailyKind.meditate: 1}));
    _saveWallet();
    _saveSerenity(now);
    notifyListeners();
    return (reward: reward, newLevel: newLevel, lotus: lotusGain, object: object);
  }

  /// Cada `streakObjectEvery` días de racha se gana el siguiente objeto de
  /// `streakObjects` que todavía no se tiene. Devuelve cuál, o null.
  String? _streakObject(int streak) {
    final m = economy.balance.meditation;
    final all = m.strings('streakObjects');
    if (streak % m.i('streakObjectEvery') != 0 || streakObjects.length >= all.length) return null;
    final object = all[streakObjects.length];
    streakObjects = [...streakObjects, object];
    _prefs.setStringList('meditation.objects', streakObjects);
    return object;
  }

  /// Registra una partida terminada de [game] y paga la recompensa. Las metas
  /// del día que se cumplieron quedan en [lastRunGoals].
  Reward finishRun(String game, int stars, {bool record = false, DateTime? now}) {
    final clock = now ?? DateTime.now();
    now ??= gardenNow();
    if (guideStep == Guide.play) advanceGuide(Guide.market);
    if (guideStep == Guide.tryRain && game == 'rain') advanceGuide(Guide.level3);
    // Jugar en un lugar también lo arregla: un dibujo nuevo en la arena, la
    // torre rearmada, las vasijas otra vez en uso.
    final req = visitorRequest;
    if (req != null && _visitorAccepted && req.kind == RequestKind.stars && req.target == game && stars >= req.n) {
      _visitorFulfilled();
    }
    final fixes = {'sand': CareKind.sand, 'stack': CareKind.stone, 'rain': CareKind.jar}[game];
    if (fixes != null && care.any((t) => t.kind == fixes)) {
      care.removeWhere((t) => t.kind == fixes);
      _saveCare();
    }
    final day = '${now.year}-${now.month}-${now.day}';
    if (day != _playsDay) {
      _playsDay = day;
      _plays = {};
    }
    final run = (_plays[game] ?? 0) + 1;
    _plays[game] = run;
    if (restsAfterPlay(game) && run >= _restFreeRuns && restStarted) {
      _restUntil[game] = clock.add(Duration(minutes: _rest.i('minutes'))).millisecondsSinceEpoch;
      _prefs.setString('rest', jsonEncode(_restUntil));
    }
    final base = economy.reward(game, stars, run);
    // Un lugar mejorado rinde más Piedritas.
    final reward = Reward(
      (base.pebbles * (1 + upgradeRules.bonus(upgradeTier(game)))).round(),
      base.essence,
      base.essenceAmount,
      tired: base.tired,
    );
    pebbles += reward.pebbles;
    essences[reward.essence] = essences[reward.essence]! + reward.essenceAmount;
    serenity = economy.serenityAfterPlay(serenity);
    final gained = levels.calmFor(stars);
    final before = level;
    final newLevel = _addCalm(gained);
    final lotusGain = _earnLotus(now, levelsUp: newLevel == null ? 0 : newLevel - before);
    lastRunGoals = _goalEvent(now, {
      DailyKind.plays: 1,
      DailyKind.stars: stars,
      if (stars >= 3) DailyKind.three: 1,
      if (record) DailyKind.record: 1,
    }, game: game);
    lastRunTea = game == 'matcha' && _serveTea(stars, now);
    runsTotal++;
    if (stars >= 3) threeTotal++;
    gamesPlayed.add(game);
    _prefs.setInt('stats.runs', runsTotal);
    _prefs.setInt('stats.three', threeTotal);
    _prefs.setStringList('stats.games', gamesPlayed.toList());
    _prefs.setString('playsDay', _playsDay);
    _prefs.setString('plays', jsonEncode(_plays));
    _saveWallet();
    _saveSerenity(now);
    notifyListeners();
    return reward.withCalm(gained, newLevel, lotus: lotusGain);
  }

  BalanceSection get _rest => economy.balance.section('rest');

  /// [game] descansa un rato después de jugarlo (ver [restStarted]).
  bool restsAfterPlay(String game) => _rest.strings('games').contains(game);

  /// Si ya hay descansos: no durante la guía del comienzo ni los primeros
  /// días, cuando se juega seguido para engancharse.
  bool get restStarted => guideStep >= Guide.decor && playDay >= _rest.i('fromDay');

  int get _restFreeRuns => _rest.i('runsBeforeRest');

  /// El próximo lugar que termina de descansar (para avisar), o null.
  (String, DateTime)? nextRestEnd({DateTime? now}) {
    final t = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final next = _restUntil.entries.where((e) => e.value > t && gameUnlocked(e.key)).toList()
      ..sort((a, b) => a.value - b.value);
    return next.isEmpty ? null : (next.first.key, DateTime.fromMillisecondsSinceEpoch(next.first.value));
  }

  /// Cuánto le falta a [game] para poder jugarse de nuevo (cero si ya está).
  Duration restLeft(String game, {DateTime? now}) {
    final until = _restUntil[game];
    if (until == null) return Duration.zero;
    final d = DateTime.fromMillisecondsSinceEpoch(until).difference(now ?? DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  int get restSkipCost => _rest.i('skipLotus');
  bool canSkipRest(String game, {DateTime? now}) => restLeft(game, now: now) > Duration.zero && lotus >= restSkipCost;

  /// Termina el descanso de [game] pagando lotos.
  bool skipRest(String game, {DateTime? now}) {
    if (!canSkipRest(game, now: now)) return false;
    lotus -= restSkipCost;
    _restUntil.remove(game);
    _prefs.setString('rest', jsonEncode(_restUntil));
    _saveWallet();
    notifyListeners();
    return true;
  }

  /// La torre como quedó después de una partida; lo juntado hasta ahora se cobra.
  void setTower(List<TowerStone> stones, {DateTime? now}) {
    collectTower(now: now);
    tower = stones;
    towerCollectedAt = now ?? DateTime.now();
    if (stones.length > bestTower) bestTower = stones.length;
    _prefs.setString(
      'tower',
      jsonEncode([
        for (final s in stones) [s.x, s.w, s.h, s.kind, s.tone, s.seed],
      ]),
    );
    _prefs.setInt('bestTower', bestTower);
    _prefs.setInt('towerCollectedAt', towerCollectedAt!.millisecondsSinceEpoch);
    notifyListeners();
  }

  /// Piedritas que la torre juntó desde la última vez que se cobró.
  int towerPending({DateTime? now}) {
    final since = towerCollectedAt;
    if (since == null || tower.isEmpty) return 0;
    final hours = (now ?? DateTime.now()).difference(since).inSeconds / 3600;
    return economy.towerYield(tower.length, hours);
  }

  int collectTower({DateTime? now}) {
    final gain = towerPending(now: now);
    if (gain == 0) return 0;
    pebbles += gain;
    towerCollectedAt = now ?? DateTime.now();
    _prefs.setInt('towerCollectedAt', towerCollectedAt!.millisecondsSinceEpoch);
    _saveWallet();
    notifyListeners();
    return gain;
  }

  void setSandDrawing(List<double> points, {SandShape? shape}) {
    sandDrawing = points;
    sandFigures++;
    sandLastShape = shape;
    if (shape != null) {
      _prefs.setInt('sandLastShape', shape.index);
      _discover('shape.${shape.name}');
    }
    _prefs.setString('sandDrawing', jsonEncode(points.map((v) => double.parse(v.toStringAsFixed(4))).toList()));
    _prefs.setInt('sandFigures', sandFigures);
    notifyListeners();
  }

  /// Devuelve true si es récord.
  bool setRainScore(int score) {
    if (score <= rainBest) return false;
    rainBest = score;
    _prefs.setInt('rainBest', score);
    return true;
  }

  /// Mejor puntaje de los minijuegos que no guardan otra cosa.
  int best(String game) => _prefs.getInt('best.$game') ?? 0;

  /// Devuelve true si es récord.
  bool setBest(String game, int score) {
    if (score <= best(game)) return false;
    _prefs.setInt('best.$game', score);
    return true;
  }

  /// El mejor ensō (`SavedInk.toFlat`), para colgarlo en el pabellón.
  List<double>? ensoInk;

  void setEnsoInk(List<double> flat) {
    ensoInk = flat;
    _prefs.setString('enso.ink', jsonEncode(flat));
    notifyListeners();
  }

  /// Las metas de hoy, en orden.
  ///
  /// Se eligen la primera vez que se miran en el día y quedan fijas, aunque
  /// en el día se destrabe la meditación.
  List<GoalDef> goalsToday({DateTime? now}) {
    final today = dayCycle.gardenDay(now ?? gardenNow());
    if (_goalListDay != today) {
      _goalListDay = today;
      _goalList = [for (final g in dailyGoals.forDay(today, canMeditate: meditationUnlocked, games: openGames)) g.id];
      _prefs.setInt('goals.listDay', today);
      _prefs.setStringList('goals.list', _goalList);
    }
    return [for (final id in _goalList) ?dailyGoals.pool.where((g) => g.id == id).firstOrNull];
  }

  /// Minijuegos abiertos ahora (el Arenero siempre).
  int get openGames =>
      1 +
      {..._unlockDays.keys, ..._unlockLevels.keys, ..._zoneOf.keys}.where((g) => g != 'sand' && gameUnlocked(g)).length;

  /// Si las metas de hoy todavía no se miraron: la línea del jardín brilla.
  bool goalsUnseen({DateTime? now}) =>
      _goalsSeenDay != dayCycle.gardenDay(now ?? gardenNow()) && goalsDone(now: now) == 0;

  void markGoalsSeen({DateTime? now}) {
    final today = dayCycle.gardenDay(now ?? gardenNow());
    if (_goalsSeenDay == today) return;
    _goalsSeenDay = today;
    _prefs.setInt('goals.seen', today);
    notifyListeners();
  }

  bool _goalsFresh(DateTime now) => dayCycle.gardenDay(now) == _goalsDay;

  /// Cuánto se avanzó en [g] hoy, hasta su objetivo.
  int goalProgress(GoalDef g, {DateTime? now}) {
    if (!_goalsFresh(now ?? gardenNow())) return 0;
    final n = g.kind == DailyKind.variety ? _goalGames.length : (_goalCounts[g.kind.name] ?? 0);
    return n.clamp(0, g.target);
  }

  bool goalDone(GoalDef g, {DateTime? now}) => _goalsFresh(now ?? gardenNow()) && _goalsPaid.contains(g.id);

  /// Metas de hoy ya cumplidas.
  int goalsDone({DateTime? now}) => goalsToday(now: now).where((g) => goalDone(g, now: now)).length;

  /// Las metas cumplidas fuera de una partida que todavía no se anunciaron.
  List<GoalDef> takePendingGoals() {
    final done = [..._pendingGoals];
    _pendingGoals.clear();
    return done;
  }

  /// Suma [add] a las metas del día, paga las que se cumplieron (y el regalo
  /// de todas juntas) y las devuelve. No avisa: lo hace quien la llama.
  List<GoalDef> _goalEvent(DateTime now, Map<DailyKind, int> add, {String? game}) {
    final today = dayCycle.gardenDay(now);
    if (today != _goalsDay) {
      _goalsDay = today;
      _goalCounts = {};
      _goalGames = {};
      _goalsPaid = {};
    }
    for (final e in add.entries) {
      _goalCounts[e.key.name] = (_goalCounts[e.key.name] ?? 0) + e.value;
    }
    if (game != null) _goalGames.add(game);
    final goals = goalsToday(now: now);
    final done = <GoalDef>[];
    for (final g in [...goals, dailyGoals.bonus]) {
      if (_goalsPaid.contains(g.id)) continue;
      final reached = g == dailyGoals.bonus
          ? goals.every((g) => _goalsPaid.contains(g.id))
          : goalProgress(g, now: now) >= g.target;
      if (!reached) continue;
      _goalsPaid.add(g.id);
      for (final c in g.give.entries) {
        _addTo(c.key, c.value);
      }
      done.add(g);
      // Cada día completo suma un sello; con todos se abre el cofre.
      if (g == dailyGoals.bonus) {
        goalSeals++;
        if (goalSeals >= dailyGoals.chest.target) {
          goalSeals = 0;
          for (final c in dailyGoals.chest.give.entries) {
            _addTo(c.key, c.value);
          }
          done.add(dailyGoals.chest);
          queueMilestone('chest');
        }
        _prefs.setInt('goals.seals', goalSeals);
      }
    }
    _prefs.setInt('goals.day', _goalsDay);
    _prefs.setString('goals.counts', jsonEncode(_goalCounts));
    _prefs.setStringList('goals.games', _goalGames.toList());
    _prefs.setStringList('goals.paid', _goalsPaid.toList());
    return done;
  }

  void _saveWallet() {
    _prefs.setInt('pebbles', pebbles);
    _prefs.setInt('lotus', lotus);
    for (final e in Essence.values) {
      _prefs.setInt('essence.${e.name}', essences[e]!);
    }
  }

  void _saveSerenity(DateTime now) {
    _prefs.setInt('serenity', serenity);
    _prefs.setInt('serenityAt', now.millisecondsSinceEpoch);
  }
}

/// La casa de té: sin té, con el té servido esperando, con la visita que ya
/// dejó su ofrenda, o con la ofrenda ya juntada hoy.
enum TeaState { empty, served, visit, visited }

/// Pasos de la guía del comienzo. Cada uno se cumple jugando: la primera
/// partida da para la primera decoración, ponerla lleva a subir de nivel, y
/// cada nivel abre un juego nuevo.
abstract final class Guide {
  static const play = 0, market = 1, buy = 2, place = 3, level2 = 4, tryRain = 5, level3 = 6, decor = 7, done = 8;
}
