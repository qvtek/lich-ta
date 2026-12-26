import 'package:material_ui/material_ui.dart';

/// Các kiểu giao diện người dùng chọn được.
enum Look {
  /// Tờ lịch treo tường, đỏ và kem.
  bloc,

  /// Nền trơn, tên sự kiện nằm ngay trong ô ngày.
  clean,

  /// Xanh đêm và vàng, có mặt trăng theo ngày âm.
  moon,

  /// Kính trong mờ trên nền màu loang.
  glass,
}

/// Một vệt màu loang ở nền; vị trí và cỡ tính theo khung màn hình.
typedef Glow = ({Color color, Alignment center, double radius});

/// Màu của một kiểu giao diện, phần mà [ColorScheme] không có chỗ chứa.
@immutable
class LookStyle extends ThemeExtension<LookStyle> {
  const LookStyle({
    required this.look,
    required this.background,
    required this.text,
    required this.muted,
    required this.accent,
    required this.onAccent,
    required this.line,
    required this.card,
    required this.solidCard,
    required this.tab,
    required this.onTab,
    required this.button,
    required this.onButton,
    required this.nav,
    required this.sunday,
    required this.lunarMark,
    required this.holiday,
    required this.event,
    required this.memorial,
    this.shine = const Color(0x00000000),
    this.glows = const [],
  });

  final Look look;
  final Color background;
  final Color text;
  final Color muted;

  /// Màu nhấn cho chữ và nút phụ.
  final Color accent;
  final Color onAccent;
  final Color line;
  final Color card;

  /// Như [card] nhưng không trong suốt, cho hộp thoại và bảng chọn.
  final Color solidCard;

  /// Thẻ hoặc ngày đang chọn.
  final Color tab;
  final Color onTab;

  /// Nút thêm.
  final Color button;
  final Color onButton;
  final Color nav;
  final Color sunday;

  /// Mùng 1 và rằm.
  final Color lunarMark;
  final Color holiday;
  final Color event;

  /// Sự kiện lặp theo ngày âm, như ngày giỗ.
  final Color memorial;

  /// Viền sáng của tấm kính.
  final Color shine;
  final List<Glow> glows;

  bool get isGlass => look == Look.glass;

  static LookStyle of(BuildContext context) =>
      Theme.of(context).extension<LookStyle>()!;

  // Đổi giao diện thì đổi hẳn, không pha hai kiểu vào nhau.
  @override
  LookStyle copyWith() => this;

