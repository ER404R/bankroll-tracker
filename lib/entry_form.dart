import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart';

import 'domain.dart';
import 'repository.dart';
import 'game_label.dart';
import 'players_ref.dart';

class EntryForm extends StatefulWidget {
  final LedgerRepository repo;
  final List<Json> bankrolls, locations, games;
  final Entry? entry;
  final bool live, finishing, embedded;
  final Future<void> Function()? onSaved;
  final Future<void> Function()? onManageGames;
  final Json prefs;
  final List<PlayerRef> players;
  const EntryForm({
    super.key,
    required this.repo,
    required this.bankrolls,
    required this.locations,
    required this.games,
    this.entry,
    this.live = false,
    this.finishing = false,
    this.embedded = false,
    this.onSaved,
    this.onManageGames,
    required this.prefs,
    this.players = const [],
  });
  @override
  State<EntryForm> createState() => _EntryFormState();
}

class _EntryFormState extends State<EntryForm> {
  late Json d;
  final controls = <String, TextEditingController>{};
  final initialMoney = <String, String>{};
  String? error;
  bool saving = false;
  late List<Json> locations, games;
  final moneyFields = [
    'buyIn',
    'cashOut',
    'rebuyCost',
    'expenses',
    'chipExpenses',
    'bounty',
    'stakingSettlement',
    'transfer',
  ];
  // Money-formatted inputs. The staking-others cost/return fields persist
  // under the calc keys (stakingBoughtCost/stakingBoughtReturn) at save
  // time, not through the generic loop — no cost/return pollution on other
  // entry kinds.
  List<String> get amountFields => [...moneyFields, 'cost', 'return'];
  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    d = Map<String, dynamic>.from(
      widget.entry?.data ??
          {
            'id': newId(),
            'kind': kinds.first,
            // Bankrolls load asynchronously; a new entry starts unassigned and
            // is seeded once the list arrives (see didUpdateWidget). Reading
            // `.first` here would throw a StateError on the first frame.
            'bankroll': firstBankroll?['id'],
            'currency': firstBankroll?['currency'],
            'start': now.subtract(const Duration(hours: 1)).toIso8601String(),
            'end': now.toIso8601String(),
            'tableSize': 'Short-Handed',
            'handsPerHour': 25,
            'events': [],
          },
    );
    locations = List.from(widget.locations);
    games = List.from(widget.games);
    // Staking-others: the calc keys (stakingPlayerId / stakingBought* /
    // stakingOpen) are authoritative; the generic keys are legacy fallback
    // only, so editing keeps the stored numbers and precision.
    if (d['kind'] == 'Staking') {
      d['playerId'] = d['stakingPlayerId'] ?? d['playerId'];
      d['cost'] = d['stakingBoughtCost'] ?? d['cost'];
      d['return'] = d['stakingBoughtReturn'] ?? d['return'];
      d['open'] = d['stakingOpen'] ?? d['open'];
    }
    // Being-staked: reconstruct backer rows from a stored share breakdown.
    final buyInForBackers = (d['buyIn'] as num?)?.toInt() ?? 0;
    for (final b in (d['stakingBackers'] as List? ?? const [])) {
      if (b is! Map) continue;
      final shareBp = (b['shareBp'] as num?)?.toInt() ?? 0;
      final amt =
          (b['amount'] as num?)?.toInt() ??
          (buyInForBackers > 0 ? buyInForBackers * shareBp ~/ 10000 : 0);
      backerList.add(
        _BackerDraft(
          playerId: b['playerId']?.toString(),
          amount: TextEditingController(
            text: widget.entry == null ? '' : moneyInput(amt),
          ),
        ),
      );
    }
    rebuyShare = d['stakingRebuyShare'] != false;
    for (final k in [
      ...amountFields,
      'rebuys',
      'breakMinutes',
      'reportedMinutes',
      'soldPercent',
      'placement',
      'players',
      'multiDay',
      'note',
    ]) {
      controls[k] = TextEditingController(
        text: amountFields.contains(k)
            ? widget.entry == null
                  ? ''
                  : moneyInput((d[k] as int?) ?? 0)
            : k == 'reportedMinutes'
            ? d.containsKey('reportedDurationSeconds')
                  ? ((d['reportedDurationSeconds'] as num) / 60).toString()
                  : ''
            : k == 'breakMinutes'
            ? widget.entry == null
                  ? ''
                  : ((d['breakSeconds'] as num? ?? 0) / 60).toString()
            : k == 'soldPercent'
            ? widget.entry == null
                  ? ''
                  : ((d['soldBp'] as num? ?? 0) / 100).toString()
            : d[k]?.toString() ?? '',
      );
    }
    for (final k in amountFields) {
      initialMoney[k] = controls[k]!.text;
    }
    // Same "untouched field keeps the stored value" rule as the money fields:
    // an imported duration is rarely a whole minute and must survive an edit
    // that leaves the field alone.
    initialText['reportedMinutes'] = controls['reportedMinutes']!.text;
  }

  @override
  void didUpdateWidget(covariant EntryForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.locations, widget.locations)) {
      locations = List.from(widget.locations);
    }
    if (!identical(oldWidget.games, widget.games)) {
      games = List.from(widget.games);
      if (widget.entry == null &&
          !games.any((g) => g['id'] == d['game'] && g['hidden'] != true)) {
        d.remove('game');
      }
    }
    // Seed the bankroll/currency of a new entry once the async list arrives.
    // didUpdateWidget is always followed by a build, so no setState is needed.
    if (d['bankroll'] == null) {
      d['bankroll'] = firstBankroll?['id'];
      d['currency'] = firstBankroll?['currency'];
    }
  }

  @override
  void dispose() {
    for (final c in controls.values) {
      c.dispose();
    }
    for (final b in backerList) {
      b.amount.dispose();
    }
    super.dispose();
  }

  static const cyan = Color(0xff49afd0);
  bool stakingExpanded = false;
  final backerList = <_BackerDraft>[];
  bool rebuyShare = true;
  int definitionEpoch = 0;

  /// First bankroll, or null while the list is still loading. The form is
  /// disabled until then so nothing dereferences an empty list.
  Json? get firstBankroll =>
      widget.bankrolls.isEmpty ? null : widget.bankrolls.first;

  /// Text as first shown in the control, used to keep stored values for fields
  /// the user did not touch (see the money fields and reported duration).
  final initialText = <String, String>{};

  Widget labeled(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            label.toUpperCase(),
            style: const TextStyle(color: cyan, fontSize: 11, height: 1.2),
          ),
        ),
        child,
      ],
    ),
  );
  Widget field(
    String key,
    String label, {
    bool text = false,
    ValueChanged<String>? onChanged,
  }) => labeled(
    label,
    TextFormField(
      key: ValueKey(key),
      controller: controls[key],
      style: const TextStyle(fontSize: 14),
      keyboardType: text
          ? TextInputType.multiline
          : const TextInputType.numberWithOptions(decimal: true, signed: true),
      maxLines: text ? 3 : 1,
      onChanged: onChanged,
      autocorrect: widget.prefs['disableAutocorrect'] != true,
      selectAllOnFocus: widget.prefs['selectInput'] == true,
      decoration: InputDecoration(
        hintText: text
            ? null
            : amountFields.contains(key)
            ? '0,00'
            : '0',
      ),
    ),
  );
  Widget dropdown(String label, String key, List<String> values) => labeled(
    label,
    DropdownButtonFormField<String>(
      key: ValueKey(key),
      initialValue: d[key],
      isExpanded: true,
      style: TextStyle(
        fontSize: 14,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xff395563)),
      items: values
          .map(
            (s) => DropdownMenuItem(
              value: s,
              child: Text(key == 'kind' ? entryKindLabel(s) : s),
            ),
          )
          .toList(),
      onChanged: (v) => setState(() {
        d[key] = v;
        if (key == 'kind') {
          d.remove('game');
          definitionEpoch++;
        }
      }),
    ),
  );
  int tryAmount(String text) {
    try {
      return amount(text);
    } catch (_) {
      return 0;
    }
  }

  int buyInValue() => tryAmount(controls['buyIn']?.text ?? '');

  /// Share in basis points derived from a backer amount over the buy-in.
  /// Returns 0 when the buy-in is absent/zero so nothing divides by zero.
  int shareBpFor(int amt) {
    final buyIn = buyInValue();
    return buyIn > 0 ? (amt * 10000 + buyIn ~/ 2) ~/ buyIn : 0;
  }

  Widget playerDropdown(
    String? value,
    ValueChanged<String?> onChanged, {
    Key? key,
  }) {
    // Archived players are no longer offered for selection ("nicht mehr in
    // der Auswahl angeboten"); an already-selected archived player stays
    // visible so editing an old entry still shows who it referenced.
    final selectable = widget.players.where((p) => !p.archived).toList();
    final selectedArchived = value == null
        ? null
        : widget.players
              .where((p) => p.id == value && p.archived)
              .firstOrNull;
    final items = [...selectable, ?selectedArchived];
    return DropdownButtonFormField<String>(
      key: key,
      initialValue: items.any((p) => p.id == value) ? value : null,
      isExpanded: true,
      style: TextStyle(
        fontSize: 14,
        color: Theme.of(context).colorScheme.onSurface,
      ),
      icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xff395563)),
      hint: const Text('Spieler wählen'),
      items: items
          .map(
            (p) => DropdownMenuItem<String>(
              value: p.id,
              child: Text(p.name, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }

  Widget backerRow(_BackerDraft b, int index) {
    final shareBp = shareBpFor(tryAmount(b.amount.text));
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: playerDropdown(
              b.playerId,
              (v) => setState(() => b.playerId = v),
              key: ValueKey('backer-player-$index'),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 96,
            child: TextField(
              key: ValueKey('backer-amount-$index'),
              controller: b.amount,
              style: const TextStyle(fontSize: 14),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(hintText: '0,00'),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 52,
            child: Text(
              '${(shareBp / 100).toStringAsFixed(1)} %',
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          IconButton(
            key: ValueKey('backer-remove-$index'),
            tooltip: 'Backer entfernen',
            icon: const Icon(Icons.close, size: 18),
            color: const Color(0xff395563),
            onPressed: () => setState(() {
              b.amount.dispose();
              backerList.removeAt(index);
            }),
          ),
        ],
      ),
    );
  }

  /// Being-staked panel: per-backer player+amount rows (share derived from the
  /// buy-in), a rebuy-share flag and the combined-share readout.
  Widget beingStaked({bool settlement = false}) {
    final total = backerList.fold<int>(
      0,
      (n, b) => n + shareBpFor(tryAmount(b.amount.text)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.players.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'Lege zuerst Spieler im Players-Tab an; die Backer-Auswahl erscheint dann hier.',
              style: TextStyle(color: Colors.blueGrey, fontSize: 12),
            ),
          ),
        for (var i = 0; i < backerList.length; i++) backerRow(backerList[i], i),
        TextButton.icon(
          key: const ValueKey('backer-add'),
          onPressed: () => setState(
            () => backerList.add(
              _BackerDraft(playerId: null, amount: TextEditingController()),
            ),
          ),
          icon: const Icon(Icons.person_add_alt, size: 18),
          label: const Text('Backer hinzufügen'),
        ),
        // Without a positive buy-in no share can be derived — hide the
        // readout instead of showing a misleading "0,0 %". The save-time
        // guard still refuses backers without a buy-in.
        if (backerList.isNotEmpty && buyInValue() > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Verkaufter Anteil: ${(total / 100).toStringAsFixed(1)} %',
              style: TextStyle(
                fontSize: 13,
                color: total > 10000 ? const Color(0xfff15d6b) : cyan,
              ),
            ),
          ),
        SwitchListTile(
          key: const ValueKey('rebuy-share'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Rebuys/Anteile teilbar'),
          subtitle: const Text(
            'Rebuys folgen demselben Anteil. Aus: ein Rebuy ist komplett eigenes Geld.',
          ),
          value: rebuyShare,
          onChanged: (v) => setState(() => rebuyShare = v),
        ),
        if (settlement) field('stakingSettlement', 'Abrechnung (±)'),
      ],
    );
  }

  Widget pair(Widget a, Widget b) => LayoutBuilder(
    builder: (c, bounds) => bounds.maxWidth < 240
        ? Column(children: [a, b])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          ),
  );
  Future<void> pickTime(String key) async {
    final old = DateTime.parse(d[key]).toLocal();
    if (widget.prefs['wheelPicker'] == true) {
      var chosen = old;
      final accepted = await showModalBottomSheet<bool>(
        context: context,
        builder: (c) => SafeArea(
          child: SizedBox(
            height: 300,
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Abbrechen'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Übernehmen'),
                    ),
                  ],
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    initialDateTime: old,
                    use24hFormat: widget.prefs['timeFormat'] != '12 Stunden',
                    onDateTimeChanged: (v) => chosen = v,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (accepted == true) setState(() => d[key] = chosen.toIso8601String());
      return;
    }

    final day = await showDatePicker(
      context: context,
      initialDate: old,
      firstDate: DateTime(1980),
      lastDate: DateTime(2100),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(old),
    );
    if (time != null) {
      setState(
        () => d[key] = DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
        ).toIso8601String(),
      );
    }
  }

  Widget dateField(String key, String label) => labeled(
    label,
    InkWell(
      onTap: () => pickTime(key),
      borderRadius: BorderRadius.circular(5),
      child: InputDecorator(
        decoration: const InputDecoration(),
        child: Text(
          DateFormat(
            widget.prefs['timeFormat'] == '12 Stunden'
                ? 'dd.MM.yy hh:mm a'
                : 'dd.MM.yy HH:mm',
          ).format(DateTime.parse(d[key]).toLocal()),
          style: const TextStyle(fontSize: 14),
        ),
      ),
    ),
  );
  String definitionLabel(String category, Json item) {
    if (category == 'location') {
      return '${item['name']} (${item['room'] ?? 'Home Game'} • ${item['currency'] ?? d['currency']})';
    }
    return gameDefinitionLabel(item);
  }

  Widget definition(String category, String label, List<Json> definitions) {
    final key = category == 'location' ? 'location' : 'game';
    final available = definitions
        .where(
          (x) =>
              (x['hidden'] != true &&
                  (category != 'game' || gameMatchesSession(x, d['kind']))) ||
              (x['id'] == d[key] &&
                  widget.entry?.s(key) == x['id'] &&
                  widget.entry?.kind == d['kind']),
        )
        .toList();
    return labeled(
      label,
      DropdownButtonFormField<String>(
        key: ValueKey('$key-${available.length}-${d[key]}-$definitionEpoch'),
        initialValue: available.any((x) => x['id'] == d[key]) ? d[key] : null,
        isExpanded: true,
        style: TextStyle(
          fontSize: 14,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xff395563)),
        hint: Text('$label wählen'),
        items: [
          for (final item in available)
            DropdownMenuItem<String>(
              value: item['id'],
              child: Text(
                definitionLabel(category, item),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          DropdownMenuItem(
            value: '__create__',
            child: Text(
              '+ $label erstellen',
              style: const TextStyle(color: cyan),
            ),
          ),
        ],
        onChanged: (v) async {
          if (v == '__create__') {
            setState(() {});
            await addDefinition(category);
            if (mounted) setState(() => definitionEpoch++);
            return;
          }
          setState(() {
            d[key] = v;
            if (category == 'location' && widget.entry == null) {
              final place = definitions.firstWhere((item) => item['id'] == v);
              d['handsPerHour'] = place['room'] == 'Online' ? 75 : 25;
            }
          });
        },
      ),
    );
  }

  Future<void> addDefinition(String category) async {
    final n = TextEditingController();
    String room = 'Home Game';
    final bb = TextEditingController();
    final sb = TextEditingController();
    String? issue;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text(
            category == 'location'
                ? 'Location erstellen'
                : tournamentKind(d['kind'])
                ? 'Turnierspiel erstellen'
                : 'Cash-Game-Spiel erstellen',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: n,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 14),
                if (category == 'location')
                  DropdownButtonFormField<String>(
                    initialValue: room,
                    items: ['Home Game', 'Casino', 'Online', 'Sonstige']
                        .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                        .toList(),
                    onChanged: (v) => room = v!,
                  )
                else ...[
                  if (tournamentKind(d['kind']))
                    const Text(
                      'Blinds optional: Startlevel in Chips, keine Geldeinsätze.',
                    ),
                  TextField(
                    controller: sb,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Small Blind',
                      hintText: defaultSmallBlindHint(bb.text),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: bb,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (_) => update(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Big Blind',
                      hintText: '0,00',
                    ),
                  ),
                ],
                if (issue != null) Text(issue!),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () async {
                try {
                  if (n.text.trim().isEmpty) {
                    throw const FormatException('Name fehlt');
                  }
                  final value = amount(bb.text);
                  if (value < 0 ||
                      (sb.text.trim().isNotEmpty && amount(sb.text) < 0)) {
                    throw const FormatException(
                      'Blind darf nicht negativ sein',
                    );
                  }
                  final item = {
                    'id': newId(),
                    'name': n.text.trim(),
                    'currency': d['currency'],
                    'room': room,
                    if (category == 'game')
                      'gameType': gameTypeForSession(d['kind']),
                    'smallBlindOverride': sb.text.trim().isNotEmpty,
                    'bigBlind': value,
                    'smallBlind': sb.text.trim().isEmpty
                        ? defaultSmallBlind(value)
                        : amount(sb.text),
                    'limit': 'NL',
                    'hidden': false,
                  };
                  await widget.repo.saveDefinition(category, item);
                  setState(() {
                    (category == 'location' ? locations : games).add(item);
                    d[category == 'location' ? 'location' : 'game'] =
                        item['id'];
                  });
                  if (c.mounted) Navigator.pop(c);
                } catch (e) {
                  update(() => issue = e.toString());
                }
              },
              child: const Text('Erstellen'),
            ),
          ],
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 400));
    n.dispose();
    bb.dispose();
    sb.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (!ready) {
      setState(() => error = 'Bankroll wird noch geladen');
      return;
    }
    setState(() => error = null);
    try {
      final entry = Map<String, dynamic>.from(d);
      for (final k in moneyFields) {
        entry[k] = widget.entry != null && controls[k]!.text == initialMoney[k]
            ? (d[k] ?? 0)
            : amount(controls[k]!.text);
      }
      for (final k in ['rebuys', 'placement', 'players']) {
        entry[k] =
            int.tryParse(
              controls[k]!.text.trim().isEmpty ? '0' : controls[k]!.text.trim(),
            ) ??
            (throw FormatException('$k: ganze Zahl erforderlich'));
      }
      final pause = double.tryParse(
        controls['breakMinutes']!.text.trim().isEmpty
            ? '0'
            : controls['breakMinutes']!.text.replaceAll(',', '.'),
      );
      if (pause == null || !pause.isFinite) {
        throw const FormatException('Ungültige Pause');
      }
      entry['breakSeconds'] = (pause * 60).round();
      if (d.containsKey('reportedDurationSeconds')) {
        if (controls['reportedMinutes']!.text == initialText['reportedMinutes']) {
          // Untouched: keep the stored seconds exactly instead of demanding a
          // whole-minute re-entry (imported durations are rarely whole).
          entry['reportedDurationSeconds'] = d['reportedDurationSeconds'];
        } else {
          final minutes = double.tryParse(
            controls['reportedMinutes']!.text.replaceAll(',', '.'),
          );
          if (minutes == null ||
              !minutes.isFinite ||
              minutes < 0 ||
              (minutes * 60) != (minutes * 60).roundToDouble()) {
            throw const FormatException(
              'Gültige Spieldauer in ganzen Minuten angeben',
            );
          }
          entry['reportedDurationSeconds'] = (minutes * 60).round();
        }
      }
      entry['note'] = controls['note']!.text;
      entry['multiDay'] = controls['multiDay']!.text;
      final kind = entry['kind'];
      final isSession = kinds.take(4).contains(kind);
      // Being-staked (tournament): derive soldBp from per-backer shares.
      final tournament = isTournament(kind);
      final buyInVal = (entry['buyIn'] as num?)?.toInt() ?? 0;
      if (tournament && backerList.isNotEmpty) {
        for (final b in backerList) {
          if (b.playerId == null) {
            throw const FormatException(
              'Bitte einen Spieler für jeden Staking-Partner wählen',
            );
          }
        }
        if (buyInVal <= 0) {
          throw const FormatException(
            'Buy-in erforderlich, um Staking-Anteile zu berechnen',
          );
        }
        var total = 0;
        final rows = <Json>[];
        for (final b in backerList) {
          final amt = amount(b.amount.text);
          if (amt < 0) {
            throw const FormatException(
              'Staking-Betrag darf nicht negativ sein',
            );
          }
          final bp = (amt * 10000 + buyInVal ~/ 2) ~/ buyInVal;
          total += bp;
          rows.add({'playerId': b.playerId, 'shareBp': bp, 'amount': amt});
        }
        if (total > 10000) {
          throw const FormatException(
            'Die Summe der Staking-Anteile darf 100 % des Buy-ins nicht überschreiten',
          );
        }
        entry['stakingBackers'] = rows;
        entry['soldBp'] = total;
        entry['stakingRebuyShare'] = rebuyShare;
      } else {
        entry.remove('stakingBackers');
        // When the edited entry derived its share from backers, removing all
        // backer rows must zero the share — otherwise a stale soldBp keeps
        // splitting profit/ROI/balance with no visible backers. Legacy entries
        // with an explicit stored soldBp (no backers) keep it.
        final hadBackers =
            (widget.entry?.data['stakingBackers'] as List? ?? const []).isNotEmpty;
        entry['soldBp'] = hadBackers ? 0 : (widget.entry?.n('soldBp') ?? 0);
        if (tournament) entry['stakingRebuyShare'] = rebuyShare;
      }
      if (kind == 'Staking') {
        if (widget.players.isNotEmpty &&
            (d['playerId'] as String? ?? '').isEmpty) {
          throw const FormatException('Bitte einen Spieler wählen');
        }
        // Calc keys per docs/STAKING_CONTRACT.md §1. An untouched cost/return
        // control keeps the stored value: the 2-decimal seed text would
        // otherwise round away historical 4-decimal precision.
        entry['stakingPlayerId'] = d['playerId'];
        entry['stakingBoughtCost'] =
            widget.entry != null && controls['cost']!.text == initialMoney['cost']
            ? (d['cost'] ?? 0)
            : amount(controls['cost']!.text);
        entry['stakingBoughtReturn'] =
            widget.entry != null &&
                controls['return']!.text == initialMoney['return']
            ? (d['return'] ?? 0)
            : amount(controls['return']!.text);
        entry['stakingOpen'] = d['open'] == true;
      }
      // Stale seed keys never leak into a saved payload of any kind (e.g.
      // after switching the Art away from Staking).
      entry.remove('playerId');
      entry.remove('cost');
      entry.remove('return');
      entry.remove('open');
      if ((kind == 'Einzahlung' || kind == 'Auszahlung') &&
          entry['transfer'] <= 0) {
        throw const FormatException('Bitte einen positiven Betrag eingeben');
      }
      if (isSession && entry['location'] == null) {
        throw const FormatException('Bitte Location wählen oder erstellen');
      }
      if (isSession && entry['game'] == null) {
        throw const FormatException('Bitte Spiel wählen oder erstellen');
      }
      final bankroll = widget.bankrolls.firstWhere(
        (b) => b['id'] == entry['bankroll'],
      );
      entry['currency'] = bankroll['currency'];
      if (isSession &&
          widget.entry == null &&
          games.firstWhere((g) => g['id'] == entry['game'])['hidden'] == true) {
        throw const FormatException('Bitte ein aktives Spiel wählen');
      }
      if (isSession) {
        final location = locations.firstWhere(
          (l) => l['id'] == entry['location'],
        );
        if (location['currency'] != entry['currency']) {
          throw const FormatException(
            'Location und Bankroll benötigen dieselbe Währung',
          );
        }
        final sameGame =
            widget.entry != null && entry['game'] == widget.entry!.s('game');
        final selectedGame = games.firstWhere((g) => g['id'] == entry['game']);
        final unchangedLegacy = sameGame && entry['kind'] == widget.entry!.kind;
        if (!unchangedLegacy &&
            !gameMatchesSession(selectedGame, entry['kind'])) {
          throw const FormatException(
            'Bitte ein zur Sessionart passendes Spiel wählen',
          );
        }
        if (!sameGame || !entry.containsKey('bigBlind')) {
          entry['bigBlind'] = selectedGame['bigBlind'] ?? 0;
        }
        if (!sameGame || !entry.containsKey('smallBlind')) {
          entry['smallBlind'] =
              selectedGame['smallBlind'] ??
              defaultSmallBlind(entry['bigBlind'] as int);
        }
      }
      if (kind == kinds[5] && entry['expenses'] < 0) {
        throw const FormatException('Kosten positiv erfassen');
      }
      if (widget.live) {
        final now = DateTime.now().toIso8601String();
        entry['start'] = now;
        entry['end'] = now;
        entry['breakSeconds'] = 0;
        entry['events'] = [];
      }
      final start = DateTime.parse(entry['start']),
          end = DateTime.parse(entry['end']);
      entry['startOffsetMinutes'] =
          widget.entry != null && start.isAtSameMomentAs(widget.entry!.start)
          ? widget.entry!.data['startOffsetMinutes'] ??
                start.timeZoneOffset.inMinutes
          : start.timeZoneOffset.inMinutes;
      entry['endOffsetMinutes'] =
          !widget.finishing &&
              widget.entry != null &&
              end.isAtSameMomentAs(widget.entry!.end)
          ? widget.entry!.data['endOffsetMinutes'] ??
                end.timeZoneOffset.inMinutes
          : end.timeZoneOffset.inMinutes;
      entry['start'] = start.toUtc().toIso8601String();
      entry['end'] = end.toUtc().toIso8601String();
      Entry(entry).validate();
      setState(() => saving = true);
      if (widget.live) {
        await widget.repo.startLive(Entry(entry));
      } else if (widget.finishing) {
        await widget.repo.finishLive(Entry(entry));
      } else {
        await widget.repo.saveEntry(Entry(entry));
      }
      if (widget.onSaved != null) await widget.onSaved!();
      if (mounted && !widget.embedded) Navigator.pop(context);
    } catch (e) {
      setState(() {
        error = e.toString();
        saving = false;
      });
    }
  }

  /// At least one bankroll must be loaded before the form is usable; a new
  /// entry cannot be attached to a missing bankroll.
  bool get ready => widget.bankrolls.isNotEmpty;

  Widget loadingState() => const Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Text(
        'Bankroll wird geladen …',
        style: TextStyle(color: Colors.blueGrey),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final kind = d['kind'];
    final session = kinds.take(4).contains(kind);
    final tournament = kinds.sublist(1, 3).contains(kind);
    return Theme(
      data: Theme.of(context).copyWith(
        inputDecorationTheme: Theme.of(context).inputDecorationTheme.copyWith(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 6,
            vertical: 8,
          ),
          isDense: true,
        ),
      ),
      child: Scaffold(
        appBar: widget.embedded
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                title: Text(
                  widget.live
                      ? 'Live Session konfigurieren'
                      : widget.finishing
                      ? 'Session abschließen'
                      : widget.entry == null
                      ? 'Eintrag hinzufügen'
                      : 'Eintrag bearbeiten',
                ),
                actions: [
                  IconButton(
                    tooltip: 'Abbrechen',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close, size: 30),
                  ),
                ],
              ),
        floatingActionButton: widget.embedded
            ? null
            : FloatingActionButton.extended(
                onPressed: saving || !ready ? null : save,
                backgroundColor: cyan,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: const StadiumBorder(),
                icon: Icon(widget.live ? Icons.play_arrow : Icons.check),
                label: Text(
                  saving
                      ? 'Wird gespeichert …'
                      : widget.live
                      ? 'Start'
                      : 'Speichern',
                ),
              ),
        body: !ready
            ? loadingState()
            : SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(10, 20, 10, 100),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        error!,
                        key: const ValueKey('formError'),
                        style: const TextStyle(
                          color: Colors.redAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  pair(
                    dropdown(
                      'Art',
                      'kind',
                      widget.live
                          ? {
                              ...liveKinds,
                              if (widget.entry != null) kind as String,
                            }.toList()
                          : {
                              ...entryKinds,
                              if (widget.entry != null) kind as String,
                            }.toList(),
                    ),
                    session
                        ? dropdown('Tischgröße', 'tableSize', [
                            'Heads-Up',
                            'Short-Handed',
                            'Full-Ring',
                          ])
                        : const SizedBox(),
                  ),
                  if (!widget.live)
                    pair(dateField('start', 'Start'), dateField('end', 'Ende')),
                  if (session) ...[
                    definition('location', 'Location', locations),
                    definition('game', 'Spiel', games),
                    if (widget.onManageGames != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: () async {
                            await widget.onManageGames!();
                            final updatedGames = await widget.repo.definitions(
                              'game',
                            );
                            if (!mounted) return;
                            setState(() {
                              games = updatedGames;
                              if (widget.entry == null &&
                                  !games.any(
                                    (g) =>
                                        g['id'] == d['game'] &&
                                        g['hidden'] != true,
                                  )) {
                                d.remove('game');
                              }
                              definitionEpoch++;
                            });
                          },
                          icon: const Icon(Icons.tune, size: 16),
                          label: const Text('Spiele verwalten'),
                        ),
                      ),
                    if (widget.live)
                      field('buyIn', 'Buy-in')
                    else
                      pair(
                        field('buyIn', 'Buy-in'),
                        field('cashOut', 'Cash-out'),
                      ),
                    if (widget.live && tournament)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: beingStaked(),
                      ),
                    if (!widget.live) ...[
                      pair(
                        field('rebuys', 'Anzahl an Rebuys'),
                        field('rebuyCost', 'Rebuy Kosten'),
                      ),
                      pair(
                        field('expenses', 'Ausgaben'),
                        field('chipExpenses', 'Ausgaben in Chips'),
                      ),
                      if (d.containsKey('reportedDurationSeconds')) ...[
                        field(
                          'reportedMinutes',
                          'Spieldauer laut Quelle (Minuten)',
                        ),
                        const Text(
                          'Diese Dauer wird für Berichte verwendet. Pausenereignisse sind nicht bekannt und werden nicht erfunden.',
                        ),
                      ] else
                        field('breakMinutes', 'Pause in Minuten'),
                      if (tournament) ...[
                        pair(
                          field('placement', 'Platzierung'),
                          field('players', 'Anzahl Spieler'),
                        ),
                        field('bounty', 'Bounty Gewinne'),
                        if (kind == kinds[2])
                          field(
                            'multiDay',
                            'Mehrtages-Verknüpfung / Event-ID',
                            text: true,
                          ),
                        // Being-staked is tournament-only per the staking
                        // contract, matching the live-path gate above.
                        labeled(
                          'Staking',
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(5),
                              ),
                              side: const BorderSide(color: Color(0xff395563)),
                              foregroundColor: Theme.of(context)
                                  .colorScheme
                                  .onSurface,
                            ),
                            onPressed: () => setState(
                              () => stakingExpanded = !stakingExpanded,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    stakingExpanded
                                        ? 'Anteile und Abrechnung'
                                        : ((d['stakingBackers'] is List &&
                                                  (d['stakingBackers'] as List)
                                                      .isNotEmpty) ||
                                              ['soldBp', 'stakingSettlement'].any(
                                                (k) => (d[k] as num? ?? 0) != 0,
                                              ))
                                        ? 'Staking-Anteile / Abrechnung vorhanden'
                                        : 'Niemand hat mich gebacket',
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                ),
                                Icon(
                                  stakingExpanded
                                      ? Icons.keyboard_arrow_up
                                      : Icons.keyboard_arrow_down,
                                  color: const Color(0xff395563),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (stakingExpanded) beingStaked(settlement: true),
                      ],
                    ],
                  ],
                  if (kind == kinds[4]) field('cashOut', 'Betrag (Bestand)'),
                  if (kind == kinds[5]) field('expenses', 'Kosten Betrag'),
                  if (kind == 'Staking') ...[
                    labeled(
                      'Spieler',
                      playerDropdown(
                        d['playerId'] as String?,
                        (v) => setState(() => d['playerId'] = v),
                        key: const ValueKey('staking-player'),
                      ),
                    ),
                    pair(
                      field(
                        'cost',
                        'Einsatz (ich gebe)',
                        onChanged: (_) => setState(() {}),
                      ),
                      field(
                        'return',
                        'Auszahlung (ich erhalte)',
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    SwitchListTile(
                      key: const ValueKey('staking-open'),
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Offen / Ergebnis offen'),
                      subtitle: const Text(
                        'Das Ergebnis steht noch aus; der Einsatz kann vorläufig fehlen.',
                      ),
                      value: d['open'] == true,
                      onChanged: (v) => setState(() => d['open'] = v),
                    ),
                    Builder(
                      builder: (c) {
                        final net =
                            tryAmount(controls['return']!.text) -
                            tryAmount(controls['cost']!.text) +
                            // Net = return − cost (+ settlement if present),
                            // matching stakingNet() in staking.dart.
                            ((d['stakingSettlement'] as num?)?.toInt() ?? 0);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            'Netto = Auszahlung − Einsatz: ${moneyInput(net)}',
                            key: const ValueKey('staking-net'),
                            style: TextStyle(
                              fontSize: 13,
                              color: net < 0
                                  ? const Color(0xfff15d6b)
                                  : net > 0
                                  ? const Color(0xff21da16)
                                  : cyan,
                            ),
                          ),
                        );
                      },
                    ),
                    const Text(
                      'Ändert nur den Saldo; zählt nicht als selbst gespielte Session (keine Stunden/ROI).',
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (isTransfer(kind)) ...[
                    field(
                      'transfer',
                      kind == kinds[6] ? 'Betrag (±)' : 'Betrag',
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        kind == kinds[6]
                            ? 'Einzahlung mit Plus-, Auszahlung mit Minuszeichen. Beide ändern keine Pokerstatistik.'
                            : 'Betrag positiv eingeben. Die gewählte Art bestimmt die Richtung; Pokerstatistiken bleiben unverändert.',
                      ),
                    ),
                  ],
                  if (!widget.embedded)
                    field('note', 'Session Notiz', text: true),
                  if (session && !widget.embedded)
                    const Text(
                      'Tags und Fotos folgen in einer späteren Version.',
                      style: TextStyle(color: Colors.blueGrey),
                    ),
                  if (widget.embedded)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                      child: OutlinedButton.icon(
                        key: const ValueKey('inline-start'),
                        onPressed: saving || !ready ? null : save,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: cyan,
                          side: const BorderSide(color: cyan, width: 2),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        icon: const Icon(Icons.monitor_heart_outlined),
                        label: Text(saving ? 'Wird gestartet …' : 'START'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One editable backer row in the being-staked panel. The amount is a raw
/// money string; the share in basis points is derived from the buy-in at save.
class _BackerDraft {
  String? playerId;
  final TextEditingController amount;
  _BackerDraft({required this.playerId, required this.amount});
}
