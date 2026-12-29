enum PresenceStatus {
  online('ONLINE', 'Online'),
  idle('IDLE', 'Ausente'),
  dnd('DND', 'Não Perturbe'),
  offline('OFFLINE', 'Offline');

  const PresenceStatus(this.raw, this.labelPt);
  final String raw;
  final String labelPt;

  static PresenceStatus fromRaw(String? raw) {
    for (final s in values) {
      if (s.raw == raw) return s;
    }
    return PresenceStatus.online;
  }
}

enum ChannelType {
  text('TEXT'),
  voice('VOICE');

  const ChannelType(this.raw);
  final String raw;

  static ChannelType fromRaw(String? raw) =>
      raw == 'VOICE' ? ChannelType.voice : ChannelType.text;
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.displayName,
    required this.handle,
    required this.avatarColor,
    this.email,
    this.photoUrl,
    this.bannerColor = '#010813',
    this.bannerUrl,
    this.bannerStyle = 'solid',
    this.profileFlag = '',
    this.avatarFrame = 'none',
    this.bio = '',
    this.pronouns = '',
    this.status = PresenceStatus.online,
    this.statusEmoji = '',
    this.customStatus,
    this.allowDms = true,
    this.createdAt,
  });

  final String id;
  final String displayName;
  final String handle;
  final String avatarColor;
  final String? email;
  final String? photoUrl;
  final String bannerColor;
  final String? bannerUrl;
  final String bannerStyle;
  final String profileFlag;
  final String avatarFrame;
  final String bio;
  final String pronouns;
  final PresenceStatus status;
  final String statusEmoji;
  final String? customStatus;
  final bool allowDms;
  final DateTime? createdAt;

  String get formattedStatusLine {
    final emoji = statusEmoji.trim();
    final text = (customStatus ?? '').trim();
    if (emoji.isNotEmpty && text.isNotEmpty) return '$emoji $text';
    if (emoji.isNotEmpty) return '$emoji ${status.labelPt}';
    if (text.isNotEmpty) return text;
    return status.labelPt;
  }

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
        id: (j['id'] ?? '').toString(),
        displayName: (j['displayName'] ?? 'Iniciado').toString(),
        handle: (j['handle'] ?? '').toString(),
        avatarColor: (j['avatarColor'] ?? '#FFC400').toString(),
        email: j['email']?.toString(),
        photoUrl: j['photoUrl']?.toString(),
        bannerColor: (j['bannerColor'] ?? j['avatarColor'] ?? '#010813').toString(),
        bannerUrl: j['bannerUrl']?.toString(),
        bannerStyle: (j['bannerStyle'] ?? 'solid').toString(),
        profileFlag: (j['profileFlag'] ?? '').toString(),
        avatarFrame: (j['avatarFrame'] ?? 'none').toString(),
        bio: (j['bio'] ?? '').toString(),
        pronouns: (j['pronouns'] ?? '').toString(),
        status: PresenceStatus.fromRaw(j['status']?.toString()),
        statusEmoji: (j['statusEmoji'] ?? '').toString(),
        customStatus: j['customStatus']?.toString(),
        allowDms: j['allowDms'] != false,
        createdAt: j['createdAt'] != null ? DateTime.tryParse(j['createdAt'].toString()) : null,
      );

  UserProfile copyWith({
    String? displayName,
    String? avatarColor,
    String? photoUrl,
    bool clearPhotoUrl = false,
    String? bannerColor,
    String? bannerUrl,
    bool clearBannerUrl = false,
    String? bannerStyle,
    String? profileFlag,
    String? avatarFrame,
    String? bio,
    String? pronouns,
    PresenceStatus? status,
    String? statusEmoji,
    String? customStatus,
    bool? allowDms,
  }) =>
      UserProfile(
        id: id,
        displayName: displayName ?? this.displayName,
        handle: handle,
        avatarColor: avatarColor ?? this.avatarColor,
        email: email,
        photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
        bannerColor: bannerColor ?? this.bannerColor,
        bannerUrl: clearBannerUrl ? null : (bannerUrl ?? this.bannerUrl),
        bannerStyle: bannerStyle ?? this.bannerStyle,
        profileFlag: profileFlag ?? this.profileFlag,
        avatarFrame: avatarFrame ?? this.avatarFrame,
        bio: bio ?? this.bio,
        pronouns: pronouns ?? this.pronouns,
        status: status ?? this.status,
        statusEmoji: statusEmoji ?? this.statusEmoji,
        customStatus: customStatus ?? this.customStatus,
        allowDms: allowDms ?? this.allowDms,
        createdAt: createdAt,
      );
}

