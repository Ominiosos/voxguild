# Sussurros • by Ominiosos (`OMINIOƧ0S`)

Plataforma social de comunidades, voz, vídeo, compartilhamento de tela e colaboração em tempo real criada pela **Ominiosos**, projetada com arquitetura poliglota de microsserviços (**Elixir + Go + Flutter + PostgreSQL**) e preparada para integração modular futura com sistemas externos (como o motor de RPG **BadRolls**).

- **Portal de Download 24/7 (Windows PC & Android)**: https://voxguild-ominiosos.netlify.app
- **Identidade Visual & Sistema de Design**: [PRODUCT.md](./PRODUCT.md) e [DESIGN.md](./DESIGN.md)

---

## 1. Comparativo de Engenharia: Discord Oficial vs. Nossa Stack (`Sussurros`)

| Camada | Como o Discord Oficial Faz | Como o **Sussurros (Ominiosos)** Faz | Vantagem Técnica da Nossa Escolha |
| :--- | :--- | :--- | :--- |
| **Chat, Presença & Gateway Tempo Real** | **Elixir** (rodando na máquina virtual **Erlang BEAM**) | **Elixir 1.17 + Phoenix 1.7 + Bandit** na **Erlang BEAM/OTP** (`backend-elixir/`) | Mesma tecnologia central do Discord: milhões de processos leves isolados, tolerância a falhas com supervisores OTP, `Phoenix Channels` e `Phoenix Presence` em memória RAM. |
| **Servidor de Voz, Vídeo & Tela (WebRTC)** | **C++** e **Rust** (com serviços históricos em **Go**) | **Go (Golang) + `pion/webrtc/v4`** (`voice-go/`) | Concorrência nativa via *goroutines*, baixíssimo uso de memória, roteamento RTP/UDP de áudio Opus e vídeo VP8 em microssegundos + negociação híbrida **P2P Direto UDP** entre amigos (~15 a 25 ms no Brasil). |
| **API HTTP Social** | **Python** (legado) migrando partes para Rust/Elixir | **Elixir (`Bandit` + `Plug` + `Ecto` + cache `ETS`)** | Elimina saltos extras de rede entre API HTTP e WebSockets: toda escrita HTTP notifica os sockets abertos diretamente na memória via `Phoenix.PubSub`, com consultas SQL paralelas (`Task.async`). |
| **Banco de Dados** | ScyllaDB + PostgreSQL + Redis | **PostgreSQL Serverless (`Neon.tech` em São Paulo `sa-east-1`)** + **ETS in-memory** | Custo zero no tier inicial, ACID completo, pool TLS persistente e cache `ETS` em memória na VM BEAM dispensando Redis externo nesta fase. |
| **Aplicativo Desktop & Mobile** | **React + Electron** no PC (~800 MB–1,2 GB de RAM) e **React Native** separado no celular | **Flutter (Dart AOT Nativo + `flutter_webrtc` C++)** (`client-flutter/`) | **Código único** compilado direto para linguagem de máquina nativa (`x86_64` `.exe` no Windows e `ARM64` `.apk` no Android / iOS), muito mais leve em RAM que o Electron. |

---

## 2. Arquitetura de Software e Paradigmas de Programação

Nosso projeto não é um monolito único: operamos uma **Arquitetura de Microsserviços Orientada a Eventos em Tempo Real**, dividida entre **Plano de Controle Social (Elixir)** e **Plano de Mídia WebRTC (Go)**, consumidos por um **Cliente Nativo Reativo (Flutter)**.

### Paradigmas por Camada
1. **`backend-elixir/` — Paradigma Funcional Imutável + Modelo de Atores (BEAM/OTP)**
   - **Padrão Arquitetural**: **Modular por Contextos Delimitados (*DDD Bounded Contexts* / *Ports & Adapters*)**:
     - `VoxGuild.Accounts`: identidade, hashing `PBKDF2`, sessões e cache `ETS` de baixa latência.
     - `VoxGuild.Communities`: servidores, canais, categorias, cargos e permissões hierárquicas.
     - `VoxGuild.Messaging`: mensagens, tópicos (*threads*), enquetes, fixados, busca e DMs.
     - `VoxGuild.Friends`: grafo social, convites mútuos e bloqueios.
     - `VoxGuild.Voice`: emissão de credenciais WebRTC assinadas de curta duração e ponte HMAC com o serviço Go.
     - `VoxGuild.Security`: sanitização, assinatura `HMAC-SHA256` de mídia privada e *rate limiting*.
2. **`voice-go/` — Paradigma Concorrente Imperativo / CSP (*Communicating Sequential Processes*)**
   - **Padrão Arquitetural**: **Standard Go Project Layout** com isolamento estrito via `internal/`:
     - `cmd/sfu/main.go`: ponto de entrada enxuto e ciclo de vida gracioso do servidor.
     - `internal/sfu/manager.go`: salas de mídia WebRTC, *forwarding* de trilhas RTP de áudio/câmera/tela e ponte de sinalização P2P.
     - `internal/sfu/nettest.go`: robôs remotos sintéticos para diagnóstico ativo de perda, *jitter* e latência RTP.
     - `internal/auth/token.go`: validação criptográfica `JWT HMAC-SHA256` *stateless* compartilhada com o Elixir.
