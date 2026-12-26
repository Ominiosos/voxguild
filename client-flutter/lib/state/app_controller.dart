import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import '../core/preferences.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../services/realtime_client.dart';
import '../services/sound_effects.dart';
import '../services/update_service.dart';
import '../services/voice_service.dart';

enum ActiveSection { server, dms }

enum AlertSeverity { error, warning, info }

class AppAlert {
  const AppAlert({
    required this.severity,
    required this.title,
    this.details,
    this.retryLabel,
    this.onRetry,
  });

  final AlertSeverity severity;
  final String title;
  final String? details;
  final String? retryLabel;
  final Future<void> Function()? onRetry;
}

enum SavedAccountSwitchResult { loggedIn, needsPassword, networkError }

class SavedAccount {
  const SavedAccount({required this.token, required this.user});
  final String token;
  final UserProfile user;

  bool get hasActiveSession => token.isNotEmpty;

  String get loginIdentifier {
    final mail = user.email?.trim() ?? '';
    if (mail.isNotEmpty) return mail;
    return '@${user.handle}';
  }

  SavedAccount withoutToken() => SavedAccount(token: '', user: user);

  Map<String, dynamic> toJson() => {
        'token': token,
        'user': {
          'id': user.id,
          'displayName': user.displayName,
          'handle': user.handle,
          'avatarColor': user.avatarColor,
          'photoUrl': user.photoUrl,
          'avatarFrame': user.avatarFrame,
          'email': user.email,
          'status': user.status.raw,
          'statusEmoji': user.statusEmoji,
          'customStatus': user.customStatus,
        },
      };

  factory SavedAccount.fromJson(Map<String, dynamic> j) => SavedAccount(
        token: (j['token'] ?? '').toString(),
        user: UserProfile.fromJson((j['user'] as Map<String, dynamic>?) ?? const {}),
      );
}

class AppController extends ChangeNotifier {
  AppController() {
    _realtime = RealtimeClient(onEvent: _onRealtimeEvent);
    _voice = VoiceService(
      onDiagnosticsChanged: (diag) {
        final prev = voiceDiagnostics.state;
        voiceDiagnostics = diag;

        if (prev == VoiceConnectionState.connecting &&
            (diag.state == VoiceConnectionState.connected ||
                diag.state == VoiceConnectionState.warning)) {
          SoundEffects.instance.play(VoxSound.join);
        } else if (diag.state == VoiceConnectionState.error &&
            prev != VoiceConnectionState.error) {
          SoundEffects.instance.play(VoxSound.error);
        }

        if (diag.state == VoiceConnectionState.error) {
          final ch = activeVoiceChannel;
          activeAlert = AppAlert(
            severity: AlertSeverity.error,
            title: diag.headline,
            details: diag.details,
            retryLabel: ch != null ? 'Reconectar voz' : null,
            onRetry: ch != null ? () => retryVoice() : null,
          );
        } else if (diag.state == VoiceConnectionState.warning) {
          activeAlert = AppAlert(
            severity: AlertSeverity.warning,
            title: diag.headline,
            details: diag.details,
            retryLabel: 'Tentar novamente',
            onRetry: () => retryVoice(),
          );
        } else if (diag.state == VoiceConnectionState.connected &&
            activeAlert?.retryLabel != null) {
          activeAlert = null;
        }
        notifyListeners();
      },
      onParticipantsUpdated: (list) {
        if (activeVoiceChannel != null) {
          voiceParticipants = list;
          voiceRoomsByChannel[activeVoiceChannel!.id] = list;
          notifyListeners();
        }
      },
      onLocalAudioActivity: (level, speaking) {
        final me = currentUser;
        if (me == null || activeVoiceChannel == null) return;
        bool changed = false;
        voiceParticipants = voiceParticipants.map((p) {
          if (p.userId == me.id && (p.speaking != speaking || p.audioLevel != level)) {
            changed = true;
            return p.copyWith(speaking: speaking, audioLevel: level);
          }
          return p;
        }).toList();
        if (changed) {
          _realtime.push('voice:${activeVoiceChannel!.id}', 'voice_state', {
            'muted': _voice.muted,
            'deafened': _voice.deafened,
            'speaking': speaking,
            'pttMode': _voice.pttMode,
            'cameraOn': _voice.cameraOn,
            'screenSharing': _voice.screenSharing,
            'audioLevel': level,
          });
        }
        notifyListeners();
      },
      onVideoStreamsChanged: () {
        _syncMyVoiceStateToPhoenix();
        notifyListeners();
      },
    );
  }

  static const _kTokenKey = 'voxguild_auth_token';
  static const _kSavedAccountsKey = 'voxguild_saved_accounts';

  final ApiClient api = ApiClient();
  final UserPreferences userPrefs = UserPreferences();
  late final RealtimeClient _realtime;
  late final VoiceService _voice;
  VoiceService get voiceService => _voice;

  bool get isStreamerModeActive =>
      userPrefs.isStreamerActive(isScreenSharing: _voice.screenSharing);

  bool initializing = true;
  bool loading = false;
  String? errorMessage;
  AppAlert? activeAlert;
  ReleaseManifest? availableUpdate;
  List<SavedAccount> savedAccounts = [];
  SavedAccount? pendingReauthAccount;

  UserProfile? currentUser;
  ActiveSection activeSection = ActiveSection.server;
  bool viewingVoiceStage = false;

  List<VoxServer> servers = [];
  VoxServer? selectedServer;
  List<Channel> channels = [];
  List<ServerRole> roles = [];
  List<ServerMember> members = [];
  Channel? selectedChannel;

  List<DmThread> dmThreads = [];
  DmThread? selectedDm;
  List<CustomEmojiAsset> customAssets = [];

  List<CustomEmojiAsset> get customEmojis =>
      customAssets.where((a) => a.kind == 'EMOJI').toList();

  List<CustomEmojiAsset> get customGifs =>
      customAssets.where((a) => a.kind == 'GIF' || a.isAnimated).toList();

  List<ChatMessage> messages = [];
  ChatMessage? replyingTo;
  String? typingLabel;
  Timer? _typingClearTimer;