class VoxServer {
  const VoxServer({
    required this.id,
    required this.name,
    required this.iconInitials,
    required this.accentColor,
    required this.ownerId,
    required this.inviteCode,
    this.description,
    this.iconUrl,
    this.bannerUrl,
    this.memberCount = 1,
  });

  final String id;
  final String name;
  final String? description;
  final String iconInitials;
  final String accentColor;
  final String? iconUrl;
  final String? bannerUrl;
  final String ownerId;
  final String inviteCode;
  final int memberCount;

  factory VoxServer.fromJson(Map<String, dynamic> j) => VoxServer(
        id: (j['id'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        description: j['description']?.toString(),
        iconInitials: (j['iconInitials'] ?? 'BR').toString(),
        accentColor: (j['accentColor'] ?? '#FFC400').toString(),
        iconUrl: j['iconUrl']?.toString(),
        bannerUrl: j['bannerUrl']?.toString(),
        ownerId: (j['ownerId'] ?? '').toString(),
        inviteCode: (j['inviteCode'] ?? '').toString(),
        memberCount: (j['memberCount'] is num) ? (j['memberCount'] as num).toInt() : 1,
      );
}

class ServerRole {
  const ServerRole({
    required this.id,
    required this.serverId,
    required this.name,
    required this.colorHex,
    required this.priority,
    this.canManageChannels = false,
    this.canManageRoles = false,
    this.canModerateMessages = false,
    this.canKickMembers = false,
    this.defaultRole = false,
  });

  final String id;
  final String serverId;
  final String name;
  final String colorHex;
  final int priority;
  final bool canManageChannels;
  final bool canManageRoles;
  final bool canModerateMessages;
  final bool canKickMembers;
  final bool defaultRole;

  factory ServerRole.fromJson(Map<String, dynamic> j) => ServerRole(
        id: (j['id'] ?? '').toString(),
        serverId: (j['serverId'] ?? '').toString(),
        name: (j['name'] ?? '').toString(),
        colorHex: (j['colorHex'] ?? '#B8C3D9').toString(),
        priority: (j['priority'] is num) ? (j['priority'] as num).toInt() : 0,
        canManageChannels: j['canManageChannels'] == true,
        canManageRoles: j['canManageRoles'] == true,
        canModerateMessages: j['canModerateMessages'] == true,
        canKickMembers: j['canKickMembers'] == true,
        defaultRole: j['defaultRole'] == true,
      );
}

class ServerMember {
  const ServerMember({
    required this.id,
    required this.userId,
    required this.serverId,
    required this.displayName,
    required this.handle,
    required this.avatarColor,
    this.globalDisplayName,
    this.nickname,
    this.photoUrl,
    this.serverAvatarUrl,
    this.bannerColor = '#010813',
    this.bannerUrl,
    this.serverBannerUrl,
    this.bannerStyle = 'solid',
    this.profileFlag = '',
    this.avatarFrame = 'none',
    this.bio = '',
    this.pronouns = '',
    this.status = PresenceStatus.online,
    this.statusEmoji = '',
    this.customStatus,
    this.isOwner = false,
    this.roleId,
    this.roleName = 'Iniciado',
    this.roleColor = '#B8C3D9',
    this.rolePriority = 0,
    this.canManageChannels = false,
    this.canManageRoles = false,
    this.canModerateMessages = false,
    this.canKickMembers = false,
    this.joinedAt,
  });

  final String id;
  final String userId;
  final String serverId;
  final String displayName;
  final String? globalDisplayName;
  final String? nickname;
  final String handle;
  final String avatarColor;
  final String? photoUrl;
  final String? serverAvatarUrl;
  final String bannerColor;
  final String? bannerUrl;
  final String? serverBannerUrl;
  final String bannerStyle;
  final String profileFlag;
  final String avatarFrame;
  final String bio;
  final String pronouns;
  final PresenceStatus status;
  final String statusEmoji;
  final String? customStatus;
  final bool isOwner;
  final String? roleId;
  final String roleName;
  final String roleColor;
  final int rolePriority;
  final bool canManageChannels;
  final bool canManageRoles;
  final bool canModerateMessages;
  final bool canKickMembers;
  final DateTime? joinedAt;

  ServerMember copyWithStatus(PresenceStatus nextStatus) => ServerMember(
        id: id,
        userId: userId,
        serverId: serverId,
        displayName: displayName,
        globalDisplayName: globalDisplayName,
        nickname: nickname,
        handle: handle,
        avatarColor: avatarColor,
        photoUrl: photoUrl,
        serverAvatarUrl: serverAvatarUrl,
        bannerColor: bannerColor,
        bannerUrl: bannerUrl,
        serverBannerUrl: serverBannerUrl,
        bannerStyle: bannerStyle,
        profileFlag: profileFlag,
        avatarFrame: avatarFrame,
        bio: bio,
        pronouns: pronouns,
        status: nextStatus,
        statusEmoji: statusEmoji,
        customStatus: customStatus,
        isOwner: isOwner,
        roleId: roleId,
        roleName: roleName,
        roleColor: roleColor,
        rolePriority: rolePriority,
        canManageChannels: canManageChannels,
        canManageRoles: canManageRoles,
        canModerateMessages: canModerateMessages,
        canKickMembers: canKickMembers,
        joinedAt: joinedAt,
      );

  factory ServerMember.fromJson(Map<String, dynamic> j) => ServerMember(
        id: (j['id'] ?? '').toString(),
        userId: (j['userId'] ?? '').toString(),
        serverId: (j['serverId'] ?? '').toString(),
        displayName: (j['displayName'] ?? 'Iniciado').toString(),
        globalDisplayName: j['globalDisplayName']?.toString(),
        nickname: j['nickname']?.toString(),
        handle: (j['handle'] ?? '').toString(),
        avatarColor: (j['avatarColor'] ?? '#FFC400').toString(),
        photoUrl: j['photoUrl']?.toString(),
        serverAvatarUrl: j['serverAvatarUrl']?.toString(),
        bannerColor: (j['bannerColor'] ?? j['avatarColor'] ?? '#010813').toString(),
        bannerUrl: j['bannerUrl']?.toString(),
        serverBannerUrl: j['serverBannerUrl']?.toString(),
        bannerStyle: (j['bannerStyle'] ?? 'solid').toString(),
        profileFlag: (j['profileFlag'] ?? '').toString(),
        avatarFrame: (j['avatarFrame'] ?? 'none').toString(),
        bio: (j['bio'] ?? '').toString(),
        pronouns: (j['pronouns'] ?? '').toString(),
        status: PresenceStatus.fromRaw(j['status']?.toString()),
        statusEmoji: (j['statusEmoji'] ?? '').toString(),
        customStatus: j['customStatus']?.toString(),
        isOwner: j['isOwner'] == true,
        roleId: j['roleId']?.toString(),
        roleName: (j['roleName'] ?? 'Iniciado').toString(),
        roleColor: (j['roleColor'] ?? '#B8C3D9').toString(),
        rolePriority: (j['rolePriority'] is num) ? (j['rolePriority'] as num).toInt() : 0,
        canManageChannels: j['canManageChannels'] == true,
        canManageRoles: j['canManageRoles'] == true,
        canModerateMessages: j['canModerateMessages'] == true,
        canKickMembers: j['canKickMembers'] == true,
        joinedAt: j['joinedAt'] != null ? DateTime.tryParse(j['joinedAt'].toString()) : null,
      );
}

class Channel {
  const Channel({
    required this.id,
    required this.serverId,
    required this.name,
    required this.type,
    this.topic,
    this.category = '',
    this.slowmodeSeconds = 0,
    this.position = 0,
  });

  final String id;
  final String serverId;
  final String name;
  final ChannelType type;
  final String? topic;
  final String category;
  final int slowmodeSeconds;
  final int position;

  String get effectiveCategory {
    final trimmed = category.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return type == ChannelType.voice ? 'RITUAIS DE VOZ' : 'CÂMARAS DE TEXTO';
  }

  factory Channel.fromJson(Map<String, dynamic> j) {
    final t = ChannelType.fromRaw(j['type']?.toString());
    final rawCat = (j['category'] ?? '').toString().trim();
    return Channel(
      id: (j['id'] ?? '').toString(),
      serverId: (j['serverId'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      type: t,
      topic: j['topic']?.toString(),
      category: rawCat.isNotEmpty
          ? rawCat
          : (t == ChannelType.voice ? 'RITUAIS DE VOZ' : 'CÂMARAS DE TEXTO'),
      slowmodeSeconds:
          (j['slowmodeSeconds'] is num) ? (j['slowmodeSeconds'] as num).toInt() : 0,
      position: (j['position'] is num) ? (j['position'] as num).toInt() : 0,
    );
  }
}

class PollOptionData {
  const PollOptionData({
    required this.id,
    required this.label,
    this.votes = const [],
  });

  final String id;
  final String label;
  final List<String> votes;

  factory PollOptionData.fromJson(Map<String, dynamic> j) => PollOptionData(
        id: (j['id'] ?? '0').toString(),
        label: (j['label'] ?? '').toString(),
        votes: (j['votes'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
      );
}

class PollData {
  const PollData({
    required this.question,
    required this.options,
    this.multiSelect = false,
  });

  final String question;
  final List<PollOptionData> options;
  final bool multiSelect;

  int get totalVotes => options.fold<int>(0, (acc, o) => acc + o.votes.length);

  factory PollData.fromJson(Map<String, dynamic> j) => PollData(
        question: (j['question'] ?? '').toString(),
        multiSelect: j['multiSelect'] == true,
        options: (j['options'] as List<dynamic>? ?? [])
            .whereType<Map>()
            .map((e) => PollOptionData.fromJson(e.map((k, v) => MapEntry(k.toString(), v))))
            .toList(),
      );
}

class DiceRollData {
  const DiceRollData({
    required this.mode,
    required this.formula,
    required this.sides,
    required this.rolls,
    required this.keptRolls,
    required this.modifier,
    required this.total,
    required this.outcome,
    required this.omenQuote,
    this.hungerRolls = const [],
    this.difficulty,
    this.entityName,
    this.label = '',
    this.isCrit = false,
    this.isFumble = false,
    this.isMessyCrit = false,
    this.isBestialFail = false,
  });

  final String mode; // 'standard' | 'vtm' | 'omen'
  final String formula;
  final int sides;
  final List<int> rolls;
  final List<int> hungerRolls;
  final List<int> keptRolls;
  final int modifier;
  final int? difficulty;
  final int total;
  final String outcome;
  final String omenQuote;
  final String? entityName;
  final String label;
  final bool isCrit;
  final bool isFumble;
  final bool isMessyCrit;
  final bool isBestialFail;

  factory DiceRollData.fromJson(Map<String, dynamic> j) {
    List<int> toInts(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .map((e) => e is num ? e.toInt() : (int.tryParse(e.toString()) ?? 0))
          .toList();
    }

    return DiceRollData(
      mode: (j['mode'] ?? 'standard').toString(),
      formula: (j['formula'] ?? '1d20').toString(),
      sides: (j['sides'] is num) ? (j['sides'] as num).toInt() : 20,
      rolls: toInts(j['rolls']),
      hungerRolls: toInts(j['hungerRolls']),
      keptRolls: toInts(j['keptRolls']),
      modifier: (j['modifier'] is num) ? (j['modifier'] as num).toInt() : 0,
      difficulty: (j['difficulty'] is num) ? (j['difficulty'] as num).toInt() : null,
      total: (j['total'] is num) ? (j['total'] as num).toInt() : 0,
      outcome: (j['outcome'] ?? 'ROLAGEM').toString(),
      omenQuote: (j['omenQuote'] ?? '').toString(),
      entityName: j['entityName']?.toString(),
      label: (j['label'] ?? '').toString(),
      isCrit: j['isCrit'] == true,
      isFumble: j['isFumble'] == true,
      isMessyCrit: j['isMessyCrit'] == true,
      isBestialFail: j['isBestialFail'] == true,
    );
  }
}

class IncomingDmCallAlert {
  const IncomingDmCallAlert({
    required this.threadId,
    required this.channelId,
    required this.callerId,
    required this.callerName,
    this.callerPhotoUrl,
  });

  final String threadId;
  final String channelId;
  final String callerId;
  final String callerName;
  final String? callerPhotoUrl;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorAvatarColor,
    required this.content,
    this.channelId,
    this.channelName,
    this.authorHandle = '',
    this.authorPhotoUrl,
    this.authorAvatarFrame = 'none',
    this.authorRoleName,
    this.authorRoleColor,
    this.imageUrl,
    this.attachmentUrl,
    this.attachmentName,
    this.replyToMessageId,
    this.replyToAuthorName,
    this.replyToPreview,
    this.parentMessageId,
    this.threadTitle,
    this.threadReplyCount = 0,
    this.pinned = false,
    this.pinnedAt,
    this.pollData,
    this.rollData,
    this.reactions = const {},
    this.edited = false,
    this.createdAt,
  });

  final String id;
  final String? channelId;
  final String? channelName;
  final String authorId;
  final String authorName;
  final String authorHandle;
  final String authorAvatarColor;
  final String? authorPhotoUrl;
  final String authorAvatarFrame;
  final String? authorRoleName;
  final String? authorRoleColor;
  final String content;
  final String? imageUrl;
  final String? attachmentUrl;
  final String? attachmentName;
  final String? replyToMessageId;
  final String? replyToAuthorName;
  final String? replyToPreview;
  final String? parentMessageId;
  final String? threadTitle;
  final int threadReplyCount;
  final bool pinned;
  final DateTime? pinnedAt;
  final PollData? pollData;
  final DiceRollData? rollData;
  final Map<String, List<String>> reactions;
  final bool edited;
  final DateTime? createdAt;

  ChatMessage copyWithAuthor({
    required String authorName,
    required String authorHandle,
    required String authorAvatarColor,
    required String? authorPhotoUrl,
    required String authorAvatarFrame,
  }) =>
      ChatMessage(
        id: id,
        channelId: channelId,
        channelName: channelName,
        authorId: authorId,
        authorName: authorName,
        authorHandle: authorHandle,
        authorAvatarColor: authorAvatarColor,
        authorPhotoUrl: authorPhotoUrl,
        authorAvatarFrame: authorAvatarFrame,
        authorRoleName: authorRoleName,
        authorRoleColor: authorRoleColor,
        content: content,
        imageUrl: imageUrl,
        attachmentUrl: attachmentUrl,
        attachmentName: attachmentName,
        replyToMessageId: replyToMessageId,
        replyToAuthorName: replyToAuthorName,
        replyToPreview: replyToPreview,
        parentMessageId: parentMessageId,
        threadTitle: threadTitle,
        threadReplyCount: threadReplyCount,
        pinned: pinned,
        pinnedAt: pinnedAt,
        pollData: pollData,
        rollData: rollData,
        reactions: reactions,
        edited: edited,
        createdAt: createdAt,
      );

  factory ChatMessage.fromJson(Map<String, dynamic> j) {
    final rawReactions = j['reactions'];
    final parsedReactions = <String, List<String>>{};
    if (rawReactions is Map) {
      rawReactions.forEach((k, v) {
        if (v is List) {
          parsedReactions[k.toString()] = v.map((e) => e.toString()).toList();
        }
      });
    }

    PollData? parsedPoll;
    if (j['pollData'] is Map) {
      parsedPoll = PollData.fromJson(
        (j['pollData'] as Map).map((k, v) => MapEntry(k.toString(), v)),
      );
    }

    DiceRollData? parsedRoll;
    if (j['rollData'] is Map) {
      parsedRoll = DiceRollData.fromJson(
        (j['rollData'] as Map).map((k, v) => MapEntry(k.toString(), v)),
      );
    }

    return ChatMessage(
      id: (j['id'] ?? '').toString(),
      channelId: j['channelId']?.toString(),
      channelName: j['channelName']?.toString(),
      authorId: (j['authorId'] ?? '').toString(),
      authorName: (j['authorName'] ?? 'Iniciado').toString(),
      authorHandle: (j['authorHandle'] ?? '').toString(),
      authorAvatarColor: (j['authorAvatarColor'] ?? '#FFC400').toString(),
      authorPhotoUrl: j['authorPhotoUrl']?.toString(),
      authorAvatarFrame: (j['authorAvatarFrame'] ?? 'none').toString(),
      authorRoleName: j['authorRoleName']?.toString(),
      authorRoleColor: j['authorRoleColor']?.toString(),
      content: (j['content'] ?? '').toString(),
      imageUrl: j['imageUrl']?.toString(),
      attachmentUrl: j['attachmentUrl']?.toString(),
      attachmentName: j['attachmentName']?.toString(),
      replyToMessageId: j['replyToMessageId']?.toString(),
      replyToAuthorName: j['replyToAuthorName']?.toString(),
      replyToPreview: j['replyToPreview']?.toString(),
      parentMessageId: j['parentMessageId']?.toString(),
      threadTitle: j['threadTitle']?.toString(),
      threadReplyCount:
          (j['threadReplyCount'] is num) ? (j['threadReplyCount'] as num).toInt() : 0,
      pinned: j['pinned'] == true,
      pinnedAt: j['pinnedAt'] != null ? DateTime.tryParse(j['pinnedAt'].toString()) : null,
      pollData: parsedPoll,
      rollData: parsedRoll,
      reactions: parsedReactions,
      edited: j['edited'] == true,
      createdAt: j['createdAt'] != null ? DateTime.tryParse(j['createdAt'].toString()) : null,
    );
  }
}

class DmThread {
  const DmThread({
    required this.id,
    required this.peer,
    this.lastMessagePreview = '',
    this.lastMessageAt,
  });

  final String id;
  final UserProfile peer;
  final String lastMessagePreview;
  final DateTime? lastMessageAt;

  factory DmThread.fromJson(Map<String, dynamic> j) => DmThread(
        id: (j['id'] ?? '').toString(),
        peer: UserProfile.fromJson((j['peer'] as Map<String, dynamic>?) ?? const {}),
        lastMessagePreview: (j['lastMessagePreview'] ?? '').toString(),
        lastMessageAt: j['lastMessageAt'] != null
            ? DateTime.tryParse(j['lastMessageAt'].toString())
            : null,
      );
}

class VoiceParticipant {
  const VoiceParticipant({
    required this.userId,
    required this.displayName,
    required this.avatarColor,
    this.photoUrl,
    this.avatarFrame = 'none',
    this.roleColor,
    this.muted = false,
    this.deafened = false,
    this.speaking = false,
    this.pttMode = false,
    this.cameraOn = false,
    this.screenSharing = false,
    this.audioLevel = 0,
  });

  final String userId;
  final String displayName;
  final String avatarColor;
  final String? photoUrl;
  final String avatarFrame;
  final String? roleColor;
  final bool muted;
  final bool deafened;
  final bool speaking;
  final bool pttMode;
  final bool cameraOn;
  final bool screenSharing;
  final int audioLevel;

  factory VoiceParticipant.fromJson(Map<String, dynamic> j) => VoiceParticipant(
        userId: (j['userId'] ?? '').toString(),
        displayName: (j['displayName'] ?? 'Iniciado').toString(),
        avatarColor: (j['avatarColor'] ?? '#FFC400').toString(),
        photoUrl: j['photoUrl']?.toString(),
        avatarFrame: (j['avatarFrame'] ?? 'none').toString(),
        roleColor: j['roleColor']?.toString(),
        muted: j['muted'] == true,
        deafened: j['deafened'] == true,
        speaking: j['speaking'] == true,
        pttMode: j['pttMode'] == true,
        cameraOn: j['cameraOn'] == true,
        screenSharing: j['screenSharing'] == true,
        audioLevel: (j['audioLevel'] is num) ? (j['audioLevel'] as num).toInt() : 0,
      );

  VoiceParticipant copyWith({
    String? displayName,
    String? avatarColor,
    String? photoUrl,
    String? avatarFrame,
    String? roleColor,
    bool? muted,
    bool? deafened,
    bool? speaking,
    bool? pttMode,
    bool? cameraOn,
    bool? screenSharing,
    int? audioLevel,
  }) =>
      VoiceParticipant(
        userId: userId,
        displayName: displayName ?? this.displayName,
        avatarColor: avatarColor ?? this.avatarColor,
        photoUrl: photoUrl ?? this.photoUrl,
        avatarFrame: avatarFrame ?? this.avatarFrame,
        roleColor: roleColor ?? this.roleColor,
        muted: muted ?? this.muted,
        deafened: deafened ?? this.deafened,
        speaking: speaking ?? this.speaking,
        pttMode: pttMode ?? this.pttMode,
        cameraOn: cameraOn ?? this.cameraOn,
        screenSharing: screenSharing ?? this.screenSharing,
        audioLevel: audioLevel ?? this.audioLevel,
      );
}

class FriendshipEntry {
  const FriendshipEntry({
    required this.id,
    required this.relation,
    required this.status,
    required this.user,
    this.since,
  });

  final String id;
  final String relation;
  final String status;
  final UserProfile user;
  final DateTime? since;

  FriendshipEntry copyWithUser(UserProfile updatedUser) => FriendshipEntry(
        id: id,
        relation: relation,
        status: status,
        user: updatedUser,
        since: since,
      );

  factory FriendshipEntry.fromJson(Map<String, dynamic> j) => FriendshipEntry(
        id: (j['id'] ?? '').toString(),
        relation: (j['relation'] ?? 'FRIEND').toString(),
        status: (j['status'] ?? 'ACCEPTED').toString(),
        user: UserProfile.fromJson((j['user'] as Map<String, dynamic>?) ?? const {}),
        since: j['since'] != null ? DateTime.tryParse(j['since'].toString()) : null,
      );
}

class FriendsOverview {
  const FriendsOverview({
    this.friends = const [],
    this.incomingRequests = const [],
    this.outgoingRequests = const [],
    this.blocked = const [],
  });

  final List<FriendshipEntry> friends;
  final List<FriendshipEntry> incomingRequests;
  final List<FriendshipEntry> outgoingRequests;
  final List<FriendshipEntry> blocked;

  factory FriendsOverview.fromJson(Map<String, dynamic> j) => FriendsOverview(
        friends: (j['friends'] as List<dynamic>? ?? [])
            .map((e) => FriendshipEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        incomingRequests: (j['incomingRequests'] as List<dynamic>? ?? [])
            .map((e) => FriendshipEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        outgoingRequests: (j['outgoingRequests'] as List<dynamic>? ?? [])
            .map((e) => FriendshipEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        blocked: (j['blocked'] as List<dynamic>? ?? [])
            .map((e) => FriendshipEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class VoiceSessionInfo {
  const VoiceSessionInfo({
    required this.channelId,
    required this.serverId,
    required this.sfuWsUrl,
    required this.token,
    this.iceServers = const [],
  });

  final String channelId;
  final String serverId;
  final String sfuWsUrl;
  final String token;
  final List<Map<String, dynamic>> iceServers;

  factory VoiceSessionInfo.fromJson(Map<String, dynamic> j) {
    final rawIce = j['iceServers'];
    final parsedIce = <Map<String, dynamic>>[];
    if (rawIce is List) {
      for (final item in rawIce) {
        if (item is Map) {
          parsedIce.add(item.map((k, v) => MapEntry(k.toString(), v)));
        }
      }
    }
    return VoiceSessionInfo(
      channelId: (j['channelId'] ?? '').toString(),
      serverId: (j['serverId'] ?? '').toString(),
      sfuWsUrl: (j['sfuWsUrl'] ?? '').toString(),
      token: (j['token'] ?? '').toString(),
      iceServers: parsedIce,
    );
  }
}

class CustomEmojiAsset {
  const CustomEmojiAsset({
    required this.id,
    required this.name,
    required this.rawFilename,
    required this.imageUrl,
    required this.reactionToken,
    this.isAnimated = false,
    this.kind = 'EMOJI',
    this.creatorId = '',
    this.serverId,
  });

  final String id;
  final String name;
  final String rawFilename;
  final String imageUrl;
  final String reactionToken;
  final bool isAnimated;
  final String kind;
  final String creatorId;
  final String? serverId;

  bool get isGifLibraryItem => kind == 'GIF';

  factory CustomEmojiAsset.fromJson(Map<String, dynamic> j) {
    final id = (j['id'] ?? '').toString();
    final name = (j['name'] ?? 'emoji').toString();
    final rawFn = (j['rawFilename'] ?? '').toString();
    return CustomEmojiAsset(
      id: id,
      name: name,
      rawFilename: rawFn,
      imageUrl: (j['imageUrl'] ?? '').toString(),
      reactionToken: (j['reactionToken'] ?? 'ce:$id:$name:$rawFn').toString(),
      isAnimated: j['isAnimated'] == true,
      kind: (j['kind'] ?? 'EMOJI').toString(),
      creatorId: (j['creatorId'] ?? '').toString(),
      serverId: j['serverId']?.toString(),
    );
  }

  static ({String id, String name, String url})? parseReactionKey(String key) {
    if (!key.startsWith('ce:')) return null;
    final rest = key.substring(3);
    final firstColon = rest.indexOf(':');
    if (firstColon <= 0) return null;
    final secondColon = rest.indexOf(':', firstColon + 1);
    if (secondColon <= firstColon + 1) return null;
    final id = rest.substring(0, firstColon);
    final name = rest.substring(firstColon + 1, secondColon);
    final url = rest.substring(secondColon + 1);
    if (url.isEmpty) return null;
    return (id: id, name: name, url: url);
  }
}
