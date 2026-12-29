import 'dart:convert';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import '../core/config.dart';
import '../models/models.dart';

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class ApiClient {
  final http.Client _http = http.Client();
  String? token;

  void dispose() {
    try {
      _http.close();
    } catch (_) {}
  }

  /// Keeps persistent TLS sockets warm to both the Elixir API and Go Voice SFU
  /// so Render Free instances never spin down while BadRolls is open.
  Future<void> warmUpCloud() async {
    try {
      await Future.wait([
        _http.get(_uri('/api/health')).timeout(const Duration(seconds: 25)),
        if (VoxConfig.apiBaseUrl.contains('onrender.com'))
          _http
              .get(Uri.parse('https://voxguild-voice.onrender.com/health'))
              .timeout(const Duration(seconds: 25)),
      ]);
    } catch (_) {}
  }

  Map<String, String> _headers({bool json = true}) => {
        if (json) 'Content-Type': 'application/json',
        'Accept': 'application/json',
        'Connection': 'keep-alive',
        if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = VoxConfig.apiBaseUrl.endsWith('/')
        ? VoxConfig.apiBaseUrl.substring(0, VoxConfig.apiBaseUrl.length - 1)
        : VoxConfig.apiBaseUrl;
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _handle(http.Response resp) async {
    Map<String, dynamic> body = {};
    if (resp.body.isNotEmpty) {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    }
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      return body;
    }
    final err = body['error']?.toString() ?? 'Erro HTTP ${resp.statusCode}';
    throw ApiException(err, statusCode: resp.statusCode);
  }

  Future<({String token, UserProfile user})> register({
    required String email,
    required String password,
    required String displayName,
    required String handle,
    String avatarColor = '#FFC400',
  }) async {
    final resp = await _http.post(
      _uri('/api/auth/register'),
      headers: _headers(),
      body: jsonEncode({
        'email': email,
        'password': password,
        'displayName': displayName,
        'handle': handle,
        'avatarColor': avatarColor,
      }),
    );
    final data = await _handle(resp);
    return (
      token: data['token'].toString(),
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<({String token, UserProfile user})> login({
    required String email,
    required String password,
  }) async {
    final resp = await _http.post(
      _uri('/api/auth/login'),
      headers: _headers(),
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = await _handle(resp);
    return (
      token: data['token'].toString(),
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<({String token, UserProfile user})> refreshAuthSession() async {
    final resp = await _http.post(_uri('/api/auth/refresh'), headers: _headers());
    if (resp.statusCode == 404) {
      final u = await getMe();
      return (token: token ?? '', user: u);
    }
    final data = await _handle(resp);
    return (
      token: data['token'].toString(),
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<void> logoutServer() async {
    if (token == null || token!.isEmpty) return;
    try {
      await _http
          .post(_uri('/api/auth/logout'), headers: _headers())
          .timeout(const Duration(seconds: 3));
    } catch (_) {}
  }

  Future<UserProfile> getMe() async {
    final data = await _handle(await _http.get(_uri('/api/me'), headers: _headers()));
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<UserProfile> updateMe({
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
    final body = <String, dynamic>{};
    if (displayName != null) body['displayName'] = displayName;
    if (avatarColor != null) body['avatarColor'] = avatarColor;
    if (photoUrl != null) body['photoUrl'] = photoUrl;
    if (bannerColor != null) body['bannerColor'] = bannerColor;
    if (bannerUrl != null) body['bannerUrl'] = bannerUrl;
    if (bannerStyle != null) body['bannerStyle'] = bannerStyle;
    if (profileFlag != null) body['profileFlag'] = profileFlag;
    if (avatarFrame != null) body['avatarFrame'] = avatarFrame;
    if (bio != null) body['bio'] = bio;
    if (pronouns != null) body['pronouns'] = pronouns;
    if (status != null) body['status'] = status.raw;
    if (statusEmoji != null) body['statusEmoji'] = statusEmoji;
    if (customStatus != null) body['customStatus'] = customStatus;
    if (allowDms != null) body['allowDms'] = allowDms;
    final data = await _handle(await _http.patch(
      _uri('/api/me'),
      headers: _headers(),
      body: jsonEncode(body),
    ));
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<ServerMember> updateMyServerProfile({
    required String serverId,
    String? nickname,
    String? serverAvatarUrl,
    String? serverBannerUrl,
  }) async {
    final body = <String, dynamic>{};
    if (nickname != null) body['nickname'] = nickname;
    if (serverAvatarUrl != null) body['serverAvatarUrl'] = serverAvatarUrl;
    if (serverBannerUrl != null) body['serverBannerUrl'] = serverBannerUrl;
    final data = await _handle(await _http.patch(
      _uri('/api/servers/$serverId/profile'),
      headers: _headers(),
      body: jsonEncode(body),
    ));
    return ServerMember.fromJson(data['member'] as Map<String, dynamic>);
  }

  Future<List<CustomEmojiAsset>> listCustomAssets() async {
    final data = await _handle(await _http.get(_uri('/api/emojis'), headers: _headers()));
    return (data['assets'] as List<dynamic>? ?? [])
        .map((e) => CustomEmojiAsset.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<CustomEmojiAsset> createCustomAsset({
    required String name,
    required String imageUrl,
    String kind = 'EMOJI',
    String? serverId,
  }) async {
    final data = await _handle(await _http.post(
      _uri('/api/emojis'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'imageUrl': imageUrl,
        'kind': kind,
        if (serverId != null && serverId.isNotEmpty) 'serverId': serverId,
      }),
    ));
    return CustomEmojiAsset.fromJson(data['asset'] as Map<String, dynamic>);
  }

  Future<void> deleteCustomAsset(String id) async {
    await _handle(await _http.delete(_uri('/api/emojis/$id'), headers: _headers()));
  }

  Future<({String token, UserProfile user})> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final data = await _handle(await _http.post(
      _uri('/api/me/password'),
      headers: _headers(),
      body: jsonEncode({
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      }),
    ));
    return (
      token: data['token'].toString(),
      user: UserProfile.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<List<UserProfile>> searchUsers(String query) async {
    final data = await _handle(
      await _http.get(_uri('/api/users/search', {'q': query}), headers: _headers()),
    );
    return (data['users'] as List<dynamic>? ?? [])
        .map((e) => UserProfile.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<FriendsOverview> getFriendsOverview() async {
    final data = await _handle(await _http.get(_uri('/api/friends'), headers: _headers()));
    return FriendsOverview.fromJson(data);
  }

  Future<({String status, FriendshipEntry entry})> sendFriendRequest({
    String? handle,
    String? userId,
  }) async {
    final data = await _handle(await _http.post(
      _uri('/api/friends/request'),
      headers: _headers(),
      body: jsonEncode({
        if (handle != null && handle.trim().isNotEmpty) 'handle': handle.trim(),
        if (userId != null && userId.trim().isNotEmpty) 'userId': userId.trim(),
      }),
    ));
    return (
      status: (data['status'] ?? 'PENDING').toString(),
      entry: FriendshipEntry.fromJson(
        (data['entry'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<FriendshipEntry> acceptFriendRequest(String friendshipId) async {
    final data = await _handle(await _http.post(
      _uri('/api/friends/$friendshipId/accept'),
      headers: _headers(),
      body: jsonEncode({}),
    ));
    return FriendshipEntry.fromJson(
      (data['entry'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<void> removeOrDeclineFriendship(String friendshipId) async {
    await _handle(
      await _http.delete(_uri('/api/friends/$friendshipId'), headers: _headers()),
    );
  }

  Future<FriendshipEntry> blockUser(String userId) async {
    final data = await _handle(await _http.post(
      _uri('/api/friends/block'),
      headers: _headers(),
      body: jsonEncode({'userId': userId}),
    ));
    return FriendshipEntry.fromJson(
      (data['entry'] as Map<String, dynamic>?) ?? const {},
    );
  }

  Future<({String url, String filename, String originalName, String kind})> uploadMediaFile(
    Uint8List bytes,
    String filename,
  ) async {
    final req = http.MultipartRequest('POST', _uri('/api/uploads'));
    req.headers.addAll(_headers(json: false));
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final streamed = await _http.send(req);
    final resp = await http.Response.fromStream(streamed);
    final data = await _handle(resp);
    return (
      url: (data['url'] ?? '').toString(),
      filename: (data['filename'] ?? '').toString(),
      originalName: (data['originalName'] ?? filename).toString(),
      kind: (data['kind'] ?? 'image').toString(),
    );
  }

  Future<String> uploadImageBytes(Uint8List bytes, String filename) async {
    final uploaded = await uploadMediaFile(bytes, filename);
    return uploaded.url;
  }

  Future<List<VoxServer>> listServers() async {
    final data = await _handle(await _http.get(_uri('/api/servers'), headers: _headers()));
    return (data['servers'] as List<dynamic>? ?? [])
        .map((e) => VoxServer.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Map<String, dynamic>> createServer({
    required String name,
    String? description,
    String? iconInitials,
    String accentColor = '#FFC400',
    String? iconUrl,
    String? bannerUrl,
  }) async {
    final resp = await _http.post(
      _uri('/api/servers'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'description': description,
        'iconInitials': iconInitials,
        'accentColor': accentColor,
        if (iconUrl != null) 'iconUrl': iconUrl,
        if (bannerUrl != null) 'bannerUrl': bannerUrl,
      }),
    );
    return _handle(resp);
  }

  Future<VoxServer> updateServer({
    required String serverId,
    String? name,
    String? description,
    String? iconInitials,
    String? accentColor,
    String? iconUrl,
    String? bannerUrl,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (description != null) body['description'] = description;
    if (iconInitials != null) body['iconInitials'] = iconInitials;
    if (accentColor != null) body['accentColor'] = accentColor;
    if (iconUrl != null) body['iconUrl'] = iconUrl;
    if (bannerUrl != null) body['bannerUrl'] = bannerUrl;
    final data = await _handle(await _http.patch(
      _uri('/api/servers/$serverId'),
      headers: _headers(),
      body: jsonEncode(body),
    ));
    return VoxServer.fromJson(data['server'] as Map<String, dynamic>);
  }

  Future<void> leaveServer(String serverId) async {
    await _handle(await _http.delete(_uri('/api/servers/$serverId/leave'), headers: _headers()));
  }

  Future<void> deleteServer(String serverId) async {
    await _handle(await _http.delete(_uri('/api/servers/$serverId'), headers: _headers()));
  }

  Future<Map<String, dynamic>> joinByInvite(String inviteCode) async {
    final resp = await _http.post(
      _uri('/api/servers/join'),
      headers: _headers(),
      body: jsonEncode({'inviteCode': inviteCode.trim().toUpperCase()}),
    );
    return _handle(resp);
  }

  Future<Map<String, dynamic>> getServerDetails(String serverId) async {
    return _handle(await _http.get(_uri('/api/servers/$serverId'), headers: _headers()));
  }

  Future<Channel> createChannel({
    required String serverId,
    required String name,
    required ChannelType type,
    String? topic,
    String? category,
    int slowmodeSeconds = 0,
  }) async {
    final data = await _handle(await _http.post(
      _uri('/api/servers/$serverId/channels'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'type': type.raw,
        'topic': topic,
        if (category != null && category.trim().isNotEmpty) 'category': category.trim(),
        'slowmodeSeconds': slowmodeSeconds,
      }),
    ));
    return Channel.fromJson(data['channel'] as Map<String, dynamic>);
  }

  Future<Channel> updateChannel({
    required String channelId,
    String? name,
    String? topic,
    String? category,
    int? slowmodeSeconds,
    int? position,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (topic != null) body['topic'] = topic;
    if (category != null) body['category'] = category;
    if (slowmodeSeconds != null) body['slowmodeSeconds'] = slowmodeSeconds;
    if (position != null) body['position'] = position;
    final data = await _handle(await _http.patch(
      _uri('/api/channels/$channelId'),
      headers: _headers(),
      body: jsonEncode(body),
    ));
    return Channel.fromJson(data['channel'] as Map<String, dynamic>);
  }

  Future<void> deleteChannel(String channelId) async {
    await _handle(await _http.delete(_uri('/api/channels/$channelId'), headers: _headers()));
  }

  Future<ServerRole> createRole({
    required String serverId,
    required String name,
    required String colorHex,
    int priority = 20,
    bool canManageChannels = false,
    bool canManageRoles = false,
    bool canModerateMessages = false,
    bool canKickMembers = false,
  }) async {
    final data = await _handle(await _http.post(
      _uri('/api/servers/$serverId/roles'),
      headers: _headers(),
      body: jsonEncode({
        'name': name,
        'colorHex': colorHex,
        'priority': priority,
        'canManageChannels': canManageChannels,
        'canManageRoles': canManageRoles,
        'canModerateMessages': canModerateMessages,
        'canKickMembers': canKickMembers,
      }),
    ));
    return ServerRole.fromJson(data['role'] as Map<String, dynamic>);
  }

  Future<ServerMember> assignRole(String serverId, String userId, String roleId) async {
    final data = await _handle(await _http.patch(
      _uri('/api/servers/$serverId/members/$userId/role'),
      headers: _headers(),
      body: jsonEncode({'roleId': roleId}),
    ));
    return ServerMember.fromJson(data['member'] as Map<String, dynamic>);
  }

  Future<void> kickMember(String serverId, String userId) async {
    await _handle(await _http.delete(
      _uri('/api/servers/$serverId/members/$userId'),
      headers: _headers(),
    ));
  }

  Future<List<ChatMessage>> listMessages(String channelId) async {
    final data = await _handle(
      await _http.get(_uri('/api/channels/$channelId/messages'), headers: _headers()),
    );
    return (data['messages'] as List<dynamic>? ?? [])
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ChatMessage>> listPinnedMessages(String channelId) async {
    final data = await _handle(
      await _http.get(_uri('/api/channels/$channelId/pins'), headers: _headers()),
    );
    return (data['messages'] as List<dynamic>? ?? [])
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<({ChatMessage parent, List<ChatMessage> messages})> listThreadMessages(
    String channelId,
    String parentMessageId,
  ) async {
    final data = await _handle(await _http.get(
      _uri('/api/channels/$channelId/messages/$parentMessageId/thread'),
      headers: _headers(),
    ));
    return (
      parent: ChatMessage.fromJson(data['parent'] as Map<String, dynamic>),
      messages: (data['messages'] as List<dynamic>? ?? [])
          .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  Future<List<ChatMessage>> searchServerMessages(String serverId, String query) async {
    final data = await _handle(await _http.get(
      _uri('/api/servers/$serverId/messages/search', {'q': query}),
      headers: _headers(),
    ));
    return (data['messages'] as List<dynamic>? ?? [])
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ChatMessage> sendMessage({
    required String channelId,
    required String content,
    String? imageUrl,
    String? attachmentUrl,
    String? attachmentName,
    String? replyToMessageId,
    String? parentMessageId,
    String? threadTitle,
    Map<String, dynamic>? poll,
    String? rollFormula,
  }) async {
    final data = await _handle(await _http.post(
      _uri('/api/channels/$channelId/messages'),
      headers: _headers(),
      body: jsonEncode({
        'content': content,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (attachmentUrl != null) 'attachmentUrl': attachmentUrl,
        if (attachmentName != null) 'attachmentName': attachmentName,
        if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
        if (parentMessageId != null) 'parentMessageId': parentMessageId,
        if (threadTitle != null) 'threadTitle': threadTitle,
        if (poll != null) 'poll': poll,
        if (rollFormula != null) 'rollFormula': rollFormula,
      }),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<ChatMessage> editMessage(String channelId, String messageId, String content) async {
    final data = await _handle(await _http.patch(
      _uri('/api/channels/$channelId/messages/$messageId'),
      headers: _headers(),
      body: jsonEncode({'content': content}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<ChatMessage> togglePinMessage(String channelId, String messageId) async {
    final data = await _handle(await _http.post(
      _uri('/api/channels/$channelId/messages/$messageId/pin'),
      headers: _headers(),
      body: jsonEncode({}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<ChatMessage> votePoll(String channelId, String messageId, String optionId) async {
    final data = await _handle(await _http.post(
      _uri('/api/channels/$channelId/messages/$messageId/vote'),
      headers: _headers(),
      body: jsonEncode({'optionId': optionId}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<ChatMessage> toggleReaction(String channelId, String messageId, String emoji) async {
    final data = await _handle(await _http.post(
      _uri('/api/channels/$channelId/messages/$messageId/reactions'),
      headers: _headers(),
      body: jsonEncode({'emoji': emoji}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<void> deleteMessage(String channelId, String messageId) async {
    await _handle(await _http.delete(
      _uri('/api/channels/$channelId/messages/$messageId'),
      headers: _headers(),
    ));
  }

  Future<VoiceSessionInfo> issueVoiceToken(String channelId) async {
    final data = await _handle(await _http.post(
      _uri('/api/channels/$channelId/voice/token'),
      headers: _headers(),
    ));
    return VoiceSessionInfo.fromJson(data);
  }

  Future<VoiceSessionInfo> issueDmVoiceToken(String threadId) async {
    final data = await _handle(await _http.post(
      _uri('/api/dms/$threadId/voice/token'),
      headers: _headers(),
    ));
    return VoiceSessionInfo.fromJson(data);
  }

  Future<VoiceSessionInfo> issueNettestVoiceToken() async {
    final data = await _handle(await _http.post(
      _uri('/api/voice/nettest'),
      headers: _headers(),
    ));
    return VoiceSessionInfo.fromJson(data);
  }

  Future<List<DmThread>> listDmThreads() async {
    final data = await _handle(await _http.get(_uri('/api/dms'), headers: _headers()));
    return (data['threads'] as List<dynamic>? ?? [])
        .map((e) => DmThread.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<DmThread> openDm(String peerId) async {
    final data = await _handle(await _http.post(
      _uri('/api/dms'),
      headers: _headers(),
      body: jsonEncode({'peerId': peerId}),
    ));
    return DmThread.fromJson(data['thread'] as Map<String, dynamic>);
  }

  Future<List<ChatMessage>> listDmMessages(String threadId) async {
    final data = await _handle(
      await _http.get(_uri('/api/dms/$threadId/messages'), headers: _headers()),
    );
    return (data['messages'] as List<dynamic>? ?? [])
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<ChatMessage>> listDmPinnedMessages(String threadId) async {
    final data = await _handle(
      await _http.get(_uri('/api/dms/$threadId/pins'), headers: _headers()),
    );
    return (data['messages'] as List<dynamic>? ?? [])
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<ChatMessage> sendDmMessage({
    required String threadId,
    required String content,
    String? imageUrl,
    String? attachmentUrl,
    String? attachmentName,
    String? replyToMessageId,
    Map<String, dynamic>? poll,
    String? rollFormula,
  }) async {
    final data = await _handle(await _http.post(
      _uri('/api/dms/$threadId/messages'),
      headers: _headers(),
      body: jsonEncode({
        'content': content,
        if (imageUrl != null) 'imageUrl': imageUrl,
        if (attachmentUrl != null) 'attachmentUrl': attachmentUrl,
        if (attachmentName != null) 'attachmentName': attachmentName,
        if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
        if (poll != null) 'poll': poll,
        if (rollFormula != null) 'rollFormula': rollFormula,
      }),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<ChatMessage> editDmMessage(String threadId, String messageId, String content) async {
    final data = await _handle(await _http.patch(
      _uri('/api/dms/$threadId/messages/$messageId'),
      headers: _headers(),
      body: jsonEncode({'content': content}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<void> deleteDmMessage(String threadId, String messageId) async {
    await _handle(await _http.delete(
      _uri('/api/dms/$threadId/messages/$messageId'),
      headers: _headers(),
    ));
  }

  Future<ChatMessage> toggleDmPinMessage(String threadId, String messageId) async {
    final data = await _handle(await _http.post(
      _uri('/api/dms/$threadId/messages/$messageId/pin'),
      headers: _headers(),
      body: jsonEncode({}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<ChatMessage> voteDmPoll(String threadId, String messageId, String optionId) async {
    final data = await _handle(await _http.post(
      _uri('/api/dms/$threadId/messages/$messageId/vote'),
      headers: _headers(),
      body: jsonEncode({'optionId': optionId}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<ChatMessage> toggleDmReaction(String threadId, String messageId, String emoji) async {
    final data = await _handle(await _http.post(
      _uri('/api/dms/$threadId/messages/$messageId/reactions'),
      headers: _headers(),
      body: jsonEncode({'emoji': emoji}),
    ));
    return ChatMessage.fromJson(data['message'] as Map<String, dynamic>);
  }
}
