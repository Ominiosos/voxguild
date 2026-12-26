package config

import (
	"bufio"
	"os"
	"path/filepath"
	"strconv"
	"strings"
)

type Config struct {
	Env            string
	HTTPPort       string
	PublicIP       string
	UDPPortMin     uint16
	UDPPortMax     uint16
	STUNURLs       []string
	TURNURLs       []string
	TURNUsername   string
	TURNCredential string
	InternalSecret string
	ElixirWebhook  string
	AllowedOrigins []string
}

func Load() Config {
	loadDotEnvIfPresent()

	env := getEnv("SFU_ENV", "dev")
	secret := getEnv("INTERNAL_SHARED_SECRET", "")
	if secret == "" {
		if env == "prod" {
			panic("FATAL: INTERNAL_SHARED_SECRET environment variable must be set in production")
		}
		secret = "dev_only_fallback_secret_override_via_dotenv_immediately_32b"
	}
	if env == "prod" && (len(secret) < 32 || strings.Contains(secret, "change_me")) {
		panic("FATAL: INTERNAL_SHARED_SECRET is too weak or uses placeholder value in production")
	}

	httpPort := getEnv("SFU_HTTP_PORT", "")
	if httpPort == "" {
		httpPort = getEnv("PORT", "7880")
	}

	udpMin := uint16(getEnvInt("SFU_UDP_PORT_MIN", 50000))
	udpMax := uint16(getEnvInt("SFU_UDP_PORT_MAX", 50100))
	if env == "prod" && os.Getenv("SFU_UDP_PORT_MIN") == "" {
		// On cloud PaaS containers (e.g. Render), let the OS allocate from the full ephemeral pool.
		udpMin = 0
		udpMax = 0
	}

	return Config{
		Env:            env,
		HTTPPort:       httpPort,
		PublicIP:       getEnv("SFU_PUBLIC_IP", "127.0.0.1"),
		UDPPortMin:     udpMin,
		UDPPortMax:     udpMax,
		STUNURLs:       splitCSV(getEnv("SFU_STUN_URLS", "stun:stun.l.google.com:19302,stun:stun.cloudflare.com:3478")),
		TURNURLs:       splitCSV(getEnv("TURN_URLS", "")),
		TURNUsername:   getEnv("TURN_USERNAME", ""),
		TURNCredential: getEnv("TURN_CREDENTIAL", ""),
		InternalSecret: secret,
		ElixirWebhook:  getEnv("SFU_ELIXIR_WEBHOOK_URL", "http://localhost:4000/internal/voice/events"),
		AllowedOrigins: splitCSV(getEnv("SFU_ALLOWED_ORIGINS", "*")),
	}
}

func loadDotEnvIfPresent() {
	candidates := []string{
		".env",
		filepath.Join("..", ".env"),
	}
	if exe, err := os.Executable(); err == nil {
		exeDir := filepath.Dir(exe)
		candidates = append(candidates,
			filepath.Join(exeDir, "..", "..", ".env"),
			filepath.Join(exeDir, "..", ".env"),
		)
	}
	for _, path := range candidates {
		f, err := os.Open(path)
		if err != nil {
			continue
		}
		scanner := bufio.NewScanner(f)
		for scanner.Scan() {
			line := strings.TrimSpace(scanner.Text())
			if line == "" || strings.HasPrefix(line, "#") {
				continue
			}
			idx := strings.IndexByte(line, '=')
			if idx <= 0 {
				continue
			}
			k := strings.TrimSpace(line[:idx])
			v := strings.Trim(strings.TrimSpace(line[idx+1:]), `"'`)
			if os.Getenv(k) == "" {
				_ = os.Setenv(k, v)
			}
		}
		_ = f.Close()
		return
	}
}

func getEnv(key, fallback string) string {
	if v := strings.TrimSpace(os.Getenv(key)); v != "" {
		return v
	}
	return fallback
}

func getEnvInt(key string, fallback int) int {
	v := strings.TrimSpace(os.Getenv(key))
	if v == "" {
		return fallback
	}
	n, err := strconv.Atoi(v)
	if err != nil {
		return fallback
	}
	return n
}

func splitCSV(raw string) []string {
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		if t := strings.TrimSpace(p); t != "" {
			out = append(out, t)
		}
	}
	return out
}