  // Live voice state
  Channel? activeVoiceChannel;
  List<VoiceParticipant> voiceParticipants = [];
  Map<String, List<VoiceParticipant>> voiceRoomsByChannel = {};
  VoiceDiagnostics voiceDiagnostics = const VoiceDiagnostics(
    state: VoiceConnectionState.disconnected,
    headline: '',
  );

  VoiceConnectionState get voiceState => voiceDiagnostics.state;
  String get voiceStatusLabel => voiceDiagnostics.headline;
  bool get voiceMuted => _voice.muted;
  bool get voiceDeafened => _voice.deafened;
  bool get voicePttMode => _voice.pttMode;
  bool get voicePttPressed => _voice.pttPressed;
  bool get voiceLoopback => _voice.loopback;
  bool get voiceCameraOn => _voice.cameraOn;
  bool get voiceScreenSharing => _voice.screenSharing;
  bool get voiceMicAvailable => _voice.micAvailable;
  int get voiceLiveMicLevel => _voice.liveMicLevel;

  void dismissAlert() {
    activeAlert = null;
    notifyListeners();
  }

  void reportError(String title, Object error, {Future<void> Function()? onRetry}) {
    SoundEffects.instance.play(VoxSound.error);
    activeAlert = AppAlert(
      severity: AlertSeverity.error,
      title: title,
      details: SecuritySanitizer.redact(error),
      retryLabel: onRetry != null ? 'Tentar novamente' : null,
      onRetry: onRetry,
    );
    notifyListeners();
  }

  ServerMember? get myMembership {
    final uid = currentUser?.id;
    if (uid == null) return null;
    for (final m in members) {
      if (m.userId == uid) return m;
    }
    return null;
  }

  List<Channel> get textChannels =>
      channels.where((c) => c.type == ChannelType.text).toList();

  List<Channel> get voiceChannels =>
      channels.where((c) => c.type == ChannelType.voice).toList();

  Future<void> bootstrap() async {
    try {
      await VoxConfig.loadRuntimeConfig();
      await userPrefs.load();
      VoxColors.applyPreferences(userPrefs);
      SoundEffects.instance.configure(
        enabled: userPrefs.uiSoundsEnabled,
        volume: userPrefs.uiSoundVolume,
      );
      await _voice.loadPreferences();
      await _loadSavedAccounts();
      final prefs = await SharedPreferences.getInstance();
      final savedToken = await DpapiSecureStore.readSecret(prefs, _kTokenKey);
      if (savedToken != null && savedToken.isNotEmpty) {
        api.token = savedToken;
        try {
          final refreshed = await api.refreshAuthSession();
          final activeToken = refreshed.token.isNotEmpty ? refreshed.token : savedToken;
          api.token = activeToken;
          currentUser = refreshed.user;
          await DpapiSecureStore.writeSecret(prefs, _kTokenKey, activeToken);
          await _rememberAccount(activeToken, currentUser!);
          _realtime.connect(activeToken);
          _realtime.joinTopic('presence:lobby');
          await refreshHome();
        } on ApiException catch (e) {
          api.token = null;
          currentUser = null;
          if (e.statusCode == 401 || e.statusCode == 403) {
            await prefs.remove(_kTokenKey);
            await _markTokenExpiredInSavedAccounts(savedToken);
          }
        }
      }
      unawaited(checkForUpdatesSilently());
    } catch (_) {
      api.token = null;
      currentUser = null;
    } finally {
      initializing = false;
      notifyListeners();
    }
  }

  Future<void> checkForUpdatesSilently() async {
    final m = await UpdateService.checkLatest();
    if (m != null && m.isNewerThanCurrent) {
      availableUpdate = m;
      notifyListeners();
    }
  }

