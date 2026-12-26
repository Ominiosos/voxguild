import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum VoxThemePreset {
  graphite(
    id: 'graphite',
    label: 'Grafite Clássico',
    subtitle: 'Visual original escuro em grafite e índigo',
    deepest: Color(0xFF1E1F22),
    sidebar: Color(0xFF2B2D31),
    chat: Color(0xFF313338),
    elevated: Color(0xFF383A40),
    border: Color(0xFF3F4147),
  ),
  midnight(
    id: 'midnight',
    label: 'Ônix Meia-Noite',
    subtitle: 'Contraste profundo ideal para telas OLED e ambientes escuros',
    deepest: Color(0xFF0B0D10),
    sidebar: Color(0xFF12151B),
    chat: Color(0xFF171B22),
    elevated: Color(0xFF1F242E),
    border: Color(0xFF2A313E),
  ),
  nordic(
    id: 'nordic',
    label: 'Ardósia Boreal',
    subtitle: 'Tons frios azulados inspirados em estúdios nórdicos',
    deepest: Color(0xFF161B24),
    sidebar: Color(0xFF1E2532),
    chat: Color(0xFF242D3C),
    elevated: Color(0xFF2D384A),
    border: Color(0xFF3A475E),
  ),
  obsidian(
    id: 'obsidian',
    label: 'Obsidiana Noturna',
    subtitle: 'Grafite quente com atmosfera aconchegante',
    deepest: Color(0xFF191518),
    sidebar: Color(0xFF231D22),
    chat: Color(0xFF2B242A),
    elevated: Color(0xFF352C34),
    border: Color(0xFF463A44),
  ),
  forest(
    id: 'forest',
    label: 'Floresta Profunda',
    subtitle: 'Escuro orgânico com nuances de pinho e musgo',
    deepest: Color(0xFF121916),
    sidebar: Color(0xFF19231F),
    chat: Color(0xFF1F2C27),
    elevated: Color(0xFF283831),
    border: Color(0xFF354940),
  );

  const VoxThemePreset({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.deepest,
    required this.sidebar,
    required this.chat,
    required this.elevated,
    required this.border,
  });

  final String id;
  final String label;
  final String subtitle;
  final Color deepest;
  final Color sidebar;
  final Color chat;
  final Color elevated;
  final Color border;

  static VoxThemePreset fromId(String? raw) {
    for (final p in values) {
      if (p.id == raw) return p;
    }
    return VoxThemePreset.graphite;
  }
}

enum ChatDensity {
  cozy('cozy', 'Confortável', 'Exibe avatares, molduras e cargos completos'),
  compact('compact', 'Compacto', 'Mensagens enxutas em linha para leitura rápida');

  const ChatDensity(this.id, this.label, this.subtitle);
  final String id;
  final String label;
  final String subtitle;

  static ChatDensity fromId(String? raw) =>
      raw == 'compact' ? ChatDensity.compact : ChatDensity.cozy;
}

class AvatarFrameOption {
  const AvatarFrameOption({
    required this.id,
    required this.label,
    required this.colors,
  });

  final String id;
  final String label;
  final List<Color> colors;

  static const List<AvatarFrameOption> all = [
    AvatarFrameOption(id: 'none', label: 'Nenhuma', colors: []),
    AvatarFrameOption(
      id: 'neon',
      label: 'Índigo Neon',
      colors: [Color(0xFF5865F2), Color(0xFF00D4FF)],
    ),
    AvatarFrameOption(
      id: 'gold',
      label: 'Coroa Dourada',
      colors: [Color(0xFFF0B232), Color(0xFFFFE082), Color(0xFFD97706)],
    ),
    AvatarFrameOption(
      id: 'emerald',
      label: 'Pulso Esmeralda',
      colors: [Color(0xFF23A55A), Color(0xFF6EE7B7)],
    ),
    AvatarFrameOption(
      id: 'crimson',
      label: 'Chama Rubi',
      colors: [Color(0xFFF23F43), Color(0xFFFF8A4C)],
    ),
    AvatarFrameOption(
      id: 'cyber',
      label: 'Cyberpunk',
      colors: [Color(0xFFEB459E), Color(0xFF00B0F4)],
    ),
    AvatarFrameOption(
      id: 'prism',
      label: 'Aurora Prisma',
      colors: [Color(0xFF5865F2), Color(0xFFEB459E), Color(0xFFF0B232), Color(0xFF23A55A)],
    ),
  ];

