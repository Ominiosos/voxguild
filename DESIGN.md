# DESIGN.md — Sistema de Design BadRolls & Ominiosos

Baseado oficialmente no **Brandbook Ominiosos (30 páginas)** e no brasão oficial **BadRolls: Roll For Your Life** (Olho Que Tudo Vê Dourado).

## 1. Paleta de Cores Oficial (Brandbook Página 18 + Neutros Tonalizados)

### Cores Primárias da Marca
- **Black Beauty (Abismo Primário)**: `#010813` (`RGB 1, 8, 19`) — superfície raiz, trilho de santuários e contraste de tinta escura sobre botões amarelos.
- **Spectra Yellow (Ouro Ominiosos / Acento Primário)**: `#FFC400` (`RGB 255, 196, 0`) — ações primárias, selos ativos, críticos naturais (`20`), anéis hipnóticos e indicadores de foco. **Sempre usa texto/ícone escuro `#010813` sobre fundo sólido `#FFC400` (contraste > 12:1 AAA).**
- **Sugar Swizzle (Pergaminho Claro / Texto Principal)**: `#FFF8E2` (`RGB 255, 248, 226`) — títulos, nomes de canais ativos e leitura principal sem branco puro `#FFFFFF`.
- **Espresso (Cinza Neutro de Apoio)**: `#333333` (`RGB 51, 51, 51`) — divisores neutros secundários.

### Camadas de Superfície Tonalizadas (Derivadas de `#010813` rumo ao azul-abissal)
- `abyss950`: `#010813` (Trilho de Santuários / Fundo mestre)
- `abyss900`: `#060E1D` (Coluna de Canais & Painel de Membros)
- `abyss850`: `#0A1528` (Palco Principal de Chat & Sala de Ritual de Voz)
- `abyss800`: `#101E36` (Cartões, Compositor de Mensagens, Gavetas Laterais)
- `abyss750`: `#172947` (Hover / Item Selecionado / Input focado)
- `abyssBorder`: `#213458` (Bordas estruturais de `1px` exato)
- `textPrimary`: `#FFF8E2` (Pergaminho Sugar Swizzle)
- `textSecondary`: `#B8C3D9` (Cinza-azulado legível)
- `textMuted`: `#6E7F9E` (Metadados, horários, categorias recolhidas)

### Cores de Apoio & Semânticas (Brandbook Página 18)
- **Princess Blue (Azul Arcano)**: `#0B2CCE` (`RGB 11, 44, 206`) — links, menções secundárias, badges de sistema e telemetria P2P.
- **Liberty (Roxo Entidade)**: `#5612AF` (`RGB 86, 18, 175`) — dados de RPG, rituais de voz, enquetes do culto e destaques místicos.
- **Sangue / Falha Crítica (Danger)**: `#E5394B` — falha crítica (`1` natural), desconectar, expurgar mensagem, mutado.
- **Pacto Ativo (Success)**: `#1FD18A` — voz conectada em rota direta P2P, amigo online, áudio captado.

## 2. Tipografia (Brandbook Página 19)
- **Família Oficial**: **Raleway** (para títulos, cabeçalhos de santuários, botões e selos `OMINIOƧ0S`), combinada com fonte geométrica limpa para densidade de leitura em chat e `JetBrainsMono` apenas para fórmulas de dados (`1d20+5`), códigos de convite e telemetria de latência (`18 ms`).
- **Escala de Produto**: razão controlada (`11px`, `12px`, `13px`, `14.5px`, `17px`, `21px`, `28px`), altura de linha generosa (`1.45`) sobre fundo escuro.

## 3. Elementos Gráficos Exclusivos (Brandbook Página 20)
1. **Padrão Topográfico Orgânico (`OminiososTopographicPainter`)**: linhas de contorno topográfico sutis (`#FFC400` a `4%–7%` de opacidade e `#0B2CCE` a `6%`) aplicadas na tela de entrada, cabeçalhos de santuário, palco de voz e portal de download.
2. **Anéis Hipnóticos Concêntricos (`OminiososRingsPainter`)**: arcos concêntricos alternando `#FFC400` e `#010813` nos cantos de destaque (Auth, Modal de Dados, Perfil e Portal Web), fiéis às páginas 20–22 do Brandbook.
3. **Selo & Olho Oculto (`BadRolls` Crest & `OMINIOƧ0S`)**: o brasão dourado com o Olho Que Tudo Vê substitui qualquer ícone genérico de chat; indicadores ativos usam losangos/sigilos dourados de `1px` ou pílulas angulares, nunca a barra branca arredondada do Discord.

## 4. Regras Estritas de Acabamento (Anti-Slop)
- Proibido `border-left` / `border-right` > `1px` colorido em cartões ou alertas (usar borda completa `1px` + fundo tonalizado + ícone).
- Proibido texto em gradiente.
- Proibido glassmorphism decorativo.
- Todos os componentes interativos possuem estados claros de hover, active, selected, disabled, loading e erro explícito.