  @override
  LookStyle lerp(LookStyle? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

LookStyle lookStyle(Look look, Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return switch (look) {
    Look.bloc => dark ? _blocDark : _blocLight,
    Look.clean => dark ? _cleanDark : _cleanLight,
    Look.moon => dark ? _moonDark : _moonLight,
    Look.glass => dark ? _glassDark : _glassLight,
  };
}

/// Trời đêm của kiểu Đêm trăng, từ trên xuống.
List<Color> nightSky(Brightness brightness) => brightness == Brightness.dark
    ? const [Color(0xFF0C1130), Color(0xFF1B2458), Color(0xFF3A3473)]
    : const [Color(0xFFC5CDF0), Color(0xFFE9ECFA), Color(0xFFF6E9DC)];

const _white = Color(0xFFFFFFFF);

const _blocDark = LookStyle(
  look: Look.bloc,
  background: Color(0xFF17120F),
  text: Color(0xFFF6EDE0),
  muted: Color(0xFFB3A696),
  accent: Color(0xFFFF7A66),
  onAccent: Color(0xFF3A0A05),
  line: Color(0xFF3A302A),
  card: Color(0xFF241D18),
  solidCard: Color(0xFF2A221D),
  tab: Color(0xFFC93A2E),
  onTab: _white,
  button: Color(0xFFC93A2E),
  onButton: _white,
  nav: Color(0xFF1D1713),
  sunday: Color(0xFFFF7A66),
  lunarMark: Color(0xFFF0B94D),
  holiday: Color(0xFFD99A2B),
  event: Color(0xFF4FA38D),
  memorial: Color(0xFFE2574C),
);

const _blocLight = LookStyle(
  look: Look.bloc,
  background: Color(0xFFEDE2CD),
  text: Color(0xFF2A1D16),
  muted: Color(0xFF665747),
  accent: Color(0xFFB3231A),
  onAccent: _white,
  line: Color(0xFFD8C8AB),
  card: Color(0xFFF7EFDF),
  solidCard: Color(0xFFFAF3E6),
  tab: Color(0xFFC1291F),
  onTab: _white,
  button: Color(0xFFC1291F),
  onButton: _white,
  nav: Color(0xFFF5ECDB),
  sunday: Color(0xFFB3231A),
  lunarMark: Color(0xFF8F3F04),
  holiday: Color(0xFFD99A2B),
  event: Color(0xFF3F8F7A),
  memorial: Color(0xFFC62828),
);

const _cleanDark = LookStyle(
  look: Look.clean,
  background: Color(0xFF0E0F11),
  text: Color(0xFFF4F5F7),
  muted: Color(0xFF9A9FA8),
  accent: Color(0xFFFF6A5D),
  onAccent: Color(0xFF2B0502),
  line: Color(0xFF24262B),
  card: Color(0xFF1A1C20),
  solidCard: Color(0xFF1F2126),
  tab: Color(0xFFF4F5F7),
  onTab: Color(0xFF0E0F11),
  button: Color(0xFFE5392C),
  onButton: _white,
  nav: Color(0xFF121316),
  sunday: Color(0xFFFF6A5D),
  lunarMark: Color(0xFFFF6A5D),
  holiday: Color(0xFF178055),
  event: Color(0xFF2B6FCB),
  memorial: Color(0xFFC93226),
);

const _cleanLight = LookStyle(
  look: Look.clean,
  background: Color(0xFFE9EBEF),
  text: Color(0xFF14161A),
  muted: Color(0xFF575D68),
  accent: Color(0xFFBE2218),
  onAccent: _white,
  line: Color(0xFFD3D7DE),
  card: Color(0xFFF7F8FA),
  solidCard: Color(0xFFF7F8FA),
  tab: Color(0xFF23262C),
  onTab: Color(0xFFFFFFFF),
  button: Color(0xFFDB2B1F),
  onButton: _white,
  nav: Color(0xFFF2F3F6),
  sunday: Color(0xFFBE2218),
  lunarMark: Color(0xFFBE2218),
  holiday: Color(0xFF178055),
  event: Color(0xFF2B6FCB),
  memorial: Color(0xFFC93226),
);

const _moonDark = LookStyle(
  look: Look.moon,
  background: Color(0xFF0F1530),
  text: Color(0xFFEEF1FF),
  muted: Color(0xFF9DA8D2),
  accent: Color(0xFFF4D58A),
  onAccent: Color(0xFF1A1F3D),
  line: Color(0xFF2A3462),
  card: Color(0xFF1A2247),
  solidCard: Color(0xFF1E2750),
  tab: Color(0xFFF4D58A),
  onTab: Color(0xFF1A1F3D),
  button: Color(0xFFF4D58A),
  onButton: Color(0xFF1A1F3D),
  nav: Color(0xFF121938),
  sunday: Color(0xFFFF9C8E),
  lunarMark: Color(0xFFF4D58A),
  holiday: Color(0xFFE0A72E),
  event: Color(0xFF6FA8FF),
  memorial: Color(0xFFFF8A7A),
);

const _moonLight = LookStyle(
  look: Look.moon,
  background: Color(0xFFDDE2F1),
  text: Color(0xFF1B2347),
  muted: Color(0xFF505A82),
  accent: Color(0xFF33428F),
  onAccent: _white,
  line: Color(0xFFC3CBE3),
  card: Color(0xFFEFF2FA),
  solidCard: Color(0xFFF3F5FC),
  tab: Color(0xFF33428F),
  onTab: _white,
  button: Color(0xFF33428F),
  onButton: _white,
  nav: Color(0xFFEBEEF8),
  sunday: Color(0xFFB5341F),
  lunarMark: Color(0xFF835200),
  holiday: Color(0xFFE0A72E),
  event: Color(0xFF3B78E0),
  memorial: Color(0xFFD9503F),
);

const _glassDark = LookStyle(
  look: Look.glass,
  background: Color(0xFF0B0D1E),
  text: _white,
  muted: Color(0xC4FFFFFF),
  accent: _white,
  onAccent: Color(0xFF1A1D3A),
  line: Color(0x33FFFFFF),
  card: Color(0x1FFFFFFF),
  solidCard: Color(0xFF23264A),
  tab: Color(0x40FFFFFF),
  onTab: _white,
  button: Color(0x38FFFFFF),
  onButton: _white,
  nav: Color(0x24FFFFFF),
  sunday: Color(0xFFFFB9CB),
  lunarMark: Color(0xFFFFD97A),
  holiday: Color(0xFFFFC94D),
  event: Color(0xFF7CC0FF),
  memorial: Color(0xFFFF8FAA),
  shine: Color(0x80FFFFFF),
  glows: [
    (color: Color(0xFF4B32D0), center: Alignment(-0.85, -0.85), radius: 1),
    (color: Color(0xFF9C2A63), center: Alignment(1.2, -0.2), radius: 0.95),
    (color: Color(0xFF0A6FA8), center: Alignment(-0.95, 0.45), radius: 0.95),
    (color: Color(0xFFA85A22), center: Alignment(0.95, 1), radius: 0.75),
  ],
);

const _glassLight = LookStyle(
  look: Look.glass,
  background: Color(0xFFC9D3EC),
  text: Color(0xFF161A33),
  muted: Color(0xFF3A4264),
  accent: Color(0xFF2333AE),
  onAccent: _white,
  line: Color(0x80FFFFFF),
  card: Color(0x61FFFFFF),
  solidCard: Color(0xFFEDF1FB),
  tab: Color(0xC7FFFFFF),
  onTab: Color(0xFF161A33),
  button: Color(0x99FFFFFF),
  onButton: Color(0xFF161A33),
  nav: Color(0x80FFFFFF),
  sunday: Color(0xFF9C1245),
  lunarMark: Color(0xFF803204),
  holiday: Color(0xFFE59A00),
  event: Color(0xFF2F83E0),
  memorial: Color(0xFFD63A63),
  shine: Color(0xC7FFFFFF),
  glows: [
    (color: Color(0xFF8F9EEE), center: Alignment(-0.85, -0.85), radius: 1),
    (color: Color(0xFFEE9FBC), center: Alignment(1.2, -0.2), radius: 0.95),
    (color: Color(0xFF7FC6EA), center: Alignment(-0.95, 0.45), radius: 0.95),
    (color: Color(0xFFEFC08A), center: Alignment(0.95, 1), radius: 0.75),
  ],
);
