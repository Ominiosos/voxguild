defmodule VoxGuild.Token do
  @moduledoc """
  Zero-dependency HMAC-SHA256 JWT signer/verifier with unique JTI claims,
  revocation enforcement, and Go Voice SFU interoperability.
  """

  @header %{"alg" => "HS256", "typ" => "JWT"}

  @spec sign_auth_token(String.t(), pos_integer()) :: String.t()
  def sign_auth_token(user_id, ttl_seconds \\ 60 * 60 * 24 * 30) do
    now = System.system_time(:second)

    claims = %{
      "sub" => user_id,
      "typ" => "access",
      "jti" => generate_jti(),
      "iat" => now,
      "exp" => now + ttl_seconds
    }

    sign(claims, jwt_secret())
  end

  @spec verify_auth_token(String.t()) :: {:ok, map()} | {:error, atom()}
  def verify_auth_token(token) do
    with {:ok, claims} <- verify(token, jwt_secret()),
         "access" <- claims["typ"],
         false <- VoxGuild.Security.revoked?(claims["jti"]) do
      {:ok, claims}
    else
      true -> {:error, :token_revoked}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :invalid_token_type}
    end
  end

  @spec sign_voice_token(map(), pos_integer()) :: String.t()
  def sign_voice_token(attrs, ttl_seconds \\ 60 * 5) do
    now = System.system_time(:second)

    claims = %{
      "sub" => attrs.user_id,
      "typ" => "voice",
      "jti" => generate_jti(),
      "server_id" => attrs.server_id,
      "channel_id" => attrs.channel_id,
      "display_name" => attrs.display_name,
      "avatar_color" => attrs.avatar_color,
      "photo_url" => Map.get(attrs, :photo_url),
      "avatar_frame" => Map.get(attrs, :avatar_frame, "none"),
      "role_color" => attrs.role_color,
      "iat" => now,
      "exp" => now + ttl_seconds
    }

    sign(claims, internal_secret())
  end

  @spec verify_voice_token(String.t()) :: {:ok, map()} | {:error, atom()}
  def verify_voice_token(token) do
    with {:ok, claims} <- verify(token, internal_secret()),
         "voice" <- claims["typ"] do
      {:ok, claims}
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, :invalid_token_type}
    end
  end

  @spec sign(map(), String.t()) :: String.t()
  def sign(claims, secret) when is_map(claims) and is_binary(secret) do
    header_b64 = encode_segment(@header)
    payload_b64 = encode_segment(claims)
    signing_input = "#{header_b64}.#{payload_b64}"
    sig = :crypto.mac(:hmac, :sha256, secret, signing_input) |> b64_encode()
    "#{signing_input}.#{sig}"
  end

  @spec verify(String.t(), String.t()) :: {:ok, map()} | {:error, atom()}
  def verify(token, secret) when is_binary(token) and is_binary(secret) do
    with true <- byte_size(token) <= 4096,
         [header_b64, payload_b64, sig_b64] <- String.split(token, "."),
         {:ok, header_json} <- b64_decode(header_b64),
         {:ok, %{"alg" => "HS256"}} <- Jason.decode(header_json),
         signing_input = "#{header_b64}.#{payload_b64}",
         expected_sig = :crypto.mac(:hmac, :sha256, secret, signing_input) |> b64_encode(),
         true <- secure_compare(expected_sig, sig_b64),
         {:ok, payload_json} <- b64_decode(payload_b64),
         {:ok, claims} when is_map(claims) <- Jason.decode(payload_json),
         true <- not expired?(claims["exp"]) do
      {:ok, claims}
    else
      false -> {:error, :invalid_signature_or_expired}
      _ -> {:error, :invalid_token}
    end
  end

  defp generate_jti do
    :crypto.strong_rand_bytes(16) |> b64_encode()
  end

  defp encode_segment(map), do: map |> Jason.encode!() |> b64_encode()
  defp b64_encode(bin), do: Base.url_encode64(bin, padding: false)
  defp b64_decode(str), do: Base.url_decode64(str, padding: false)

  defp expired?(exp) when is_integer(exp), do: System.system_time(:second) >= exp
  defp expired?(_), do: true

  defp secure_compare(a, b) when byte_size(a) == byte_size(b) do
    :crypto.hash_equals(a, b)
  end

  defp secure_compare(_, _), do: false

  defp jwt_secret, do: Application.fetch_env!(:voxguild, :jwt_secret)
  defp internal_secret, do: Application.fetch_env!(:voxguild, :internal_shared_secret)
end