3. **`client-flutter/` — Paradigma Declarativo Reativo & Orientado a Objetos**
   - **Padrão Arquitetural**: **Arquitetura em Camadas com Cache *Stale-While-Revalidate* (`0 ms`) e UI Otimista** (evoluindo para **Clean Architecture / Feature-First Modular** com porta dedicada de integrações externas para plugar o sistema de RPG **BadRolls** de forma desacoplada):
     - `core/`: tokens de design (`theme.dart`), criptografia local Windows `DPAPI` (`security.dart`), preferências e configuração.
     - `services/`: pool HTTP `Keep-Alive` persistente (`api_client.dart`), cliente WebSocket resiliente (`realtime_client.dart`), motor WebRTC (`voice_service.dart`), soundboard e auto-updater `SHA-256`.
     - `state/`: coordenação reativa, cache instantâneo de servidores/canais e reconciliação otimista de mensagens.
     - `widgets/`: telas modulares (`OverviewHomeView`, `VoiceStageView`, `VoiceLoungeModes`, `ChatView`, `FriendsHubView`).

---

## 3. Segurança, Privacidade de Áudio e Proteção do Código-Fonte

### Privacidade de Áudio e Vídeo
- **Criptografia Obrigatória em Trânsito**: Toda chamada de voz, webcam e compartilhamento de tela trafega via **WebRTC `DTLS-SRTP` (`AES-128/256`)** com sinalização em **`WSS / TLS 1.3`** e tokens de sala temporários assinados. Provedores de internet, redes Wi-Fi públicas ou terceiros não conseguem interceptar nem ouvir pacotes de voz.
- **Zero Gravação**: Nas rotas diretas **P2P**, o áudio criptografado vai diretamente do computador de um participante ao outro sem passar pelo servidor. Quando roteado pelo SFU em Go (chamadas em grupo), os pacotes RTP passam apenas por buffers voláteis em memória RAM por milissegundos e **jamais são gravados em disco ou banco de dados**.
- **Comportamento ao Fechar o Aplicativo (`0%` de escuta em segundo plano)**: O aplicativo **não instala nenhum serviço oculto ou *daemon* residente**. Ao fechar a janela do `Sussurros` (`X`), o processo nativo é encerrado imediatamente pelo sistema operacional, liberando o *handle* físico do microfone no Windows/Android e destruindo todos os sockets UDP/WebSocket no mesmo instante.

### Proteção de Credenciais Locais e Código-Fonte
- **Segredos no Cliente**: Tokens de sessão salvos no Windows são protegidos com **Windows `DPAPI` (`CryptProtectData`)** atrelados ao usuário logado do sistema operacional, e todos os logs passam por redator automático (`SecuritySanitizer`) que remove JWTs e assinaturas.
- **Compilação Binária Nativa (`AOT`)**: Diferente de apps em Electron/JavaScript (onde o código-fonte pode ser extraído de arquivos `.asar`), o Flutter `--release` compila o código Dart antecipadamente (**Ahead-of-Time**) para **código de máquina nativo (`x86_64` e `ARM64`)**, enquanto todo o código Elixir e Go permanece exclusivamente nos servidores em nuvem.
- **Próximo Nível de Blindagem (Recomendado para Produção Comercial)**:
  1. Manter o repositório principal de código-fonte como **`PRIVATE`** no GitHub e usar um repositório público separado contendo apenas os binários de release (`.zip` / `.apk`).
  2. Compilar releases com `--obfuscate --split-debug-info` para ofuscar símbolos internos contra engenharia reversa.
  3. Implementar **E2EE de quadros de áudio (*WebRTC Insertable Streams*)** para criptografia ponta-a-ponta *zero-trust* mesmo em salas SFU com muitas pessoas.

---

## 4. Ordem de Prioridade de Produto & Engenharia (Roadmap)

1. **Prioridade 1 (Entregue na `v1.1.0`) — Desacoplamento Social & Central Inteligente (`Início`)**
   - Separação da rede social **Sussurros** em relação ao futuro sistema de RPG **BadRolls**.
   - Nova tela **Início (Resumo Geral)** ao clicar na logo superior esquerda: central de notificações, radar ao vivo mostrando **onde seus amigos estão (inclusive em qual call de voz estão agora, com entrada em 1 clique)**, salas de voz ativas e atalhos de comunidades.
   - Animação fluida de entrada/transição e **Diagnóstico de Conexão & Voz** movido exclusivamente para `Configurações -> Voz e Vídeo` com indicadores verdes (`#1FD18A`) claros de aprovação.
2. **Prioridade 2 (Entregue na `v1.1.0`) — Lobbies de Voz Dinâmicos Multi-Visão**
   - **Visão 1 (`Grade`)**: mosaico responsivo estilo Discord (`50/50`, triângulo `2+1`, `2x2`, `3+2`, etc.).
   - **Visão 2 (`Mesa`)**: mesa oval interativa estilo pôquer/conclave onde cada participante escolhe livremente em qual cadeira/ponta quer sentar em tempo real.
   - **Visão 3 (`Quadro`)**: quadro branco colaborativo em tempo real na call para todos desenharem, escreverem notas e colarem fotos juntos.
3. **Prioridade 3 (Próxima Etapa) — Blindagem de Repositório & Modularização Clean Architecture**
   - Fechamento do repo de código como `PRIVATE` + repo público separado só para binários de auto-update + flag `--obfuscate`.
   - Refatoração incremental do cliente Flutter em módulos `features/*` + API de *Plugins/Integrações* para conectar o sistema **BadRolls RPG** via eventos/webhooks.
4. **Prioridade 4 (Escala & Infraestrutura)**
   - Migração dos containers de API/Voz para região **Sul do Brasil (São Paulo)** (reduzindo o RTT de API/SFU de ~180 ms para ~12 ms) + E2EE de quadros de voz.