  static AvatarFrameOption fromId(String? id) {
    for (final f in all) {
      if (f.id == id) return f;
    }
    return all.first;
  }
}

class ProfileFlagOption {
  const ProfileFlagOption({
    required this.id,
    required this.label,
    required this.stripes,
    this.emblem,
  });

  final String id;
  final String label;
  final List<Color> stripes;
  final String? emblem;

  static const List<ProfileFlagOption> all = [
    ProfileFlagOption(id: '', label: 'Sem Bandeira', stripes: []),
    ProfileFlagOption(
      id: 'br',
      label: 'Brasil',
      stripes: [Color(0xFF009B3A), Color(0xFFFEDF00), Color(0xFF002776)],
      emblem: 'BR',
    ),
    ProfileFlagOption(
      id: 'pt',
      label: 'Portugal',
      stripes: [Color(0xFF046A38), Color(0xFFDA291C), Color(0xFFFFE900)],
      emblem: 'PT',
    ),
    ProfileFlagOption(
      id: 'us',
      label: 'Estados Unidos',
      stripes: [Color(0xFFB22234), Color(0xFFFFFFFF), Color(0xFF3C3B6E)],
      emblem: 'US',
    ),
    ProfileFlagOption(
      id: 'jp',
      label: 'Japão',
      stripes: [Color(0xFFF8FAFC), Color(0xFFBC002D), Color(0xFFF8FAFC)],
      emblem: 'JP',
    ),
    ProfileFlagOption(
      id: 'kr',
      label: 'Coreia',
      stripes: [Color(0xFFF8FAFC), Color(0xFFCD2E3A), Color(0xFF0047A0)],
      emblem: 'KR',
    ),
    ProfileFlagOption(
      id: 'ar',
      label: 'Argentina',
      stripes: [Color(0xFF74ACDF), Color(0xFFFFFFFF), Color(0xFF74ACDF)],
      emblem: 'AR',
    ),
    ProfileFlagOption(
      id: 'eu',
      label: 'União Europeia',
      stripes: [Color(0xFF003399), Color(0xFFFFCC00), Color(0xFF003399)],
      emblem: 'EU',
    ),
    ProfileFlagOption(
      id: 'rainbow',
      label: 'Prisma / Pride',
      stripes: [
        Color(0xFFE40303),
        Color(0xFFFF8C00),
        Color(0xFFFFED00),
        Color(0xFF008026),
        Color(0xFF24408E),
        Color(0xFF732982),
      ],
    ),
    ProfileFlagOption(
      id: 'cyber',
      label: 'Guilda Cyber',
      stripes: [Color(0xFF5865F2), Color(0xFF00D4FF), Color(0xFFEB459E)],
      emblem: '⚡',
    ),
    ProfileFlagOption(
      id: 'royal',
      label: 'Ordem Dourada',
      stripes: [Color(0xFF1E1B18), Color(0xFFF0B232), Color(0xFF1E1B18)],
      emblem: '👑',
    ),
  ];

  static ProfileFlagOption fromId(String? id) {
    for (final f in all) {
      if (f.id == id) return f;
    }
    return all.first;
  }
}

class BannerStyleOption {
  const BannerStyleOption({
    required this.id,
    required this.label,
    required this.animated,
  });

  final String id;
  final String label;
  final bool animated;

  static const List<BannerStyleOption> all = [
    BannerStyleOption(id: 'solid', label: 'Degradê Clássico', animated: false),
    BannerStyleOption(id: 'flag_backdrop', label: 'Bandeira Ondulante (Animado)', animated: true),
    BannerStyleOption(id: 'aurora', label: 'Aurora Boreal (Animado)', animated: true),
    BannerStyleOption(id: 'synthwave', label: 'Grade Synthwave (Animado)', animated: true),
    BannerStyleOption(id: 'cybergrid', label: 'Órbita Neon (Animado)', animated: true),
    BannerStyleOption(id: 'ember', label: 'Chamas Carmesins (Animado)', animated: true),
    BannerStyleOption(id: 'ocean', label: 'Oceano Profundo (Animado)', animated: true),
  ];

  static BannerStyleOption fromId(String? id) {
    for (final b in all) {
      if (b.id == id) return b;
    }
    return all.first;
  }
}

