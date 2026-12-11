import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'ai_settings.dart';
import 'api.dart';
import 'models.dart';
import 'updater.dart';
import 'version.dart';

class AppState extends ChangeNotifier {
  final LotteryApi _api = LotteryApi();

  final Map<String, List<Draw>> _draws = {'ssq': [], 'dlt': []};
  List<Ticket> _tickets = [];
  DateTime? _lastSync;
  bool _ready = false;
  bool _syncing = false;
  String? _syncError;
  String? _lastSyncMessage;
  bool _historyBusy = false;
  String? _historyMessage;
  int _historyDone = 0;
  int _historyTotal = 0;

  File? _file;
  File? _settingsFile;
  AiConfig _ai = const AiConfig();
  String _themeMode = 'system';

  // ---- 更新检测 ----
  String _appVersion = kAppVersionFallback;
  bool _autoUpdateCheck = true;
  DateTime? _lastUpdateCheck;
  String _dismissedUpdate = '';
  UpdateInfo? _update;
  bool _checkingUpdate = false;
  String? _updateError;
  String? _updateSource;

  String get appVersion => _appVersion;
  bool get autoUpdateCheck => _autoUpdateCheck;
  DateTime? get lastUpdateCheck => _lastUpdateCheck;
  UpdateInfo? get update => _update;
  bool get checkingUpdate => _checkingUpdate;
  String? get updateError => _updateError;
  String? get updateSource => _updateSource;

  /// 有比当前版本新的发布，且用户没有对这一版点过「稍后」。
  UpdateInfo? get pendingUpdate {
    final u = _update;
    if (u == null) return null;
    if (compareVersions(u.version, _appVersion) <= 0) return null;
    if (u.version == _dismissedUpdate) return null;
    return u;
  }

  AiConfig get ai => _ai;

  /// 'system' | 'light' | 'dark'
  String get themeMode => _themeMode;

  bool get ready => _ready;
  bool get syncing => _syncing;
  String? get syncError => _syncError;
  String? get lastSyncMessage => _lastSyncMessage;
  DateTime? get lastSync => _lastSync;
  bool get historyBusy => _historyBusy;
  String? get historyMessage => _historyMessage;
  int get historyDone => _historyDone;
  int get historyTotal => _historyTotal;

  int historyCount(String game) => _draws[game]?.length ?? 0;

  /// 本地最早一期，用来判断回测能跑多少期。
  String oldestIssue(String game) {
    final list = _draws[game];
    if (list == null || list.isEmpty) return '';
    return list.last.issue;
  }

  List<Ticket> get tickets => List.unmodifiable(_tickets);

  Draw? latestDraw(String game) {
    final list = _draws[game];
    if (list == null || list.isEmpty) return null;
    return list.first;
  }

  List<Draw> drawsOf(String game, {int limit = 30}) =>
      _draws[game]?.take(limit).toList() ?? const [];

  /// 期号 -> 开奖，避免每帧对每张票线性扫描几千期。
  final Map<String, Map<String, Draw>> _drawIndex = {'ssq': {}, 'dlt': {}};

  void _reindex() {
    for (final entry in _draws.entries) {
      _drawIndex[entry.key] = {for (final d in entry.value) d.issue: d};
    }
  }

  Draw? drawForTicket(Ticket ticket) => _drawIndex[ticket.game]?[ticket.issue];

  TicketResult resultOf(Ticket ticket) => evaluate(ticket, drawForTicket(ticket));

  String suggestedIssue(GameConfig game) {
    final latest = latestDraw(game.key);
    if (latest == null) return '';
    return nextIssue(game, latest.issue);
  }

  /// 账本读取失败时置位：备份原文件，并停止一切写入，避免把空账本覆盖上去。
  bool _ledgerBroken = false;
  String? get loadError => _loadError;
  String? _loadError;

  Future<void> init() async {
    Directory dir;
    try {
      dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) await dir.create(recursive: true);
    } catch (err) {
      debugPrint('无法访问数据目录: $err');
      _loadError = '无法访问应用数据目录，本次不会保存任何改动';
      _ledgerBroken = true;
      _ready = true;
      notifyListeners();
      return;
    }
    _file = File('${dir.path}/ledger.json');
    _settingsFile = File('${dir.path}/settings.json');

