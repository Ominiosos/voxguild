import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxguild/core/gif_studio.dart';
import 'package:voxguild/core/preferences.dart';
import 'package:voxguild/core/security.dart';
import 'package:voxguild/core/theme.dart';
import 'package:voxguild/main.dart';
import 'package:voxguild/models/lounge_models.dart';
import 'package:voxguild/models/models.dart';
import 'package:voxguild/services/update_service.dart';
import 'package:voxguild/services/voice_service.dart';
import 'package:voxguild/state/app_controller.dart';
import 'package:voxguild/widgets/home_shell.dart';
import 'package:voxguild/widgets/overview_home_view.dart';
import 'package:voxguild/widgets/voice_lounge_modes.dart';
import 'package:voxguild/widgets/voice_view.dart';

void main() {
  test('parses ChatMessage with reactions and reply metadata', () {
    final msg = ChatMessage.fromJson({
      'id': 'm1',
      'authorId': 'u1',
      'authorName': 'Leruya',
      'authorAvatarColor': '#5865F2',
      'content': 'Fala galera!',
      'replyToAuthorName': 'Ana',
      'replyToPreview': 'Bom dia!',
      'reactions': {
        '🔥': ['u1', 'u2'],
      },
    });

    expect(msg.id, 'm1');
    expect(msg.reactions['🔥'], ['u1', 'u2']);
    expect(msg.replyToAuthorName, 'Ana');
  });

  test('parses PresenceStatus safely with fallback', () {
    expect(PresenceStatus.fromRaw('DND'), PresenceStatus.dnd);
    expect(PresenceStatus.fromRaw('UNKNOWN'), PresenceStatus.online);
  });

  test('SecuritySanitizer scrubs query tokens, signatures, Bearer headers, and raw JWTs', () {
    const rawErr =
        "WebSocketException: Connection to 'http://localhost:7880/ws/voice?token=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiJ1c2VyLTEifQ.AbCdEfGhIjKlMn#' failed with Authorization: Bearer secret_abc123 and sig=hmac999";
    final cleaned = SecuritySanitizer.redact(rawErr);
    expect(cleaned.contains('eyJhbGci'), isFalse);
    expect(cleaned.contains('secret_abc123'), isFalse);
    expect(cleaned.contains('hmac999'), isFalse);
    expect(cleaned.contains('token=[PROTEGIDO]'), isTrue);
    expect(cleaned.contains('Bearer [PROTEGIDO]'), isTrue);
    expect(cleaned.contains('sig=[PROTEGIDO]'), isTrue);
  });

  test('Windows DPAPI encrypts and decrypts local session secrets with user+entropy binding', () {
    if (!Platform.isWindows) return;
    const sampleJwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJsZXJ1eWEifQ.signature123456';
    final encrypted = DpapiSecureStore.protectString(sampleJwt);
    expect(encrypted.startsWith('dpapi:v1:'), isTrue);
    expect(encrypted.contains('eyJhbGci'), isFalse);

    final decrypted = DpapiSecureStore.unprotectString(encrypted);
    expect(decrypted, sampleJwt);

    // Tampered ciphertext must fail closed (null)
    final tampered = '${encrypted.substring(0, encrypted.length - 4)}AAAA';
    expect(DpapiSecureStore.unprotectString(tampered), isNull);
  });

  test('ReleaseManifest validates strict semver and 64-hex SHA-256 digest', () {
    final badVer = ReleaseManifest.fromJson({
      'version': '0.6.0; calc.exe',
      'buildNumber': 99,
      'downloadUrl': 'http://localhost:4000/pkg.zip',
      'sha256': 'a' * 64,
      'available': true,
    });
    expect(badVer.hasValidVersion, isFalse);
    expect(badVer.isNewerThanCurrent, isFalse);

    final missingHash = ReleaseManifest.fromJson({
      'version': '0.6.0',
      'buildNumber': 99,
      'downloadUrl': 'http://localhost:4000/pkg.zip',
      'sha256': 'invalid_short_hash',
      'available': true,
    });
    expect(missingHash.hasValidSha256, isFalse);

    final valid = ReleaseManifest.fromJson({
      'version': '0.6.0',
      'buildNumber': 99,
      'downloadUrl': 'http://localhost:4000/pkg.zip',
      'sha256': '0123456789abcdef' * 4,
      'available': true,
    });
    expect(valid.hasValidVersion, isTrue);
    expect(valid.hasValidSha256, isTrue);
    expect(valid.isNewerThanCurrent, isTrue);
  });

  test('UserProfile and UserPreferences support full profile customization, themes, and Streamer Mode', () {
    final u = UserProfile.fromJson({
      'id': 'u1',
      'displayName': 'Leruya',
      'handle': 'leruya',
      'avatarColor': '#5865F2',
      'bannerColor': '#1E293B',
      'avatarFrame': 'neon',
      'pronouns': 'ele/dele',
      'bio': 'Criador do VoxGuild',
      'status': 'ONLINE',
      'statusEmoji': '🎮',
      'customStatus': 'Codando em Elixir & Go',
      'allowDms': false,
    });
    expect(u.avatarFrame, 'neon');
    expect(u.pronouns, 'ele/dele');
    expect(u.bio, 'Criador do VoxGuild');
    expect(u.formattedStatusLine, '🎮 Codando em Elixir & Go');
    expect(u.allowDms, isFalse);

    final prefs = UserPreferences()
      ..themePreset = VoxThemePreset.ominiosos
      ..accentColorHex = '#FFC400'
      ..autoStreamerOnShare = true
      ..streamerMode = false;

    VoxColors.applyPreferences(prefs);
    expect(VoxColors.graphiteDeepest, VoxThemePreset.ominiosos.deepest);
    expect(VoxColors.onAccent, VoxColors.ominiososBlack);
    expect(prefs.isStreamerActive(isScreenSharing: false), isFalse);
    expect(prefs.isStreamerActive(isScreenSharing: true), isTrue);
    expect(AvatarFrameOption.fromId('prism').colors.length, 4);

    final rollMsg = ChatMessage.fromJson({
      'id': 'm-roll',
      'authorId': 'u1',
      'authorName': 'Leruya',
      'authorAvatarColor': '#FFC400',
      'content': 'Furtividade no Elysium',
      'pinned': true,
      'threadReplyCount': 3,
      'rollData': {
        'mode': 'vtm',
        'formula': 'Parada 6d10 (Fome 2 • Dif 2)',
        'sides': 10,
        'rolls': [8, 7, 3, 2],
        'hungerRolls': [10, 6],
        'keptRolls': [8, 7, 3, 2, 10, 6],
        'modifier': 0,
        'total': 4,
        'isCrit': false,
        'outcome': 'SUCESSO NOTURNO',
        'omenQuote': 'Sangue frio.',
      },
      'pollData': {
        'question': 'Qual mesa hoje?',
        'multiSelect': false,
        'options': [
          {'id': '0', 'label': 'Vampiro V5', 'votes': ['u1', 'u2']},
          {'id': '1', 'label': 'D&D 5e', 'votes': []},
        ],
      },
    });
    expect(rollMsg.pinned, isTrue);
    expect(rollMsg.threadReplyCount, 3);
    expect(rollMsg.rollData?.mode, 'vtm');
    expect(rollMsg.rollData?.hungerRolls, [10, 6]);
    expect(rollMsg.pollData?.totalVotes, 2);
  });

  test('VoiceService keeps microphone gate open during connecting & connected states without PTT toggle', () {
    final vs = VoiceService();
    vs.state = VoiceConnectionState.connecting;
    vs.muted = false;
    vs.deafened = false;
    vs.pttMode = false;
    expect(vs.isMicGateOpen, isTrue);

    vs.state = VoiceConnectionState.connected;
    expect(vs.isMicGateOpen, isTrue);

    // When PTT mode is enabled, gate closes until PTT key/button is pressed
    vs.setPttMode(true);
    expect(vs.isMicGateOpen, isFalse);
    vs.setPttPressed(true);
    expect(vs.isMicGateOpen, isTrue);
  });

  test('Gif89aEncoder produces spec-valid multi-frame looping GIF89a and CustomEmojiAsset parses reactions', () {
    final frameA = Uint8List(8 * 8 * 4);
    final frameB = Uint8List(8 * 8 * 4);
    for (int i = 0; i < frameA.length; i += 4) {
      frameA[i] = 88;
      frameA[i + 1] = 101;
      frameA[i + 2] = 242;
      frameA[i + 3] = 255;

      frameB[i] = 35;
      frameB[i + 1] = 165;
      frameB[i + 2] = 90;
      frameB[i + 3] = 255;
    }

    final gif = Gif89aEncoder.encodeFrames(
      width: 8,
      height: 8,
      rgbaFrames: [frameA, frameB],
    );

    expect(ascii.decode(gif.sublist(0, 6)), 'GIF89a');
    expect(gif.last, 0x3B);
    expect(latin1.decode(gif).contains('NETSCAPE2.0'), isTrue);

    final parsed = CustomEmojiAsset.parseReactionKey(
      'ce:550e8400:gg_neon:/api/media/abc.gif?exp=999&sig=xyz',
    );
    expect(parsed, isNotNull);
    expect(parsed!.name, 'gg_neon');
    expect(parsed.url, '/api/media/abc.gif?exp=999&sig=xyz');
  });

  test('SavedAccount preserves remembered profile when session expires and falls back to @handle loginIdentifier', () {
    final active = SavedAccount.fromJson({
      'token': 'jwt_token_123',
      'user': {
        'id': 'u-leruya',
        'displayName': 'Leruya',
        'handle': 'leruya',
        'avatarColor': '#5865F2',
        'email': 'leandro.tq02@gmail.com',
      },
    });
    expect(active.hasActiveSession, isTrue);
    expect(active.loginIdentifier, 'leandro.tq02@gmail.com');

    final downgraded = SavedAccount.fromJson(active.withoutToken().toJson());
    expect(downgraded.hasActiveSession, isFalse);
    expect(downgraded.user.id, 'u-leruya');
    expect(downgraded.loginIdentifier, 'leandro.tq02@gmail.com');

    final legacyNoEmail = SavedAccount.fromJson({
      'token': '',
      'user': {
        'id': 'u-legacy',
        'displayName': 'Leruya',
        'handle': 'leruya',
      },
    });
    expect(legacyNoEmail.loginIdentifier, '@leruya');
  });

  test('FriendsOverview parses friends/requests and VoiceParticipant preserves photoUrl & avatarFrame', () {
    final overview = FriendsOverview.fromJson({
      'friends': [
        {
          'id': 'fr-1',
          'relation': 'FRIEND',
          'status': 'ACCEPTED',
          'user': {'id': 'u-2', 'displayName': 'Zambs', 'handle': 'zambs', 'status': 'ONLINE'},
        },
      ],
      'incomingRequests': [
        {
          'id': 'fr-2',
          'relation': 'INCOMING',
          'status': 'PENDING',
          'user': {'id': 'u-3', 'displayName': 'Primo', 'handle': 'primo'},
        },
      ],
    });
    expect(overview.friends.length, 1);
    expect(overview.friends.first.user.handle, 'zambs');
    expect(overview.incomingRequests.length, 1);

    final vp = VoiceParticipant.fromJson({
      'userId': 'u-1',
      'displayName': 'Leruya',
      'avatarColor': '#5865F2',
      'photoUrl': '/api/media/abc.png?sig=1',
      'avatarFrame': 'gold',
      'speaking': true,
    });
    final stopped = vp.copyWith(speaking: false);
    expect(stopped.photoUrl, '/api/media/abc.png?sig=1');
    expect(stopped.avatarFrame, 'gold');
    expect(stopped.speaking, isFalse);
  });

  test('VoiceStageLayoutSolver adapts 50/50 for 2, 2+1 triangle for 3, 2x2 for 4, 3+2 for 5', () {
    // 1 person on desktop widescreen
    final p1 = VoiceStageLayoutSolver.solve(count: 1, availWidth: 1000, availHeight: 620);
    expect(p1.rowCounts, [1]);
    expect(p1.tileWidth, greaterThan(700));

    // 2 people on desktop widescreen -> 50/50 side-by-side
    final p2Wide = VoiceStageLayoutSolver.solve(count: 2, availWidth: 1000, availHeight: 620);
    expect(p2Wide.rowCounts, [2]);

    // 2 people on narrow portrait -> 50/50 stacked top/bottom
    final p2Portrait = VoiceStageLayoutSolver.solve(count: 2, availWidth: 380, availHeight: 720);
    expect(p2Portrait.rowCounts, [1, 1]);

    // 3 people on desktop -> [2, 1] symmetric triangle
    final p3 = VoiceStageLayoutSolver.solve(count: 3, availWidth: 1000, availHeight: 620);
    expect(p3.rowCounts, [2, 1]);

    // 4 people on desktop -> [2, 2]
    final p4 = VoiceStageLayoutSolver.solve(count: 4, availWidth: 1000, availHeight: 620);
    expect(p4.rowCounts, [2, 2]);

    // 5 people on desktop -> [3, 2]
    final p5 = VoiceStageLayoutSolver.solve(count: 5, availWidth: 1000, availHeight: 620);
    expect(p5.rowCounts, [3, 2]);

    // 6 people on desktop -> [3, 3]
    final p6 = VoiceStageLayoutSolver.solve(count: 6, availWidth: 1000, availHeight: 620);
    expect(p6.rowCounts, [3, 3]);

    // 9 people on desktop -> [3, 3, 3]
    final p9 = VoiceStageLayoutSolver.solve(count: 9, availWidth: 1000, availHeight: 620);
    expect(p9.rowCounts, [3, 3, 3]);
  });

  test('WhiteboardStroke, WhiteboardNote, WhiteboardImageItem and UI shells compile & serialize cleanly', () {
    expect(const VoxGuildApp(), isA<VoxGuildApp>());
    expect(HomeShell, isNotNull);
    expect(OverviewHomeView, isNotNull);
    expect(PokerTableStageView, isNotNull);
    expect(CollaborativeWhiteboardStageView, isNotNull);

    final stroke = WhiteboardStroke(
      id: 'st-1',
      authorId: 'u-1',
      colorHex: '#FFC400',
      strokeWidth: 3.5,
      isHighlighter: false,
      points: const [Offset(0.1234, 0.5678), Offset(0.8, 0.9)],
    );
    final parsedStroke = WhiteboardStroke.fromJson(stroke.toJson());
    expect(parsedStroke.id, 'st-1');
    expect(parsedStroke.colorHex, '#FFC400');
    expect(parsedStroke.points.length, 2);
    expect(parsedStroke.points.first.dx, closeTo(0.1234, 0.001));

    const note = WhiteboardNote(
      id: 'nt-1',
      authorId: 'u-1',
      authorName: 'Leruya',
      text: 'Plano da call',
      colorHex: '#1FD18A',
      x: 0.4,
      y: 0.5,
    );
    final movedNote = WhiteboardNote.fromJson(note.copyWithPosition(0.65, 0.72).toJson());
    expect(movedNote.text, 'Plano da call');
    expect(movedNote.x, closeTo(0.65, 0.001));

    const img = WhiteboardImageItem(
      id: 'im-1',
      authorId: 'u-1',
      imageUrl: '/api/media/board1.png',
      x: 0.5,
      y: 0.5,
      widthFactor: 0.24,
    );
    final parsedImg = WhiteboardImageItem.fromJson(img.toJson());
    expect(parsedImg.imageUrl, '/api/media/board1.png');
    expect(parsedImg.widthFactor, closeTo(0.24, 0.001));
  });
}
