import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum VoxThemePreset {
  ominiosos(
    id: 'ominiosos',
    label: 'Abismo Ominiosos (Oficial)',
    subtitle: 'Pantone Black Beauty (#010813) com camadas navais ocultistas',
    deepest: Color(0xFF010813),
    sidebar: Color(0xFF060E1D),
    chat: Color(0xFF0A1528),
    elevated: Color(0xFF101E36),
    border: Color(0xFF213458),
  ),
  masquerade(
    id: 'masquerade',
    label: 'Elysium Carmesim',
    subtitle: 'Veludo noturno inspirado em Vampiro: A Máscara',
    deepest: Color(0xFF090407),
    sidebar: Color(0xFF12080E),
    chat: Color(0xFF190C14),
    elevated: Color(0xFF24121D),
    border: Color(0xFF3E1F31),
  ),
  cognito(
    id: 'cognito',
    label: 'Subsolo 4 (Departamento)',
    subtitle: 'Burocracia conspiratória fria de laboratório secreto',
    deepest: Color(0xFF060B10),
    sidebar: Color(0xFF0C141D),
    chat: Color(0xFF111C28),
    elevated: Color(0xFF182738),
    border: Color(0xFF273D56),
  ),
  obsidian(
    id: 'obsidian',
    label: 'Obsidiana Ritual',
    subtitle: 'Pedra vulcânica quente para sessões longas de RPG',
    deepest: Color(0xFF0D0B0A),
    sidebar: Color(0xFF161311),
    chat: Color(0xFF1E1A17),
    elevated: Color(0xFF28231E),
    border: Color(0xFF3D342C),
  ),
  graphite(
    id: 'graphite',
    label: 'Cinza Espresso (#333333)',
    subtitle: 'Neutro técnico baseado no cinza de apoio do Brandbook',
    deepest: Color(0xFF141518),
    sidebar: Color(0xFF1E2024),
    chat: Color(0xFF25282D),
    elevated: Color(0xFF30333A),
    border: Color(0xFF3F434D),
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
    return VoxThemePreset.ominiosos;
  }
}

enum ChatDensity {
  cozy('cozy', 'Confortável', 'Exibe avatares, molduras rituais e cargos completos'),
  compact('compact', 'Compacto', 'Registros enxutos estilo dossiê confidencial');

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
    AvatarFrameOption(id: 'none', label: 'Sem Selo', colors: []),
    AvatarFrameOption(
      id: 'gold',
      label: 'Olho Dourado (BadRolls)',
      colors: [Color(0xFFFFC400), Color(0xFFFFF8E2), Color(0xFFB78103)],
    ),
    AvatarFrameOption(
      id: 'crimson',
      label: 'Pacto de Sangue',
      colors: [Color(0xFFE5394B), Color(0xFF7F1D1D)],
    ),
    AvatarFrameOption(
      id: 'neon',
      label: 'Arcano Ominiosos',
      colors: [Color(0xFF0B2CCE), Color(0xFF5612AF)],
    ),
    AvatarFrameOption(
      id: 'emerald',
      label: 'Alquimia Esmeralda',
      colors: [Color(0xFF1FD18A), Color(0xFF065F46)],
    ),
    AvatarFrameOption(
      id: 'cyber',
      label: 'Entidade Maior',
      colors: [Color(0xFF5612AF), Color(0xFFFFC400)],
    ),
    AvatarFrameOption(
      id: 'prism',
      label: 'Eclipse das 22 Entidades',
      colors: [Color(0xFFFFC400), Color(0xFF5612AF), Color(0xFF0B2CCE), Color(0xFFE5394B)],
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
    ProfileFlagOption(id: '', label: 'Sem Estandarte', stripes: []),
    ProfileFlagOption(
      id: 'royal',
      label: 'Culto Ominiosos',
      stripes: [Color(0xFF010813), Color(0xFFFFC400), Color(0xFF010813)],
      emblem: '👁',
    ),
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
      label: 'Círculo Arcano',
      stripes: [Color(0xFF5612AF), Color(0xFF0B2CCE), Color(0xFFFFC400)],
      emblem: '✦',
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
    BannerStyleOption(id: 'solid', label: 'Topografia Ominiosos', animated: false),
    BannerStyleOption(id: 'flag_backdrop', label: 'Estandarte Ondulante (Animado)', animated: true),
    BannerStyleOption(id: 'ember', label: 'Brasas do Ritual (Animado)', animated: true),
    BannerStyleOption(id: 'cybergrid', label: 'Anéis Hipnóticos (Animado)', animated: true),
    BannerStyleOption(id: 'aurora', label: 'Névoa Astral (Animado)', animated: true),
    BannerStyleOption(id: 'synthwave', label: 'Horizonte Subterrâneo (Animado)', animated: true),
    BannerStyleOption(id: 'ocean', label: 'Abismo Marinho (Animado)', animated: true),
  ];

  static BannerStyleOption fromId(String? id) {
    for (final b in all) {
      if (b.id == id) return b;
    }
    return all.first;
  }
}

class UserPreferences {
  VoxThemePreset themePreset = VoxThemePreset.ominiosos;
  String accentColorHex = '#FFC400';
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
    (hex: '#FFC400', name: 'Ouro Ominiosos (Spectra)'),
    (hex: '#5612AF', name: 'Roxo Entidade (Liberty)'),
    (hex: '#0B2CCE', name: 'Azul Arcano (Princess)'),
    (hex: '#E5394B', name: 'Sangue da Máscara'),
    (hex: '#1FD18A', name: 'Alquimia Verde'),
    (hex: '#FFF8E2', name: 'Pergaminho Claro'),
    (hex: '#FF6B4A', name: 'Brasa Ritual'),
    (hex: '#14B8A6', name: 'Abismo Turquesa'),
  ];

  bool isStreamerActive({required bool isScreenSharing}) =>
      streamerMode || (autoStreamerOnShare && isScreenSharing);

  Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final migratedToBadRolls = sp.getBool('badrolls_brand_v1_migrated') ?? false;
      if (!migratedToBadRolls) {
        themePreset = VoxThemePreset.ominiosos;
        accentColorHex = '#FFC400';
        await sp.setString('vox_pref_theme', themePreset.id);
        await sp.setString('vox_pref_accent', accentColorHex);
        await sp.setBool('badrolls_brand_v1_migrated', true);
      } else {
        themePreset = VoxThemePreset.fromId(sp.getString('vox_pref_theme'));
        accentColorHex = sp.getString('vox_pref_accent') ?? '#FFC400';
      }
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
      await sp.setBool('badrolls_brand_v1_migrated', true);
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