    // 设置与账本分别解析：settings.json 坏了绝不能连累账本。
    try {
      if (await _settingsFile!.exists()) {
        final raw = jsonDecode(await _settingsFile!.readAsString());
        if (raw is Map) {
          // 旧格式：整个文件就是 AiConfig。
          _ai = AiConfig.fromJson(raw['ai'] is Map
              ? Map<String, dynamic>.from(raw['ai'] as Map)
              : Map<String, dynamic>.from(raw));
          final mode = raw['themeMode'];
          if (mode is String && const ['system', 'light', 'dark'].contains(mode)) _themeMode = mode;
          if (raw['autoUpdateCheck'] is bool) _autoUpdateCheck = raw['autoUpdateCheck'] as bool;
          if (raw['dismissedUpdate'] is String) _dismissedUpdate = raw['dismissedUpdate'] as String;
          final checked = raw['lastUpdateCheck'];
          if (checked is String) _lastUpdateCheck = DateTime.tryParse(checked)?.toLocal();
        }
      }
    } catch (err) {
      debugPrint('读取设置失败: $err');
    }

    try {
      if (await _file!.exists()) {
        final raw = jsonDecode(await _file!.readAsString());
        if (raw is! Map) throw const FormatException('账本格式不是对象');
        _tickets = [
          for (final t in (raw['tickets'] as List? ?? const []))
            if (t is Map<String, dynamic>) Ticket.fromJson(t),
        ];
        final draws = raw['draws'];
        if (draws is Map) {
          for (final game in _draws.keys) {
            final bucket = draws[game];
            if (bucket is Map) {
              final list = [
                for (final d in bucket.values)
                  if (d is Map<String, dynamic>) Draw.fromJson(d),
              ];
              list.sort((a, b) => b.issue.compareTo(a.issue));
              _draws[game] = list;
            }
          }
        }
        final last = raw['lastSync'];
        if (last is String) _lastSync = DateTime.tryParse(last)?.toLocal();
      }
    } catch (err) {
      debugPrint('读取账本失败: $err');
      _ledgerBroken = true;
      _loadError = '账本文件损坏，已备份为 ledger.json.bak，本次运行不会覆盖它';
      try {
        await _file!.rename('${_file!.path}.bak');
      } catch (e) {
        debugPrint('备份损坏账本失败: $e');
      }
    }
    _reindex();
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) _appVersion = normalizeVersion(info.version);
    } catch (err) {
      debugPrint('读取版本失败: $err');
    }
    _ready = true;
    notifyListeners();
    unawaited(sync(force: false, silent: true));
    if (_autoUpdateCheck) unawaited(checkUpdate(silent: true));
  }

  Future<void> saveAi(AiConfig config) async {
    _ai = config;
    notifyListeners();
    await _persistSettings();
  }

  Future<void> setThemeMode(String mode) async {
    if (!const ['system', 'light', 'dark'].contains(mode) || mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    await _persistSettings();
  }

  /// 仅供测试注入检查结果。
  @visibleForTesting
  void debugSetUpdate(UpdateInfo? info) {
    _update = info;
    notifyListeners();
  }

  Future<void> setAutoUpdateCheck(bool value) async {
    if (_autoUpdateCheck == value) return;
    _autoUpdateCheck = value;
    notifyListeners();
    await _persistSettings();
    if (value) unawaited(checkUpdate(silent: true));
  }

  /// silent=true 用于启动时的自动检查：24 小时内不重复请求，失败不打扰用户。
  Future<void> checkUpdate({bool silent = false}) async {
    if (_checkingUpdate) return;
    if (silent) {
      final last = _lastUpdateCheck;
      if (last != null && DateTime.now().difference(last) < const Duration(hours: 24)) return;
    }
    _checkingUpdate = true;
    _updateError = null;
    notifyListeners();
    final result = await fetchLatestRelease();
    _checkingUpdate = false;
    _lastUpdateCheck = DateTime.now();
    _updateSource = result.source;
    if (result.ok) {
      _update = result.latest;
    } else {
      _updateError = result.error ?? '检查失败';
    }
    notifyListeners();
    await _persistSettings();
  }

  /// 「稍后再说」：这一版不再自动弹，手动检查仍能看到。
  Future<void> dismissUpdate(String version) async {
    _dismissedUpdate = version;
    notifyListeners();
    await _persistSettings();
  }

  Future<void> _writeChain = Future.value();

  /// 把写盘排成队，避免两次并发保存抢同一个 .tmp 文件。
  Future<void> _enqueue(Future<void> Function() job) {
    final next = _writeChain.then((_) => job());
    _writeChain = next.catchError((_) {});
    return next;
  }

  Future<void> _persistSettings() async {
    final file = _settingsFile;
    if (file == null) return;
    final body = jsonEncode({
      'ai': _ai.toJson(),
      'themeMode': _themeMode,
      'autoUpdateCheck': _autoUpdateCheck,
      'dismissedUpdate': _dismissedUpdate,
      'lastUpdateCheck': _lastUpdateCheck?.toUtc().toIso8601String(),
    });
    await _enqueue(() async {
      try {
        await file.writeAsString(body, flush: true);
      } catch (err) {
        debugPrint('保存设置失败: $err');
      }
    });
  }

  Future<void> _persist() async {
    final file = _file;
    if (file == null || _ledgerBroken) return;
    final payload = {
      'version': 1,
      'tickets': _tickets.map((t) => t.toJson()).toList(),
      'draws': {
        for (final entry in _draws.entries)
          entry.key: {for (final d in entry.value) d.issue: d.toJson()},
      },
      'lastSync': _lastSync?.toUtc().toIso8601String(),
    };
    final body = jsonEncode(payload);
    await _enqueue(() async {
      try {
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(body, flush: true);
        await tmp.rename(file.path);
      } catch (err) {
        debugPrint('保存失败: $err');
      }
    });
  }

  Future<void> sync({bool force = false, bool silent = false}) async {
    if (_syncing) return;
    final stale = _lastSync == null || DateTime.now().difference(_lastSync!) > const Duration(minutes: 10);
    if (!force && !stale) return;
    _syncing = true;
    _syncError = null;
    if (!silent) notifyListeners();

    final errors = <String, String?>{};
    final added = <String, int>{};
    final updated = <String, int>{};
    var anyOk = false;

    for (final game in GameConfig.all) {
      try {
        final fetched = await _api.fetch(game.key);
        final byIssue = {for (final d in _draws[game.key] ?? <Draw>[]) d.issue: d};
        var a = 0;
        var u = 0;
        for (final d in fetched) {
          if (byIssue.containsKey(d.issue)) {
            u++;
          } else {
            a++;
          }
          byIssue[d.issue] = d;
        }
        final list = byIssue.values.toList()..sort((x, y) => y.issue.compareTo(x.issue));
        _draws[game.key] = list.take(3000).toList();
        _reindex();
        added[game.key] = a;
        updated[game.key] = u;
        anyOk = true;
      } catch (err) {
        errors[game.key] = err.toString().replaceFirst('Exception: ', '');
      }
    }

    if (anyOk) _lastSync = DateTime.now();
    final report = SyncReport(errors: errors, added: added, updated: updated, at: DateTime.now());
    _syncError = errors.isEmpty ? null : report.summary;
    _lastSyncMessage = report.summary;
    _syncing = false;
    await _persist();
    notifyListeners();
  }

  /// 拉更长的历史（回测和统计用）。不影响已有票据。
  Future<void> loadHistory({int periods = 500}) async {
    if (_historyBusy || _syncing) return;
    final pages = (periods / 100).ceil().clamp(1, 30);
    _historyBusy = true;
    _historyMessage = null;
    _historyDone = 0;
    _historyTotal = pages * 100 * GameConfig.all.length;
    notifyListeners();

    final added = <String, int>{};
    final errors = <String>[];
    for (final game in GameConfig.all) {
      final base = _historyDone;
      try {
        final fetched = await _api.fetch(
          game.key,
          pageSize: 100,
          pages: pages,
          onProgress: (done, _) {
            _historyDone = base + done;
            notifyListeners();
          },
        );
        final byIssue = {for (final d in _draws[game.key] ?? <Draw>[]) d.issue: d};
        var a = 0;
        for (final d in fetched) {
          if (!byIssue.containsKey(d.issue)) a++;
          byIssue[d.issue] = d;
        }
        final list = byIssue.values.toList()..sort((x, y) => y.issue.compareTo(x.issue));
        _draws[game.key] = list.take(3000).toList();
        _reindex();
        added[game.key] = a;
      } catch (err) {
        errors.add('${game.name}：${err.toString().replaceFirst('Exception: ', '')}');
      }
      _historyDone = base + pages * 100;
      notifyListeners();
    }

    _historyBusy = false;
    _historyMessage = errors.isNotEmpty
        ? errors.join('；')
        : GameConfig.all.map((g) => '${g.name} +${added[g.key] ?? 0} 期').join('，');
    if (added.isNotEmpty) _lastSync = DateTime.now();
    await _persist();
    notifyListeners();
  }

  Ticket? findTicket(String id) {
    for (final t in _tickets) {
      if (t.id == id) return t;
    }
    return null;
  }

  Future<String?> addTicket(Ticket ticket) async {
    if (_tickets.any((t) => t.signature == ticket.signature)) {
      return '已经记录了一张完全相同的彩票';
    }
    _tickets = [..._tickets, ticket];
    await _persist();
    notifyListeners();
    return null;
  }

  Future<String?> updateTicket(Ticket ticket) async {
    if (_tickets.any((t) => t.id != ticket.id && t.signature == ticket.signature)) {
      return '与另一张彩票重复';
    }
    _tickets = [for (final t in _tickets) t.id == ticket.id ? ticket : t];
    await _persist();
    notifyListeners();
    return null;
  }

  Future<void> deleteTicket(String id) async {
    _tickets = _tickets.where((t) => t.id != id).toList();
    await _persist();
    notifyListeners();
  }

  Future<void> toggleClaimed(Ticket ticket) async {
    final updated = Ticket(
      id: ticket.id,
      game: ticket.game,
      issue: ticket.issue,
      rows: ticket.rows,
      multiplier: ticket.multiplier,
      append: ticket.append,
      buyDate: ticket.buyDate,
      note: ticket.note,
      claimed: !ticket.claimed,
      createdAt: ticket.createdAt,
      updatedAt: DateTime.now().toIso8601String(),
    );
    await updateTicket(updated);
  }

  Future<ImportReport> importTickets(List<dynamic> incoming) async {
    final invalid = <String>[];
    final seen = _tickets.map((t) => t.signature).toSet();
    var imported = 0;
    var duplicate = 0;
    final additions = <Ticket>[];
    for (var i = 0; i < incoming.length; i++) {
      try {
        final ticket = normalizeTicket(incoming[i]);
        if (seen.contains(ticket.signature)) {
          duplicate++;
          continue;
        }
        seen.add(ticket.signature);
        additions.add(ticket);
        imported++;
      } catch (err) {
        invalid.add('第 ${i + 1} 行：${err.toString().replaceFirst('Exception: ', '')}');
      }
    }
    if (additions.isNotEmpty) {
      _tickets = [..._tickets, ...additions];
      await _persist();
      notifyListeners();
    }
    return ImportReport(imported: imported, duplicate: duplicate, invalid: invalid);
  }

  Future<void> clearTickets() async {
    _tickets = [];
    await _persist();
    notifyListeners();
  }

  /// 导入完整备份：票据 + 开奖缓存。坏条目跳过，不让整份备份失败。
  Future<void> importBackup(Map<String, dynamic> data) async {
    final tickets = data['tickets'];
    if (tickets is List) await importTickets(tickets);
    final draws = data['draws'];
    if (draws is! Map) return;
    for (final game in _draws.keys) {
      final bucket = draws[game];
      if (bucket is! Map) continue;
      final byIssue = {for (final d in _draws[game] ?? const <Draw>[]) d.issue: d};
      for (final d in bucket.values) {
        if (d is! Map<String, dynamic>) continue;
        try {
          final draw = Draw.fromJson(d);
          if (draw.issue.isEmpty || draw.front.isEmpty) continue;
          byIssue[draw.issue] = draw;
        } catch (err) {
          debugPrint('跳过坏开奖记录: $err');
        }
      }
      final list = byIssue.values.toList()..sort((a, b) => b.issue.compareTo(a.issue));
      _draws[game] = list.take(3000).toList();
    }
    _reindex();
    await _persist();
    notifyListeners();
  }

  Summary get summary => Summary.from(_tickets, resultOf);
}

