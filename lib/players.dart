import 'package:flutter/material.dart';

import 'repository.dart';

/// Reusable player selection: pick an existing player or quickly create one.
///
/// Self-contained — it loads active players from [LedgerRepository] itself —
/// so entry forms and the staking stage can embed it directly or use the
/// one-shot [select] helper.
class PlayerPicker extends StatefulWidget {
  final LedgerRepository repo;
  final void Function(Player player) onSelected;
  final String? selectedId;
  final String label;
  const PlayerPicker({
    super.key,
    required this.repo,
    required this.onSelected,
    this.selectedId,
    this.label = 'Spieler',
  });

  /// Show the picker in a bottom sheet; returns the chosen player or null.
  static Future<Player?> select(
    BuildContext context,
    LedgerRepository repo, {
    String? selectedId,
  }) async {
    Player? picked;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (c) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.viewInsetsOf(c).bottom,
        ),
        child: PlayerPicker(
          repo: repo,
          selectedId: selectedId,
          onSelected: (p) {
            picked = p;
            Navigator.pop(c);
          },
        ),
      ),
    );
    return picked;
  }

  @override
  State<PlayerPicker> createState() => _PlayerPickerState();
}

class _PlayerPickerState extends State<PlayerPicker> {
  List<Player> players = [];
  String? selected;
  String? error;
  bool loaded = false;
  late final TextEditingController name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _load({String? select}) async {
    final active = await widget.repo.players(activeOnly: true);
    if (!mounted) return;
    setState(() {
      players = active;
      if (!loaded) {
        loaded = true;
        if (active.any((p) => p.id == widget.selectedId)) {
          selected = widget.selectedId;
        }
      }
      if (select != null && active.any((p) => p.id == select)) {
        selected = select;
      }
      if (selected != null && !active.any((p) => p.id == selected)) {
        selected = null;
      }
    });
  }

  Future<void> _create() async {
    try {
      final p = await widget.repo.createPlayer(name.text);
      name.clear();
      setState(() => error = null);
      await _load(select: p.id);
      widget.onSelected(p);
    } catch (e) {
      setState(() => error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DropdownButtonFormField<String>(
        initialValue: selected,
        decoration: InputDecoration(labelText: widget.label),
        items: [
          for (final p in players)
            DropdownMenuItem(value: p.id, child: Text(p.name)),
        ],
        onChanged: (v) {
          final p = players.firstWhere((x) => x.id == v);
          setState(() => selected = v);
          widget.onSelected(p);
        },
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Neuer Spieler'),
              onSubmitted: (_) => _create(),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(onPressed: _create, child: const Text('Anlegen')),
        ],
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}