  Future<void> _loadSavedAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = await DpapiSecureStore.readSecret(prefs, _kSavedAccountsKey);
      if (raw != null && raw.isNotEmpty) {
        final list = jsonDecode(raw) as List<dynamic>;
        savedAccounts = list
            .map((e) => SavedAccount.fromJson(e as Map<String, dynamic>))
            .where((a) => a.user.id.isNotEmpty)
            .toList();
      }
    } catch (_) {}
  }

  Future<void> _markTokenExpiredInSavedAccounts(String expiredToken) async {
    bool changed = false;
    savedAccounts = savedAccounts.map((a) {
      if (a.token == expiredToken && a.token.isNotEmpty) {
        changed = true;
        final downgraded = a.withoutToken();
        pendingReauthAccount ??= downgraded;
        return downgraded;
      }
      return a;
    }).toList();
    if (changed) {
      await _persistSavedAccounts();
    }
  }

  Future<void> _rememberAccount(String token, UserProfile user) async {
    // Preserve known email from existing saved record if partial payload omitted it
    String? knownEmail = user.email;
    if (knownEmail == null || knownEmail.isEmpty) {
      for (final existing in savedAccounts) {
        if (existing.user.id == user.id &&
            existing.user.email != null &&
            existing.user.email!.isNotEmpty) {
          knownEmail = existing.user.email;
          break;
        }
      }
    }
    final mergedUser = (knownEmail != null && knownEmail != user.email)
        ? UserProfile(
            id: user.id,
            displayName: user.displayName,
            handle: user.handle,
            avatarColor: user.avatarColor,
            email: knownEmail,
            photoUrl: user.photoUrl,
            bannerColor: user.bannerColor,
            bannerUrl: user.bannerUrl,
            bannerStyle: user.bannerStyle,
            profileFlag: user.profileFlag,
            avatarFrame: user.avatarFrame,
            bio: user.bio,
            pronouns: user.pronouns,
            status: user.status,
            statusEmoji: user.statusEmoji,
            customStatus: user.customStatus,
            allowDms: user.allowDms,
            createdAt: user.createdAt,
          )
        : user;

    savedAccounts = [
      SavedAccount(token: token, user: mergedUser),
      ...savedAccounts.where((a) => a.user.id != user.id),
    ];
    await _persistSavedAccounts();
  }

  Future<void> _persistSavedAccounts() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await DpapiSecureStore.writeSecret(
        prefs,
        _kSavedAccountsKey,
        jsonEncode(savedAccounts.map((a) => a.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> login(String email, String password) async {
    await _runAuth(() => api.login(email: email, password: password));
  }

  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    required String handle,
    String avatarColor = '#5865F2',
  }) async {
    await _runAuth(() => api.register(
          email: email,
          password: password,
          displayName: displayName,
          handle: handle,
          avatarColor: avatarColor,
        ));
  }

  Future<void> _runAuth(Future<({String token, UserProfile user})> Function() call) async {
    loading = true;
    errorMessage = null;
    activeAlert = null;
    notifyListeners();
    try {
      final res = await call();
      api.token = res.token;
      currentUser = res.user;
      pendingReauthAccount = null;
      final prefs = await SharedPreferences.getInstance();
      await DpapiSecureStore.writeSecret(prefs, _kTokenKey, res.token);
      await _rememberAccount(res.token, res.user);
      _realtime.connect(res.token);
      _realtime.joinTopic('presence:lobby');
      await refreshHome();
      unawaited(checkForUpdatesSilently());
    } catch (e) {
      errorMessage = SecuritySanitizer.redact(e);
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> logout({
    bool revokeSession = true,
    bool removeSavedAccount = false,
  }) async {
    final exitingUser = currentUser;
    await leaveVoice(playSound: false);
    if (revokeSession) {
      await api.logoutServer();
    }
    _realtime.disconnect();
    api.token = null;
    currentUser = null;
    activeAlert = null;
    errorMessage = null;
    servers = [];
    selectedServer = null;
    channels = [];
    members = [];
    roles = [];
    selectedChannel = null;
    dmThreads = [];
    selectedDm = null;
    customAssets = [];
    messages = [];
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kTokenKey);
    if (exitingUser != null) {
      if (removeSavedAccount) {
        savedAccounts = savedAccounts.where((a) => a.user.id != exitingUser.id).toList();
        await _persistSavedAccounts();
      } else if (revokeSession) {
        // Keep the account remembered on the login screen, requiring password next time
        savedAccounts = savedAccounts
            .map((a) => a.user.id == exitingUser.id ? SavedAccount(token: '', user: exitingUser) : a)
            .toList();
        if (!savedAccounts.any((a) => a.user.id == exitingUser.id)) {
          savedAccounts = [SavedAccount(token: '', user: exitingUser), ...savedAccounts];
        }
        await _persistSavedAccounts();
      }
    }
    notifyListeners();
  }

  /// Explicitly forgets a saved account from this computer when the user clicks the 'X' button.
  Future<void> forgetSavedAccount(String userId) async {
    savedAccounts = savedAccounts.where((a) => a.user.id != userId).toList();
    if (pendingReauthAccount?.user.id == userId) {
      pendingReauthAccount = null;
      errorMessage = null;
    }
    await _persistSavedAccounts();
    notifyListeners();
  }

  void selectAccountForPasswordLogin(SavedAccount? account) {
    pendingReauthAccount = account;
    errorMessage = null;
    notifyListeners();
  }

  /// Keeps the current account's 1-click session active and opens the Login screen to add/switch accounts.
  Future<void> prepareSwitchToNewAccount() async {
    pendingReauthAccount = null;
    await logout(revokeSession: false, removeSavedAccount: false);
  }

  /// Switches into a saved account in 1 click, NEVER deleting the saved account if re-auth is needed.
  Future<SavedAccountSwitchResult> switchToSavedAccount(SavedAccount account) async {
    if (!account.hasActiveSession) {
      if (currentUser != null) {
        await logout(revokeSession: false, removeSavedAccount: false);
      }
      pendingReauthAccount = account;
      errorMessage = null;
      notifyListeners();
      return SavedAccountSwitchResult.needsPassword;
    }

    await leaveVoice(playSound: false);
    _realtime.disconnect();
    loading = true;
    activeAlert = null;
    errorMessage = null;
    servers = [];
    selectedServer = null;
    channels = [];
    members = [];
    roles = [];
    selectedChannel = null;
    dmThreads = [];
    selectedDm = null;
    customAssets = [];
    messages = [];
    notifyListeners();

    try {
      api.token = account.token;
      final refreshed = await api.refreshAuthSession();
      final activeToken = refreshed.token.isNotEmpty ? refreshed.token : account.token;
      final freshUser = refreshed.user;
      api.token = activeToken;
      currentUser = freshUser;
      pendingReauthAccount = null;
      final prefs = await SharedPreferences.getInstance();
      await DpapiSecureStore.writeSecret(prefs, _kTokenKey, activeToken);
      await _rememberAccount(activeToken, freshUser);
      _realtime.connect(activeToken);
      _realtime.joinTopic('presence:lobby');
      await refreshHome();
      return SavedAccountSwitchResult.loggedIn;
    } on ApiException catch (e) {
      api.token = null;
      currentUser = null;
      if (e.statusCode == 401 || e.statusCode == 403) {
        final downgraded = account.withoutToken();
        savedAccounts = savedAccounts
            .map((a) => a.user.id == account.user.id ? downgraded : a)
            .toList();
        await _persistSavedAccounts();
        pendingReauthAccount = downgraded;
        errorMessage =
            'A sessão de ${account.user.displayName} (@${account.user.handle}) expirou. Digite sua senha para entrar.';
        return SavedAccountSwitchResult.needsPassword;
      }
      errorMessage = SecuritySanitizer.redact(e);
      return SavedAccountSwitchResult.networkError;
    } catch (e) {
      // Network error / server unreachable: keep saved token intact so 1-click still works once online!
      api.token = null;
      currentUser = null;
      errorMessage =
          'Não foi possível conectar ao servidor para abrir @${account.user.handle}: ${SecuritySanitizer.redact(e)}';
      return SavedAccountSwitchResult.networkError;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshHome() async {
    try {
      final results = await Future.wait([
        api.listServers(),
        api.listDmThreads(),
        api.listCustomAssets().catchError((_) => <CustomEmojiAsset>[]),
      ]);
      servers = results[0] as List<VoxServer>;
      dmThreads = results[1] as List<DmThread>;
      customAssets = results[2] as List<CustomEmojiAsset>;
      if (selectedServer == null && servers.isNotEmpty) {
        await selectServer(servers.first);
      } else {
        notifyListeners();
      }
    } catch (e) {
      reportError('Falha ao carregar servidores', e, onRetry: refreshHome);
    }
  }

  Future<void> selectServer(VoxServer server) async {
    if (selectedServer != null && selectedServer!.id != server.id) {
      _realtime.leaveTopic('server:${selectedServer!.id}');
    }
    if (selectedDm != null) {
      _realtime.leaveTopic('dm:${selectedDm!.id}');
      selectedDm = null;
    }
    activeSection = ActiveSection.server;
    viewingVoiceStage = false;
    selectedServer = server;
    replyingTo = null;
    notifyListeners();

    try {
      final details = await api.getServerDetails(server.id);
      selectedServer = VoxServer.fromJson(details['server'] as Map<String, dynamic>);
      channels = (details['channels'] as List<dynamic>? ?? [])
          .map((e) => Channel.fromJson(e as Map<String, dynamic>))
          .toList();
      roles = (details['roles'] as List<dynamic>? ?? [])
          .map((e) => ServerRole.fromJson(e as Map<String, dynamic>))
          .toList();
      members = (details['members'] as List<dynamic>? ?? [])
          .map((e) => ServerMember.fromJson(e as Map<String, dynamic>))
          .toList();

      _realtime.joinTopic('server:${server.id}');

      final firstText = textChannels.isNotEmpty ? textChannels.first : null;
      if (firstText != null) {
        await selectChannel(firstText);
      } else if (channels.isNotEmpty) {
        await selectChannel(channels.first);
      } else {
        selectedChannel = null;
        messages = [];
        notifyListeners();
      }
    } catch (e) {
      reportError('Não foi possível abrir o servidor ${server.name}', e,
          onRetry: () => selectServer(server));
    }
  }

  Future<void> selectChannel(Channel channel) async {
    if (channel.type == ChannelType.voice) {
      activeSection = ActiveSection.server;
      viewingVoiceStage = true;
      if (activeVoiceChannel?.id == channel.id &&
          (voiceState == VoiceConnectionState.connected ||
              voiceState == VoiceConnectionState.warning ||
              voiceState == VoiceConnectionState.connecting)) {
        notifyListeners();
        return;
      }
      await joinVoice(channel);
      return;
    }

    if (selectedChannel != null && selectedChannel!.id != channel.id) {
      _realtime.leaveTopic('channel:${selectedChannel!.id}');
    }
    activeSection = ActiveSection.server;
    viewingVoiceStage = false;
    selectedChannel = channel;
    selectedDm = null;
    replyingTo = null;
    notifyListeners();

    try {
      messages = await api.listMessages(channel.id);
      _realtime.joinTopic('channel:${channel.id}');
      notifyListeners();
    } catch (e) {
      reportError('Erro ao carregar #${channel.name}', e,
          onRetry: () => selectChannel(channel));
    }
  }

  void openVoiceStage() {
    if (activeVoiceChannel == null) return;
    activeSection = ActiveSection.server;
    viewingVoiceStage = true;
    notifyListeners();
  }

  void hideVoiceStageToChat() {
    viewingVoiceStage = false;
    if (selectedChannel == null && textChannels.isNotEmpty) {
      selectChannel(textChannels.first);
    } else {
      notifyListeners();
    }
  }

  Future<void> openDmSection() async {
    if (selectedChannel != null) {
      _realtime.leaveTopic('channel:${selectedChannel!.id}');
    }
    activeSection = ActiveSection.dms;
    viewingVoiceStage = false;
    try {
      dmThreads = await api.listDmThreads();
      if (selectedDm == null && dmThreads.isNotEmpty) {
        await selectDmThread(dmThreads.first);
      } else {
        notifyListeners();
      }
    } catch (e) {
      reportError('Falha ao carregar mensagens diretas', e, onRetry: openDmSection);
    }
  }

  Future<void> selectDmThread(DmThread thread) async {
    if (selectedDm != null && selectedDm!.id != thread.id) {
      _realtime.leaveTopic('dm:${selectedDm!.id}');
    }
    activeSection = ActiveSection.dms;
    viewingVoiceStage = false;
    selectedDm = thread;
    replyingTo = null;
    notifyListeners();

    try {
      messages = await api.listDmMessages(thread.id);
      _realtime.joinTopic('dm:${thread.id}');
      notifyListeners();
    } catch (e) {
      reportError('Falha ao carregar conversa com ${thread.peer.displayName}', e,
          onRetry: () => selectDmThread(thread));
    }
  }

  Future<void> startDmWith(String peerId) async {
    try {
      final thread = await api.openDm(peerId);
      dmThreads = await api.listDmThreads();
      await selectDmThread(thread);
    } catch (e) {
      reportError('Não foi possível abrir a mensagem direta', e);
    }
  }

  Future<void> createServer({
    required String name,
    String? description,
    String accentColor = '#5865F2',
  }) async {
    try {
      final details = await api.createServer(
        name: name,
        description: description,
        accentColor: accentColor,
      );
      final srv = VoxServer.fromJson(details['server'] as Map<String, dynamic>);
      servers = [...servers, srv];
      await selectServer(srv);
    } catch (e) {
      reportError('Falha ao criar servidor', e);
      rethrow;
    }
  }

  Future<void> joinServerByInvite(String code) async {
    try {
      final details = await api.joinByInvite(code);
      final srv = VoxServer.fromJson(details['server'] as Map<String, dynamic>);
      if (!servers.any((s) => s.id == srv.id)) {
        servers = [...servers, srv];
      }
      await selectServer(srv);
    } catch (e) {
      reportError('Falha ao usar convite', e);
      rethrow;
    }
  }

  Future<void> createChannel({
    required String name,
    required ChannelType type,
    String? topic,
  }) async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      final ch = await api.createChannel(serverId: srv.id, name: name, type: type, topic: topic);
      if (!channels.any((c) => c.id == ch.id)) {
        channels = [...channels, ch];
      }
      if (ch.type == ChannelType.text) {
        await selectChannel(ch);
      } else {
        notifyListeners();
      }
    } catch (e) {
      reportError('Não foi possível criar o canal', e);
      rethrow;
    }
  }

  Future<void> createRole({
    required String name,
    required String colorHex,
    bool canManageChannels = false,
    bool canManageRoles = false,
    bool canModerateMessages = false,
    bool canKickMembers = false,
  }) async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      final role = await api.createRole(
        serverId: srv.id,
        name: name,
        colorHex: colorHex,
        canManageChannels: canManageChannels,
        canManageRoles: canManageRoles,
        canModerateMessages: canModerateMessages,
        canKickMembers: canKickMembers,
      );
      roles = [role, ...roles];
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível criar o cargo', e);
    }
  }

  Future<void> assignMemberRole(String userId, String roleId) async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      final updated = await api.assignRole(srv.id, userId, roleId);
      members = members.map((m) => m.userId == userId ? updated : m).toList();
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível alterar o cargo do membro', e);
    }
  }

  Future<void> kickMember(String userId) async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      await api.kickMember(srv.id, userId);
      members = members.where((m) => m.userId != userId).toList();
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível expulsar o membro', e);
    }
  }

  void setReplyTarget(ChatMessage? msg) {
    replyingTo = msg;
    notifyListeners();
  }

  Future<void> sendMessage(String text, {Uint8List? imageBytes, String? imageName}) async {
    try {
      String? uploadedUrl;
      if (imageBytes != null && imageName != null) {
        uploadedUrl = await api.uploadImageBytes(imageBytes, imageName);
      }
      final trimmed = text.trim();
      if (trimmed.isEmpty && uploadedUrl == null) return;

      final replyId = replyingTo?.id;
      replyingTo = null;

      if (activeSection == ActiveSection.dms && selectedDm != null) {
        final msg = await api.sendDmMessage(
          threadId: selectedDm!.id,
          content: trimmed,
          imageUrl: uploadedUrl,
          replyToMessageId: replyId,
        );
        _upsertMessage(msg);
      } else if (selectedChannel != null) {
        final msg = await api.sendMessage(
          channelId: selectedChannel!.id,
          content: trimmed,
          imageUrl: uploadedUrl,
          replyToMessageId: replyId,
        );
        _upsertMessage(msg);
      }
      notifyListeners();
    } catch (e) {
      reportError('Falha ao enviar mensagem', e);
      rethrow;
    }
  }

  Future<void> toggleReaction(String messageId, String emoji) async {
    try {
      if (activeSection == ActiveSection.dms && selectedDm != null) {
        final updated = await api.toggleDmReaction(selectedDm!.id, messageId, emoji);
        _upsertMessage(updated);
      } else if (selectedChannel != null) {
        final updated = await api.toggleReaction(selectedChannel!.id, messageId, emoji);
        _upsertMessage(updated);
      }
      notifyListeners();
    } catch (e) {
      reportError('Falha ao reagir à mensagem', e);
    }
  }

  Future<void> deleteMessage(String messageId) async {
    if (selectedChannel == null) return;
    try {
      await api.deleteMessage(selectedChannel!.id, messageId);
      messages = messages.where((m) => m.id != messageId).toList();
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível excluir a mensagem', e);
    }
  }

  void sendTyping() {
    if (activeSection == ActiveSection.dms && selectedDm != null) {
      _realtime.push('dm:${selectedDm!.id}', 'typing', {});
    } else if (selectedChannel != null) {
      _realtime.push('channel:${selectedChannel!.id}', 'typing', {});
    }
  }

  Future<void> updateUserPreferences(void Function(UserPreferences p) mutate) async {
    mutate(userPrefs);
    VoxColors.applyPreferences(userPrefs);
    SoundEffects.instance.configure(
      enabled: userPrefs.uiSoundsEnabled,
      volume: userPrefs.uiSoundVolume,
    );
    await userPrefs.save();
    notifyListeners();
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await api.changePassword(
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
    api.token = res.token;
    currentUser = res.user;
    final prefs = await SharedPreferences.getInstance();
    await DpapiSecureStore.writeSecret(prefs, _kTokenKey, res.token);
    await _rememberAccount(res.token, res.user);
    notifyListeners();
  }

  Future<void> updateProfile({
    String? displayName,
    String? avatarColor,
    String? photoUrl,
    String? bannerColor,
    String? bannerUrl,
    String? bannerStyle,
    String? profileFlag,
    String? avatarFrame,
    String? bio,
    String? pronouns,
    PresenceStatus? status,
    String? statusEmoji,
    String? customStatus,
    bool? allowDms,
  }) async {
    try {
      final updated = await api.updateMe(
        displayName: displayName,
        avatarColor: avatarColor,
        photoUrl: photoUrl,
        bannerColor: bannerColor,
        bannerUrl: bannerUrl,
        bannerStyle: bannerStyle,
        profileFlag: profileFlag,
        avatarFrame: avatarFrame,
        bio: bio,
        pronouns: pronouns,
        status: status,
        statusEmoji: statusEmoji,
        customStatus: customStatus,
        allowDms: allowDms,
      );
      currentUser = updated;
      await _rememberAccount(api.token ?? '', updated);
      _applyUpdatedUserToCaches(updated);
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível atualizar seu perfil', e);
      rethrow;
    }
  }

  Future<ServerMember> updateServerProfile({
    required String serverId,
    String? nickname,
    String? serverAvatarUrl,
    String? serverBannerUrl,
  }) async {
    final updated = await api.updateMyServerProfile(
      serverId: serverId,
      nickname: nickname,
      serverAvatarUrl: serverAvatarUrl,
      serverBannerUrl: serverBannerUrl,
    );
    if (selectedServer?.id == serverId) {
      members = members.map((m) => m.userId == updated.userId ? updated : m).toList();
      messages = messages.map((msg) {
        if (msg.authorId == updated.userId) {
          return ChatMessage(
            id: msg.id,
            authorId: msg.authorId,
            authorName: updated.displayName,
            authorHandle: updated.handle,
            authorAvatarColor: updated.avatarColor,
            authorPhotoUrl: updated.photoUrl,
            authorAvatarFrame: updated.avatarFrame,
            authorRoleName: msg.authorRoleName,
            authorRoleColor: msg.authorRoleColor,
            content: msg.content,
            imageUrl: msg.imageUrl,
            replyToMessageId: msg.replyToMessageId,
            replyToAuthorName: msg.replyToAuthorName,
            replyToPreview: msg.replyToPreview,
            reactions: msg.reactions,
            edited: msg.edited,
            createdAt: msg.createdAt,
          );
        }
        return msg;
      }).toList();
    }
    notifyListeners();
    return updated;
  }

  Future<CustomEmojiAsset> uploadAndCreateCustomAsset({
    required Uint8List bytes,
    required String filename,
    required String name,
    String kind = 'EMOJI',
    String? serverId,
  }) async {
    final uploadedUrl = await api.uploadImageBytes(bytes, filename);
    final created = await api.createCustomAsset(
      name: name,
      imageUrl: uploadedUrl,
      kind: kind,
      serverId: serverId,
    );
    customAssets = [created, ...customAssets.where((a) => a.id != created.id)];
    notifyListeners();
    return created;
  }

  Future<void> deleteCustomAsset(String assetId) async {
    await api.deleteCustomAsset(assetId);
    customAssets = customAssets.where((a) => a.id != assetId).toList();
    notifyListeners();
  }

  Future<void> sendExistingMediaUrl(String mediaUrl, {String caption = ''}) async {
    final replyId = replyingTo?.id;
    replyingTo = null;
    if (activeSection == ActiveSection.dms && selectedDm != null) {
      final msg = await api.sendDmMessage(
        threadId: selectedDm!.id,
        content: caption.trim(),
        imageUrl: mediaUrl,
        replyToMessageId: replyId,
      );
      _upsertMessage(msg);
    } else if (selectedChannel != null) {
      final msg = await api.sendMessage(
        channelId: selectedChannel!.id,
        content: caption.trim(),
        imageUrl: mediaUrl,
        replyToMessageId: replyId,
      );
      _upsertMessage(msg);
    }
    notifyListeners();
  }

  void _applyUpdatedUserToCaches(UserProfile u) {
    members = members.map((m) {
      if (m.userId == u.id) {
        final effectiveName =
            (m.nickname != null && m.nickname!.trim().isNotEmpty) ? m.nickname! : u.displayName;
        return ServerMember(
          id: m.id,
          userId: m.userId,
          serverId: m.serverId,
          displayName: effectiveName,
          globalDisplayName: u.displayName,
          nickname: m.nickname,
          handle: u.handle,
          avatarColor: u.avatarColor,
          photoUrl: m.serverAvatarUrl ?? u.photoUrl,
          serverAvatarUrl: m.serverAvatarUrl,
          bannerColor: u.bannerColor,
          bannerUrl: m.serverBannerUrl ?? u.bannerUrl,
          serverBannerUrl: m.serverBannerUrl,
          bannerStyle: u.bannerStyle,
          profileFlag: u.profileFlag,
          avatarFrame: u.avatarFrame,
          bio: u.bio,
          pronouns: u.pronouns,
          status: u.status,
          statusEmoji: u.statusEmoji,
          customStatus: u.customStatus,
          isOwner: m.isOwner,
          roleId: m.roleId,
          roleName: m.roleName,
          roleColor: m.roleColor,
          rolePriority: m.rolePriority,
          canManageChannels: m.canManageChannels,
          canManageRoles: m.canManageRoles,
          canModerateMessages: m.canModerateMessages,
          canKickMembers: m.canKickMembers,
          joinedAt: m.joinedAt,
        );
      }
      return m;
    }).toList();

    dmThreads = dmThreads.map((t) {
      if (t.peer.id == u.id) {
        return DmThread(
          id: t.id,
          peer: u,
          lastMessagePreview: t.lastMessagePreview,
          lastMessageAt: t.lastMessageAt,
        );
      }
      return t;
    }).toList();

    if (selectedDm != null && selectedDm!.peer.id == u.id) {
      selectedDm = DmThread(
        id: selectedDm!.id,
        peer: u,
        lastMessagePreview: selectedDm!.lastMessagePreview,
        lastMessageAt: selectedDm!.lastMessageAt,
      );
    }

    messages = messages.map((msg) {
      if (msg.authorId == u.id) {
        return ChatMessage(
          id: msg.id,
          authorId: msg.authorId,
          authorName: u.displayName,
          authorHandle: u.handle,
          authorAvatarColor: u.avatarColor,
          authorPhotoUrl: u.photoUrl,
          authorAvatarFrame: u.avatarFrame,
          authorRoleName: msg.authorRoleName,
          authorRoleColor: msg.authorRoleColor,
          content: msg.content,
          imageUrl: msg.imageUrl,
          replyToMessageId: msg.replyToMessageId,
          replyToAuthorName: msg.replyToAuthorName,
          replyToPreview: msg.replyToPreview,
          reactions: msg.reactions,
          edited: msg.edited,
          createdAt: msg.createdAt,
        );
      }
      return msg;
    }).toList();
  }

  // ==============================
  // Voice Channel Actions
  // ==============================

  Future<void> joinVoice(Channel channel) async {
    final prevCh = activeVoiceChannel;
    if (prevCh != null && prevCh.id != channel.id) {
      _realtime.leaveTopic('voice:${prevCh.id}');
      final meId = currentUser?.id;
      if (meId != null && voiceRoomsByChannel.containsKey(prevCh.id)) {
        voiceRoomsByChannel[prevCh.id] =
            voiceRoomsByChannel[prevCh.id]!.where((p) => p.userId != meId).toList();
      }
    }

    activeVoiceChannel = channel;
    viewingVoiceStage = true;
    final initialMe = currentUser != null
        ? VoiceParticipant(
            userId: currentUser!.id,
            displayName: currentUser!.displayName,
            avatarColor: currentUser!.avatarColor,
            roleColor: myMembership?.roleColor,
          )
        : null;
    voiceParticipants = [if (initialMe != null) initialMe];
    voiceRoomsByChannel[channel.id] = voiceParticipants;
    notifyListeners();

    try {
      final session = await api.issueVoiceToken(channel.id);
      if (activeVoiceChannel?.id != channel.id) return;
      _realtime.joinTopic('voice:${channel.id}', {
        'muted': userPrefs.joinMutedByDefault,
        'pttMode': userPrefs.defaultPttOnJoin,
      });
      await _voice.join(
        session,
        startInPtt: userPrefs.defaultPttOnJoin,
        startMuted: userPrefs.joinMutedByDefault,
      );
      _syncMyVoiceStateToPhoenix();
    } catch (e) {
      if (activeVoiceChannel?.id != channel.id) return;
      if (voiceDiagnostics.state != VoiceConnectionState.error) {
        SoundEffects.instance.play(VoxSound.error);
        final detail = e.toString().replaceFirst('Exception: ', '');
        voiceDiagnostics = VoiceDiagnostics(
          state: VoiceConnectionState.error,
          headline: 'Falha ao iniciar canal de voz',
          details: detail,
        );
        activeAlert = AppAlert(
          severity: AlertSeverity.error,
          title: 'Falha ao entrar em ${channel.name}',
          details: detail,
          retryLabel: 'Tentar novamente',
          onRetry: () => retryVoice(),
        );
      }
      notifyListeners();
    }
  }

  Future<void> retryVoice() async {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    activeAlert = null;
    await joinVoice(ch);
  }

  /// Instant synchronous UI disconnect + sound cue; native WebRTC teardown runs asynchronously.
  Future<void> leaveVoice({bool playSound = true}) async {
    final oldCh = activeVoiceChannel;
    if (oldCh == null && voiceState == VoiceConnectionState.disconnected) return;

    if (playSound) {
      SoundEffects.instance.play(VoxSound.leave);
    }

    if (oldCh != null) {
      _realtime.leaveTopic('voice:${oldCh.id}');
      final meId = currentUser?.id;
      if (meId != null && voiceRoomsByChannel.containsKey(oldCh.id)) {
        voiceRoomsByChannel[oldCh.id] =
            voiceRoomsByChannel[oldCh.id]!.where((p) => p.userId != meId).toList();
      }
    }

    activeVoiceChannel = null;
    viewingVoiceStage = false;
    voiceParticipants = [];
    voiceDiagnostics = const VoiceDiagnostics(
      state: VoiceConnectionState.disconnected,
      headline: '',
    );
    if (activeAlert?.retryLabel != null) {
      activeAlert = null;
    }

    // Ensure a text channel is visible immediately upon leaving voice
    if (selectedChannel == null && textChannels.isNotEmpty) {
      selectedChannel = textChannels.first;
    }
    notifyListeners();

    await _voice.leave();
  }

  void toggleVoiceMute() {
    if (!_voice.micAvailable) {
      SoundEffects.instance.play(VoxSound.error);
      activeAlert = AppAlert(
        severity: AlertSeverity.warning,
        title: 'Microfone indisponível',
        details:
            'Nenhum microfone ativo foi liberado pelo sistema. Verifique as permissões de microfone do Windows e clique em Reconectar.',
        retryLabel: 'Reconectar voz',
        onRetry: retryVoice,
      );
      notifyListeners();
      return;
    }
    final nextMuted = !_voice.muted;
    SoundEffects.instance.play(nextMuted ? VoxSound.mute : VoxSound.unmute);
    _voice.setMuted(nextMuted);
    _syncMyVoiceStateToPhoenix();
  }

  void toggleVoiceDeafen() {
    final nextDeafened = !_voice.deafened;
    SoundEffects.instance.play(nextDeafened ? VoxSound.deafen : VoxSound.unmute);
    _voice.setDeafened(nextDeafened);
    _syncMyVoiceStateToPhoenix();
  }

  void toggleVoicePttMode() {
    final nextPtt = !_voice.pttMode;
    SoundEffects.instance.play(nextPtt ? VoxSound.pttDown : VoxSound.pttUp);
    _voice.setPttMode(nextPtt);
    _syncMyVoiceStateToPhoenix();
  }

  void setVoicePttPressed(bool pressed) {
    if (!_voice.pttMode || _voice.pttPressed == pressed) return;
    SoundEffects.instance.play(pressed ? VoxSound.pttDown : VoxSound.pttUp);
    _voice.setPttPressed(pressed);
    _syncMyVoiceStateToPhoenix();
  }

  void toggleVoiceLoopback() {
    final next = !_voice.loopback;
    SoundEffects.instance.play(next ? VoxSound.unmute : VoxSound.mute);
    _voice.setLoopback(next);
    notifyListeners();
  }

  Future<void> toggleVoiceCamera() async {
    try {
      if (_voice.cameraOn) {
        SoundEffects.instance.play(VoxSound.mute);
        await _voice.disableCamera();
      } else {
        SoundEffects.instance.play(VoxSound.unmute);
        await _voice.enableCamera();
      }
      _syncMyVoiceStateToPhoenix();
    } catch (e) {
      reportError('Não foi possível abrir a câmera', e);
    }
  }

  Future<void> startVoiceScreenShare({
    DesktopCapturerSource? desktopSource,
    int fps = 30,
    int maxHeight = 1080,
  }) async {
    try {
      SoundEffects.instance.play(VoxSound.join);
      await _voice.startScreenShare(
        desktopSource: desktopSource,
        fps: fps,
        maxHeight: maxHeight,
      );
      _syncMyVoiceStateToPhoenix();
    } catch (e) {
      reportError('Não foi possível compartilhar a tela', e);
    }
  }

  Future<void> stopVoiceScreenShare() async {
    SoundEffects.instance.play(VoxSound.leave);
    await _voice.stopScreenShare();
    _syncMyVoiceStateToPhoenix();
  }

  void _syncMyVoiceStateToPhoenix() {
    final ch = activeVoiceChannel;
    final me = currentUser;
    if (ch == null || me == null) return;
    final state = {
      'muted': _voice.muted,
      'deafened': _voice.deafened,
      'speaking': _voice.isActivelySpeaking,
      'pttMode': _voice.pttMode,
      'cameraOn': _voice.cameraOn,
      'screenSharing': _voice.screenSharing,
      'audioLevel': _voice.liveMicLevel,
    };
    _realtime.push('voice:${ch.id}', 'voice_state', state);
    voiceParticipants = voiceParticipants.map((p) {
      if (p.userId == me.id) {
        return p.copyWith(
          muted: state['muted'] as bool,
          deafened: state['deafened'] as bool,
          speaking: state['speaking'] as bool,
          pttMode: state['pttMode'] as bool,
          cameraOn: state['cameraOn'] as bool,
          screenSharing: state['screenSharing'] as bool,
          audioLevel: state['audioLevel'] as int,
        );
      }
      return p;
    }).toList();
    voiceRoomsByChannel[ch.id] = voiceParticipants;
    notifyListeners();
  }

  void _onRealtimeEvent(String topic, String event, Map<String, dynamic> payload) {
    if (topic == 'presence:lobby' && event == 'user_updated') {
      final updated = UserProfile.fromJson(payload);
      if (currentUser?.id == updated.id) {
        currentUser = updated.copyWith();
      }
      _applyUpdatedUserToCaches(updated);
      notifyListeners();
      return;
    }
    if (topic.startsWith('channel:') || topic.startsWith('dm:')) {
      if (event == 'message_created' || event == 'message_updated') {
        final incoming = ChatMessage.fromJson(payload);
        final isNew = !messages.any((m) => m.id == incoming.id);
        _upsertMessage(incoming);
        if (event == 'message_created' &&
            isNew &&
            incoming.authorId != currentUser?.id &&
            userPrefs.messageSoundEnabled &&
            currentUser?.status != PresenceStatus.dnd) {
          SoundEffects.instance.play(VoxSound.message);
        }
        notifyListeners();
      } else if (event == 'message_deleted') {
        final id = payload['id']?.toString();
        messages = messages.where((m) => m.id != id).toList();
        notifyListeners();
      } else if (event == 'user_typing') {
        final name = payload['displayName']?.toString() ?? 'Alguém';
        typingLabel = '$name está digitando...';
        _typingClearTimer?.cancel();
        _typingClearTimer = Timer(const Duration(seconds: 3), () {
          typingLabel = null;
          notifyListeners();
        });
        notifyListeners();
      }
    } else if (topic.startsWith('server:')) {
      if (event == 'channel_created') {
        final ch = Channel.fromJson(payload);
        if (!channels.any((c) => c.id == ch.id)) channels = [...channels, ch];
        notifyListeners();
      } else if (event == 'role_created') {
        final role = ServerRole.fromJson(payload);
        if (!roles.any((r) => r.id == role.id)) roles = [role, ...roles];
        notifyListeners();
      } else if (event == 'member_joined') {
        final m = ServerMember.fromJson(payload);
        if (!members.any((e) => e.userId == m.userId)) members = [...members, m];
        notifyListeners();
      } else if (event == 'member_updated') {
        final m = ServerMember.fromJson(payload);
        members = members.map((e) => e.userId == m.userId ? m : e).toList();
        notifyListeners();
      } else if (event == 'member_kicked') {
        final kickedId = payload['userId']?.toString();
        members = members.where((e) => e.userId != kickedId).toList();
        notifyListeners();
      } else if (event == 'custom_emoji_created') {
        final created = CustomEmojiAsset.fromJson(payload);
        if (!customAssets.any((a) => a.id == created.id)) {
          customAssets = [created, ...customAssets];
          notifyListeners();
        }
      } else if (event == 'custom_emoji_deleted') {
        final id = payload['id']?.toString();
        customAssets = customAssets.where((a) => a.id != id).toList();
        notifyListeners();
      } else if (event == 'voice_room_updated') {
        final cid = payload['channelId']?.toString() ?? payload['channel_id']?.toString();
        final list = (payload['participants'] as List<dynamic>? ?? [])
            .map((e) => VoiceParticipant.fromJson(e as Map<String, dynamic>))
            .toList();
        if (cid != null) {
          // If we already left this channel locally, filter out stale self record
          final filtered = (activeVoiceChannel?.id != cid && currentUser != null)
              ? list.where((p) => p.userId != currentUser!.id).toList()
              : list;
          voiceRoomsByChannel[cid] = filtered;
          if (activeVoiceChannel?.id == cid && filtered.isNotEmpty) {
            voiceParticipants = filtered;
          }
          notifyListeners();
        }
      }
    } else if (topic.startsWith('voice:')) {
      final cid = topic.substring('voice:'.length);
      if (activeVoiceChannel?.id != cid) return;

      if (event == 'presence_state') {
        final list = <VoiceParticipant>[];
        payload.forEach((_, v) {
          if (v is Map<String, dynamic> && v['metas'] is List && (v['metas'] as List).isNotEmpty) {
            final meta = (v['metas'] as List).first;
            if (meta is Map<String, dynamic>) list.add(VoiceParticipant.fromJson(meta));
          }
        });
        if (list.isNotEmpty) {
          voiceParticipants = list;
          voiceRoomsByChannel[cid] = list;
          notifyListeners();
        }
      } else if (event == 'participant_state') {
        final uid = payload['userId']?.toString();
        voiceParticipants = voiceParticipants.map((p) {
          if (p.userId == uid) {
            return p.copyWith(
              muted: payload['muted'] as bool?,
              deafened: payload['deafened'] as bool?,
              speaking: payload['speaking'] as bool?,
              pttMode: payload['pttMode'] as bool?,
              cameraOn: payload['cameraOn'] as bool?,
              screenSharing: payload['screenSharing'] as bool?,
              audioLevel: (payload['audioLevel'] is num) ? (payload['audioLevel'] as num).toInt() : null,
            );
          }
          return p;
        }).toList();
        voiceRoomsByChannel[cid] = voiceParticipants;
        notifyListeners();
      }
    }
  }

  void _upsertMessage(ChatMessage msg) {
    final idx = messages.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      messages = [...messages]..[idx] = msg;
    } else {
      messages = [...messages, msg];
    }
  }

  @override
  void dispose() {
    _typingClearTimer?.cancel();
    _realtime.disconnect();
    _voice.leave();
    super.dispose();
  }
}
