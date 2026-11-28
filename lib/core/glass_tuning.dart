/// 液态玻璃的自定义参数（用户手动输入）。
///
/// 每个字段都是「可空覆盖」：`null` 表示沿用 prism 该控件预设的默认值，
/// 非 null 才会覆盖。所有数值在 [parse] / [fromStorage] 时都会经过 clamp，
/// 并拒绝 NaN / Infinity —— 这是「防炸」的核心：Shader 里出现 NaN 或超大
/// 半径会让 GPU 光栅化直接崩掉整个 App，这里从源头把值夹到安全区间。
///
/// 覆盖范围与 [LiquidGlassStyle] 的可调字段一致，但 core 层不依赖 prism_ui，
/// 只在应用根 `main.dart` 映射过去。
class GlassTuning {
  const GlassTuning({
    this.blur,
    this.hazeBlur,
    this.refraction,
    this.bevel,
    this.saturation,
    this.brightness,
    this.dispersion,
  });

  /// 空覆盖（全部沿用预设）。
  static const GlassTuning empty = GlassTuning();

  final double? blur;
  final double? hazeBlur;
  final double? refraction;
  final double? bevel;
  final double? saturation;
  final double? brightness;
  final double? dispersion;

  bool get isEmpty =>
      blur == null &&
      hazeBlur == null &&
      refraction == null &&
      bevel == null &&
      saturation == null &&
      brightness == null &&
      dispersion == null;

  // 每个参数的安全区间（防炸）。refraction 允许负值做凸起透镜。
  static const double _blurMin = 0, _blurMax = 64;
  static const double _hazeBlurMin = 0, _hazeBlurMax = 64;
  static const double _refractionMin = -120, _refractionMax = 120;
  static const double _bevelMin = 0, _bevelMax = 120;
  static const double _saturationMin = 0, _saturationMax = 8;
  static const double _brightnessMin = 0.2, _brightnessMax = 4;
  static const double _dispersionMin = 0, _dispersionMax = 40;

  /// 把一段用户输入解析成 double，非法 / 超范围一律回落 [fallback]。
  ///
  /// [fallback] 为 null 时，非法输入返回 null（= 不覆盖，沿用预设）。
  static double? _num(Object? value, double min, double max, double? fallback) {
    if (value == null) return null;
    double? parsed;
    if (value is num) {
      parsed = value.toDouble();
    } else {
      final text = value.toString().trim();
      if (text.isEmpty) return null;
      parsed = double.tryParse(text);
    }
    if (parsed == null || !parsed.isFinite) return fallback;
    return parsed.clamp(min, max);
  }

  /// 从原始输入（字符串 / 数字）构造，全部经过 clamp 防炸。
  factory GlassTuning.parse({
    Object? blur,
    Object? hazeBlur,
    Object? refraction,
    Object? bevel,
    Object? saturation,
    Object? brightness,
    Object? dispersion,
  }) {
    return GlassTuning(
      blur: _num(blur, _blurMin, _blurMax, null),
      hazeBlur: _num(hazeBlur, _hazeBlurMin, _hazeBlurMax, null),
      refraction: _num(refraction, _refractionMin, _refractionMax, null),
      bevel: _num(bevel, _bevelMin, _bevelMax, null),
      saturation: _num(saturation, _saturationMin, _saturationMax, null),
      brightness: _num(brightness, _brightnessMin, _brightnessMax, null),
      dispersion: _num(dispersion, _dispersionMin, _dispersionMax, null),
    );
  }

  factory GlassTuning.fromStorage(Object? value) {
    if (value is! Map) return empty;
    final m = value.cast<String, dynamic>();
    return GlassTuning(
      blur: _num(m['blur'], _blurMin, _blurMax, null),
      hazeBlur: _num(m['hazeBlur'], _hazeBlurMin, _hazeBlurMax, null),
      refraction: _num(m['refraction'], _refractionMin, _refractionMax, null),
      bevel: _num(m['bevel'], _bevelMin, _bevelMax, null),
      saturation: _num(m['saturation'], _saturationMin, _saturationMax, null),
      brightness: _num(m['brightness'], _brightnessMin, _brightnessMax, null),
      dispersion: _num(m['dispersion'], _dispersionMin, _dispersionMax, null),
    );
  }

  Map<String, dynamic> toStorage() => <String, dynamic>{
        'blur': blur,
        'hazeBlur': hazeBlur,
        'refraction': refraction,
        'bevel': bevel,
        'saturation': saturation,
        'brightness': brightness,
        'dispersion': dispersion,
      };

  /// 各字段的安全区间，供设置页展示「范围提示」。
  static String rangeOf(String key) {
    return switch (key) {
      'blur' => '$_blurMin – $_blurMax',
      'hazeBlur' => '$_hazeBlurMin – $_hazeBlurMax',
      'refraction' => '$_refractionMin – $_refractionMax',
      'bevel' => '$_bevelMin – $_bevelMax',
      'saturation' => '$_saturationMin – $_saturationMax',
      'brightness' => '$_brightnessMin – $_brightnessMax',
      'dispersion' => '$_dispersionMin – $_dispersionMax',
      _ => '',
    };
  }

  GlassTuning copyWith({
    double? blur,
    double? hazeBlur,
    double? refraction,
    double? bevel,
    double? saturation,
    double? brightness,
    double? dispersion,
    bool clearAll = false,
  }) {
    if (clearAll) return empty;
    return GlassTuning(
      blur: blur ?? this.blur,
      hazeBlur: hazeBlur ?? this.hazeBlur,
      refraction: refraction ?? this.refraction,
      bevel: bevel ?? this.bevel,
      saturation: saturation ?? this.saturation,
      brightness: brightness ?? this.brightness,
      dispersion: dispersion ?? this.dispersion,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is GlassTuning &&
      other.blur == blur &&
      other.hazeBlur == hazeBlur &&
      other.refraction == refraction &&
      other.bevel == bevel &&
      other.saturation == saturation &&
      other.brightness == brightness &&
      other.dispersion == dispersion;

  @override
  int get hashCode => Object.hash(blur, hazeBlur, refraction, bevel,
      saturation, brightness, dispersion);
}
