# BadRolls • Ominiosos (*Roll For Your Life*)

Plataforma de comunicação em tempo real, santuários secretos e RPG de mesa criada pela **Ominiosos (`OMINIOƧ0S`)**, construída com **Elixir (Phoenix)** + **Go (`pion/webrtc/v4` SFU + Rota Direta P2P)** + **Flutter (Windows `.exe`, Android `.apk` e iOS)** + **Neon PostgreSQL**.

- **Portal de Download 24/7 (Windows PC & Android)**: https://voxguild-ominiosos.netlify.app
- **Design System & Identidade Ominiosos**: [PRODUCT.md](./PRODUCT.md) e [DESIGN.md](./DESIGN.md)

## Funcionalidades Completas (v1.0.0)

- **Identidade Oficial Ominiosos**: Paleta oficial do Brandbook (`#010813` Black Beauty, `#FFC400` Spectra Yellow, `#FFF8E2` Sugar Swizzle, `#0B2CCE` Princess Blue, `#5612AF` Liberty Purple), fonte **Raleway**, linhas topográficas orgânicas, anéis hipnóticos e humor ácido inspirado em *Vampiro: A Máscara* e *Inside Job*.
- **Motor Criptográfico de Dados RPG & Vampiro V5**:
  - `/roll 1d20+5`, `/roll 4d6kh3`, vantagem (`2d20kh1`), desvantagem (`2d20kl1`), `d100`.
  - `/vtm 6 2 3` (Paradas d10 de *Vampiro: A Máscara* com Dados de Fome, Crítico Bestial e Falha Bestial).
  - `/omen` (Oráculo das 22 Entidades Maiores da Ominiosos).
  - Bandeja Ritual interativa disponível no chat, nas DMs, nos tópicos e dentro das chamadas de voz.
- **Voz, Vídeo & Tela de Ultrabaixa Latência**:
  - Malha híbrida **P2P Direta UDP** (~15 a 25 ms Brasil a Brasil) com fallback automático via túnel binário WebSocket no Go SFU.
  - Controle de **Volume Individual por Participante (`0%` a `200%`)**, Soundboard sincronizado na call (`Efeitos 🐭`), compartilhamento de tela em 1080p, webcam, PTT, teste diagnóstico de 5s com 3 robôs e **Chat Lateral da Call**.
- **Paridade Completa de Comunidades & Social**:
  - Categorias recolhíveis de canais, criação/edição/exclusão de canais e configurações completas do santuário (ícone, capa, cargos, moderação, abandonar/dissolver).
  - **Tópicos (`Threads`)**, **Enquetes / Plebiscitos em tempo real**, **Mensagens Fixadas**, **Busca Global no Santuário**, edição de mensagens, Markdown rico (`**negrito**`, `*itálico*`, `` `código` ``, spoilers confidenciais `||segredo||` e `@menções`), anexos de arquivos (`.pdf`, `.zip`, `.mp3`, `.wav`, `.txt`, `.json`) e estúdio de Emojis/GIFs animados.
  - **Amigos & Chamadas Diretas 1x1 em DMs**: Pedidos de amizade por `@iniciado` ou direto pelo cartão de perfil e chamadas de voz/vídeo dentro das Mensagens Diretas.
