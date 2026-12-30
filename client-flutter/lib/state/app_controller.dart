import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Offset;
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/config.dart';
import '../core/preferences.dart';
import '../core/security.dart';
import '../core/theme.dart';
import '../models/lounge_models.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../services/realtime_client.dart';
import '../services/sound_effects.dart';
import '../services/soundboard_service.dart';
import '../services/update_service.dart';
import '../services/voice_service.dart';

enum ActiveSection { server, dms }

enum FriendsTab { online, all, pending, blocked, add }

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
          final enriched = list.map(resolveVoiceParticipant).toList();
          voiceParticipants = enriched;
          voiceRoomsByChannel[activeVoiceChannel!.id] = enriched;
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
      onSoundboardPlayed: _handleIncomingSoundboard,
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
  bool viewingOverviewHub = true;
  bool viewingFriendsHub = false;
  FriendsTab activeFriendsTab = FriendsTab.online;

  // Dynamic Voice Call Lounge Modes (Grid, Poker Table Seats, Collaborative Whiteboard)
  VoiceStageMode voiceStageMode = VoiceStageMode.grid;
  final Map<String, int> voiceSeatByUser = {};
  List<WhiteboardStroke> whiteboardStrokes = [];
  List<WhiteboardNote> whiteboardNotes = [];
  List<WhiteboardImageItem> whiteboardImages = [];
  List<FriendshipEntry> friends = [];
  List<FriendshipEntry> incomingFriendRequests = [];
  List<FriendshipEntry> outgoingFriendRequests = [];
  List<FriendshipEntry> blockedUsers = [];
  List<CustomEmojiAsset> customAssets = [];

  int get pendingFriendsCount => incomingFriendRequests.length;

  List<FriendshipEntry> get onlineFriends =>
      friends.where((f) => f.user.status != PresenceStatus.offline).toList();

  FriendshipEntry? friendshipWith(String userId) {
    for (final f in friends) {
      if (f.user.id == userId) return f;
    }
    for (final f in incomingFriendRequests) {
      if (f.user.id == userId) return f;
    }
    for (final f in outgoingFriendRequests) {
      if (f.user.id == userId) return f;
    }
    for (final f in blockedUsers) {
      if (f.user.id == userId) return f;
    }
    return null;
  }

  String relationWith(String userId) {
    if (userId.isEmpty) return 'NONE';
    if (userId == currentUser?.id) return 'SELF';
    return friendshipWith(userId)?.relation ?? 'NONE';
  }

  /// Resolves live customized avatar photo, ornate frame, nickname, and role color
  /// for any voice room participant so call tiles & sidebar bubbles always stay personalized.
  VoiceParticipant resolveVoiceParticipant(VoiceParticipant p) {
    ServerMember? mem;
    for (final m in members) {
      if (m.userId == p.userId) {
        mem = m;
        break;
      }
    }
    final isMe = p.userId == currentUser?.id;
    final friendUser = friendshipWith(p.userId)?.user;

    final resolvedPhoto = (mem?.photoUrl != null && mem!.photoUrl!.isNotEmpty)
        ? mem.photoUrl
        : (isMe && currentUser?.photoUrl != null && currentUser!.photoUrl!.isNotEmpty)
            ? currentUser!.photoUrl
            : (friendUser?.photoUrl != null && friendUser!.photoUrl!.isNotEmpty)
                ? friendUser.photoUrl
                : p.photoUrl;

    final resolvedFrame = (mem != null && mem.avatarFrame.isNotEmpty && mem.avatarFrame != 'none')
        ? mem.avatarFrame
        : (isMe && currentUser != null && currentUser!.avatarFrame != 'none')
            ? currentUser!.avatarFrame
            : (friendUser != null && friendUser.avatarFrame != 'none')
                ? friendUser.avatarFrame
                : p.avatarFrame;

    final resolvedColor = mem?.avatarColor ??
        (isMe ? currentUser?.avatarColor : null) ??
        friendUser?.avatarColor ??
        p.avatarColor;

    final resolvedName = (mem != null && mem.displayName.trim().isNotEmpty)
        ? mem.displayName
        : (isMe && currentUser != null ? currentUser!.displayName : p.displayName);

    final resolvedRoleColor = mem?.roleColor ?? p.roleColor;

    return p.copyWith(
      displayName: resolvedName,
      avatarColor: resolvedColor,
      photoUrl: resolvedPhoto,
      avatarFrame: resolvedFrame,
      roleColor: resolvedRoleColor,
    );
  }

  List<CustomEmojiAsset> get customEmojis =>
      customAssets.where((a) => a.kind == 'EMOJI').toList();

  List<CustomEmojiAsset> get customGifs =>
      customAssets.where((a) => a.kind == 'GIF' || a.isAnimated).toList();

  List<ChatMessage> messages = [];
  ChatMessage? replyingTo;
  ChatMessage? editingMessage;
  String? typingLabel;
  Timer? _typingClearTimer;

  // Collapsible Channel Categories
  final Set<String> collapsedCategories = <String>{};

  // Thread Drawer State ("Tópicos")
  ChatMessage? activeThreadParent;
  List<ChatMessage> activeThreadMessages = [];
  bool loadingThread = false;

  // Incoming 1-on-1 DM Voice/Video Call Banner
  IncomingDmCallAlert? incomingDmCall;
  Timer? _incomingCallTimer;

  // Authoritative Real-Time Online/Offline Lobby Presence Map
  final Map<String, PresenceStatus> _liveLobbyPresence = <String, PresenceStatus>{};
  bool _hasLobbyPresenceSnapshot = false;

  PresenceStatus effectivePresenceFor(String userId, PresenceStatus fallback) {
    if (userId.isEmpty) return PresenceStatus.offline;
    if (userId == currentUser?.id) return currentUser?.status ?? fallback;
    if (!_hasLobbyPresenceSnapshot) return fallback;
    return _liveLobbyPresence[userId] ?? PresenceStatus.offline;
  }

  /// Finds which voice channel in the active sanctuary `userId` is currently talking in.
  Channel? voiceChannelWhereUserIs(String userId) {
    if (userId.isEmpty) return null;
    if (activeVoiceChannel != null &&
        voiceParticipants.any((p) => p.userId == userId)) {
      return activeVoiceChannel;
    }
    for (final entry in voiceRoomsByChannel.entries) {
      if (entry.value.any((p) => p.userId == userId)) {
        for (final ch in channels) {
          if (ch.id == entry.key) return ch;
        }
      }
    }
    return null;
  }

  void _syncPresenceAcrossCaches() {
    if (!_hasLobbyPresenceSnapshot) return;
    final myId = currentUser?.id;

    members = members.map((m) {
      if (m.userId == myId) return m;
      final live = _liveLobbyPresence[m.userId] ?? PresenceStatus.offline;
      return m.status == live ? m : m.copyWithStatus(live);
    }).toList();

    friends = friends.map((f) {
      final live = _liveLobbyPresence[f.user.id] ?? PresenceStatus.offline;
      return f.user.status == live ? f : f.copyWithUser(f.user.copyWith(status: live));
    }).toList();

    incomingFriendRequests = incomingFriendRequests.map((f) {
      final live = _liveLobbyPresence[f.user.id] ?? PresenceStatus.offline;
      return f.user.status == live ? f : f.copyWithUser(f.user.copyWith(status: live));
    }).toList();

    outgoingFriendRequests = outgoingFriendRequests.map((f) {
      final live = _liveLobbyPresence[f.user.id] ?? PresenceStatus.offline;
      return f.user.status == live ? f : f.copyWithUser(f.user.copyWith(status: live));
    }).toList();

    dmThreads = dmThreads.map((t) {
      final live = _liveLobbyPresence[t.peer.id] ?? PresenceStatus.offline;
      if (t.peer.status == live) return t;
      return DmThread(
        id: t.id,
        peer: t.peer.copyWith(status: live),
        lastMessagePreview: t.lastMessagePreview,
        lastMessageAt: t.lastMessageAt,
      );
    }).toList();

    if (selectedDm != null) {
      final live = _liveLobbyPresence[selectedDm!.peer.id] ?? PresenceStatus.offline;
      if (selectedDm!.peer.status != live) {
        selectedDm = DmThread(
          id: selectedDm!.id,
          peer: selectedDm!.peer.copyWith(status: live),
          lastMessagePreview: selectedDm!.lastMessagePreview,
          lastMessageAt: selectedDm!.lastMessageAt,
        );
      }
    }
  }

  Map<String, List<Channel>> get channelsByCategory {
    final grouped = <String, List<Channel>>{};
    for (final ch in channels) {
      final cat = ch.effectiveCategory;
      grouped.putIfAbsent(cat, () => <Channel>[]).add(ch);
    }
    return grouped;
  }

  bool isCategoryCollapsed(String category) =>
      collapsedCategories.contains(category.toUpperCase());

  void toggleCategoryCollapsed(String category) {
    final key = category.toUpperCase();
    if (collapsedCategories.contains(key)) {
      collapsedCategories.remove(key);
    } else {
      collapsedCategories.add(key);
    }
    notifyListeners();
  }

  double peerVolume(String userId) => _voice.peerVolumeFor(userId);

  Future<void> setPeerVolume(String userId, double multiplier) async {
    await _voice.setPeerVolume(userId, multiplier);
    notifyListeners();
  }

  // Live voice state
  Channel? activeVoiceChannel;
  List<VoiceParticipant> voiceParticipants = [];
  Map<String, List<VoiceParticipant>> voiceRoomsByChannel = {};
  VoiceDiagnostics voiceDiagnostics = const VoiceDiagnostics(
    state: VoiceConnectionState.disconnected,
    headline: '',
  );

  // Voice Channel Dedicated Side-Chat ("Chat da Call" rectangular right drawer)
  bool voiceSideChatOpen = false;
  int voiceSideChatUnread = 0;
  List<ChatMessage> voiceChatMessages = [];
  ChatMessage? voiceChatReplyingTo;
  String? voiceChatTypingLabel;
  Timer? _voiceTypingClearTimer;

  // Live Soundboard event toast
  ActiveSoundboardEvent? activeSoundboardEvent;
  Timer? _soundboardClearTimer;
  Timer? _cloudWarmTimer;

  // Instant 0ms Stale-While-Revalidate in-memory navigation & message caches
  final Map<
      String,
      ({
        VoxServer server,
        List<Channel> channels,
        List<ServerRole> roles,
        List<ServerMember> members,
      })> _serverBundleCache = {};
  final Map<String, List<ChatMessage>> _channelMessageCache = {};
  final Map<String, List<ChatMessage>> _dmMessageCache = {};

  void _startCloudKeepWarm() {
    _cloudWarmTimer?.cancel();
    unawaited(api.warmUpCloud());
    _cloudWarmTimer = Timer.periodic(const Duration(minutes: 4), (_) {
      unawaited(api.warmUpCloud());
    });
  }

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
      _startCloudKeepWarm();
      final prefs = await SharedPreferences.getInstance();
      final savedToken = await DpapiSecureStore.readSecret(prefs, _kTokenKey);
      if (savedToken != null && savedToken.isNotEmpty) {
        api.token = savedToken;
        // Fast-path: restore remembered profile immediately so UI unblocks faster
        for (final acc in savedAccounts) {
          if (acc.token == savedToken) {
            currentUser = acc.user;
            break;
          }
        }
        try {
          if (currentUser != null) {
            _realtime.connect(savedToken);
            _realtime.joinTopic('presence:lobby');
            final bootResults = await Future.wait([
              api.refreshAuthSession(),
              refreshHome(),
            ]);
            final refreshed = bootResults[0] as ({String token, UserProfile user});
            final activeToken = refreshed.token.isNotEmpty ? refreshed.token : savedToken;
            api.token = activeToken;
            currentUser = refreshed.user;
            await DpapiSecureStore.writeSecret(prefs, _kTokenKey, activeToken);
            await _rememberAccount(activeToken, currentUser!);
          } else {
            final refreshed = await api.refreshAuthSession();
            final activeToken = refreshed.token.isNotEmpty ? refreshed.token : savedToken;
            api.token = activeToken;
            currentUser = refreshed.user;
            await DpapiSecureStore.writeSecret(prefs, _kTokenKey, activeToken);
            await _rememberAccount(activeToken, currentUser!);
            _realtime.connect(activeToken);
            _realtime.joinTopic('presence:lobby');
            await refreshHome();
          }
        } on ApiException catch (e) {
          _realtime.disconnect();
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
    viewingFriendsHub = true;
    friends = [];
    incomingFriendRequests = [];
    outgoingFriendRequests = [];
    blockedUsers = [];
    customAssets = [];
    messages = [];
    _serverBundleCache.clear();
    _channelMessageCache.clear();
    _dmMessageCache.clear();
    _liveLobbyPresence.clear();
    _hasLobbyPresenceSnapshot = false;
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
    viewingFriendsHub = true;
    friends = [];
    incomingFriendRequests = [];
    outgoingFriendRequests = [];
    blockedUsers = [];
    customAssets = [];
    messages = [];
    _serverBundleCache.clear();
    _channelMessageCache.clear();
    _dmMessageCache.clear();
    _liveLobbyPresence.clear();
    _hasLobbyPresenceSnapshot = false;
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
        api.getFriendsOverview().catchError((_) => const FriendsOverview()),
      ]);
      servers = results[0] as List<VoxServer>;
      dmThreads = results[1] as List<DmThread>;
      customAssets = results[2] as List<CustomEmojiAsset>;
      _applyFriendsOverview(results[3] as FriendsOverview);

      // Subscribe to all user servers & warm voice/channel radar in background
      // so the Início dashboard always knows where friends are across all servers!
      for (final srv in servers) {
        _realtime.joinTopic('server:${srv.id}');
        unawaited(_warmServerRadarSilently(srv.id));
      }

      if (selectedServer == null && servers.isNotEmpty) {
        // Default landing on the smart Início Overview Hub while preloading first server
        activeSection = ActiveSection.dms;
        viewingOverviewHub = true;
        viewingFriendsHub = false;
        notifyListeners();
      } else {
        notifyListeners();
      }
    } catch (e) {
      reportError('Falha ao carregar servidores', e, onRetry: refreshHome);
    }
  }

  void _applyFriendsOverview(FriendsOverview overview) {
    friends = overview.friends;
    incomingFriendRequests = overview.incomingRequests;
    outgoingFriendRequests = overview.outgoingRequests;
    blockedUsers = overview.blocked;
    _syncPresenceAcrossCaches();
  }

  Future<void> refreshFriends() async {
    try {
      final overview = await api.getFriendsOverview();
      _applyFriendsOverview(overview);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _warmServerRadarSilently(String serverId) async {
    try {
      final details = await api.getServerDetails(serverId);
      final freshServer = VoxServer.fromJson(details['server'] as Map<String, dynamic>);
      final freshChannels = (details['channels'] as List<dynamic>? ?? [])
          .map((e) => Channel.fromJson(e as Map<String, dynamic>))
          .toList();
      final freshRoles = (details['roles'] as List<dynamic>? ?? [])
          .map((e) => ServerRole.fromJson(e as Map<String, dynamic>))
          .toList();
      final freshMembers = (details['members'] as List<dynamic>? ?? [])
          .map((e) => ServerMember.fromJson(e as Map<String, dynamic>))
          .toList();

      _serverBundleCache[serverId] = (
        server: freshServer,
        channels: freshChannels,
        roles: freshRoles,
        members: freshMembers,
      );

      final rawVoiceRooms = details['voiceRooms'];
      if (rawVoiceRooms is Map) {
        bool anyVoice = false;
        rawVoiceRooms.forEach((cid, rawList) {
          final chId = cid.toString();
          if (activeVoiceChannel?.id == chId && _voice.connected) return;
          if (rawList is List) {
            final parsed = rawList
                .whereType<Map>()
                .map((m) => resolveVoiceParticipant(
                      VoiceParticipant.fromJson(
                        m.map((k, v) => MapEntry(k.toString(), v)),
                      ),
                    ))
                .toList();
            voiceRoomsByChannel[chId] = parsed;
            if (parsed.isNotEmpty) anyVoice = true;
          }
        });
        if (anyVoice) notifyListeners();
      }
    } catch (_) {}
  }

  /// All voice rooms across all your servers that currently have >=1 live participant.
  List<({VoxServer server, Channel channel, List<VoiceParticipant> participants})>
      get activeVoiceRoomsAcrossServers {
    final out = <({VoxServer server, Channel channel, List<VoiceParticipant> participants})>[];
    for (final srv in servers) {
      final bundle = _serverBundleCache[srv.id];
      final srvChannels =
          (selectedServer?.id == srv.id && channels.isNotEmpty) ? channels : (bundle?.channels ?? const <Channel>[]);
      for (final ch in srvChannels) {
        if (ch.type != ChannelType.voice) continue;
        final peers = activeVoiceChannel?.id == ch.id
            ? voiceParticipants
            : (voiceRoomsByChannel[ch.id] ?? const <VoiceParticipant>[]);
        if (peers.isNotEmpty) {
          out.add((server: srv, channel: ch, participants: peers));
        }
      }
    }
    return out;
  }

  int activeVoiceUserCountInServer(String serverId) {
    int count = 0;
    final bundle = _serverBundleCache[serverId];
    final srvChannels = (selectedServer?.id == serverId && channels.isNotEmpty)
        ? channels
        : (bundle?.channels ?? const <Channel>[]);
    for (final ch in srvChannels) {
      if (ch.type != ChannelType.voice) continue;
      final peers = activeVoiceChannel?.id == ch.id
          ? voiceParticipants
          : (voiceRoomsByChannel[ch.id] ?? const <VoiceParticipant>[]);
      count += peers.length;
    }
    return count;
  }

  ({VoxServer server, Channel channel})? findVoiceLocationOfUser(String userId) {
    for (final room in activeVoiceRoomsAcrossServers) {
      if (room.participants.any((p) => p.userId == userId)) {
        return (server: room.server, channel: room.channel);
      }
    }
    return null;
  }

  Future<void> jumpToServerVoiceChannel(VoxServer server, Channel voiceCh) async {
    if (selectedServer?.id != server.id) {
      await selectServer(server);
    }
    await selectChannel(voiceCh);
  }

  Future<void> openFriendsHub([FriendsTab? tab]) async {
    if (selectedChannel != null) {
      _realtime.leaveTopic('channel:${selectedChannel!.id}');
    }
    if (selectedDm != null) {
      _realtime.leaveTopic('dm:${selectedDm!.id}');
      selectedDm = null;
    }
    activeSection = ActiveSection.dms;
    viewingVoiceStage = false;
    viewingOverviewHub = false;
    viewingFriendsHub = true;
    if (tab != null) {
      activeFriendsTab = tab;
    }
    notifyListeners();
    await Future.wait([
      refreshFriends(),
      api.listDmThreads().then((list) => dmThreads = list).catchError((_) => <DmThread>[]),
    ]);
    notifyListeners();
  }

  void setFriendsTab(FriendsTab tab) {
    activeFriendsTab = tab;
    viewingOverviewHub = false;
    viewingFriendsHub = true;
    notifyListeners();
  }

  Future<String> sendFriendRequest({String? handle, String? userId}) async {
    final res = await api.sendFriendRequest(handle: handle, userId: userId);
    await refreshFriends();
    if (res.status == 'ACCEPTED') {
      return 'Vocês agora são amigos! 🎉';
    }
    if (res.status == 'ALREADY_FRIENDS') {
      return 'Vocês já são amigos!';
    }
    if (res.status == 'ALREADY_SENT') {
      return 'Pedido de amizade já estava pendente.';
    }
    return 'Pedido de amizade enviado para @${res.entry.user.handle}!';
  }

  Future<void> acceptFriendRequest(String friendshipId) async {
    try {
      await api.acceptFriendRequest(friendshipId);
      SoundEffects.instance.play(VoxSound.join);
      await refreshFriends();
    } catch (e) {
      reportError('Não foi possível aceitar o pedido de amizade', e);
    }
  }

  Future<void> removeOrDeclineFriendship(String friendshipId) async {
    try {
      await api.removeOrDeclineFriendship(friendshipId);
      await refreshFriends();
    } catch (e) {
      reportError('Não foi possível atualizar a amizade', e);
    }
  }

  Future<void> blockUserAccount(String userId) async {
    try {
      await api.blockUser(userId);
      await refreshFriends();
    } catch (e) {
      reportError('Não foi possível bloquear o usuário', e);
    }
  }

  Future<void> selectServer(VoxServer server) async {
    if (selectedDm != null) {
      _realtime.leaveTopic('dm:${selectedDm!.id}');
      selectedDm = null;
    }
    activeSection = ActiveSection.server;
    viewingVoiceStage = false;
    selectedServer = server;
    replyingTo = null;
    editingMessage = null;
    activeThreadParent = null;
    activeThreadMessages = [];

    // 0ms Stale-While-Revalidate instant render if server was visited previously
    final cachedBundle = _serverBundleCache[server.id];
    if (cachedBundle != null) {
      selectedServer = cachedBundle.server;
      channels = cachedBundle.channels;
      roles = cachedBundle.roles;
      members = cachedBundle.members;
      _syncPresenceAcrossCaches();
      final cachedFirst = textChannels.isNotEmpty
          ? textChannels.first
          : (channels.isNotEmpty ? channels.first : null);
      if (cachedFirst != null && cachedFirst.type == ChannelType.text) {
        selectedChannel = cachedFirst;
        messages = _channelMessageCache[cachedFirst.id] ?? const [];
      }
    }
    notifyListeners();

    try {
      final details = await api.getServerDetails(server.id);
      if (selectedServer?.id != server.id) return;
      final freshServer = VoxServer.fromJson(details['server'] as Map<String, dynamic>);
      final freshChannels = (details['channels'] as List<dynamic>? ?? [])
          .map((e) => Channel.fromJson(e as Map<String, dynamic>))
          .toList();
      final freshRoles = (details['roles'] as List<dynamic>? ?? [])
          .map((e) => ServerRole.fromJson(e as Map<String, dynamic>))
          .toList();
      final freshMembers = (details['members'] as List<dynamic>? ?? [])
          .map((e) => ServerMember.fromJson(e as Map<String, dynamic>))
          .toList();

      selectedServer = freshServer;
      channels = freshChannels;
      roles = freshRoles;
      members = freshMembers;
      _syncPresenceAcrossCaches();
      _serverBundleCache[server.id] = (
        server: freshServer,
        channels: freshChannels,
        roles: freshRoles,
        members: freshMembers,
      );

      final rawVoiceRooms = details['voiceRooms'];
      if (rawVoiceRooms is Map) {
        rawVoiceRooms.forEach((cid, rawList) {
          final chId = cid.toString();
          if (activeVoiceChannel?.id == chId && _voice.connected) return;
          if (rawList is List) {
            voiceRoomsByChannel[chId] = rawList
                .whereType<Map>()
                .map((m) => resolveVoiceParticipant(
                      VoiceParticipant.fromJson(
                        m.map((k, v) => MapEntry(k.toString(), v)),
                      ),
                    ))
                .toList();
          }
        });
      }

      _realtime.joinTopic('server:${server.id}');

      final firstText = textChannels.isNotEmpty ? textChannels.first : null;
      final targetCh =
          (selectedChannel != null && freshChannels.any((c) => c.id == selectedChannel!.id))
              ? freshChannels.firstWhere((c) => c.id == selectedChannel!.id)
              : (firstText ?? (channels.isNotEmpty ? channels.first : null));

      if (targetCh != null) {
        await selectChannel(targetCh);
        // Prefetch remaining text channels in background so switching channels is 0ms!
        for (final other in textChannels.where((c) => c.id != targetCh.id).take(4)) {
          if (!_channelMessageCache.containsKey(other.id)) {
            unawaited(
              api.listMessages(other.id).then((msgs) {
                _channelMessageCache[other.id] = msgs;
              }).catchError((_) {}),
            );
          }
        }
      } else {
        selectedChannel = null;
        messages = [];
        notifyListeners();
      }
    } catch (e) {
      if (cachedBundle == null) {
        reportError('Não foi possível abrir o servidor ${server.name}', e,
            onRetry: () => selectServer(server));
      }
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
    editingMessage = null;
    activeThreadParent = null;
    activeThreadMessages = [];
    // Instant 0ms message swap from cache (no stale messages from previous channel!)
    messages = _channelMessageCache[channel.id] ?? const [];
    _realtime.joinTopic('channel:${channel.id}');
    notifyListeners();

    try {
      final fresh = await api.listMessages(channel.id);
      _channelMessageCache[channel.id] = fresh;
      if (selectedChannel?.id == channel.id && activeSection == ActiveSection.server) {
        messages = fresh;
        notifyListeners();
      }
    } catch (e) {
      if (!_channelMessageCache.containsKey(channel.id)) {
        reportError('Erro ao carregar #${channel.name}', e,
            onRetry: () => selectChannel(channel));
      }
    }
  }

  void openVoiceStage() {
    if (activeVoiceChannel == null) return;
    if (activeVoiceChannel!.serverId != 'dm') {
      activeSection = ActiveSection.server;
    }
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
    viewingOverviewHub = true;
    viewingFriendsHub = false;
    selectedDm = null;
    notifyListeners();
    try {
      await Future.wait([
        api.listDmThreads().then((t) => dmThreads = t),
        refreshFriends(),
      ]);
      notifyListeners();
    } catch (e) {
      reportError('Falha ao carregar Início e Amigos', e, onRetry: openDmSection);
    }
  }

  Future<void> selectDmThread(DmThread thread) async {
    if (selectedDm != null && selectedDm!.id != thread.id) {
      _realtime.leaveTopic('dm:${selectedDm!.id}');
    }
    activeSection = ActiveSection.dms;
    viewingVoiceStage = false;
    viewingOverviewHub = false;
    viewingFriendsHub = false;
    selectedDm = thread;
    replyingTo = null;
    editingMessage = null;
    activeThreadParent = null;
    activeThreadMessages = [];
    messages = _dmMessageCache[thread.id] ?? const [];
    _realtime.joinTopic('dm:${thread.id}');
    notifyListeners();

    try {
      final fresh = await api.listDmMessages(thread.id);
      _dmMessageCache[thread.id] = fresh;
      if (selectedDm?.id == thread.id && activeSection == ActiveSection.dms) {
        messages = fresh;
        notifyListeners();
      }
    } catch (e) {
      if (!_dmMessageCache.containsKey(thread.id)) {
        reportError('Falha ao carregar conversa com ${thread.peer.displayName}', e,
            onRetry: () => selectDmThread(thread));
      }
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
    String accentColor = '#FFC400',
    String? iconUrl,
    String? bannerUrl,
  }) async {
    try {
      final details = await api.createServer(
        name: name,
        description: description,
        accentColor: accentColor,
        iconUrl: iconUrl,
        bannerUrl: bannerUrl,
      );
      final srv = VoxServer.fromJson(details['server'] as Map<String, dynamic>);
      servers = [...servers, srv];
      await selectServer(srv);
    } catch (e) {
      reportError('Falha ao fundar santuário', e);
      rethrow;
    }
  }

  Future<void> updateCurrentServer({
    String? name,
    String? description,
    String? iconInitials,
    String? accentColor,
    String? iconUrl,
    String? bannerUrl,
  }) async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      final updated = await api.updateServer(
        serverId: srv.id,
        name: name,
        description: description,
        iconInitials: iconInitials,
        accentColor: accentColor,
        iconUrl: iconUrl,
        bannerUrl: bannerUrl,
      );
      selectedServer = updated;
      servers = servers.map((s) => s.id == updated.id ? updated : s).toList();
      notifyListeners();
    } catch (e) {
      reportError('Falha ao atualizar configurações do santuário', e);
      rethrow;
    }
  }

  Future<void> leaveCurrentServer() async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      if (activeVoiceChannel?.serverId == srv.id) {
        await leaveVoice(playSound: false);
      }
      await api.leaveServer(srv.id);
      _realtime.leaveTopic('server:${srv.id}');
      servers = servers.where((s) => s.id != srv.id).toList();
      if (servers.isNotEmpty) {
        await selectServer(servers.first);
      } else {
        selectedServer = null;
        channels = [];
        members = [];
        roles = [];
        selectedChannel = null;
        messages = [];
        notifyListeners();
      }
    } catch (e) {
      reportError('Não foi possível deixar o santuário', e);
      rethrow;
    }
  }

  Future<void> deleteCurrentServer() async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      if (activeVoiceChannel?.serverId == srv.id) {
        await leaveVoice(playSound: false);
      }
      await api.deleteServer(srv.id);
      _realtime.leaveTopic('server:${srv.id}');
      servers = servers.where((s) => s.id != srv.id).toList();
      if (servers.isNotEmpty) {
        await selectServer(servers.first);
      } else {
        selectedServer = null;
        channels = [];
        members = [];
        roles = [];
        selectedChannel = null;
        messages = [];
        notifyListeners();
      }
    } catch (e) {
      reportError('Não foi possível dissolver o santuário', e);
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
    String? category,
    int slowmodeSeconds = 0,
  }) async {
    final srv = selectedServer;
    if (srv == null) return;
    try {
      final ch = await api.createChannel(
        serverId: srv.id,
        name: name,
        type: type,
        topic: topic,
        category: category,
        slowmodeSeconds: slowmodeSeconds,
      );
      if (!channels.any((c) => c.id == ch.id)) {
        channels = [...channels, ch];
      }
      if (ch.type == ChannelType.text) {
        await selectChannel(ch);
      } else {
        notifyListeners();
      }
    } catch (e) {
      reportError('Não foi possível criar a câmara', e);
      rethrow;
    }
  }

  Future<void> updateChannelDetails({
    required String channelId,
    String? name,
    String? topic,
    String? category,
    int? slowmodeSeconds,
  }) async {
    try {
      final updated = await api.updateChannel(
        channelId: channelId,
        name: name,
        topic: topic,
        category: category,
        slowmodeSeconds: slowmodeSeconds,
      );
      channels = channels.map((c) => c.id == updated.id ? updated : c).toList();
      if (selectedChannel?.id == updated.id) selectedChannel = updated;
      if (activeVoiceChannel?.id == updated.id) activeVoiceChannel = updated;
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível editar a câmara', e);
      rethrow;
    }
  }

  Future<void> deleteChannelById(String channelId) async {
    try {
      if (activeVoiceChannel?.id == channelId) {
        await leaveVoice(playSound: false);
      }
      await api.deleteChannel(channelId);
      channels = channels.where((c) => c.id != channelId).toList();
      if (selectedChannel?.id == channelId) {
        final nextText = textChannels.isNotEmpty ? textChannels.first : null;
        if (nextText != null) {
          await selectChannel(nextText);
        } else {
          selectedChannel = null;
          messages = [];
        }
      }
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível excluir a câmara', e);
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
    if (msg != null) editingMessage = null;
    notifyListeners();
  }

  void setEditingTarget(ChatMessage? msg) {
    editingMessage = msg;
    if (msg != null) replyingTo = null;
    notifyListeners();
  }

  Future<void> sendMessage(
    String text, {
    Uint8List? imageBytes,
    String? imageName,
    Map<String, dynamic>? poll,
    String? rollFormula,
  }) async {
    try {
      String? uploadedImageUrl;
      String? uploadedAttachmentUrl;
      String? uploadedAttachmentName;
      if (imageBytes != null && imageName != null) {
        final up = await api.uploadMediaFile(imageBytes, imageName);
        if (up.kind == 'file') {
          uploadedAttachmentUrl = up.url;
          uploadedAttachmentName = up.originalName;
        } else {
          uploadedImageUrl = up.url;
        }
      }
      final trimmed = text.trim();
      if (trimmed.isEmpty &&
          uploadedImageUrl == null &&
          uploadedAttachmentUrl == null &&
          poll == null &&
          (rollFormula == null || rollFormula.trim().isEmpty)) {
        return;
      }

      if (editingMessage != null &&
          uploadedImageUrl == null &&
          uploadedAttachmentUrl == null &&
          poll == null &&
          rollFormula == null) {
        final target = editingMessage!;
        editingMessage = null;
        await editMessageContent(target.id, trimmed);
        return;
      }

      final replyTarget = replyingTo;
      final replyId = replyTarget?.id;
      replyingTo = null;

      // 0ms Optimistic UI insertion for instant perceived chat latency
      final me = currentUser;
      final isServerEvaluatedCommand = trimmed.startsWith('/roll') ||
          trimmed.startsWith('/r ') ||
          trimmed.startsWith('/vtm') ||
          trimmed.startsWith('/omen') ||
          (rollFormula != null && rollFormula.trim().isNotEmpty) ||
          poll != null;

      String? optimisticId;
      if (me != null &&
          !isServerEvaluatedCommand &&
          uploadedImageUrl == null &&
          uploadedAttachmentUrl == null) {
        optimisticId = 'optimistic-${DateTime.now().microsecondsSinceEpoch}';
        final mem = (activeSection == ActiveSection.server) ? myMembership : null;
        final optimisticMsg = ChatMessage(
          id: optimisticId,
          channelId: activeSection == ActiveSection.dms ? selectedDm?.id : selectedChannel?.id,
          authorId: me.id,
          authorName: mem?.displayName ?? me.displayName,
          authorHandle: me.handle,
          authorAvatarColor: me.avatarColor,
          authorPhotoUrl: mem?.photoUrl ?? me.photoUrl,
          authorAvatarFrame: me.avatarFrame,
          authorRoleName: mem?.roleName,
          authorRoleColor: mem?.roleColor,
          content: trimmed,
          replyToMessageId: replyTarget?.id,
          replyToAuthorName: replyTarget?.authorName,
          replyToPreview: replyTarget?.content,
          createdAt: DateTime.now(),
        );
        messages = [...messages, optimisticMsg];
        notifyListeners();
      }

      try {
        if (activeSection == ActiveSection.dms && selectedDm != null) {
          final dmId = selectedDm!.id;
          final msg = await api.sendDmMessage(
            threadId: dmId,
            content: trimmed,
            imageUrl: uploadedImageUrl,
            attachmentUrl: uploadedAttachmentUrl,
            attachmentName: uploadedAttachmentName,
            replyToMessageId: replyId,
            poll: poll,
            rollFormula: rollFormula,
          );
          if (optimisticId != null) {
            messages = messages.where((m) => m.id != optimisticId).toList();
          }
          _upsertMessage(msg);
          _dmMessageCache[dmId] = messages;
        } else if (selectedChannel != null) {
          final chId = selectedChannel!.id;
          final msg = await api.sendMessage(
            channelId: chId,
            content: trimmed,
            imageUrl: uploadedImageUrl,
            attachmentUrl: uploadedAttachmentUrl,
            attachmentName: uploadedAttachmentName,
            replyToMessageId: replyId,
            poll: poll,
            rollFormula: rollFormula,
          );
          if (optimisticId != null) {
            messages = messages.where((m) => m.id != optimisticId).toList();
          }
          _upsertMessage(msg);
          _channelMessageCache[chId] = messages;
        }
        notifyListeners();
      } catch (sendErr) {
        if (optimisticId != null) {
          messages = messages.where((m) => m.id != optimisticId).toList();
          notifyListeners();
        }
        rethrow;
      }
    } catch (e) {
      reportError('Falha ao enviar mensagem', e);
      rethrow;
    }
  }

  Future<void> editMessageContent(
    String messageId,
    String newContent, {
    bool inVoiceChat = false,
  }) async {
    final trimmed = newContent.trim();
    if (trimmed.isEmpty) return;
    try {
      if (inVoiceChat && activeVoiceChannel != null) {
        final ch = activeVoiceChannel!;
        final updated = ch.serverId == 'dm'
            ? await api.editDmMessage(ch.id.replaceFirst('dm-', ''), messageId, trimmed)
            : await api.editMessage(ch.id, messageId, trimmed);
        _upsertVoiceChatMessage(updated);
      } else if (activeSection == ActiveSection.dms && selectedDm != null) {
        final updated = await api.editDmMessage(selectedDm!.id, messageId, trimmed);
        _upsertMessage(updated);
      } else if (selectedChannel != null) {
        final updated = await api.editMessage(selectedChannel!.id, messageId, trimmed);
        _upsertMessage(updated);
      }
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível editar a mensagem', e);
    }
  }

  Future<void> togglePinMessage(String messageId, {bool inVoiceChat = false}) async {
    try {
      if (inVoiceChat && activeVoiceChannel != null) {
        final ch = activeVoiceChannel!;
        final updated = ch.serverId == 'dm'
            ? await api.toggleDmPinMessage(ch.id.replaceFirst('dm-', ''), messageId)
            : await api.togglePinMessage(ch.id, messageId);
        _upsertVoiceChatMessage(updated);
      } else if (activeSection == ActiveSection.dms && selectedDm != null) {
        final updated = await api.toggleDmPinMessage(selectedDm!.id, messageId);
        _upsertMessage(updated);
      } else if (selectedChannel != null) {
        final updated = await api.togglePinMessage(selectedChannel!.id, messageId);
        _upsertMessage(updated);
      }
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível fixar a mensagem', e);
    }
  }

  Future<List<ChatMessage>> fetchCurrentPinnedMessages({bool forVoiceSideChat = false}) async {
    if (forVoiceSideChat && activeVoiceChannel != null) {
      final ch = activeVoiceChannel!;
      return ch.serverId == 'dm'
          ? api.listDmPinnedMessages(ch.id.replaceFirst('dm-', ''))
          : api.listPinnedMessages(ch.id);
    }
    if (activeSection == ActiveSection.dms && selectedDm != null) {
      return api.listDmPinnedMessages(selectedDm!.id);
    }
    if (selectedChannel != null) {
      return api.listPinnedMessages(selectedChannel!.id);
    }
    return const [];
  }

  Future<void> voteOnPoll(
    String messageId,
    String optionId, {
    bool inVoiceChat = false,
  }) async {
    try {
      if (inVoiceChat && activeVoiceChannel != null) {
        final ch = activeVoiceChannel!;
        final updated = ch.serverId == 'dm'
            ? await api.voteDmPoll(ch.id.replaceFirst('dm-', ''), messageId, optionId)
            : await api.votePoll(ch.id, messageId, optionId);
        _upsertVoiceChatMessage(updated);
      } else if (activeSection == ActiveSection.dms && selectedDm != null) {
        final updated = await api.voteDmPoll(selectedDm!.id, messageId, optionId);
        _upsertMessage(updated);
      } else if (selectedChannel != null) {
        final updated = await api.votePoll(selectedChannel!.id, messageId, optionId);
        _upsertMessage(updated);
      }
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível registrar seu voto', e);
    }
  }

  Future<void> openThread(ChatMessage parentMsg) async {
    final chId = parentMsg.channelId ?? selectedChannel?.id;
    if (chId == null) return;
    activeThreadParent = parentMsg;
    activeThreadMessages = [];
    loadingThread = true;
    notifyListeners();
    try {
      final res = await api.listThreadMessages(chId, parentMsg.id);
      activeThreadParent = res.parent;
      activeThreadMessages = res.messages;
      _upsertMessage(res.parent);
    } catch (e) {
      reportError('Não foi possível abrir o tópico', e);
    } finally {
      loadingThread = false;
      notifyListeners();
    }
  }

  void closeThread() {
    activeThreadParent = null;
    activeThreadMessages = [];
    loadingThread = false;
    notifyListeners();
  }

  Future<void> sendThreadReply(
    String content, {
    String? threadTitle,
    String? rollFormula,
  }) async {
    final parent = activeThreadParent;
    final chId = parent?.channelId ?? selectedChannel?.id;
    if (parent == null || chId == null) return;
    try {
      final msg = await api.sendMessage(
        channelId: chId,
        content: content.trim(),
        parentMessageId: parent.id,
        threadTitle: threadTitle,
        rollFormula: rollFormula,
      );
      if (!activeThreadMessages.any((m) => m.id == msg.id)) {
        activeThreadMessages = [...activeThreadMessages, msg];
      }
      notifyListeners();
    } catch (e) {
      reportError('Falha ao responder no tópico', e);
      rethrow;
    }
  }

  Future<List<ChatMessage>> searchCurrentServerMessages(String query) async {
    final srv = selectedServer;
    if (srv == null || query.trim().length < 2) return const [];
    return api.searchServerMessages(srv.id, query.trim());
  }

  Future<void> jumpToChannelById(String? channelId) async {
    if (channelId == null || channelId.isEmpty) return;
    for (final ch in channels) {
      if (ch.id == channelId) {
        await selectChannel(ch);
        return;
      }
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
    try {
      if (activeSection == ActiveSection.dms && selectedDm != null) {
        await api.deleteDmMessage(selectedDm!.id, messageId);
        messages = messages.where((m) => m.id != messageId).toList();
      } else if (selectedChannel != null) {
        await api.deleteMessage(selectedChannel!.id, messageId);
        messages = messages.where((m) => m.id != messageId).toList();
        activeThreadMessages = activeThreadMessages.where((m) => m.id != messageId).toList();
      }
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
      voiceParticipants = voiceParticipants
          .map((p) => p.userId == updated.userId ? resolveVoiceParticipant(p) : p)
          .toList();
      voiceRoomsByChannel.updateAll(
        (_, list) =>
            list.map((p) => p.userId == updated.userId ? resolveVoiceParticipant(p) : p).toList(),
      );
      messages = messages.map((msg) {
        if (msg.authorId == updated.userId) {
          return msg.copyWithAuthor(
            authorName: updated.displayName,
            authorHandle: updated.handle,
            authorAvatarColor: updated.avatarColor,
            authorPhotoUrl: updated.photoUrl,
            authorAvatarFrame: updated.avatarFrame,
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

    friends = friends.map((f) => f.user.id == u.id ? f.copyWithUser(u) : f).toList();
    incomingFriendRequests = incomingFriendRequests
        .map((f) => f.user.id == u.id ? f.copyWithUser(u) : f)
        .toList();
    outgoingFriendRequests = outgoingFriendRequests
        .map((f) => f.user.id == u.id ? f.copyWithUser(u) : f)
        .toList();

    voiceParticipants = voiceParticipants
        .map((p) => p.userId == u.id ? resolveVoiceParticipant(p) : p)
        .toList();
    voiceRoomsByChannel.updateAll(
      (_, list) => list.map((p) => p.userId == u.id ? resolveVoiceParticipant(p) : p).toList(),
    );

    messages = messages.map((msg) {
      if (msg.authorId == u.id) {
        return msg.copyWithAuthor(
          authorName: u.displayName,
          authorHandle: u.handle,
          authorAvatarColor: u.avatarColor,
          authorPhotoUrl: u.photoUrl,
          authorAvatarFrame: u.avatarFrame,
        );
      }
      return msg;
    }).toList();
  }

  // ==============================
  // Voice Channel Actions
  // ==============================

  void dismissIncomingDmCall() {
    incomingDmCall = null;
    _incomingCallTimer?.cancel();
    notifyListeners();
  }

  Future<void> acceptIncomingDmCall() async {
    final alert = incomingDmCall;
    if (alert == null) return;
    dismissIncomingDmCall();
    DmThread? target;
    for (final t in dmThreads) {
      if (t.id == alert.threadId) {
        target = t;
        break;
      }
    }
    if (target == null) {
      try {
        dmThreads = await api.listDmThreads();
        for (final t in dmThreads) {
          if (t.id == alert.threadId) {
            target = t;
            break;
          }
        }
      } catch (_) {}
    }
    if (target != null) {
      await selectDmThread(target);
      await startDmVoiceCall(target);
    }
  }

  Future<void> startDmVoiceCall(DmThread thread) async {
    final dmChannel = Channel(
      id: 'dm-${thread.id}',
      serverId: 'dm',
      name: 'Chamada • ${thread.peer.displayName}',
      type: ChannelType.voice,
      category: 'CHAMADA DIRETA',
    );
    await joinVoice(dmChannel);
  }

  Future<void> joinVoice(Channel channel) async {
    final isDmVoice = channel.serverId == 'dm' && channel.id.startsWith('dm-');
    final dmThreadId = isDmVoice ? channel.id.substring(3) : '';
    final prevCh = activeVoiceChannel;
    if (prevCh != null && prevCh.id != channel.id) {
      _realtime.leaveTopic('voice:${prevCh.id}');
      if (prevCh.serverId != 'dm' && selectedChannel?.id != prevCh.id) {
        _realtime.leaveTopic('channel:${prevCh.id}');
      }
      final meId = currentUser?.id;
      if (meId != null && voiceRoomsByChannel.containsKey(prevCh.id)) {
        voiceRoomsByChannel[prevCh.id] =
            voiceRoomsByChannel[prevCh.id]!.where((p) => p.userId != meId).toList();
      }
    }

    activeVoiceChannel = channel;
    viewingVoiceStage = true;
    voiceStageMode = VoiceStageMode.grid;
    voiceSeatByUser.clear();
    whiteboardStrokes = [];
    whiteboardNotes = [];
    whiteboardImages = [];
    voiceChatMessages = isDmVoice
        ? (_dmMessageCache[dmThreadId] ?? const [])
        : (_channelMessageCache[channel.id] ?? const []);
    voiceChatReplyingTo = null;
    voiceChatTypingLabel = null;
    voiceSideChatUnread = 0;
    final initialMe = currentUser != null
        ? resolveVoiceParticipant(VoiceParticipant(
            userId: currentUser!.id,
            displayName: currentUser!.displayName,
            avatarColor: currentUser!.avatarColor,
            photoUrl: currentUser!.photoUrl,
            avatarFrame: currentUser!.avatarFrame,
            roleColor: myMembership?.roleColor,
          ))
        : null;
    voiceParticipants = [if (initialMe != null) initialMe];
    voiceRoomsByChannel[channel.id] = voiceParticipants;
    notifyListeners();

    if (isDmVoice) {
      _realtime.joinTopic('dm:$dmThreadId');
      unawaited(
        api.listDmMessages(dmThreadId).then((msgs) {
          _dmMessageCache[dmThreadId] = msgs;
          if (activeVoiceChannel?.id == channel.id) {
            voiceChatMessages = msgs;
            notifyListeners();
          }
        }).catchError((_) {}),
      );
    } else {
      _realtime.joinTopic('channel:${channel.id}');
      unawaited(
        api.listMessages(channel.id).then((msgs) {
          _channelMessageCache[channel.id] = msgs;
          if (activeVoiceChannel?.id == channel.id) {
            voiceChatMessages = msgs;
            notifyListeners();
          }
        }).catchError((_) {}),
      );
    }

    try {
      final session = isDmVoice
          ? await api.issueDmVoiceToken(dmThreadId)
          : await api.issueVoiceToken(channel.id);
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
      if (selectedChannel?.id != oldCh.id) {
        _realtime.leaveTopic('channel:${oldCh.id}');
      }
      final meId = currentUser?.id;
      if (meId != null && voiceRoomsByChannel.containsKey(oldCh.id)) {
        voiceRoomsByChannel[oldCh.id] =
            voiceRoomsByChannel[oldCh.id]!.where((p) => p.userId != meId).toList();
      }
    }

    activeVoiceChannel = null;
    viewingVoiceStage = false;
    voiceStageMode = VoiceStageMode.grid;
    voiceSeatByUser.clear();
    whiteboardStrokes = [];
    whiteboardNotes = [];
    whiteboardImages = [];
    voiceSideChatOpen = false;
    voiceSideChatUnread = 0;
    voiceChatMessages = [];
    voiceChatReplyingTo = null;
    voiceChatTypingLabel = null;
    activeSoundboardEvent = null;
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

  // ==============================
  // Voice Channel Side-Chat & Soundboard
  // ==============================

  /// Opens a voice channel's text chat (like Discord's 💬 icon on voice channels):
  /// - If currently connected to that voice room, brings up the Voice Stage with the docked right chat open.
  /// - Otherwise opens that voice channel's text chat directly without joining voice!
  Future<void> openVoiceChannelChat(Channel channel) async {
    if (activeVoiceChannel?.id == channel.id) {
      activeSection = ActiveSection.server;
      viewingVoiceStage = true;
      if (!voiceSideChatOpen) {
        toggleVoiceSideChat();
      } else {
        voiceSideChatUnread = 0;
        notifyListeners();
      }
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
    editingMessage = null;
    activeThreadParent = null;
    activeThreadMessages = [];
    messages = _channelMessageCache[channel.id] ?? const [];
    _realtime.joinTopic('channel:${channel.id}');
    notifyListeners();

    try {
      final fresh = await api.listMessages(channel.id);
      _channelMessageCache[channel.id] = fresh;
      if (selectedChannel?.id == channel.id && activeSection == ActiveSection.server) {
        messages = fresh;
        notifyListeners();
      }
    } catch (e) {
      if (!_channelMessageCache.containsKey(channel.id)) {
        reportError('Erro ao abrir chat de ${channel.name}', e);
      }
    }
  }

  // ==============================
  // Dynamic Voice Lounge Modes: Poker Table Seats & Multiplayer Whiteboard
  // ==============================

  void setVoiceStageMode(VoiceStageMode mode) {
    if (voiceStageMode == mode) return;
    voiceStageMode = mode;
    final ch = activeVoiceChannel;
    if (mode == VoiceStageMode.whiteboard && ch != null) {
      _realtime.push('voice:${ch.id}', 'room_activity', {'kind': 'board_sync_req'});
    }
    notifyListeners();
  }

  void selectVoiceTableSeat(int seatIndex) {
    final me = currentUser;
    final ch = activeVoiceChannel;
    if (me == null || ch == null) return;
    // Prevent taking an already occupied seat
    for (final entry in voiceSeatByUser.entries) {
      if (entry.key != me.id && entry.value == seatIndex) {
        return;
      }
    }
    voiceSeatByUser[me.id] = seatIndex;
    _realtime.push('voice:${ch.id}', 'room_activity', {
      'kind': 'seat_select',
      'seatIndex': seatIndex,
    });
    notifyListeners();
  }

  void addWhiteboardStroke({
    required String colorHex,
    required double strokeWidth,
    required List<Offset> points,
    bool isHighlighter = false,
  }) {
    final me = currentUser;
    final ch = activeVoiceChannel;
    if (me == null || ch == null || points.isEmpty) return;
    final stroke = WhiteboardStroke(
      id: '${me.id}-${DateTime.now().microsecondsSinceEpoch}',
      authorId: me.id,
      colorHex: colorHex,
      strokeWidth: strokeWidth,
      points: points,
      isHighlighter: isHighlighter,
    );
    whiteboardStrokes = [...whiteboardStrokes, stroke];
    _realtime.push('voice:${ch.id}', 'room_activity', {
      'kind': 'board_stroke',
      'data': stroke.toJson(),
    });
    notifyListeners();
  }

  void addWhiteboardNote(
    String text,
    String colorHex, {
    double x = 0.35,
    double y = 0.35,
  }) {
    final me = currentUser;
    final ch = activeVoiceChannel;
    if (me == null || ch == null) return;
    final note = WhiteboardNote(
      id: 'note-${me.id}-${DateTime.now().microsecondsSinceEpoch}',
      authorId: me.id,
      authorName: me.displayName,
      text: text,
      colorHex: colorHex,
      x: x,
      y: y,
    );
    whiteboardNotes = [...whiteboardNotes, note];
    _realtime.push('voice:${ch.id}', 'room_activity', {
      'kind': 'board_note',
      'data': note.toJson(),
    });
    notifyListeners();
  }

  void moveWhiteboardNote(String noteId, double nx, double ny) {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    whiteboardNotes = whiteboardNotes
        .map((n) => n.id == noteId ? n.copyWithPosition(nx, ny) : n)
        .toList();
    _realtime.push('voice:${ch.id}', 'room_activity', {
      'kind': 'board_note_move',
      'data': {'id': noteId, 'x': nx, 'y': ny},
    });
    notifyListeners();
  }

  Future<void> uploadAndPlaceWhiteboardImage(Uint8List bytes, String filename) async {
    final me = currentUser;
    final ch = activeVoiceChannel;
    if (me == null || ch == null) return;
    final url = await api.uploadImageBytes(bytes, filename);
    final item = WhiteboardImageItem(
      id: 'img-${me.id}-${DateTime.now().microsecondsSinceEpoch}',
      authorId: me.id,
      imageUrl: url,
      x: 0.28,
      y: 0.22,
    );
    whiteboardImages = [...whiteboardImages, item];
    _realtime.push('voice:${ch.id}', 'room_activity', {
      'kind': 'board_image',
      'data': item.toJson(),
    });
    notifyListeners();
  }

  void moveWhiteboardImage(String itemId, double nx, double ny) {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    whiteboardImages = whiteboardImages
        .map((i) => i.id == itemId ? i.copyWithPosition(nx, ny) : i)
        .toList();
    _realtime.push('voice:${ch.id}', 'room_activity', {
      'kind': 'board_image_move',
      'data': {'id': itemId, 'x': nx, 'y': ny},
    });
    notifyListeners();
  }

  void undoMyLastWhiteboardItem() {
    final me = currentUser;
    final ch = activeVoiceChannel;
    if (me == null || ch == null) return;
    final idx = whiteboardStrokes.lastIndexWhere((s) => s.authorId == me.id);
    if (idx >= 0) {
      final removedId = whiteboardStrokes[idx].id;
      whiteboardStrokes = [...whiteboardStrokes]..removeAt(idx);
      _realtime.push('voice:${ch.id}', 'room_activity', {
        'kind': 'board_undo',
        'data': {'strokeId': removedId},
      });
      notifyListeners();
    }
  }

  void clearWhiteboard() {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    whiteboardStrokes = [];
    whiteboardNotes = [];
    whiteboardImages = [];
    _realtime.push('voice:${ch.id}', 'room_activity', {'kind': 'board_clear'});
    notifyListeners();
  }

  void toggleVoiceSideChat() {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    voiceSideChatOpen = !voiceSideChatOpen;
    if (voiceSideChatOpen) {
      voiceSideChatUnread = 0;
      if (ch.serverId == 'dm') {
        final tid = ch.id.replaceFirst('dm-', '');
        if (voiceChatMessages.isEmpty && _dmMessageCache.containsKey(tid)) {
          voiceChatMessages = _dmMessageCache[tid]!;
        }
        _realtime.joinTopic('dm:$tid');
        unawaited(
          api.listDmMessages(tid).then((msgs) {
            _dmMessageCache[tid] = msgs;
            if (activeVoiceChannel?.id == ch.id) {
              voiceChatMessages = msgs;
              notifyListeners();
            }
          }).catchError((_) {}),
        );
      } else {
        if (voiceChatMessages.isEmpty && _channelMessageCache.containsKey(ch.id)) {
          voiceChatMessages = _channelMessageCache[ch.id]!;
        }
        _realtime.joinTopic('channel:${ch.id}');
        unawaited(
          api.listMessages(ch.id).then((msgs) {
            _channelMessageCache[ch.id] = msgs;
            if (activeVoiceChannel?.id == ch.id) {
              voiceChatMessages = msgs;
              notifyListeners();
            }
          }).catchError((_) {}),
        );
      }
    }
    notifyListeners();
  }

  void setVoiceChatReplyTarget(ChatMessage? msg) {
    voiceChatReplyingTo = msg;
    notifyListeners();
  }

  void sendVoiceChatTyping() {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    if (ch.serverId == 'dm') {
      _realtime.push('dm:${ch.id.replaceFirst('dm-', '')}', 'typing', {});
    } else {
      _realtime.push('channel:${ch.id}', 'typing', {});
    }
  }

  Future<void> sendVoiceChatMessage(
    String text, {
    Uint8List? imageBytes,
    String? imageName,
    Map<String, dynamic>? poll,
    String? rollFormula,
  }) async {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    try {
      String? uploadedImageUrl;
      String? uploadedAttachmentUrl;
      String? uploadedAttachmentName;
      if (imageBytes != null && imageName != null) {
        final up = await api.uploadMediaFile(imageBytes, imageName);
        if (up.kind == 'file') {
          uploadedAttachmentUrl = up.url;
          uploadedAttachmentName = up.originalName;
        } else {
          uploadedImageUrl = up.url;
        }
      }
      final trimmed = text.trim();
      if (trimmed.isEmpty &&
          uploadedImageUrl == null &&
          uploadedAttachmentUrl == null &&
          poll == null &&
          (rollFormula == null || rollFormula.trim().isEmpty)) {
        return;
      }
      final replyTarget = voiceChatReplyingTo;
      final replyId = replyTarget?.id;
      voiceChatReplyingTo = null;

      final me = currentUser;
      final isServerEvaluated = trimmed.startsWith('/roll') ||
          trimmed.startsWith('/r ') ||
          trimmed.startsWith('/vtm') ||
          trimmed.startsWith('/omen') ||
          (rollFormula != null && rollFormula.trim().isNotEmpty) ||
          poll != null;

      String? optimisticId;
      if (me != null &&
          !isServerEvaluated &&
          uploadedImageUrl == null &&
          uploadedAttachmentUrl == null) {
        optimisticId = 'optimistic-${DateTime.now().microsecondsSinceEpoch}';
        final mem = ch.serverId != 'dm' ? myMembership : null;
        final optMsg = ChatMessage(
          id: optimisticId,
          channelId: ch.id,
          authorId: me.id,
          authorName: mem?.displayName ?? me.displayName,
          authorHandle: me.handle,
          authorAvatarColor: me.avatarColor,
          authorPhotoUrl: mem?.photoUrl ?? me.photoUrl,
          authorAvatarFrame: me.avatarFrame,
          authorRoleName: mem?.roleName,
          authorRoleColor: mem?.roleColor,
          content: trimmed,
          replyToMessageId: replyTarget?.id,
          replyToAuthorName: replyTarget?.authorName,
          replyToPreview: replyTarget?.content,
          createdAt: DateTime.now(),
        );
        voiceChatMessages = [...voiceChatMessages, optMsg];
        notifyListeners();
      }

      try {
        final msg = ch.serverId == 'dm'
            ? await api.sendDmMessage(
                threadId: ch.id.replaceFirst('dm-', ''),
                content: trimmed,
                imageUrl: uploadedImageUrl,
                attachmentUrl: uploadedAttachmentUrl,
                attachmentName: uploadedAttachmentName,
                replyToMessageId: replyId,
                poll: poll,
                rollFormula: rollFormula,
              )
            : await api.sendMessage(
                channelId: ch.id,
                content: trimmed,
                imageUrl: uploadedImageUrl,
                attachmentUrl: uploadedAttachmentUrl,
                attachmentName: uploadedAttachmentName,
                replyToMessageId: replyId,
                poll: poll,
                rollFormula: rollFormula,
              );
        if (optimisticId != null) {
          voiceChatMessages =
              voiceChatMessages.where((m) => m.id != optimisticId).toList();
        }
        _upsertVoiceChatMessage(msg);
        if (ch.serverId == 'dm') {
          final tid = ch.id.replaceFirst('dm-', '');
          _dmMessageCache[tid] = voiceChatMessages;
          if (selectedDm?.id == tid) {
            _upsertMessage(msg);
          }
        } else {
          _channelMessageCache[ch.id] = voiceChatMessages;
          if (selectedChannel?.id == ch.id) {
            _upsertMessage(msg);
          }
        }
        notifyListeners();
      } catch (sendErr) {
        if (optimisticId != null) {
          voiceChatMessages =
              voiceChatMessages.where((m) => m.id != optimisticId).toList();
          notifyListeners();
        }
        rethrow;
      }
    } catch (e) {
      reportError('Falha ao enviar mensagem no chat da chamada', e);
      rethrow;
    }
  }

  Future<void> sendVoiceChatExistingMedia(String mediaUrl, {String caption = ''}) async {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    final replyId = voiceChatReplyingTo?.id;
    voiceChatReplyingTo = null;
    final msg = ch.serverId == 'dm'
        ? await api.sendDmMessage(
            threadId: ch.id.replaceFirst('dm-', ''),
            content: caption.trim(),
            imageUrl: mediaUrl,
            replyToMessageId: replyId,
          )
        : await api.sendMessage(
            channelId: ch.id,
            content: caption.trim(),
            imageUrl: mediaUrl,
            replyToMessageId: replyId,
          );
    _upsertVoiceChatMessage(msg);
    notifyListeners();
  }

  Future<void> toggleVoiceChatReaction(String messageId, String emoji) async {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    try {
      final updated = ch.serverId == 'dm'
          ? await api.toggleDmReaction(ch.id.replaceFirst('dm-', ''), messageId, emoji)
          : await api.toggleReaction(ch.id, messageId, emoji);
      _upsertVoiceChatMessage(updated);
      notifyListeners();
    } catch (e) {
      reportError('Falha ao reagir no chat da chamada', e);
    }
  }

  Future<void> deleteVoiceChatMessage(String messageId) async {
    final ch = activeVoiceChannel;
    if (ch == null) return;
    try {
      if (ch.serverId == 'dm') {
        await api.deleteDmMessage(ch.id.replaceFirst('dm-', ''), messageId);
      } else {
        await api.deleteMessage(ch.id, messageId);
      }
      voiceChatMessages = voiceChatMessages.where((m) => m.id != messageId).toList();
      notifyListeners();
    } catch (e) {
      reportError('Não foi possível excluir a mensagem', e);
    }
  }

  void _upsertVoiceChatMessage(ChatMessage msg) {
    int optIdx = -1;
    if (msg.authorId == currentUser?.id) {
      optIdx = voiceChatMessages.indexWhere(
        (m) => m.id.startsWith('optimistic-') && m.content == msg.content,
      );
    }
    final idx = voiceChatMessages.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      final next = [...voiceChatMessages]..[idx] = msg;
      voiceChatMessages = optIdx >= 0
          ? next.where((m) => m.id != voiceChatMessages[optIdx].id).toList()
          : next;
    } else if (optIdx >= 0) {
      voiceChatMessages = [...voiceChatMessages]..[optIdx] = msg;
    } else {
      voiceChatMessages = [...voiceChatMessages, msg];
    }
    final ch = activeVoiceChannel;
    if (ch != null) {
      if (ch.serverId == 'dm') {
        _dmMessageCache[ch.id.replaceFirst('dm-', '')] = voiceChatMessages;
      } else {
        _channelMessageCache[ch.id] = voiceChatMessages;
      }
    }
  }

  Future<void> triggerSoundboardClip(SoundboardClip clip) async {
    final me = currentUser;
    if (me == null || activeVoiceChannel == null) return;

    if (!_voice.deafened) {
      unawaited(
        SoundboardService.instance.playClip(
          presetId: clip.presetId,
          audioBase64: clip.audioBase64,
          ext: clip.ext,
          volume: _voice.prefs.outputVolume,
        ),
      );
    }

    _showSoundboardBanner(
      userId: me.id,
      displayName: me.displayName,
      emoji: clip.emoji,
      label: clip.label,
    );

    _voice.sendSoundboardSignal({
      'soundId': clip.id,
      'emoji': clip.emoji,
      'label': clip.label,
      if (clip.presetId != null) 'presetId': clip.presetId,
      if (clip.ext != null) 'ext': clip.ext,
      if (clip.audioBase64 != null) 'audioBase64': clip.audioBase64,
    });
  }

  void _handleIncomingSoundboard(Map<String, dynamic> payload) {
    final uid = payload['userId']?.toString() ?? '';
    final name = payload['displayName']?.toString() ?? 'Participante';
    final emoji = payload['emoji']?.toString() ?? '🔊';
    final label = payload['label']?.toString() ?? 'Efeito sonoro';
    final presetId = payload['presetId']?.toString();
    final ext = payload['ext']?.toString();
    final audioB64 = payload['audioBase64']?.toString();

    if (!_voice.deafened) {
      unawaited(
        SoundboardService.instance.playClip(
          presetId: presetId,
          audioBase64: audioB64,
          ext: ext,
          volume: _voice.prefs.outputVolume,
        ),
      );
    }

    _showSoundboardBanner(
      userId: uid,
      displayName: name,
      emoji: emoji,
      label: label,
    );
  }

  void _showSoundboardBanner({
    required String userId,
    required String displayName,
    required String emoji,
    required String label,
  }) {
    activeSoundboardEvent = ActiveSoundboardEvent(
      userId: userId,
      displayName: displayName,
      emoji: emoji,
      label: label,
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );
    _soundboardClearTimer?.cancel();
    _soundboardClearTimer = Timer(const Duration(milliseconds: 3200), () {
      activeSoundboardEvent = null;
      notifyListeners();
    });
    notifyListeners();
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
    if (topic == 'presence:lobby' && event == 'presence_state') {
      _liveLobbyPresence.clear();
      payload.forEach((uid, entry) {
        final st = _extractPresenceStatusFromEntry(entry);
        if (st != null) {
          _liveLobbyPresence[uid.toString()] = st;
        }
      });
      _hasLobbyPresenceSnapshot = true;
      _syncPresenceAcrossCaches();
      notifyListeners();
      return;
    }
    if (topic == 'presence:lobby' && event == 'presence_diff') {
      final leaves = payload['leaves'];
      if (leaves is Map) {
        for (final uid in leaves.keys) {
          _liveLobbyPresence.remove(uid.toString());
        }
      }
      final joins = payload['joins'];
      if (joins is Map) {
        joins.forEach((uid, entry) {
          final st = _extractPresenceStatusFromEntry(entry);
          if (st != null) {
            _liveLobbyPresence[uid.toString()] = st;
          }
        });
      }
      _hasLobbyPresenceSnapshot = true;
      _syncPresenceAcrossCaches();
      notifyListeners();
      return;
    }
    if (topic == 'presence:lobby' && event == 'user_presence') {
      final uid = payload['userId']?.toString() ?? '';
      final rawSt = payload['status']?.toString() ?? 'OFFLINE';
      if (uid.isNotEmpty) {
        final parsed = PresenceStatus.fromRaw(rawSt);
        if (parsed == PresenceStatus.offline) {
          _liveLobbyPresence.remove(uid);
        } else {
          _liveLobbyPresence[uid] = parsed;
        }
        _hasLobbyPresenceSnapshot = true;
        _syncPresenceAcrossCaches();
        notifyListeners();
      }
      return;
    }
    if (topic == 'presence:lobby' && event == 'user_updated') {
      final updated = UserProfile.fromJson(payload);
      if (currentUser?.id == updated.id) {
        final myPreferred = payload['preferredStatus'] != null
            ? PresenceStatus.fromRaw(payload['preferredStatus'].toString())
            : updated.status;
        currentUser = updated.copyWith(status: myPreferred);
      } else {
        if (updated.status == PresenceStatus.offline) {
          _liveLobbyPresence.remove(updated.id);
        } else {
          _liveLobbyPresence[updated.id] = updated.status;
        }
      }
      _applyUpdatedUserToCaches(
        currentUser?.id == updated.id ? currentUser! : updated,
      );
      notifyListeners();
      return;
    }
    if (topic == 'presence:lobby' && event == 'friendship_updated') {
      final myId = currentUser?.id;
      final actorId = payload['actorId']?.toString();
      final targetId = payload['targetId']?.toString();
      if (myId != null && (actorId == myId || targetId == myId)) {
        final action = payload['action']?.toString();
        if (action == 'request_sent' && targetId == myId && userPrefs.messageSoundEnabled) {
          SoundEffects.instance.play(VoxSound.message);
        } else if (action == 'request_accepted' && actorId != myId) {
          SoundEffects.instance.play(VoxSound.join);
        }
        unawaited(refreshFriends());
      }
      return;
    }
    if (event == 'dm_call_ringing') {
      final myId = currentUser?.id;
      final targetId = payload['targetUserId']?.toString();
      final callerId = payload['callerId']?.toString() ?? '';
      final chId = payload['channelId']?.toString() ?? '';
      if (myId != null &&
          targetId == myId &&
          callerId != myId &&
          activeVoiceChannel?.id != chId) {
        incomingDmCall = IncomingDmCallAlert(
          threadId: payload['threadId']?.toString() ?? '',
          channelId: chId,
          callerId: callerId,
          callerName: payload['callerName']?.toString() ?? 'Iniciado',
          callerPhotoUrl: payload['callerPhotoUrl']?.toString(),
        );
        SoundEffects.instance.play(VoxSound.join);
        _incomingCallTimer?.cancel();
        _incomingCallTimer = Timer(const Duration(seconds: 25), () {
          incomingDmCall = null;
          notifyListeners();
        });
        notifyListeners();
      }
      return;
    }
    if (topic.startsWith('channel:') || topic.startsWith('dm:')) {
      final isChannelTopic = topic.startsWith('channel:');
      final topicChannelId = isChannelTopic ? topic.substring('channel:'.length) : '';
      final topicDmId = !isChannelTopic ? topic.substring('dm:'.length) : '';
      final isVoiceChat = activeVoiceChannel != null &&
          ((isChannelTopic && activeVoiceChannel!.id == topicChannelId) ||
              (!isChannelTopic &&
                  activeVoiceChannel!.serverId == 'dm' &&
                  activeVoiceChannel!.id == 'dm-$topicDmId'));
      final isMainChat = (!isChannelTopic &&
              activeSection == ActiveSection.dms &&
              selectedDm != null &&
              topic == 'dm:${selectedDm!.id}') ||
          (isChannelTopic && selectedChannel?.id == topicChannelId);

      if (event == 'thread_message_created') {
        final incoming = ChatMessage.fromJson(payload);
        if (activeThreadParent != null &&
            incoming.parentMessageId == activeThreadParent!.id) {
          final idx = activeThreadMessages.indexWhere((m) => m.id == incoming.id);
          if (idx >= 0) {
            activeThreadMessages = [...activeThreadMessages]..[idx] = incoming;
          } else {
            activeThreadMessages = [...activeThreadMessages, incoming];
          }
          notifyListeners();
        }
        return;
      }

      if (event == 'message_created' || event == 'message_updated') {
        final incoming = ChatMessage.fromJson(payload);
        if (activeThreadParent?.id == incoming.id) {
          activeThreadParent = incoming;
        }
        bool playChime = false;

        if (isVoiceChat) {
          final isNewVoice = !voiceChatMessages.any((m) => m.id == incoming.id);
          _upsertVoiceChatMessage(incoming);
          if (event == 'message_created' && isNewVoice && incoming.authorId != currentUser?.id) {
            if (!voiceSideChatOpen) {
              voiceSideChatUnread++;
            }
            playChime = true;
          }
        }

        if (isMainChat) {
          final isNewMain = !messages.any((m) => m.id == incoming.id);
          _upsertMessage(incoming);
          if (event == 'message_created' && isNewMain && incoming.authorId != currentUser?.id) {
            playChime = true;
          }
        }

        if (playChime &&
            userPrefs.messageSoundEnabled &&
            currentUser?.status != PresenceStatus.dnd) {
          SoundEffects.instance.play(VoxSound.message);
        }
        if (isVoiceChat || isMainChat) {
          notifyListeners();
        }
      } else if (event == 'message_deleted') {
        final id = payload['id']?.toString();
        if (isVoiceChat) {
          voiceChatMessages = voiceChatMessages.where((m) => m.id != id).toList();
        }
        if (isMainChat) {
          messages = messages.where((m) => m.id != id).toList();
        }
        notifyListeners();
      } else if (event == 'user_typing') {
        final name = payload['displayName']?.toString() ?? 'Alguém';
        if (isVoiceChat) {
          voiceChatTypingLabel = '$name está digitando...';
          _voiceTypingClearTimer?.cancel();
          _voiceTypingClearTimer = Timer(const Duration(seconds: 3), () {
            voiceChatTypingLabel = null;
            notifyListeners();
          });
        }
        if (isMainChat) {
          typingLabel = '$name está digitando...';
          _typingClearTimer?.cancel();
          _typingClearTimer = Timer(const Duration(seconds: 3), () {
            typingLabel = null;
            notifyListeners();
          });
        }
        notifyListeners();
      }
    } else if (topic.startsWith('server:')) {
      if (event == 'server_updated') {
        final updated = VoxServer.fromJson(payload);
        servers = servers.map((s) => s.id == updated.id ? updated : s).toList();
        if (selectedServer?.id == updated.id) {
          selectedServer = updated;
        }
        notifyListeners();
      } else if (event == 'server_deleted') {
        final sid = payload['serverId']?.toString();
        servers = servers.where((s) => s.id != sid).toList();
        if (selectedServer?.id == sid) {
          selectedServer = servers.isNotEmpty ? servers.first : null;
          if (selectedServer != null) {
            unawaited(selectServer(selectedServer!));
          } else {
            channels = [];
            members = [];
            roles = [];
            selectedChannel = null;
            messages = [];
          }
        }
        notifyListeners();
      } else if (event == 'channel_created') {
        final ch = Channel.fromJson(payload);
        if (!channels.any((c) => c.id == ch.id)) channels = [...channels, ch];
        notifyListeners();
      } else if (event == 'channel_updated') {
        final ch = Channel.fromJson(payload);
        channels = channels.map((c) => c.id == ch.id ? ch : c).toList();
        if (selectedChannel?.id == ch.id) selectedChannel = ch;
        if (activeVoiceChannel?.id == ch.id) activeVoiceChannel = ch;
        notifyListeners();
      } else if (event == 'channel_deleted') {
        final cid = payload['id']?.toString();
        channels = channels.where((c) => c.id != cid).toList();
        if (selectedChannel?.id == cid) {
          selectedChannel = textChannels.isNotEmpty ? textChannels.first : null;
          if (selectedChannel != null) {
            unawaited(selectChannel(selectedChannel!));
          } else {
            messages = [];
          }
        }
        notifyListeners();
      } else if (event == 'role_created') {
        final role = ServerRole.fromJson(payload);
        if (!roles.any((r) => r.id == role.id)) roles = [role, ...roles];
        notifyListeners();
      } else if (event == 'member_joined') {
        final m = ServerMember.fromJson(payload);
        if (!members.any((e) => e.userId == m.userId)) members = [...members, m];
        _syncPresenceAcrossCaches();
        notifyListeners();
      } else if (event == 'member_updated') {
        final m = ServerMember.fromJson(payload);
        members = members.map((e) => e.userId == m.userId ? m : e).toList();
        _syncPresenceAcrossCaches();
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
        if (!payload.containsKey('participants')) return;
        final list = (payload['participants'] as List<dynamic>? ?? [])
            .map((e) => resolveVoiceParticipant(
                  VoiceParticipant.fromJson(e as Map<String, dynamic>),
                ))
            .toList();
        if (cid != null) {
          // While actively connected to this channel's Go SFU, NEVER let a partial
          // Phoenix presence snapshot delete live WebRTC participants (fixes disappearing bubble bug!).
          if (activeVoiceChannel?.id == cid && _voice.connected) {
            final byId = <String, VoiceParticipant>{
              for (final p in voiceParticipants) p.userId: resolveVoiceParticipant(p),
            };
            for (final incoming in list) {
              final existing = byId[incoming.userId];
              if (existing != null) {
                byId[incoming.userId] = resolveVoiceParticipant(existing.copyWith(
                  photoUrl: incoming.photoUrl ?? existing.photoUrl,
                  avatarFrame: incoming.avatarFrame != 'none'
                      ? incoming.avatarFrame
                      : existing.avatarFrame,
                  roleColor: incoming.roleColor ?? existing.roleColor,
                ));
              }
            }
            voiceParticipants = byId.values.toList();
            voiceRoomsByChannel[cid] = voiceParticipants;
          } else {
            final filtered = (activeVoiceChannel?.id != cid && currentUser != null)
                ? list.where((p) => p.userId != currentUser!.id).toList()
                : list;
            voiceRoomsByChannel[cid] = filtered;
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
            if (meta is Map<String, dynamic>) {
              final vp = resolveVoiceParticipant(VoiceParticipant.fromJson(meta));
              list.add(vp);
              if (meta['seatIndex'] is num) {
                voiceSeatByUser[vp.userId] = (meta['seatIndex'] as num).toInt();
              }
            }
          }
        });
        if (list.isNotEmpty) {
          if (_voice.connected && voiceParticipants.isNotEmpty) {
            final merged = <String, VoiceParticipant>{
              for (final p in voiceParticipants) p.userId: resolveVoiceParticipant(p),
            };
            for (final inc in list) {
              merged.putIfAbsent(inc.userId, () => inc);
            }
            voiceParticipants = merged.values.toList();
          } else {
            voiceParticipants = list;
          }
          voiceRoomsByChannel[cid] = voiceParticipants;
          notifyListeners();
        }
      } else if (event == 'participant_state') {
        final uid = payload['userId']?.toString();
        if (uid != null && payload['seatIndex'] is num) {
          voiceSeatByUser[uid] = (payload['seatIndex'] as num).toInt();
        }
        voiceParticipants = voiceParticipants.map((p) {
          if (p.userId == uid) {
            return resolveVoiceParticipant(p.copyWith(
              muted: payload['muted'] as bool?,
              deafened: payload['deafened'] as bool?,
              speaking: payload['speaking'] as bool?,
              pttMode: payload['pttMode'] as bool?,
              cameraOn: payload['cameraOn'] as bool?,
              screenSharing: payload['screenSharing'] as bool?,
              audioLevel: (payload['audioLevel'] is num)
                  ? (payload['audioLevel'] as num).toInt()
                  : null,
            ));
          }
          return p;
        }).toList();
        voiceRoomsByChannel[cid] = voiceParticipants;
        notifyListeners();
      } else if (event == 'room_activity') {
        final fromUid = payload['fromUserId']?.toString() ?? '';
        final kind = payload['kind']?.toString() ?? '';
        final data = payload['data'] is Map
            ? (payload['data'] as Map).map((k, v) => MapEntry(k.toString(), v))
            : const <String, dynamic>{};

        if (kind == 'seat_select' && fromUid.isNotEmpty && payload['seatIndex'] is num) {
          voiceSeatByUser[fromUid] = (payload['seatIndex'] as num).toInt();
          notifyListeners();
        } else if (kind == 'board_stroke' && fromUid != currentUser?.id) {
          final stroke = WhiteboardStroke.fromJson(data);
          if (stroke.id.isNotEmpty && !whiteboardStrokes.any((s) => s.id == stroke.id)) {
            whiteboardStrokes = [...whiteboardStrokes, stroke];
            notifyListeners();
          }
        } else if (kind == 'board_note' && fromUid != currentUser?.id) {
          final note = WhiteboardNote.fromJson(data);
          if (note.id.isNotEmpty && !whiteboardNotes.any((n) => n.id == note.id)) {
            whiteboardNotes = [...whiteboardNotes, note];
            notifyListeners();
          }
        } else if (kind == 'board_note_move' && fromUid != currentUser?.id) {
          final id = data['id']?.toString() ?? '';
          final nx = (data['x'] is num) ? (data['x'] as num).toDouble() : null;
          final ny = (data['y'] is num) ? (data['y'] as num).toDouble() : null;
          if (id.isNotEmpty && nx != null && ny != null) {
            whiteboardNotes = whiteboardNotes
                .map((n) => n.id == id ? n.copyWithPosition(nx, ny) : n)
                .toList();
            notifyListeners();
          }
        } else if (kind == 'board_image' && fromUid != currentUser?.id) {
          final item = WhiteboardImageItem.fromJson(data);
          if (item.id.isNotEmpty && !whiteboardImages.any((i) => i.id == item.id)) {
            whiteboardImages = [...whiteboardImages, item];
            notifyListeners();
          }
        } else if (kind == 'board_image_move' && fromUid != currentUser?.id) {
          final id = data['id']?.toString() ?? '';
          final nx = (data['x'] is num) ? (data['x'] as num).toDouble() : null;
          final ny = (data['y'] is num) ? (data['y'] as num).toDouble() : null;
          if (id.isNotEmpty && nx != null && ny != null) {
            whiteboardImages = whiteboardImages
                .map((i) => i.id == id ? i.copyWithPosition(nx, ny) : i)
                .toList();
            notifyListeners();
          }
        } else if (kind == 'board_undo') {
          final sid = data['strokeId']?.toString() ?? '';
          if (sid.isNotEmpty) {
            whiteboardStrokes = whiteboardStrokes.where((s) => s.id != sid).toList();
            notifyListeners();
          }
        } else if (kind == 'board_clear') {
          whiteboardStrokes = [];
          whiteboardNotes = [];
          whiteboardImages = [];
          notifyListeners();
        } else if (kind == 'board_sync_req' && fromUid != currentUser?.id) {
          if (whiteboardStrokes.isNotEmpty ||
              whiteboardNotes.isNotEmpty ||
              whiteboardImages.isNotEmpty) {
            _realtime.push('voice:$cid', 'room_activity', {
              'kind': 'board_sync_state',
              'data': {
                'strokes': whiteboardStrokes.map((s) => s.toJson()).toList(),
                'notes': whiteboardNotes.map((n) => n.toJson()).toList(),
                'images': whiteboardImages.map((i) => i.toJson()).toList(),
              },
            });
          }
        } else if (kind == 'board_sync_state' && fromUid != currentUser?.id) {
          if (whiteboardStrokes.isEmpty &&
              whiteboardNotes.isEmpty &&
              whiteboardImages.isEmpty) {
            final rawS = data['strokes'];
            final rawN = data['notes'];
            final rawI = data['images'];
            if (rawS is List) {
              whiteboardStrokes = rawS
                  .whereType<Map>()
                  .map((m) => WhiteboardStroke.fromJson(
                      m.map((k, v) => MapEntry(k.toString(), v))))
                  .toList();
            }
            if (rawN is List) {
              whiteboardNotes = rawN
                  .whereType<Map>()
                  .map((m) => WhiteboardNote.fromJson(
                      m.map((k, v) => MapEntry(k.toString(), v))))
                  .toList();
            }
            if (rawI is List) {
              whiteboardImages = rawI
                  .whereType<Map>()
                  .map((m) => WhiteboardImageItem.fromJson(
                      m.map((k, v) => MapEntry(k.toString(), v))))
                  .toList();
            }
            notifyListeners();
          }
        }
      }
    }
  }

  PresenceStatus? _extractPresenceStatusFromEntry(dynamic entry) {
    if (entry is Map && entry['metas'] is List && (entry['metas'] as List).isNotEmpty) {
      final meta = (entry['metas'] as List).first;
      if (meta is Map) {
        final raw = meta['status']?.toString() ?? 'ONLINE';
        return PresenceStatus.fromRaw(raw);
      }
      return PresenceStatus.online;
    }
    return null;
  }

  void _upsertMessage(ChatMessage msg) {
    // Reconcile any pending local optimistic bubble if WebSocket echo arrives before HTTP response
    int optIdx = -1;
    if (msg.authorId == currentUser?.id) {
      optIdx = messages.indexWhere(
        (m) => m.id.startsWith('optimistic-') && m.content == msg.content,
      );
    }
    final idx = messages.indexWhere((m) => m.id == msg.id);
    if (idx >= 0) {
      final next = [...messages]..[idx] = msg;
      messages = optIdx >= 0 ? next.where((m) => m.id != messages[optIdx].id).toList() : next;
    } else if (optIdx >= 0) {
      messages = [...messages]..[optIdx] = msg;
    } else {
      messages = [...messages, msg];
    }
    if (activeSection == ActiveSection.server && selectedChannel != null) {
      _channelMessageCache[selectedChannel!.id] = messages;
    } else if (activeSection == ActiveSection.dms && selectedDm != null) {
      _dmMessageCache[selectedDm!.id] = messages;
    }
  }

  @override
  void dispose() {
    _cloudWarmTimer?.cancel();
    _typingClearTimer?.cancel();
    _realtime.disconnect();
    _voice.leave();
    api.dispose();
    super.dispose();
  }
}
