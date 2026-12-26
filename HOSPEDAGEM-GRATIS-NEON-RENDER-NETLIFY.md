# Hospedagem 100% Gratuita do VoxGuild (Neon.tech + Render + Netlify)

Você já tem conta no **Neon.tech** (`console.neon.tech`) e no **Netlify** (`app.netlify.com`) — eles formam a dupla perfeita junto com o **Render.com (Plano Free)** para deixar o VoxGuild online **24h por dia de graça**, sem precisar de Radmin VPN e sem precisar deixar seu PC ligado!

> **Por que o primo recebeu `ERR_CONNECTION_TIMED_OUT` em `26.125.233.182`?**
> Porque `26.125.233.182` é um IP privado do Radmin VPN: no Opera GX pela internet normal ele não existe (e a sua NordVPN ligada também bloqueava o Radmin).

---

## Opção 1 — Testar AGORA MESMO em 20 segundos (Sem Radmin VPN, grátis)
Se quiser mandar um link **`https://`** real para o seu primo abrir no Opera GX **agora de noite**:
1. Dê dois cliques em **`Abrir-Site-Publico-Gratis.bat`** na pasta do projeto.
2. Ele baixa o túnel oficial gratuito da Cloudflare (`cloudflared`), gera um link público **`https://xxxx.trycloudflare.com/download`**, já empacota o `.zip` configurado nesse endereço e copia o link para o seu `Ctrl+V`!
3. Mande esse link `https://xxxx.trycloudflare.com/download` para o seu primo — abre na hora no Opera GX dele sem Radmin VPN!

---

## Opção 2 — Servidor 24/7 na Nuvem 100% Grátis (Neon.tech + Render + Netlify)

### Passo 1: Pegar a URL do banco no seu Neon.tech
1. Abra seu painel do Neon: `https://console.neon.tech/app/org-icy-field-64546576/projects`
2. Crie (ou abra) um projeto chamado `voxguild` e clique em **Connect**.
3. Copie a Connection String (`postgresql://neondb_owner:...@ep-...neon.tech/neondb?sslmode=require`).
   *(Já deixei o `backend-elixir/config/runtime.exs` configurado nativamente para o SSL + SNI do Neon.tech — não precisa editar nada na URL!)*

### Passo 2: Subir o Backend Elixir + Go WebRTC no Render.com (Grátis)
*(O Netlify hospeda apenas sites estáticos HTML/JS; quem roda servidores Elixir + Go de graça com Docker é o **Render.com** ou **Koyeb**).*
1. Suba esta pasta `VoxGuild` para um repositório no seu **GitHub**.
2. Crie conta grátis em `https://dashboard.render.com` -> clique em **New +** -> **Blueprint**.
3. Selecione seu repositório `VoxGuild` (ele vai ler automaticamente o arquivo **`render.yaml`** que já deixei pronto na raiz!).
4. Cole a URL do seu **Neon.tech** no campo `DATABASE_URL` e clique em **Apply**.
   - Ele cria sozinho as tabelas no seu Neon.tech (`VoxGuild.Release.migrate_and_seed()`) e te entrega `https://voxguild-api.onrender.com` e `wss://voxguild-voice.onrender.com/ws/voice`!

### Passo 3: Publicar a Página Bonita de Download no seu Netlify (`app.netlify.com`)
1. Abra a pasta **`netlify-site/index.html`** e confirme o endereço `https://voxguild-api.onrender.com` (ou o nome que o Render gerou).
2. No `https://app.netlify.com`, arraste a pasta **`netlify-site`** para fazer o deploy em 5 segundos!
3. Pronto: você terá um site fixo **`https://seu-voxguild.netlify.app`** para mandar para qualquer amigo baixar o app!
