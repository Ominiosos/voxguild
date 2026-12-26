package server

import (
	"bytes"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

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
