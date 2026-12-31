import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/painting.dart' show HSVColor;
import 'package:shared_preferences/shared_preferences.dart';

import '../drawing/stroke.dart';

/// Verschiebbare Fenster neben den Knöpfen.
enum PanelKind { tools, stroke, color }

/// Knöpfe der Werkzeugleiste in ihrer Reihenfolge.
enum ToolbarItem {
  tools('Pinsel und Marker', PanelKind.tools),
  stroke('Größe und Härte', PanelKind.stroke),
  crop('Zuschneiden'),
  pipette('Pipette'),
  color('Farbe', PanelKind.color);

  final String label;

  /// Fenster, das der Knopf öffnet.
  final PanelKind? panel;
  const ToolbarItem(this.label, [this.panel]);
}

/// Ein offenes Fenster.
class OpenPanel {
  final PanelKind kind;

  /// Ecke oben links, wenn es verschoben wurde.
  final Offset? position;

  /// Mit der Werkzeugleiste ausgeblendet?
  final bool isHidden;
  const OpenPanel(this.kind, {this.position, this.isHidden = false});
}

/// Alles, was nach einem Neustart wieder so sein soll wie davor.
class Workspace {
  static const defaultLevels = {
    Tool.marker: 0.45,
    Tool.brush: 0.2,
    Tool.shape: 0.2,
  };

  final Tool tool;

  /// Stellung des Größenreglers je Werkzeug.
  final Map<Tool, double> levels;

  /// Härte der Kante beider Pinsel: 1 ist hart, 0 ganz weich.
  final double hardness;
  final HSVColor color;

  /// Offene Fenster, das oberste zuletzt.
  final List<OpenPanel> panels;

  /// Knöpfe, die in der Werkzeugleiste fehlen.
  final Set<ToolbarItem> hiddenItems;
  const Workspace({
    this.tool = Tool.brush,
    this.levels = defaultLevels,
    this.hardness = 1,
    this.color = const HSVColor.fromAHSV(1, 103.8655, 0.704142, 0.662745),
    this.panels = const [],
    this.hiddenItems = const {},
  });

  String encode() => jsonEncode({
    'tool': tool.name,
    'levels': {for (final e in levels.entries) e.key.name: e.value},
    'hardness': hardness,
    'color': [color.hue, color.saturation, color.value],
    'panels': [
      for (final panel in panels)
        {
          'kind': panel.kind.name,
          if (panel.position case final at?) 'at': [at.dx, at.dy],
          if (panel.isHidden) 'hidden': true,
        },
    ],
    'hiddenItems': [for (final item in hiddenItems) item.name],
  });

  /// Unbekanntes aus anderen Versionen wird übergangen. Wirft bei
  /// unbrauchbarem Inhalt.
  factory Workspace.decode(String text) {
    final data = jsonDecode(text) as Map<String, Object?>;
    double part(Object? value, [double most = 1]) =>
        (value! as num).toDouble().clamp(0, most);
    final levels = data['levels']! as Map<String, Object?>;
    final color = data['color']! as List;
    final kinds = PanelKind.values.asNameMap();
    final items = ToolbarItem.values.asNameMap();
    return Workspace(
      tool: Tool.values.asNameMap()[data['tool']] ?? Tool.brush,
      levels: {
        for (final MapEntry(key: tool, :value) in defaultLevels.entries)
          tool: part(levels[tool.name] ?? value),
      },
      hardness: part(data['hardness']),
      color: HSVColor.fromAHSV(
        1,
        part(color[0], 360),
        part(color[1]),
        part(color[2]),
      ),
      panels: [
        for (final panel in (data['panels']! as List).cast<Map>())
          if (kinds[panel['kind']] case final kind?)
            OpenPanel(
              kind,
              position: switch (panel['at']) {
                [final num x, final num y] => Offset(
                  x.toDouble(),
                  y.toDouble(),
                ),
                _ => null,
              },
              isHidden: panel['hidden'] == true,
            ),
      ],
      hiddenItems: {
        for (final name in data['hiddenItems']! as List) ?items[name],
      },
    );
  }
}

const _key = 'workspace';

Future<Workspace> loadWorkspace() async {
  try {
    final store = await SharedPreferences.getInstance();
    return Workspace.decode(store.getString(_key)!);
  } catch (_) {
    // Erster Start oder unlesbar: Dann gilt der Ausgangszustand.
    return const Workspace();
  }
}

/// [data] kommt aus [Workspace.encode].
Future<void> saveWorkspace(String data) async {
  try {
    final store = await SharedPreferences.getInstance();
    await store.setString(_key, data);
  } catch (_) {
    // Beim nächsten Start steht dann der Stand davor, das ist zu verschmerzen.
  }
}
