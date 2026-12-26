defmodule VoxGuild.TokenTest do
  use ExUnit.Case, async: true

  test "signs and verifies auth token and supports immediate server-side JTI revocation" do
    token = VoxGuild.Token.sign_auth_token("user-123")
    assert {:ok, claims} = VoxGuild.Token.verify_auth_token(token)
    assert claims["sub"] == "user-123"
    assert claims["typ"] == "access"
    assert is_binary(claims["jti"]) and byte_size(claims["jti"]) >= 16

    assert :ok = VoxGuild.Security.revoke_token(claims["jti"], claims["exp"])
    assert {:error, :token_revoked} = VoxGuild.Token.verify_auth_token(token)
  end

  test "signs and verifies voice token for Go SFU" do
    token =
      VoxGuild.Token.sign_voice_token(%{
        user_id: "u1",
        server_id: "s1",
        channel_id: "c1",
        display_name: "Leruya",
        avatar_color: "#5865F2",
        role_color: "#F0B232"
      })

    assert {:ok, claims} = VoxGuild.Token.verify_voice_token(token)
    assert claims["channel_id"] == "c1"
    assert claims["typ"] == "voice"
  end

  test "signs private media URLs with HMAC-SHA256 and blocks path traversal or tampering" do
    fname = "550e8400-e29b-41d4-a716-446655440000.png"
    signed = VoxGuild.Security.sign_media_path(fname, 600)
    assert String.starts_with?(signed, "/api/media/#{fname}?")

    uri = URI.parse(signed)
    params = URI.decode_query(uri.query)

    assert VoxGuild.Security.verify_media_signature(fname, params["exp"], params["sig"])
    refute VoxGuild.Security.verify_media_signature(fname, params["exp"], params["sig"] <> "x")
    refute VoxGuild.Security.verify_media_signature(
             "11111111-2222-3333-4444-555555555555.png",
             params["exp"],
             params["sig"]
           )
    assert VoxGuild.Security.sign_media_path("../../.env") == nil
    refute VoxGuild.Security.valid_media_filename?("../secret.png")
    refute VoxGuild.Security.valid_media_filename?("550e8400-e29b-41d4-a716-446655440000.html")
  end

  test "enforces ETS sliding rate limits" do
    key = "test_rate:#{System.unique_integer([:positive])}"
    assert :ok = VoxGuild.Security.check_rate_limit(key, 3, 60)
    assert :ok = VoxGuild.Security.check_rate_limit(key, 3, 60)
    assert :ok = VoxGuild.Security.check_rate_limit(key, 3, 60)
    assert {:error, :rate_limited, retry} = VoxGuild.Security.check_rate_limit(key, 3, 60)
    assert retry >= 1
  end
end
