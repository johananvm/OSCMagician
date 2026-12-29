import 'package:material_ui/material_ui.dart';

/// Number of columns/rows in the layout grid (portrait orientation).
const int kGridCols = 16;
const int kGridRows = 24;

/// Saved with each page. Pages without it use the earlier 8 × 12 grid.
const int kGridVersion = 2;

enum PageOrientation { portrait, landscape }

enum ControlType {
  hSlider('Horizontal slider'),
  vSlider('Vertical slider'),
  pushButton('Push button (on/off)'),
  holdButton('Hold button'),
  toggleButton('Toggle button'),
  knob('Turnable knob'),
  hMeter('Horizontal meter'),
  vMeter('Vertical meter'),
  text('Label'),
  shape('Shape');

  const ControlType(this.label);
  final String label;

  /// Labels and shapes have no numeric value controls.
  bool get isDecoration => this == text || this == shape;

  bool get isMeter => this == hMeter || this == vMeter;
}

class OscControl {
  OscControl({
    required this.id,
    required this.type,
    this.name = '',
    this.address = '/control',
    this.receiveOscText = false,
    this.min = 0.0,
    this.max = 1.0,
    this.color = Colors.teal,
    this.fillColor,
    this.fillOpacity = 0.06,
    this.gridX = 0,
    this.gridY = 0,
    int? gridW,
    int? gridH,
    double? value,
  }) : gridW = gridW ?? _defaultW(type),
       gridH = gridH ?? _defaultH(type) {
    this.value = value ?? min;
  }

  final String id;
  ControlType type;
  String name;
  String address;
  bool receiveOscText;
  double min;
  double max;
  Color color;
  Color? fillColor;
  double fillOpacity;
  int gridX;
  int gridY;
  int gridW;
  int gridH;

  /// Current value, always within [min, max].
  late double value;

  static int _defaultW(ControlType t) => switch (t) {
    ControlType.hSlider => 8,
    ControlType.vSlider => 4,
    ControlType.knob => 4,
    ControlType.hMeter => 8,
    ControlType.vMeter => 2,
    ControlType.text => 6,
    ControlType.shape => 8,
    _ => 4,
  };

  static int _defaultH(ControlType t) => switch (t) {
    ControlType.hSlider => 4,
    ControlType.vSlider => 8,
    ControlType.knob => 6,
    ControlType.hMeter => 2,
    ControlType.vMeter => 8,
    ControlType.text => 2,
    ControlType.shape => 8,
    _ => 4,
  };

  /// Normalized value 0..1 for rendering.
  double get normalized =>
      max == min ? 0 : ((value - min) / (max - min)).clamp(0.0, 1.0);

  set normalized(double n) => value = min + (max - min) * n.clamp(0.0, 1.0);

  bool get isOn => normalized >= 0.5;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'name': name,
    'address': address,
    'receiveOscText': receiveOscText,
    'min': min,
    'max': max,
    'color': color.toARGB32(),
    if (type == ControlType.shape) ...{
      if (fillColor != null) 'fillColor': fillColor!.toARGB32(),
      'fillOpacity': fillOpacity,
    },
    'gridX': gridX,
    'gridY': gridY,
    'gridW': gridW,
    'gridH': gridH,
    'value': value,
  };

  factory OscControl.fromJson(Map<String, dynamic> json) => OscControl(
    id: json['id'] as String,
    type: ControlType.values.firstWhere(
      (t) => t.name == json['type'],
      orElse: () => ControlType.hSlider,
    ),
    name: json['name'] as String? ?? '',
    address: json['address'] as String? ?? '/control',
    receiveOscText: json['receiveOscText'] as bool? ?? false,
    min: (json['min'] as num?)?.toDouble() ?? 0.0,
    max: (json['max'] as num?)?.toDouble() ?? 1.0,
    color: Color(json['color'] as int? ?? Colors.teal.toARGB32()),
    fillColor: json['fillColor'] == null
        ? null
        : Color(json['fillColor'] as int),
    fillOpacity: _readFillOpacity(json),
    gridX: json['gridX'] as int? ?? 0,
    gridY: json['gridY'] as int? ?? 0,
    gridW: json['gridW'] as int?,
    gridH: json['gridH'] as int?,
    value: (json['value'] as num?)?.toDouble(),
  );

  static double _readFillOpacity(Map<String, dynamic> json) {
    final opacity = (json['fillOpacity'] as num?)?.toDouble() ?? 0.06;
    if (!opacity.isFinite || opacity < 0 || opacity > 1) {
      throw const FormatException('Shape fill opacity must be between 0 and 1');
    }
    return opacity;
  }
}

class OscPage {
  OscPage({
    required this.name,
    List<OscControl>? controls,
    this.orientation = PageOrientation.portrait,
  }) : controls = controls ?? [];

  String name;
  final List<OscControl> controls;
  PageOrientation orientation;

  int get gridCols =>
      orientation == PageOrientation.portrait ? kGridCols : kGridRows;
  int get gridRows =>
      orientation == PageOrientation.portrait ? kGridRows : kGridCols;

  Map<String, dynamic> toJson() => {
    'name': name,
    'orientation': orientation.name,
    'gridVersion': kGridVersion,
    'controls': controls.map((c) => c.toJson()).toList(),
  };

  factory OscPage.fromJson(Map<String, dynamic> json) => OscPage(
    name: json['name'] as String? ?? 'Page',
    orientation: PageOrientation.values.firstWhere(
      (o) => o.name == json['orientation'],
      orElse: () => PageOrientation.portrait,
    ),
    controls: (json['controls'] as List<dynamic>? ?? []).map((c) {
      final control = c as Map<String, dynamic>;
      if (json['gridVersion'] == kGridVersion) {
        return OscControl.fromJson(control);
      }
      return OscControl.fromJson({
        ...control,
        for (final key in const ['gridX', 'gridY', 'gridW', 'gridH'])
          if (control[key] is int) key: (control[key] as int) * 2,
      });
    }).toList(),
  );
}

class AppSettings {
  AppSettings({
    this.targetIp = '192.168.1.100',
    this.targetPort = 8000,
    this.listenPort = 9000,
    this.editInPortrait = true,
  });

  String targetIp;
  int targetPort;
  int listenPort;

  /// Edit landscape pages with the device held upright.
  bool editInPortrait;

  Map<String, dynamic> toJson() => {
    'targetIp': targetIp,
    'targetPort': targetPort,
    'listenPort': listenPort,
    'editInPortrait': editInPortrait,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    targetIp: json['targetIp'] as String? ?? '192.168.1.100',
    targetPort: json['targetPort'] as int? ?? 8000,
    listenPort: json['listenPort'] as int? ?? 9000,
    editInPortrait: json['editInPortrait'] as bool? ?? true,
  );
}
