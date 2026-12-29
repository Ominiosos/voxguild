defmodule VoxGuildWeb.UploadController do
  use VoxGuildWeb, :controller

  alias VoxGuild.Media.UploadedBlob
  alias VoxGuild.Repo
  alias VoxGuild.Security

  def create(conn, %{"file" => %Plug.Upload{} = upload}) do
    user = conn.assigns[:current_user]
    rate_key = "upload:u:#{(user && user.id) || "anon"}"

    case Security.check_rate_limit(rate_key, 15, 60) do
      {:error, :rate_limited, retry_after} ->
        conn
        |> put_resp_header("retry-after", Integer.to_string(retry_after))
        |> put_status(:too_many_requests)
        |> json(%{error: "Limite de uploads atingido. Aguarde #{retry_after}s."})

      :ok ->
        max_bytes = Application.fetch_env!(:voxguild, :upload_max_bytes)

        case File.stat(upload.path) do
          {:ok, %{size: size}} when size <= 0 ->
            conn |> put_status(:bad_request) |> json(%{error: "Arquivo vazio."})

          {:ok, %{size: size}} when size > max_bytes ->
            conn
            |> put_status(:payload_too_large)
            |> json(%{error: "Imagem acima do limite permitido."})

          {:ok, _stat} ->
            case detect_upload_magic(upload.path, upload.filename) do
              {:ok, ext, kind} ->
                upload_dir = Application.fetch_env!(:voxguild, :upload_dir)
                File.mkdir_p!(upload_dir)

                filename = "#{Ecto.UUID.generate()}#{ext}"
                dest = Path.join(upload_dir, filename)
                raw_bytes = File.read!(upload.path)
                File.write!(dest, raw_bytes)

                safe_original =
                  (upload.filename || filename)
                  |> Path.basename()
                  |> String.replace(~r/[^\w.\- ()\[\]]/u, "_")
                  |> String.slice(0, 80)

                _ =
                  %UploadedBlob{}
                  |> UploadedBlob.changeset(%{
                    filename: filename,
                    content_type: mime_for_filename(filename),
                    data: raw_bytes,
                    uploader_id: user && user.id
                  })
                  |> Repo.insert(
                    on_conflict: :replace_all,
                    conflict_target: :filename
                  )

                json(conn, %{
                  filename: filename,
                  originalName: safe_original,
                  kind: kind,
                  url: Security.sign_media_path(filename)
                })

              :error ->
                conn
                |> put_status(:unsupported_media_type)
                |> json(%{
                  error:
                    "Formato não suportado. Envie imagens (PNG, JPG, GIF, WebP) ou anexos seguros (PDF, ZIP, MP3, WAV, TXT, MD, JSON)."
                })
            end

          {:error, _} ->
            conn |> put_status(:bad_request) |> json(%{error: "Falha ao ler upload."})
        end
    end
  end

  def create(conn, _), do: conn |> put_status(:bad_request) |> json(%{error: "file required"})

  def show_media(conn, %{"filename" => filename} = params) do
    if Security.verify_media_signature(filename, params["exp"], params["sig"]) do
      upload_dir = Application.fetch_env!(:voxguild, :upload_dir) |> Path.expand()
      target_path = Path.join(upload_dir, filename) |> Path.expand()

      if String.starts_with?(target_path, upload_dir <> "/") or
           String.starts_with?(target_path, upload_dir <> "\\") do
        cond do
          File.regular?(target_path) ->
            conn
            |> put_media_security_headers(filename)
            |> send_file(200, target_path)

          blob = Repo.get_by(UploadedBlob, filename: filename) ->
            # Warm local disk cache asynchronously-safe for subsequent hits
            try do
              File.mkdir_p!(upload_dir)
              File.write!(target_path, blob.data)
            rescue
              _ -> :ok
            end

            conn
            |> put_media_security_headers(filename, blob.content_type)
            |> send_resp(200, blob.data)

          true ->
            conn |> put_status(:not_found) |> json(%{error: "not_found"})
        end
      else
        conn |> put_status(:forbidden) |> json(%{error: "forbidden"})
      end
    else
      conn
      |> put_status(:forbidden)
      |> json(%{error: "Acesso negado: assinatura de mídia inválida ou expirada."})
    end
  end

  defp detect_upload_magic(path, orig_name) do
    ext_hint = Path.extname(to_string(orig_name || "")) |> String.downcase()

    case File.open(path, [:read, :binary], fn io -> IO.binread(io, 16) end) do
      {:ok, <<0x89, "PNG", 0x0D, 0x0A, 0x1A, 0x0A, _::binary>>} ->
        {:ok, ".png", "image"}

      {:ok, <<0xFF, 0xD8, 0xFF, _::binary>>} ->
        {:ok, ".jpg", "image"}

      {:ok, <<"GIF87a", _::binary>>} ->
        {:ok, ".gif", "image"}

      {:ok, <<"GIF89a", _::binary>>} ->
        {:ok, ".gif", "image"}

      {:ok, <<"RIFF", _size::32, "WEBP", _::binary>>} ->
        {:ok, ".webp", "image"}

      {:ok, <<"%PDF-", _::binary>>} ->
        {:ok, ".pdf", "file"}

      {:ok, <<"PK", 0x03, 0x04, _::binary>>} ->
        {:ok, ".zip", "file"}

      {:ok, <<"RIFF", _size::32, "WAVE", _::binary>>} ->
        {:ok, ".wav", "file"}

      {:ok, <<"ID3", _::binary>>} ->
        {:ok, ".mp3", "file"}

      {:ok, <<0xFF, b, _::binary>>} when b in [0xFB, 0xF3, 0xF2, 0xFA] ->
        {:ok, ".mp3", "file"}

      {:ok, sample} when is_binary(sample) and ext_hint in [".txt", ".md", ".json"] ->
        raw = File.read!(path)

        if byte_size(raw) <= 2_000_000 and String.valid?(raw) do
          {:ok, ext_hint, "file"}
        else
          :error
        end

      _ ->
        :error
    end
  end

  defp put_media_security_headers(conn, filename, content_type \\ nil) do
    ext = Path.extname(filename) |> String.downcase()
    disposition = if ext in [".png", ".jpg", ".jpeg", ".gif", ".webp"], do: "inline", else: "attachment"

    conn
    |> put_resp_content_type(content_type || mime_for_filename(filename))
    |> put_resp_header("content-security-policy", "default-src 'none'; sandbox")
    |> put_resp_header("x-content-type-options", "nosniff")
    |> put_resp_header("cross-origin-resource-policy", "cross-origin")
    |> put_resp_header("content-disposition", "#{disposition}; filename=\"#{filename}\"")
    |> put_resp_header("cache-control", "private, max-age=3600")
  end

  defp mime_for_filename(name) do
    case Path.extname(name) |> String.downcase() do
      ".png" -> "image/png"
      ".jpg" -> "image/jpeg"
      ".jpeg" -> "image/jpeg"
      ".gif" -> "image/gif"
      ".webp" -> "image/webp"
      ".pdf" -> "application/pdf"
      ".zip" -> "application/zip"
      ".mp3" -> "audio/mpeg"
      ".wav" -> "audio/wav"
      ".json" -> "application/json"
      ".txt" -> "text/plain; charset=utf-8"
      ".md" -> "text/plain; charset=utf-8"
      _ -> "application/octet-stream"
    end
  end
end
