package server

import (
	"context"
	"crypto/subtle"
	"encoding/json"
	"fmt"
	"log"
	"net"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/gorilla/websocket"
	"github.com/pion/webrtc/v4"
	"github.com/voxguild/voice-go/internal/auth"
	"github.com/voxguild/voice-go/internal/config"
	"github.com/voxguild/voice-go/internal/sfu"
)

const (
	maxWSMessageBytes = 768 * 1024 // 768 KB max frame size (supports custom soundboard audio clips <= 450 KB)
	wsReadTimeout     = 45 * time.Second
)

type ipRateWindow struct {
	count   int
	resetAt time.Time
}

type Server struct {
	cfg      config.Config
	manager  *sfu.Manager
	api      *webrtc.API
	upgrader websocket.Upgrader

	rateMu  sync.Mutex
	ipRates map[string]*ipRateWindow
}

type wsEnvelope struct {
	Type    string          `json:"type"`
	Payload json.RawMessage `json:"payload"`
}

type statePayload struct {
	Muted         *bool `json:"muted"`
	Deafened      *bool `json:"deafened"`
	Speaking      *bool `json:"speaking"`
	PTTMode       *bool `json:"pttMode"`
	Loopback      *bool `json:"loopback"`
	CameraOn      *bool `json:"cameraOn"`
	ScreenSharing *bool `json:"screenSharing"`
	AudioLevel    *int  `json:"audioLevel"`
}

type videoMetaPayload struct {
	StreamID string `json:"streamId"`
	TrackID  string `json:"trackId"`
	Source   string `json:"source"`
}

type evictPayload struct {
	ServerID    string `json:"serverId"`
	ServerIDAlt string `json:"server_id"`
	UserID      string `json:"userId"`
	UserIDAlt   string `json:"user_id"`
}

type p2pSignalPayload struct {
	TargetUserID string          `json:"targetUserId"`
	SigType      string          `json:"sigType"`
	Data         json.RawMessage `json:"data"`
}

type soundboardPayload struct {
	SoundID     string `json:"soundId"`
	Emoji       string `json:"emoji"`
	Label       string `json:"label"`
	PresetID    string `json:"presetId,omitempty"`
	Ext         string `json:"ext,omitempty"`
	AudioBase64 string `json:"audioBase64,omitempty"`
}

func New(cfg config.Config) (*Server, error) {
	se := webrtc.SettingEngine{}
	se.SetIncludeLoopbackCandidate(true)
	if cfg.UDPPortMin > 0 && cfg.UDPPortMax >= cfg.UDPPortMin {
		if err := se.SetEphemeralUDPPortRange(cfg.UDPPortMin, cfg.UDPPortMax); err != nil {
			return nil, err
		}
	}
	if cfg.PublicIP != "" && cfg.PublicIP != "127.0.0.1" {
		se.SetNAT1To1IPs([]string{cfg.PublicIP}, webrtc.ICECandidateTypeHost)
	}

	m := &webrtc.MediaEngine{}
	if err := m.RegisterDefaultCodecs(); err != nil {
		return nil, err
	}

	api := webrtc.NewAPI(webrtc.WithSettingEngine(se), webrtc.WithMediaEngine(m))

	s := &Server{
		cfg:     cfg,
		manager: sfu.NewManager(cfg.ElixirWebhook, cfg.InternalSecret),
		api:     api,
		ipRates: make(map[string]*ipRateWindow),
	}
	s.upgrader = websocket.Upgrader{
		HandshakeTimeout:  8 * time.Second,
		ReadBufferSize:    2048,
		WriteBufferSize:   2048,
		EnableCompression: false,
		CheckOrigin:       s.checkAllowedOrigin,
	}
	return s, nil
}

func (s *Server) checkAllowedOrigin(r *http.Request) bool {
	origin := strings.TrimSpace(r.Header.Get("Origin"))
	// Native desktop/mobile WebSocket clients typically omit Browser Origin header
	if origin == "" {
		return true
	}
	for _, allowed := range s.cfg.AllowedOrigins {
		if allowed == "*" || strings.EqualFold(allowed, origin) {
			return true
		}
	}
	return false
}