class Summary {
  final int invested;
  final int winnings;
  final int pendingCost;
  final int ticketCount;
  final int wonCount;
  final int pendingCount;
  final Map<int, int> levelCounts;

  const Summary({
    required this.invested,
    required this.winnings,
    required this.pendingCost,
    required this.ticketCount,
    required this.wonCount,
    required this.pendingCount,
    required this.levelCounts,
  });

  int get net => winnings - invested;
  double get roi => invested == 0 ? 0 : winnings / invested;
  int get drawnCount => ticketCount - pendingCount;
  double get hitRate => drawnCount <= 0 ? 0 : wonCount / drawnCount;

  factory Summary.from(List<Ticket> tickets, TicketResult Function(Ticket) resultOf) {
    var invested = 0;
    var winnings = 0;
    var pendingCost = 0;
    var won = 0;
    var pending = 0;
    final levels = <int, int>{};
    for (final t in tickets) {
      invested += t.cost;
      final r = resultOf(t);
      if (r.pending) {
        pending++;
        pendingCost += t.cost;
      } else if (r.won) {
        won++;
        winnings += r.totalAmount;
        levels[r.bestLevel] = (levels[r.bestLevel] ?? 0) + 1;
      }
    }
    return Summary(
      invested: invested,
      winnings: winnings,
      pendingCost: pendingCost,
      ticketCount: tickets.length,
      wonCount: won,
      pendingCount: pending,
      levelCounts: levels,
    );
  }
}

