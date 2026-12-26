package server

import (
	"bytes"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/gorilla/websocket"
	"github.com/pion/rtp"
	"github.com/pion/webrtc/v4"
	"github.com/voxguild/voice-go/internal/config"
)

func newTestServer(t *testing.T) (*Server, http.Handler) {
	t.Helper()
	srv, err := New(config.Config{
		Env:            "test",
		HTTPPort:       "7880",
		InternalSecret: "super_secret_32_byte_test_hmac_key_0123456789",
		AllowedOrigins: []string{"http://localhost:4000"},
	})
	if err != nil {
		t.Fatalf("failed to create server: %v", err)
	}
	return srv, srv.Routes()
}

func TestInternalEndpointsRequireConstantTimeSecret(t *testing.T) {
	_, handler := newTestServer(t)

	// Legacy public /api/rooms must NOT exist
	reqOld := httptest.NewRequest(http.MethodGet, "/api/rooms", nil)
	recOld := httptest.NewRecorder()
	handler.ServeHTTP(recOld, reqOld)
	if recOld.Code != http.StatusNotFound {
		t.Fatalf("expected /api/rooms to be 404, got %d", recOld.Code)
	}

	// Unauthenticated /internal/rooms must return 401
	reqNoAuth := httptest.NewRequest(http.MethodGet, "/internal/rooms", nil)
	recNoAuth := httptest.NewRecorder()
	handler.ServeHTTP(recNoAuth, reqNoAuth)
	if recNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without secret, got %d", recNoAuth.Code)
	}

	// Wrong secret must return 401
	reqWrong := httptest.NewRequest(http.MethodGet, "/internal/rooms", nil)
	reqWrong.Header.Set("X-Vox-Internal-Secret", "wrong_secret_value")
	recWrong := httptest.NewRecorder()
	handler.ServeHTTP(recWrong, reqWrong)
	if recWrong.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 with wrong secret, got %d", recWrong.Code)
	}

	// Correct secret succeeds and includes hardened HTTP security headers
	reqOK := httptest.NewRequest(http.MethodGet, "/internal/rooms", nil)
	reqOK.Header.Set("X-Vox-Internal-Secret", "super_secret_32_byte_test_hmac_key_0123456789")
	recOK := httptest.NewRecorder()
	handler.ServeHTTP(recOK, reqOK)
	if recOK.Code != http.StatusOK {
		t.Fatalf("expected 200 with valid secret, got %d", recOK.Code)
	}
	if recOK.Header().Get("X-Content-Type-Options") != "nosniff" {
		t.Fatalf("missing X-Content-Type-Options: nosniff header")
	}
	if recOK.Header().Get("X-Frame-Options") != "DENY" {
		t.Fatalf("missing X-Frame-Options: DENY header")
	}

	// Authenticated /internal/evict
	evictReq := httptest.NewRequest(
		http.MethodPost,
		"/internal/evict",
		bytes.NewBufferString(`{"serverId":"srv-1","userId":"usr-1"}`),
	)
	evictReq.Header.Set("X-Vox-Internal-Secret", "super_secret_32_byte_test_hmac_key_0123456789")
	evictRec := httptest.NewRecorder()
	handler.ServeHTTP(evictRec, evictReq)
	if evictRec.Code != http.StatusOK {
		t.Fatalf("expected 200 on evict, got %d", evictRec.Code)
	}
}

func TestVoiceWSRejectsInvalidTokenWithoutLeakingAndEnforcesRateLimit(t *testing.T) {
	_, handler := newTestServer(t)

	secretLeakProbe := "eyJhbGciOiJIUzI1NiJ9.SENSITIVE_PAYLOAD.SIGNATURE"
	req := httptest.NewRequest(http.MethodGet, "/ws/voice?token="+secretLeakProbe, nil)
	req.RemoteAddr = "10.20.30.40:54321"
	rec := httptest.NewRecorder()
	handler.ServeHTTP(rec, req)

	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on forged token, got %d", rec.Code)
	}
	if strings.Contains(rec.Body.String(), "SENSITIVE_PAYLOAD") {
		t.Fatalf("response leaked token contents: %s", rec.Body.String())
	}

	// Exhaust 35/min per-IP handshake rate limit
	var lastCode int
	for i := 0; i < 40; i++ {
		r := httptest.NewRequest(http.MethodGet, "/ws/voice?token=invalid", nil)
		r.RemoteAddr = "10.20.30.99:50000"
		w := httptest.NewRecorder()
		handler.ServeHTTP(w, r)
		lastCode = w.Code
	}
	if lastCode != http.StatusTooManyRequests {
		t.Fatalf("expected 429 after exceeding IP handshake rate limit, got %d", lastCode)
	}
}