class UserPreferences {
  VoxThemePreset themePreset = VoxThemePreset.graphite;
  String accentColorHex = '#5865F2';
  ChatDensity chatDensity = ChatDensity.cozy;
  double chatFontScale = 1.0;
  bool use24HourTime = true;
  bool showImagePreviews = true;
  bool sendWithEnter = true;
  bool reducedMotion = false;

  bool uiSoundsEnabled = true;
  double uiSoundVolume = 0.85;
  bool messageSoundEnabled = true;

  bool joinMutedByDefault = false;
  bool defaultPttOnJoin = false;
  bool mirrorLocalCamera = true;
  int defaultScreenFps = 30;
  int defaultScreenHeight = 1080;

  bool streamerMode = false;
  bool autoStreamerOnShare = true;

  static const List<({String hex, String name})> accentOptions = [
    (hex: '#5865F2', name: 'Índigo'),
    (hex: '#23A55A', name: 'Esmeralda'),
    (hex: '#00B0F4', name: 'Ciano'),
    (hex: '#EB459E', name: 'Magenta'),
    (hex: '#F0B232', name: 'Âmbar'),
    (hex: '#9B59B6', name: 'Ametista'),
    (hex: '#FF6B4A', name: 'Coral'),
    (hex: '#14B8A6', name: 'Turquesa'),
  ];

  bool isStreamerActive({required bool isScreenSharing}) =>
      streamerMode || (autoStreamerOnShare && isScreenSharing);

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      themePreset = VoxThemePreset.fromId(sp.getString('vox_pref_theme'));
      accentColorHex = sp.getString('vox_pref_accent') ?? '#5865F2';
      chatDensity = ChatDensity.fromId(sp.getString('vox_pref_density'));
      chatFontScale = (sp.getDouble('vox_pref_font_scale') ?? 1.0).clamp(0.85, 1.25);
      use24HourTime = sp.getBool('vox_pref_24h') ?? true;
      showImagePreviews = sp.getBool('vox_pref_img_preview') ?? true;
      sendWithEnter = sp.getBool('vox_pref_enter_send') ?? true;
      reducedMotion = sp.getBool('vox_pref_reduced_motion') ?? false;

      uiSoundsEnabled = sp.getBool('vox_pref_ui_sounds') ?? true;
      uiSoundVolume = (sp.getDouble('vox_pref_ui_sound_vol') ?? 0.85).clamp(0.0, 1.0);
      messageSoundEnabled = sp.getBool('vox_pref_msg_sound') ?? true;

      joinMutedByDefault = sp.getBool('vox_pref_join_muted') ?? false;
      defaultPttOnJoin = sp.getBool('vox_pref_join_ptt') ?? false;
      mirrorLocalCamera = sp.getBool('vox_pref_mirror_cam') ?? true;
      defaultScreenFps = sp.getInt('vox_pref_screen_fps') ?? 30;
      defaultScreenHeight = sp.getInt('vox_pref_screen_h') ?? 1080;

      streamerMode = sp.getBool('vox_pref_streamer') ?? false;
      autoStreamerOnShare = sp.getBool('vox_pref_auto_streamer') ?? true;
    } catch (_) {}
  }

  Future<void> save() async {
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('vox_pref_theme', themePreset.id);
      await sp.setString('vox_pref_accent', accentColorHex);
      await sp.setString('vox_pref_density', chatDensity.id);
      await sp.setDouble('vox_pref_font_scale', chatFontScale);
      await sp.setBool('vox_pref_24h', use24HourTime);
      await sp.setBool('vox_pref_img_preview', showImagePreviews);
      await sp.setBool('vox_pref_enter_send', sendWithEnter);
      await sp.setBool('vox_pref_reduced_motion', reducedMotion);

      await sp.setBool('vox_pref_ui_sounds', uiSoundsEnabled);
      await sp.setDouble('vox_pref_ui_sound_vol', uiSoundVolume);
      await sp.setBool('vox_pref_msg_sound', messageSoundEnabled);

      await sp.setBool('vox_pref_join_muted', joinMutedByDefault);
      await sp.setBool('vox_pref_join_ptt', defaultPttOnJoin);
      await sp.setBool('vox_pref_mirror_cam', mirrorLocalCamera);
      await sp.setInt('vox_pref_screen_fps', defaultScreenFps);
      await sp.setInt('vox_pref_screen_h', defaultScreenHeight);

      await sp.setBool('vox_pref_streamer', streamerMode);
      await sp.setBool('vox_pref_auto_streamer', autoStreamerOnShare);
    } catch (_) {}
  }
}