class ImportReport {
  final int imported;
  final int duplicate;
  final List<String> invalid;

  const ImportReport({required this.imported, required this.duplicate, required this.invalid});

  String get message {
    final parts = <String>['导入 $imported 张'];
    if (duplicate > 0) parts.add('跳过重复 $duplicate 张');
    if (invalid.isNotEmpty) parts.add('${invalid.length} 张格式有误');
    return parts.join('，');
  }
}

/// 校验并补全一张票据。抛 [Exception] 表示数据不合法。
Ticket normalizeTicket(dynamic raw) {
  if (raw is! Map) throw Exception('数据格式不正确');
  final gameKey = '${raw['game'] ?? 'ssq'}';
  final game = GameConfig.of(gameKey);
  final issue = '${raw['issue'] ?? ''}'.trim();
  if (!RegExp(r'^\d{5,7}$').hasMatch(issue)) throw Exception('期号应为 5-7 位数字');

  final rawRows = raw['rows'];
  if (rawRows is! List || rawRows.isEmpty) throw Exception('至少需要一注号码');
  if (rawRows.length > 20) throw Exception('一张彩票最多 20 注');

  final rows = <BetRow>[];
  for (final r in rawRows) {
    if (r is! Map) throw Exception('号码格式不正确');
    final front = [for (final v in (r['front'] as List? ?? const [])) _asInt(v)];
    final back = [for (final v in (r['back'] as List? ?? const [])) _asInt(v)];
    rows.add(BetRow(front: front.toSet().toList()..sort(), back: back.toSet().toList()..sort()));
  }
  for (final r in rows) {
    if (r.front.length < game.frontPick || r.front.length > game.frontMax) {
      throw Exception('${game.frontLabel}号码数量应为 ${game.frontPick}-${game.frontMax} 个');
    }
    if (r.back.length < game.backPick || r.back.length > game.backMax) {
      throw Exception('${game.backLabel}号码数量应为 ${game.backPick}-${game.backMax} 个');
    }
    if (r.front.any((v) => v < 1 || v > game.frontMax)) throw Exception('${game.frontLabel}号码超出范围');
    if (r.back.any((v) => v < 1 || v > game.backMax)) throw Exception('${game.backLabel}号码超出范围');
  }

  final multiplier = _asInt(raw['multiplier'] ?? 1);
  if (multiplier < 1 || multiplier > 99) throw Exception('倍数应为 1-99');

  final now = DateTime.now().toIso8601String();
  return Ticket(
    id: '${raw['id'] ?? ''}'.isNotEmpty ? '${raw['id']}' : _newId(),
    game: game.key,
    issue: issue,
    rows: rows,
    multiplier: multiplier,
    append: game.hasAppend && raw['append'] == true,
    buyDate: raw['buyDate']?.toString(),
    note: '${raw['note'] ?? ''}'.trim(),
    claimed: raw['claimed'] == true,
    createdAt: raw['createdAt']?.toString().isNotEmpty == true ? '${raw['createdAt']}' : now,
    updatedAt: now,
  );
}

int _asInt(dynamic value) {
  if (value is num) return value.round();
  final parsed = int.tryParse('$value'.trim());
  if (parsed == null) throw Exception('数字格式不正确');
  return parsed;
}

String _newId() {
  final now = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final rand = DateTime.now().hashCode.toRadixString(36);
  return '$now$rand';
}
