# VoxGuild

Rede social de comunidades inspirada no Discord, construída com a arquitetura **Elixir (Phoenix)** + **Go (`pion/webrtc` SFU)** + **Flutter (Android, iOS e Windows `.exe`)** + **PostgreSQL**.

## Arquitetura

```mermaid
flowchart LR
  subgraph Clients["Clientes Multiplataforma (Flutter)"]
    Android["Android APK"]
    iOS["iOS IPA"]
    Desktop["Windows (.exe)"]
  end

  subgraph Elixir["backend-elixir (Elixir / Phoenix)"]
    REST["REST API + Uploads"]
    WS["Phoenix Channels + Presence"]
    Auth["Auth & Voice Token Signer"]
  end

  subgraph GoSFU["voice-go (Go / pion-webrtc v4)"]
    Sig["WS Signaling /ws/voice"]
    SFU["Audio SFU (Mute / Deafen / PTT)"]
  end

  PG[("PostgreSQL 16")]

  Clients -- "HTTP/JSON + WebSocket" --> REST
  Clients -- "Realtime Chat / DM / Presence / Signaling" --> WS
  Clients -- "WebRTC Audio (Opus / UDP)" --> SFU
  Clients -- "SDP / ICE" --> Sig
  Elixir --> PG
  GoSFU -- "Webhook (HMAC) voice events" --> Elixir
  Auth -. "Token assinado (HMAC-SHA256)" .-> Sig
```

## Estrutura do Monorepo

- `backend-elixir/` — API REST, Phoenix Channels (chat, DMs, reações, respostas, presença online), cargos/permissões, upload de imagens e emissão de tokens de voz assinados.
- `voice-go/` — Servidor SFU de áudio em tempo real em Go usando `pion/webrtc/v4`, com suporte a microfone, mute, deafen, Push-to-Talk (PTT) e detecção de fala ativa.
- `client-flutter/` — Aplicativo cliente multiplataforma com tema escuro **grafite e índigo**, responsivo para **Desktop (Windows)** e **Mobile (Android/iOS)**.
- `docker-compose.yml` — Orquestração local de PostgreSQL + Elixir Phoenix + Go Voice SFU.

## Funcionalidades v1

- **Autenticação & Perfil**: Cadastro, login, avatar colorido, status online (`ONLINE`, `IDLE`, `DND`, `OFFLINE`) e status personalizado.
- **Servidores & Convites**: Criação de servidores personalizados, geração de código de convite (`inviteCode`) e entrada por código.
- **Canais de Texto (`#`)**: Mensagens em tempo real, respostas (`reply`), reações com emoji, envio de imagens e edição/exclusão moderada.
- **Canais de Voz ao Vivo (`🔊`)**: Salas WebRTC reais via Go SFU com microfone, mute, deafen, **Push-to-Talk (PTT)** (botão de segurar no mobile / barra de espaço no PC) e anel visual de fala ativa.
- **Mensagens Diretas (DMs)**: Conversas privadas em tempo real com status online dos membros.
- **Cargos & Moderação**: Cargos personalizados com cores e permissões (`canManageChannels`, `canManageRoles`, `canModerateMessages`, `canKickMembers`) e expulsão de membros.

## Início Rápido

### 1. Subir backend + banco + SFU com Docker

```powershell
Copy-Item .env.example .env
docker compose up --build
```

- API Elixir: `http://localhost:4000` (health: `/api/health`)
- Go Voice SFU: `http://localhost:7880` (health: `/health`)
- PostgreSQL: `localhost:5432`

### 2. Rodar localmente sem Docker (desenvolvimento)

**PostgreSQL** (apenas banco no Docker):
```powershell
docker compose up -d postgres
```

**Elixir Phoenix**:
```powershell
cd backend-elixir
mix deps.get
mix ecto.setup
mix phx.server
```

**Go Voice SFU**:
```powershell
cd voice-go
go mod tidy
go run ./cmd/sfu
```

**Flutter Client**:
```powershell
cd client-flutter
flutter pub get
# Windows Desktop
flutter run -d windows
# Android
flutter run -d android
```

## Build dos Instaladores / Executáveis

```powershell
cd client-flutter

# Executável Windows (.exe)
flutter build windows --release
# Saída: build/windows/x64/runner/Release/voxguild.exe

# APK Android
flutter build apk --release
# Saída: build/app/outputs/flutter-apk/app-release.apk

# iOS (executar em macOS com Xcode)
flutter build ipa --release
```

> Dica: use `--dart-define=API_BASE_URL=https://seu-servidor.com --dart-define=WS_BASE_URL=wss://seu-servidor.com/socket/websocket --dart-define=VOICE_SFU_URL=wss://voz.seu-servidor.com/ws/voice` ao gerar builds de produção.