func (s *Server) allowIPAttempt(r *http.Request, limitPerMinute int) bool {
	host := ""
	if xff := strings.TrimSpace(r.Header.Get("X-Forwarded-For")); xff != "" {
		parts := strings.Split(xff, ",")
		host = strings.TrimSpace(parts[0])
	}
	if host == "" {
		var err error
		host, _, err = net.SplitHostPort(r.RemoteAddr)
		if err != nil {
			host = r.RemoteAddr
		}
	}
	now := time.Now()

	s.rateMu.Lock()
	defer s.rateMu.Unlock()

	if len(s.ipRates) > 4096 {
		for k, v := range s.ipRates {
			if now.After(v.resetAt) {
				delete(s.ipRates, k)
			}
		}
	}

	win, exists := s.ipRates[host]
	if !exists || now.After(win.resetAt) {
		s.ipRates[host] = &ipRateWindow{count: 1, resetAt: now.Add(time.Minute)}
		return true
	}
	if win.count >= limitPerMinute {
		return false
	}
	win.count++
	return true
}

func (s *Server) verifyInternalSecret(r *http.Request) bool {
	provided := r.Header.Get("X-Vox-Internal-Secret")
	expected := s.cfg.InternalSecret
	if len(provided) == 0 || len(provided) != len(expected) {
		return false
	}
	return subtle.ConstantTimeCompare([]byte(provided), []byte(expected)) == 1
}

func (s *Server) Routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/health", s.handleHealth)
	mux.HandleFunc("/internal/rooms", s.handleInternalRooms)
	mux.HandleFunc("/internal/evict", s.handleInternalEvict)
	mux.HandleFunc("/ws/voice", s.handleVoiceWS)
	return securityHeadersMiddleware(mux)
}

// handleHealth exposes minimal liveness without leaking room count or user metadata.
func (s *Server) handleHealth(w http.ResponseWriter, _ *http.Request) {
	writeJSON(w, http.StatusOK, map[string]any{
		"status":    "ok",
		"service":   "voxguild-voice-go",
		"timestamp": time.Now().UTC().Format(time.RFC3339),
	})
}

// handleInternalRooms requires X-Vox-Internal-Secret so room participant lists never leak publicly.
func (s *Server) handleInternalRooms(w http.ResponseWriter, r *http.Request) {
	if !s.verifyInternalSecret(r) {
		writeJSON(w, http.StatusUnauthorized, map[string]any{"error": "unauthorized"})
		return
	}
	writeJSON(w, http.StatusOK, map[string]any{
		"rooms": s.manager.ListRooms(),
	})
}

func (s *Server) handleInternalEvict(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		writeJSON(w, http.StatusMethodNotAllowed, map[string]any{"error": "method_not_allowed"})
		return
	}
	if !s.verifyInternalSecret(r) {
		writeJSON(w, http.StatusUnauthorized, map[string]any{"error": "unauthorized"})
		return
	}
	r.Body = http.MaxBytesReader(w, r.Body, 4096)
	var p evictPayload
	if err := json.NewDecoder(r.Body).Decode(&p); err != nil {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "invalid_payload"})
		return
	}
	if p.ServerID == "" {
		p.ServerID = p.ServerIDAlt
	}
	if p.UserID == "" {
		p.UserID = p.UserIDAlt
	}
	if p.UserID == "" {
		writeJSON(w, http.StatusBadRequest, map[string]any{"error": "invalid_payload"})
		return
	}
	count := s.manager.EvictUserFromServer(p.ServerID, p.UserID)
	writeJSON(w, http.StatusOK, map[string]any{"evicted": count})
}

