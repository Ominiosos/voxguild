defmodule VoxGuild.Security do
  @moduledoc """
  Centralized security subsystem providing:
  1. High-speed ETS rate limiting (login brute-force, registration spam, upload/API flood protection).
  2. Server-side JWT revocation (JTI denylist on logout / account kick).
  3. HMAC-SHA256 signed URLs for private chat & DM image attachments so uploaded user files are never public.
  """
  use GenServer

  @rate_table :voxguild_rate_limits
  @revoked_table :voxguild_revoked_tokens
  @sweep_interval_ms 60_000

  def start_link(_opts) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  @spec check_rate_limit(String.t(), pos_integer(), pos_integer()) ::
          :ok | {:error, :rate_limited, pos_integer()}
  def check_rate_limit(key, max_requests, window_sec \\ 60) do
    ensure_tables!()
    now = System.system_time(:second)
    bucket = div(now, window_sec)
    ets_key = {key, bucket}
    expires_at = (bucket + 1) * window_sec

    count =
      :ets.update_counter(
        @rate_table,
        ets_key,
        {2, 1},
        {ets_key, 0, expires_at}
      )

    if count <= max_requests do
      :ok
    else
      {:error, :rate_limited, max(1, expires_at - now)}
    end
  end

  @spec revoke_token(String.t() | nil, integer() | nil) :: :ok
  def revoke_token(jti, exp) when is_binary(jti) and jti != "" do
    ensure_tables!()
    ttl_exp = if is_integer(exp), do: exp, else: System.system_time(:second) + 86_400 * 7
    :ets.insert(@revoked_table, {jti, ttl_exp})
    :ok
  end

  def revoke_token(_, _), do: :ok

  @spec revoked?(String.t() | nil) :: boolean()
  def revoked?(jti) when is_binary(jti) and jti != "" do
    case :ets.whereis(@revoked_table) do
      :undefined ->
        false

      _ ->
        case :ets.lookup(@revoked_table, jti) do
          [{^jti, exp}] -> exp > System.system_time(:second)
          [] -> false
        end
    end
  end

  def revoked?(_), do: false

  # ==============================
  # Signed Private Media URLs
  # ==============================

  @spec sign_media_path(String.t() | nil, pos_integer()) :: String.t() | nil
  def sign_media_path(stored_ref, ttl_sec \\ 60 * 60 * 12)
  def sign_media_path(nil, _ttl), do: nil
  def sign_media_path("", _ttl), do: nil

  def sign_media_path(stored_ref, ttl_sec) when is_binary(stored_ref) do
    # External https URLs stay untouched; internal filenames get time-limited HMAC signatures
    if String.starts_with?(stored_ref, "http://") or String.starts_with?(stored_ref, "https://") do
      stored_ref
    else
      filename = extract_filename(stored_ref)

      if valid_media_filename?(filename) do
        exp = System.system_time(:second) + ttl_sec
        sig = compute_media_mac(filename, exp)
        "/api/media/#{filename}?exp=#{exp}&sig=#{sig}"
      else
        nil
      end
    end
  end

  @spec verify_media_signature(String.t(), String.t() | nil, String.t() | nil) :: boolean()
  def verify_media_signature(filename, exp_str, provided_sig)
      when is_binary(filename) and is_binary(exp_str) and is_binary(provided_sig) do
    with true <- valid_media_filename?(filename),
         {exp, ""} <- Integer.parse(exp_str),
         true <- exp > System.system_time(:second),
         expected = compute_media_mac(filename, exp),
         true <- byte_size(expected) == byte_size(provided_sig),
         true <- :crypto.hash_equals(expected, provided_sig) do
      true
    else
      _ -> false
    end
  end

  def verify_media_signature(_, _, _), do: false

  @spec valid_media_filename?(String.t()) :: boolean()
  def valid_media_filename?(name) when is_binary(name) do
    Regex.match?(
      ~r/^[0-9a-fA-F-]{36}\.(png|jpg|jpeg|webp|gif|pdf|zip|mp3|wav|txt|json|md)$/,
      name
    )
  end

  def valid_media_filename?(_), do: false

  defp extract_filename(ref) do
    ref
    |> String.split("?")
    |> List.first()
    |> Path.basename()
  end

  defp compute_media_mac(filename, exp) do
    secret = Application.fetch_env!(:voxguild, :jwt_secret)
    :crypto.mac(:hmac, :sha256, secret, "media:#{filename}:#{exp}")
    |> Base.url_encode64(padding: false)
  end

  # ==============================
  # GenServer Callbacks
  # ==============================

  @impl true
  def init(state) do
    ensure_tables!()
    Process.send_after(self(), :sweep, @sweep_interval_ms)
    {:ok, state}
  end

  @impl true
  def handle_info(:sweep, state) do
    now = System.system_time(:second)

    if :ets.whereis(@rate_table) != :undefined do
      :ets.select_delete(@rate_table, [{{:_, :_, :"$1"}, [{:<, :"$1", now}], [true]}])
    end

    if :ets.whereis(@revoked_table) != :undefined do
      :ets.select_delete(@revoked_table, [{{:_, :"$1"}, [{:<, :"$1", now}], [true]}])
    end

    Process.send_after(self(), :sweep, @sweep_interval_ms)
    {:noreply, state}
  end

  defp ensure_tables! do
    if :ets.whereis(@rate_table) == :undefined do
      try do
        :ets.new(@rate_table, [:named_table, :public, :set, {:write_concurrency, true}])
      rescue
        ArgumentError -> :ok
      end
    end

    if :ets.whereis(@revoked_table) == :undefined do
      try do
        :ets.new(@revoked_table, [:named_table, :public, :set, {:read_concurrency, true}])
      rescue
        ArgumentError -> :ok
      end
    end
  end
end
