defmodule VoxGuildWeb.ReleaseController do
  use VoxGuildWeb, :controller

  def latest(conn, _params) do
    case read_manifest() do
      {:ok, manifest} ->
        base = request_base_url(conn)
        rel_path = manifest["downloadPath"] || "/uploads/releases/#{manifest["filename"]}"

        download_url =
          case manifest["downloadUrl"] do
            url when is_binary(url) and url != "" -> url
            _ -> "#{base}#{rel_path}"
          end

        json(conn, Map.put(manifest, "downloadUrl", download_url))

      :error ->
        json(conn, %{
          version: "0.3.0",
          buildNumber: 3,
          available: false,
          message: "Nenhum pacote publicado ainda. Execute .\\publish-release.ps1 no servidor."
        })
    end
  end

  def portal(conn, _params) do
    base = request_base_url(conn)

    {version, notes, size_mb, download_href, has_pkg} =
      case read_manifest() do
        {:ok, m} ->
          ver = m["version"] || "0.3.0"
          nts = m["releaseNotes"] || "Cliente Desktop Windows com Auto-Updater, Voz WebRTC e Chat em tempo real."
          bytes = m["sizeBytes"] || 0
          mb = if is_number(bytes) and bytes > 0, do: Float.round(bytes / 1_048_576, 1), else: 0.0
          rel = m["downloadPath"] || "/uploads/releases/#{m["filename"]}"
          url = if is_binary(m["downloadUrl"]) and m["downloadUrl"] != "", do: m["downloadUrl"], else: "#{base}#{rel}"
          {ver, nts, mb, url, true}

        :error ->
          {"0.3.0", "Execute .\\publish-release.ps1 no host para gerar o instalador .zip.", 0.0, "#", false}
      end

    html = """
    <!DOCTYPE html>
    <html lang="pt-BR">
    <head>
      <meta charset="UTF-8" />
      <meta name="viewport" content="width=device-width, initial-scale=1.0" />
      <title>Baixar VoxGuild — Windows Desktop</title>
      <style>
        * { box-sizing: border-box; margin: 0; padding: 0; }
        body {
          background: #1E1F22;
          color: #F2F3F5;
          font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
          min-height: 100vh;
          display: flex;
          align-items: center;
          justify-content: center;
          padding: 24px;
        }
        .card {
          background: #2B2D31;
          border: 1px solid #3F4147;
          border-radius: 18px;
          max-width: 540px;
          width: 100%;
          padding: 36px;
          box-shadow: 0 24px 64px rgba(0,0,0,0.45);
        }
        .badge {
          display: inline-block;
          background: rgba(88,101,242,0.18);
          color: #8EA1E1;
          border: 1px solid rgba(88,101,242,0.45);
          border-radius: 99px;
          font-size: 12px;
          font-weight: 700;
          padding: 4px 12px;
          margin-bottom: 16px;
        }
        h1 { font-size: 30px; margin-bottom: 8px; letter-spacing: -0.5px; }
        p.sub { color: #B5BAC1; font-size: 15px; line-height: 1.5; margin-bottom: 22px; }
        .notes {
          background: #1E1F22;
          border: 1px solid #3F4147;
          border-radius: 10px;
          padding: 14px;
          font-size: 13px;
          color: #B5BAC1;
          margin-bottom: 22px;
          line-height: 1.5;
        }
        .server-box {
          background: #1E1F22;
          border-radius: 8px;
          padding: 10px 12px;
          font-family: monospace;
          font-size: 12px;
          color: #23A55A;
          margin-bottom: 22px;
          word-break: break-all;
        }
        a.btn {
          display: block;
          text-align: center;
          background: #5865F2;
          color: #fff;
          text-decoration: none;
          font-weight: 700;
          font-size: 15px;
          padding: 14px 20px;
          border-radius: 10px;
          transition: background 0.15s;
        }
        a.btn:hover { background: #4752C4; }
        a.btn.disabled { background: #383A40; color: #80848E; pointer-events: none; }
        .meta { text-align: center; color: #949BA4; font-size: 12px; margin-top: 14px; }
      </style>
    </head>
    <body>
      <div class="card">
        <span class="badge">VoxGuild Desktop • v#{escape_html(version)}</span>
        <h1>Baixar VoxGuild para PC</h1>
        <p class="sub">
          Comunidades, chat em tempo real (Elixir) e voz WebRTC ao vivo (Go SFU) com atualizações automáticas integradas no aplicativo.
        </p>
        <div class="notes">
          <strong>Novidades da versão v#{escape_html(version)}:</strong><br/>
          #{escape_html(notes)}
        </div>
        <div class="server-box">
          Servidor pré-configurado: #{escape_html(base)}
        </div>
        <a class="btn #{if has_pkg, do: "", else: "disabled"}" href="#{escape_html(download_href)}">
          #{if has_pkg, do: "⬇ Baixar VoxGuild v#{escape_html(version)} Windows (.zip • #{size_mb} MB)", else: "Pacote ainda não publicado no servidor"}
        </a>
        <div class="meta">
          Extraia o .zip e abra <strong>voxguild.exe</strong>. Quando saírem novas versões, o próprio aplicativo avisa e atualiza sozinho!
        </div>
      </div>
    </body>
    </html>
    """

    conn
    |> put_resp_content_type("text/html")
    |> send_resp(200, html)
  end

  defp read_manifest do
    upload_dir = Application.fetch_env!(:voxguild, :upload_dir)
    manifest_path = Path.join([upload_dir, "releases", "latest.json"])

    with true <- File.exists?(manifest_path),
         {:ok, raw} <- File.read(manifest_path),
         {:ok, decoded} when is_map(decoded) <- Jason.decode(String.trim_leading(raw, "\uFEFF")) do
      {:ok, Map.put(decoded, "available", true)}
    else
      _ -> :error
    end
  end

  defp request_base_url(conn) do
    forwarded_proto = get_req_header(conn, "x-forwarded-proto") |> List.first()
    scheme = forwarded_proto || Atom.to_string(conn.scheme)

    host_header = get_req_header(conn, "host") |> List.first()

    if host_header && host_header != "" do
      "#{scheme}://#{host_header}"
    else
      port_part =
        if (scheme == "http" and conn.port == 80) or (scheme == "https" and conn.port == 443),
          do: "",
          else: ":#{conn.port}"

      "#{scheme}://#{conn.host}#{port_part}"
    end
  end

  defp escape_html(val) do
    val
    |> to_string()
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&#39;")
  end
end