func (s *Server) handleVoiceWS(w http.ResponseWriter, r *http.Request) {
	if !s.allowIPAttempt(r, 35) {
		http.Error(w, "too_many_requests", http.StatusTooManyRequests)
		return
	}

	token := r.URL.Query().Get("token")
	claims, err := auth.VerifyVoiceToken(token, s.cfg.InternalSecret)
	if err != nil {
		// Never echo detailed token error or token string back to unauthenticated callers
		http.Error(w, "unauthorized", http.StatusUnauthorized)
		return
	}

	conn, err := s.upgrader.Upgrade(w, r, nil)
	if err != nil {
		log.Printf("[ws] upgrade failed for user=%s", claims.UserID)
		return
	}
	defer conn.Close()
	if tcpConn, ok := conn.UnderlyingConn().(*net.TCPConn); ok {
		_ = tcpConn.SetNoDelay(true)
	}

	conn.SetReadLimit(maxWSMessageBytes)
	_ = conn.SetReadDeadline(time.Now().Add(wsReadTimeout))
	conn.SetPongHandler(func(string) error {
		_ = conn.SetReadDeadline(time.Now().Add(wsReadTimeout))
		return nil
	})

	var writeMu sync.Mutex
	sendBinary := func(pkt []byte) error {
		writeMu.Lock()
		defer writeMu.Unlock()
		_ = conn.SetWriteDeadline(time.Now().Add(5 * time.Second))
		return conn.WriteMessage(websocket.BinaryMessage, pkt)
	}

	// Per-peer loopback UDP bridge so WebRTC DTLS-SRTP media seamlessly traverses
	// PaaS HTTPS/WSS load balancers (e.g. Render Free port 443) and symmetric CGNATs
	// when direct UDP ports 50000-50100 are unreachable.
	tunnelUDP, tunnelErr := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: 0})
	tunnelLocalPort := 0
	if tunnelErr == nil && tunnelUDP != nil {
		tunnelLocalPort = tunnelUDP.LocalAddr().(*net.UDPAddr).Port
		defer tunnelUDP.Close()
	}

	var (
		tunnelMu         sync.Mutex
		pionLoopbackAddr *net.UDPAddr
		pendingTunnelPkt [][]byte
	)

	if tunnelUDP != nil {
		go func() {
			buf := make([]byte, 2048)
			for {
				n, _, rErr := tunnelUDP.ReadFromUDP(buf)
				if rErr != nil {
					return
				}
				if n > 0 {
					if wErr := sendBinary(buf[:n]); wErr != nil {
						return
					}
				}
			}
		}()
	}

	sendJSON := func(eventType string, payload any) error {
		if tunnelUDP != nil && (eventType == "answer" || eventType == "sfu_offer") {
			if sd, ok := payload.(webrtc.SessionDescription); ok {
				sd.SDP = stripLoopbackCandidatesSDP(sd.SDP)
				payload = sd
			}
		}
		writeMu.Lock()
		defer writeMu.Unlock()
		_ = conn.SetWriteDeadline(time.Now().Add(5 * time.Second))
		return conn.WriteJSON(map[string]any{
			"type":    eventType,
			"payload": payload,
		})
	}

	iceServers := make([]webrtc.ICEServer, 0, 2)
	if len(s.cfg.STUNURLs) > 0 {
		iceServers = append(iceServers, webrtc.ICEServer{URLs: s.cfg.STUNURLs})
	}
	if len(s.cfg.TURNURLs) > 0 {
		iceServers = append(iceServers, webrtc.ICEServer{
			URLs:       s.cfg.TURNURLs,
			Username:   s.cfg.TURNUsername,
			Credential: s.cfg.TURNCredential,
		})
	}

	pc, err := s.api.NewPeerConnection(webrtc.Configuration{ICEServers: iceServers})
	if err != nil {
		log.Printf("[sfu] PeerConnection error")
		return
	}

	if _, err := pc.AddTransceiverFromKind(webrtc.RTPCodecTypeAudio, webrtc.RTPTransceiverInit{
		Direction: webrtc.RTPTransceiverDirectionSendrecv,
	}); err != nil {
		_ = pc.Close()
		return
	}

	peer := &sfu.Peer{
		Claims:     claims,
		PC:         pc,
		SendSignal: sendJSON,
	}

	room := s.manager.GetOrCreateRoom(claims.ChannelID, claims.ServerID)

	pc.OnICECandidate(func(c *webrtc.ICECandidate) {
		if c == nil {
			return
		}
		if tunnelUDP != nil && c.Address == "127.0.0.1" && c.Protocol == webrtc.ICEProtocolUDP {
			addr := &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: int(c.Port)}
			tunnelMu.Lock()
			if pionLoopbackAddr == nil {
				pionLoopbackAddr = addr
			}
			queued := pendingTunnelPkt
			pendingTunnelPkt = nil
			tunnelMu.Unlock()
			for _, pkt := range queued {
				_, _ = tunnelUDP.WriteToUDP(pkt, addr)
			}
			return
		}
		if c.Address == "::1" || (tunnelUDP != nil && c.Address == "127.0.0.1") {
			return
		}
		_ = sendJSON("ice_candidate", c.ToJSON())
	})

	injectTunnelCandidate := func() {
		if tunnelUDP == nil || tunnelLocalPort <= 0 {
			return
		}
		candStr := fmt.Sprintf("candidate:999999 1 udp 2130706430 127.0.0.1 %d typ host", tunnelLocalPort)
		mid := "0"
		idx := uint16(0)
		_ = pc.AddICECandidate(webrtc.ICECandidateInit{
			Candidate:     candStr,
			SDPMid:        &mid,
			SDPMLineIndex: &idx,
		})
	}

	pc.OnTrack(func(remote *webrtc.TrackRemote, _ *webrtc.RTPReceiver) {
		room.ForwardMediaTrack(peer, remote)
	})

	room.AddPeer(peer)
	defer s.manager.RemovePeer(claims.ChannelID, claims.UserID)

	var nettestCancel context.CancelFunc
	var lastSoundboardAt time.Time
	defer func() {
		if nettestCancel != nil {
			nettestCancel()
		}
	}()

	_ = sendJSON("room_state", map[string]any{
		"channelId":    claims.ChannelID,
		"participants": room.Snapshots(),
	})

	for {
		msgType, rawMsg, err := conn.ReadMessage()
		if err != nil {
			return
		}
		_ = conn.SetReadDeadline(time.Now().Add(wsReadTimeout))

		if msgType == websocket.BinaryMessage {
			if tunnelUDP != nil && len(rawMsg) > 0 && len(rawMsg) <= 2048 {
				tunnelMu.Lock()
				dst := pionLoopbackAddr
				if dst == nil && len(pendingTunnelPkt) < 48 {
					cp := append([]byte(nil), rawMsg...)
					pendingTunnelPkt = append(pendingTunnelPkt, cp)
				}
				tunnelMu.Unlock()
				if dst != nil {
					_, _ = tunnelUDP.WriteToUDP(rawMsg, dst)
				}
			}
			continue
		}

		var env wsEnvelope
		if err := json.Unmarshal(rawMsg, &env); err != nil {
			continue
		}

		switch env.Type {
		case "video_meta":
			var vm videoMetaPayload
			if err := json.Unmarshal(env.Payload, &vm); err != nil {
				continue
			}
			if len(vm.StreamID) > 128 || len(vm.TrackID) > 128 {
				continue
			}
			peer.RegisterVideoMeta(vm.StreamID, vm.TrackID, vm.Source)

		case "video_stop":
			var vm videoMetaPayload
			if err := json.Unmarshal(env.Payload, &vm); err != nil {
				continue
			}
			if vm.Source == "cam" || vm.Source == "screen" {
				room.RemovePeerVideoSource(peer, vm.Source)
			}

		case "offer":
			var offer webrtc.SessionDescription
			if err := json.Unmarshal(env.Payload, &offer); err != nil {
				continue
			}
			if tunnelUDP != nil {
				offer.SDP = stripLoopbackCandidatesSDP(offer.SDP)
			}
			if err := peer.HandleClientOffer(offer); err == nil {
				injectTunnelCandidate()
			}

		case "client_answer":
			var answer webrtc.SessionDescription
			if err := json.Unmarshal(env.Payload, &answer); err != nil {
				continue
			}
			if tunnelUDP != nil {
				answer.SDP = stripLoopbackCandidatesSDP(answer.SDP)
			}
			if err := peer.HandleClientAnswer(answer); err == nil {
				injectTunnelCandidate()
			}

		case "ice_candidate":
			var cand webrtc.ICECandidateInit
			if err := json.Unmarshal(env.Payload, &cand); err != nil {
				continue
			}
			if tunnelUDP != nil && isLoopbackCandidateString(cand.Candidate) {
				continue
			}
			_ = pc.AddICECandidate(cand)

		case "voice_state":
			var st statePayload
			if err := json.Unmarshal(env.Payload, &st); err != nil {
				continue
			}
			if st.AudioLevel != nil {
				clamped := *st.AudioLevel
				if clamped < 0 {
					clamped = 0
				} else if clamped > 100 {
					clamped = 100
				}
				st.AudioLevel = &clamped
			}
			peer.UpdateState(
				st.Muted,
				st.Deafened,
				st.Speaking,
				st.PTTMode,
				st.Loopback,
				st.CameraOn,
				st.ScreenSharing,
				st.AudioLevel,
			)
			if st.Loopback != nil {
				room.SetPeerLoopback(peer, *st.Loopback)
			}
			if st.CameraOn != nil && !*st.CameraOn {
				room.RemovePeerVideoSource(peer, "cam")
			}
			if st.ScreenSharing != nil && !*st.ScreenSharing {
				room.RemovePeerVideoSource(peer, "screen")
			}
			room.BroadcastSignal(claims.UserID, "participant_state", peer.Snapshot())

		case "start_nettest":
			if nettestCancel != nil {
				nettestCancel()
			}
			ctx, cancel := context.WithTimeout(context.Background(), 12*time.Second)
			nettestCancel = cancel
			go func() {
				defer cancel()
				room.RunBotDiagnosticTest(ctx, peer)
			}()

		case "p2p_signal":
			var sig p2pSignalPayload
			if err := json.Unmarshal(env.Payload, &sig); err != nil {
				continue
			}
			if sig.SigType != "offer" && sig.SigType != "answer" && sig.SigType != "ice" {
				continue
			}
			if len(sig.Data) == 0 || len(sig.Data) > 32768 {
				continue
			}
			room.RelayP2PSignal(claims.UserID, sig.TargetUserID, sig.SigType, sig.Data)

		case "soundboard":
			if time.Since(lastSoundboardAt) < 850*time.Millisecond {
				continue
			}
			var sb soundboardPayload
			if err := json.Unmarshal(env.Payload, &sb); err != nil {
				continue
			}
			if len(sb.Label) > 64 || len(sb.Emoji) > 24 || len(sb.AudioBase64) > 620000 {
				continue
			}
			if sb.PresetID == "" && sb.AudioBase64 == "" {
				continue
			}
			lastSoundboardAt = time.Now()
			room.BroadcastSignal(claims.UserID, "soundboard_play", map[string]any{
				"userId":      claims.UserID,
				"displayName": claims.DisplayName,
				"soundId":     sb.SoundID,
				"emoji":       sb.Emoji,
				"label":       sb.Label,
				"presetId":    sb.PresetID,
				"ext":         sb.Ext,
				"audioBase64": sb.AudioBase64,
			})

		case "ping":
			_ = sendJSON("pong", map[string]any{"ts": time.Now().UnixMilli()})
		}
	}
}

func securityHeadersMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("Access-Control-Allow-Origin", "*")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
		w.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func writeJSON(w http.ResponseWriter, status int, payload any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(payload)
}

func isLoopbackCandidateString(cand string) bool {
	c := strings.TrimSpace(cand)
	if c == "" {
		return false
	}
	return strings.Contains(c, " 127.0.0.1 ") || strings.Contains(c, " ::1 ")
}

func stripLoopbackCandidatesSDP(sdp string) string {
	if sdp == "" || (!strings.Contains(sdp, "127.0.0.1") && !strings.Contains(sdp, "::1")) {
		return sdp
	}
	lines := strings.Split(sdp, "\n")
	out := make([]string, 0, len(lines))
	for _, line := range lines {
		trimmed := strings.TrimSpace(line)
		if strings.HasPrefix(trimmed, "a=candidate:") &&
			(strings.Contains(trimmed, " 127.0.0.1 ") || strings.Contains(trimmed, " ::1 ")) {
			continue
		}
		out = append(out, line)
	}
	return strings.Join(out, "\n")
}