func mintVoiceJWTForTest(t *testing.T, secret, userID, channelID string) string {
	t.Helper()
	h, _ := json.Marshal(map[string]string{"alg": "HS256", "typ": "JWT"})
	p, _ := json.Marshal(map[string]any{
		"sub":          userID,
		"typ":          "voice",
		"server_id":    "srv-cloud",
		"channel_id":   channelID,
		"display_name": "Leruya",
		"avatar_color": "#5865F2",
		"iat":          time.Now().Unix(),
		"exp":          time.Now().Add(10 * time.Minute).Unix(),
	})
	input := base64.RawURLEncoding.EncodeToString(h) + "." + base64.RawURLEncoding.EncodeToString(p)
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(input))
	sig := base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
	return input + "." + sig
}

// TestVoiceWSBinaryUDPMediaTunnel proves that when ALL direct UDP/LAN/STUN candidates
// are blocked (exact Render.com Free / Symmetric CGNAT topology), WebRTC DTLS-SRTP
// connects and streams bidirectional RTP audio (including loopback & server tracks)
// over the Binary WebSocket UDP bridge on port 443.
func TestVoiceWSBinaryUDPMediaTunnel(t *testing.T) {
	secret := "super_secret_32_byte_test_hmac_key_0123456789"
	_, handler := newTestServer(t)
	ts := httptest.NewServer(handler)
	defer ts.Close()

	tok := mintVoiceJWTForTest(t, secret, "user-tunnel-1", "chn-tunnel-1")
	wsURL := "ws" + strings.TrimPrefix(ts.URL, "http") + "/ws/voice?token=" + tok

	wsConn, _, err := websocket.DefaultDialer.Dial(wsURL, nil)
	if err != nil {
		t.Fatalf("ws dial failed: %v", err)
	}
	defer wsConn.Close()

	var wsWriteMu sync.Mutex
	wsSendJSON := func(typ string, payload any) {
		wsWriteMu.Lock()
		defer wsWriteMu.Unlock()
		_ = wsConn.WriteJSON(map[string]any{"type": typ, "payload": payload})
	}
	wsSendBinary := func(b []byte) {
		wsWriteMu.Lock()
		defer wsWriteMu.Unlock()
		_ = wsConn.WriteMessage(websocket.BinaryMessage, b)
	}

	// Client-side local loopback UDP proxy (mirrors Flutter RawDatagramSocket)
	clientProxyUDP, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: 0})
	if err != nil {
		t.Fatalf("client proxy listen failed: %v", err)
	}
	defer clientProxyUDP.Close()
	clientProxyPort := clientProxyUDP.LocalAddr().(*net.UDPAddr).Port

	var clientPCAddr atomic.Pointer[net.UDPAddr]

	go func() {
		buf := make([]byte, 2048)
		for {
			n, src, rErr := clientProxyUDP.ReadFromUDP(buf)
			if rErr != nil {
				return
			}
			clientPCAddr.Store(src)
			if n > 0 {
				wsSendBinary(buf[:n])
			}
		}
	}()

	// Client PeerConnection restricted strictly to 127.0.0.1 loopback (simulating NO direct UDP to server!)
	se := webrtc.SettingEngine{}
	se.SetIncludeLoopbackCandidate(true)
	se.SetIPFilter(func(ip net.IP) bool {
		return ip.IsLoopback() && ip.To4() != nil
	})
	m := &webrtc.MediaEngine{}
	if err := m.RegisterDefaultCodecs(); err != nil {
		t.Fatalf("RegisterDefaultCodecs: %v", err)
	}
	clientAPI := webrtc.NewAPI(webrtc.WithSettingEngine(se), webrtc.WithMediaEngine(m))
	clientPC, err := clientAPI.NewPeerConnection(webrtc.Configuration{})
	if err != nil {
		t.Fatalf("client NewPeerConnection: %v", err)
	}
	defer clientPC.Close()

	clientPC.OnICECandidate(func(c *webrtc.ICECandidate) {
		if c != nil {
			t.Logf("client gathered candidate: %s:%d (%s)", c.Address, c.Port, c.Protocol)
		}
		if c != nil && c.Address == "127.0.0.1" && c.Protocol == webrtc.ICEProtocolUDP {
			clientPCAddr.CompareAndSwap(nil, &net.UDPAddr{IP: net.IPv4(127, 0, 0, 1), Port: int(c.Port)})
		}
		// Notice: we send ZERO ICE candidates to the server! Direct UDP is 100% blocked.
	})

	var receivedRTPCount atomic.Int32
	clientPC.OnTrack(func(tr *webrtc.TrackRemote, _ *webrtc.RTPReceiver) {
		for {
			_, _, rErr := tr.ReadRTP()
			if rErr != nil {
				return
			}
			receivedRTPCount.Add(1)
		}
	})

	micTrack, err := webrtc.NewTrackLocalStaticRTP(
		webrtc.RTPCodecCapability{MimeType: webrtc.MimeTypePCMU, ClockRate: 8000},
		"audio",
		"mic-stream",
	)
	if err != nil {
		t.Fatalf("NewTrackLocalStaticRTP: %v", err)
	}
	if _, err := clientPC.AddTrack(micTrack); err != nil {
		t.Fatalf("AddTrack: %v", err)
	}

	injectClientTunnelCand := func() {
		cand := fmt.Sprintf("candidate:888888 1 udp 2130706430 127.0.0.1 %d typ host", clientProxyPort)
		mid := "0"
		idx := uint16(0)
		_ = clientPC.AddICECandidate(webrtc.ICECandidateInit{
			Candidate:     cand,
			SDPMid:        &mid,
			SDPMLineIndex: &idx,
		})
	}

	connectedCh := make(chan struct{})
	var connOnce sync.Once
	clientPC.OnConnectionStateChange(func(st webrtc.PeerConnectionState) {
		if st == webrtc.PeerConnectionStateConnected {
			connOnce.Do(func() { close(connectedCh) })
		}
	})

	go func() {
		for {
			mt, raw, rErr := wsConn.ReadMessage()
			if rErr != nil {
				return
			}
			if mt == websocket.BinaryMessage {
				if dst := clientPCAddr.Load(); dst != nil {
					_, _ = clientProxyUDP.WriteToUDP(raw, dst)
				}
				continue
			}
			var env struct {
				Type    string          `json:"type"`
				Payload json.RawMessage `json:"payload"`
			}
			if json.Unmarshal(raw, &env) != nil {
				continue
			}
			switch env.Type {
			case "answer":
				var ans webrtc.SessionDescription
				if json.Unmarshal(env.Payload, &ans) == nil {
					ans.SDP = stripLoopbackCandidatesSDP(ans.SDP)
					_ = clientPC.SetRemoteDescription(ans)
					injectClientTunnelCand()
				}
			case "sfu_offer":
				var off webrtc.SessionDescription
				if json.Unmarshal(env.Payload, &off) == nil {
					off.SDP = stripLoopbackCandidatesSDP(off.SDP)
					_ = clientPC.SetRemoteDescription(off)
					ans, aErr := clientPC.CreateAnswer(nil)
					if aErr == nil {
						_ = clientPC.SetLocalDescription(ans)
						ans.SDP = stripLoopbackCandidatesSDP(ans.SDP)
						wsSendJSON("client_answer", ans)
						injectClientTunnelCand()
					}
				}
			}
			// Notice: we ignore ALL server ice_candidate messages too — 100% tunnel-only!
		}
	}()

	offer, err := clientPC.CreateOffer(nil)
	if err != nil {
		t.Fatalf("CreateOffer: %v", err)
	}
	if err := clientPC.SetLocalDescription(offer); err != nil {
		t.Fatalf("SetLocalDescription: %v", err)
	}
	offer.SDP = stripLoopbackCandidatesSDP(offer.SDP)
	wsSendJSON("offer", offer)

	select {
	case <-connectedCh:
	case <-time.After(5 * time.Second):
		t.Fatalf("timed out waiting for WebRTC DTLS-SRTP connection over Binary WS UDP Tunnel")
	}

	// Enable SFU loopback so server forwards our RTP audio back to us (also tests sfu_offer renegotiation!)
	wsSendJSON("voice_state", map[string]any{"loopback": true})

	payload := make([]byte, 160)
	for i := range payload {
		payload[i] = 0x7F
	}
	deadline := time.Now().Add(4 * time.Second)
	seq := uint16(1)
	tsVal := uint32(160)
	for time.Now().Before(deadline) && receivedRTPCount.Load() < 5 {
		pkt := &rtp.Packet{
			Header: rtp.Header{
				Version:        2,
				PayloadType:    0,
				SequenceNumber: seq,
				Timestamp:      tsVal,
				SSRC:           0x12345678,
			},
			Payload: payload,
		}
		_ = micTrack.WriteRTP(pkt)
		seq++
		tsVal += 160
		time.Sleep(20 * time.Millisecond)
	}

	if got := receivedRTPCount.Load(); got < 5 {
		t.Fatalf("expected >= 5 round-trip SRTP audio packets over Binary WS tunnel, got %d", got)
	}
}
