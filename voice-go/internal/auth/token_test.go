package auth

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"testing"
	"time"
)

func signTestToken(t *testing.T, claims map[string]any, secret string) string {
	t.Helper()
	h, _ := json.Marshal(map[string]string{"alg": "HS256", "typ": "JWT"})
	p, _ := json.Marshal(claims)
	input := base64.RawURLEncoding.EncodeToString(h) + "." + base64.RawURLEncoding.EncodeToString(p)
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(input))
	sig := base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
	return input + "." + sig
}

func TestVerifyVoiceToken(t *testing.T) {
	secret := "test_shared_secret_min_32_characters_long"
	tok := signTestToken(t, map[string]any{
		"sub":          "user-1",
		"typ":          "voice",
		"server_id":    "srv-1",
		"channel_id":   "chn-1",
		"display_name": "Leruya",
		"avatar_color": "#5865F2",
		"iat":          time.Now().Unix(),
		"exp":          time.Now().Add(10 * time.Minute).Unix(),
	}, secret)

	claims, err := VerifyVoiceToken(tok, secret)
	if err != nil {
		t.Fatalf("expected valid token, got error: %v", err)
	}
	if claims.UserID != "user-1" || claims.ChannelID != "chn-1" {
		t.Fatalf("unexpected claims: %+v", claims)
	}

	if _, err := VerifyVoiceToken(tok, "wrong-secret"); err != ErrInvalidSignature {
		t.Fatalf("expected ErrInvalidSignature, got %v", err)
	}
}
